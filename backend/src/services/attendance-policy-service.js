'use strict';
const { Op } = require('sequelize');
const { AttendancePolicy, EmployeeLeave, EmployeeShift, AttendanceRecord, User, UserBranch, Branch, AuditLog, sequelize } = require('../models');
const { validDate } = require('./employee-shift-validation');
function fail(message, status = 400, code = 'ATTENDANCE_POLICY_ERROR') { return Object.assign(new Error(message), { statusCode: status, code }); }
function canAccess(actor, branchId) { return (actor.roles || []).includes('admin') || (actor.branchIds || []).map(Number).includes(Number(branchId)); }
async function branch(restaurantId, actor, branchId, transaction) {
  if (!Number.isSafeInteger(branchId) || branchId < 1) throw fail('Valid branchId is required.');
  const row = await Branch.findOne({ where: { id: branchId, restaurantId, isActive: true }, transaction });
  if (!row) throw fail('Branch not found or inactive.', 404, 'BRANCH_NOT_FOUND');
  if (!canAccess(actor, branchId)) throw fail('You are not assigned to this branch.', 403, 'BRANCH_FORBIDDEN');
  return row;
}
async function getPolicy(restaurantId, actor, branchId) {
  await branch(restaurantId, actor, Number(branchId));
  const [policy] = await AttendancePolicy.findOrCreate({
    where: { restaurantId, branchId: Number(branchId) },
    defaults: { restaurantId, branchId: Number(branchId), lateGraceMinutes: 10, lateDeductionPerMinute: 0, deductAbsence: true },
  });
  return policy;
}
async function savePolicy(restaurantId, actor, input = {}, ipAddress) {
  const branchId = Number(input.branchId), grace = Number(input.lateGraceMinutes);
  const perMinute = Number(input.lateDeductionPerMinute ?? 0);
  if (!Number.isInteger(grace) || grace < 0 || grace > 240) throw fail('Grace minutes must be between 0 and 240.');
  if (!Number.isFinite(perMinute) || perMinute < 0 || perMinute > 100000) throw fail('Late deduction per minute is invalid.');
  return sequelize.transaction(async (transaction) => {
    await branch(restaurantId, actor, branchId, transaction);
    const [policy] = await AttendancePolicy.findOrCreate({ where: { restaurantId, branchId }, defaults: { restaurantId, branchId }, transaction });
    const before = policy.get({ plain: true });
    await policy.update({ lateGraceMinutes: grace, lateDeductionPerMinute: perMinute.toFixed(2), deductAbsence: input.deductAbsence !== false }, { transaction });
    await AuditLog.create({ restaurantId, branchId, actorUserId: actor.id, entityType: 'attendance_policy', entityId: String(policy.id), action: 'attendance.policy_updated', metadata: { before, after: policy.get({ plain: true }) }, afterData: policy.get({ plain: true }), ipAddress: ipAddress || null }, { transaction });
    return policy;
  });
}
async function requestLeave(restaurantId, userId, input = {}, ipAddress) {
  const branchId = Number(input.branchId), startDate = input.startDate, endDate = input.endDate;
  if (!validDate(startDate) || !validDate(endDate) || endDate < startDate) throw fail('Enter valid leave dates in YYYY-MM-DD format.');
  if (!['paid', 'unpaid'].includes(input.leaveType)) throw fail('Leave type must be paid or unpaid.');
  const reason = String(input.reason || '').trim().slice(0, 500);
  if (!reason) throw fail('Leave reason is required.');
  return sequelize.transaction(async (transaction) => {
    const employee = await User.findOne({ where: { id: userId, restaurantId, isActive: true }, transaction });
    if (!employee) throw fail('Active employee not found.', 404, 'STAFF_NOT_FOUND');
    const activeBranch = await Branch.findOne({ where: { id: branchId, restaurantId, isActive: true }, transaction });
    if (!activeBranch) throw fail('Branch not found or inactive.', 404, 'BRANCH_NOT_FOUND');
    const assigned = await UserBranch.findOne({ where: { userId, branchId }, transaction });
    if (!assigned) throw fail('You are not assigned to this branch.', 403, 'BRANCH_FORBIDDEN');
    const overlap = await EmployeeLeave.findOne({ where: { restaurantId, userId, status: { [Op.in]: ['pending', 'approved'] }, startDate: { [Op.lte]: endDate }, endDate: { [Op.gte]: startDate }, }, transaction });
    if (overlap) throw fail('A pending or approved leave already overlaps these dates.', 409, 'LEAVE_OVERLAP');
    const leave = await EmployeeLeave.create({ restaurantId, branchId, userId, startDate, endDate, leaveType: input.leaveType, reason, requestedByUserId: userId }, { transaction });
    await AuditLog.create({ restaurantId, branchId, actorUserId: userId, entityType: 'employee_leave', entityId: String(leave.id), action: 'attendance.leave_requested', metadata: { startDate, endDate, leaveType: input.leaveType }, afterData: leave.get({ plain: true }), ipAddress: ipAddress || null }, { transaction });
    return leave;
  });
}
async function listLeaves(restaurantId, actor, query = {}) {
  const where = { restaurantId };
  if (query.mine === 'true') where.userId = actor.id;
  else if (query.branchId) { const id = Number(query.branchId); await branch(restaurantId, actor, id); where.branchId = id; }
  else if (!(actor.roles || []).includes('admin')) where.branchId = { [Op.in]: (actor.branchIds || []).map(Number) };
  if (query.status) { if (!['pending', 'approved', 'rejected'].includes(query.status)) throw fail('Invalid leave status.'); where.status = query.status; }
  return EmployeeLeave.findAll({ where, include: [{ model: User, as: 'employee', attributes: ['id', 'name', 'email'] }, { model: Branch, as: 'branch', attributes: ['id', 'name'] }], order: [['createdAt', 'DESC']], limit: 300 });
}
async function decideLeave(restaurantId, actor, id, decision, ipAddress) {
  if (!['approve', 'reject'].includes(decision)) throw fail('Decision must be approve or reject.');
  return sequelize.transaction(async (transaction) => {
    const leave = await EmployeeLeave.findOne({ where: { id: Number(id), restaurantId }, transaction, lock: transaction.LOCK.UPDATE });
    if (!leave) throw fail('Leave request not found.', 404, 'LEAVE_NOT_FOUND');
    await branch(restaurantId, actor, leave.branchId, transaction);
    if (leave.status !== 'pending') throw fail('Only pending leave requests can be reviewed.', 409, 'LEAVE_STATUS_INVALID');
    if (decision === 'approve') {
      // Keep scheduled shifts intact; payroll needs them to classify approved leave correctly.
    }
    leave.status = decision === 'approve' ? 'approved' : 'rejected';
    leave.reviewedByUserId = actor.id; leave.reviewedAt = new Date();
    await leave.save({ transaction });
    await AuditLog.create({ restaurantId, branchId: leave.branchId, actorUserId: actor.id, entityType: 'employee_leave', entityId: String(leave.id), action: 'attendance.leave_' + (decision === 'approve' ? 'approved' : 'rejected'), metadata: { userId: leave.userId, startDate: leave.startDate, endDate: leave.endDate }, afterData: leave.get({ plain: true }), ipAddress: ipAddress || null }, { transaction });
    return leave;
  });
}
function summarizePayrollAttendance({ shifts, attendance, leaves, policy, monthStart, monthEnd }) {
  const byDate = new Map();
  for (const row of attendance) {
    const date = new Date(new Date(row.checkInAt).getTime() + 5 * 60 * 60 * 1000).toISOString().slice(0, 10);
    const current = byDate.get(date) || [];
    current.push(row); byDate.set(date, current);
  }
  const leaveByDate = new Map();
  for (const leave of leaves) {
    for (let day = leave.startDate; day <= leave.endDate; day = new Date(new Date(day + 'T00:00:00Z').getTime() + 86400000).toISOString().slice(0, 10)) {
      if (day >= monthStart && day <= monthEnd) leaveByDate.set(day, leave.leaveType);
    }
  }
  const shiftByDate = new Map();
  for (const shift of shifts) {
    if (shift.shiftDate < monthStart || shift.shiftDate > monthEnd || shift.status !== 'scheduled') continue;
    const existing = shiftByDate.get(shift.shiftDate);
    if (!existing || String(shift.startTime) < String(existing.startTime)) shiftByDate.set(shift.shiftDate, shift);
  }
  let scheduledDays = 0, absentDays = 0, paidLeaveDays = 0, unpaidLeaveDays = 0, lateMinutes = 0, lateDeduction = 0;
  const grace = Number(policy?.lateGraceMinutes ?? 10);
  const rate = Number(policy?.lateDeductionPerMinute ?? 0);
  for (const [date, shift] of shiftByDate) {
    scheduledDays++;
    const leaveType = leaveByDate.get(date);
    if (leaveType === 'paid') { paidLeaveDays++; continue; }
    if (leaveType === 'unpaid') { unpaidLeaveDays++; absentDays++; continue; }
    const records = byDate.get(date) || [];
    if (!records.length) { absentDays++; continue; }
    const earliest = records.reduce((min, row) => new Date(row.checkInAt) < min ? new Date(row.checkInAt) : min, new Date(records[0].checkInAt));
    const [hour, minute] = String(shift.startTime).slice(0, 5).split(':').map(Number);
    const scheduledAt = new Date(date + 'T00:00:00+05:00');
    scheduledAt.setUTCHours(scheduledAt.getUTCHours() + hour, scheduledAt.getUTCMinutes() + minute, 0, 0);
    const late = Math.max(0, Math.floor((earliest - scheduledAt) / 60000) - grace);
    if (late > 0) { lateMinutes += late; lateDeduction += late * rate; }
  }
  return { scheduledDays, absentDays, paidLeaveDays, unpaidLeaveDays, lateMinutes, lateDeduction: Number(lateDeduction.toFixed(2)) };
}
module.exports = { getPolicy, savePolicy, requestLeave, listLeaves, decideLeave, summarizePayrollAttendance };
