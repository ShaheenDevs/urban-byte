'use strict';

const { Op } = require('sequelize');
const overtimeService = require('./attendance-overtime-service');
const { AttendanceRecord, User, UserBranch, Role, Branch, AuditLog, EmployeeShift, EmployeeLeave, AttendancePolicy, sequelize } = require('../models');

function fail(message, status = 400, code = 'ATTENDANCE_ERROR') {
  const error = new Error(message); error.statusCode = status; error.code = code; return error;
}
async function assertBranchAccess(restaurantId, userId, branchId, transaction) {
  const branch = await Branch.findOne({ where: { id: branchId, restaurantId, isActive: true }, transaction });
  if (!branch) throw fail('Branch not found or inactive.', 404, 'BRANCH_NOT_FOUND');
  const account = await User.findByPk(userId, { include: [{ model: Role, as: 'roles', through: { attributes: [] } }], transaction });
  if ((account?.roles || []).some((role) => role.slug === 'admin')) return branch;
  const assignment = await UserBranch.findOne({ where: { userId, branchId }, transaction });
  if (!assignment) throw fail('You are not assigned to this branch.', 403, 'BRANCH_FORBIDDEN');
  return branch;
}
async function audit(transaction, restaurantId, userId, record, action, ipAddress) {
  await AuditLog.create({
    restaurantId, branchId: record.branchId, actorUserId: userId, entityType: 'attendance', entityId: String(record.id),
    action, metadata: { branchId: record.branchId, checkInAt: record.checkInAt, checkOutAt: record.checkOutAt }, afterData: { branchId: record.branchId, userId: record.userId, checkInAt: record.checkInAt, checkOutAt: record.checkOutAt }, ipAddress: ipAddress || null,
  }, { transaction });
}
async function checkIn(restaurantId, userId, input = {}, ipAddress) {
  const branchId = Number(input.branchId);
  if (!Number.isSafeInteger(branchId) || branchId < 1) throw fail('A valid branchId is required.');
  return sequelize.transaction(async (transaction) => {
    const user = await User.findOne({ where: { id: userId, restaurantId, isActive: true }, transaction, lock: transaction.LOCK.UPDATE });
    if (!user) throw fail('Active staff account not found.', 404, 'STAFF_NOT_FOUND');
    await assertBranchAccess(restaurantId, userId, branchId, transaction);
    const open = await AttendanceRecord.findOne({ where: { restaurantId, userId, checkOutAt: null }, transaction, lock: transaction.LOCK.UPDATE });
    if (open) throw fail('You already have an open attendance shift. Check out before starting another.', 409, 'ATTENDANCE_ALREADY_OPEN');
    const record = await AttendanceRecord.create({
      restaurantId, branchId, userId, checkInAt: new Date(),
      checkInNote: input.note ? String(input.note).trim().slice(0, 250) : null,
    }, { transaction });
    await audit(transaction, restaurantId, userId, record, 'attendance.checked_in', ipAddress);
    return record;
  });
}
async function checkOut(restaurantId, userId, input = {}, ipAddress) {
  return sequelize.transaction(async (transaction) => {
    const user = await User.findOne({ where: { id: userId, restaurantId, isActive: true }, transaction, lock: transaction.LOCK.UPDATE });
    if (!user) throw fail('Active staff account not found.', 404, 'STAFF_NOT_FOUND');
    const record = await AttendanceRecord.findOne({
      where: { restaurantId, userId, checkOutAt: null }, transaction, lock: transaction.LOCK.UPDATE,
    });
    if (!record) throw fail('No open attendance shift found.', 409, 'ATTENDANCE_NOT_OPEN');
    record.checkOutAt = new Date();
    record.checkOutNote = input.note ? String(input.note).trim().slice(0, 250) : null;
    await record.save({ transaction });
    await overtimeService.refreshDailyOvertime(transaction, restaurantId, record.branchId, userId, record.checkInAt);
    await audit(transaction, restaurantId, userId, record, 'attendance.checked_out', ipAddress);
    return record;
  });
}

async function createManual(restaurantId, actor, input = {}, ipAddress) {
  const branchId = Number(input.branchId);
  const userId = Number(input.userId);
  const checkInAt = new Date(input.checkInAt);
  const checkOutAt = input.checkOutAt ? new Date(input.checkOutAt) : null;
  if (!Number.isSafeInteger(branchId) || branchId < 1 || !Number.isSafeInteger(userId) || userId < 1) throw fail('A valid employee and branch are required.');
  if (!input.checkInAt || Number.isNaN(checkInAt.getTime())) throw fail('A valid check-in date and time are required.');
  if (input.checkOutAt && (!checkOutAt || Number.isNaN(checkOutAt.getTime()))) throw fail('A valid check-out date and time is required.');
  if (checkOutAt && checkOutAt <= checkInAt) throw fail('Check-out must be later than check-in.');
  const note = String(input.note || '').trim().slice(0, 250);
  return sequelize.transaction(async (transaction) => {
    const branch = await Branch.findOne({ where: { id: branchId, restaurantId, isActive: true }, transaction });
    if (!branch) throw fail('Branch not found or inactive.', 404, 'BRANCH_NOT_FOUND');
    const actorIsAdmin = (actor.roles || []).includes('admin');
    const actorBranches = (actor.branchIds || []).map(Number);
    if (!actorIsAdmin && !actorBranches.includes(branchId)) throw fail('You are not assigned to this branch.', 403, 'BRANCH_FORBIDDEN');
    const staff = await User.findOne({ where: { id: userId, restaurantId, isActive: true }, transaction });
    if (!staff) throw fail('Active employee not found.', 404, 'STAFF_NOT_FOUND');
    const assigned = await UserBranch.findOne({ where: { userId, branchId }, transaction });
    if (!assigned) throw fail('Employee is not assigned to the selected branch.', 400, 'EMPLOYEE_BRANCH_MISMATCH');
    const open = await AttendanceRecord.findOne({ where: { restaurantId, userId, checkOutAt: null }, transaction, lock: transaction.LOCK.UPDATE });
    if (open) throw fail('Employee already has an open attendance record.', 409, 'ATTENDANCE_ALREADY_OPEN');
    const record = await AttendanceRecord.create({
      restaurantId, branchId, userId, checkInAt, checkOutAt,
      checkInNote: note || 'Manually entered by manager',
      checkOutNote: checkOutAt ? (note || 'Manually entered by manager') : null,
    }, { transaction });
    if (checkOutAt) await overtimeService.refreshDailyOvertime(transaction, restaurantId, branchId, userId, checkInAt);
    await AuditLog.create({
      restaurantId, branchId, actorUserId: actor.id, entityType: 'attendance',
      entityId: String(record.id), action: 'attendance.manually_created',
      metadata: { userId, checkInAt, checkOutAt, note }, afterData: {
        userId, branchId, checkInAt, checkOutAt,
      }, ipAddress: ipAddress || null,
    }, { transaction });
    return record;
  });
}

async function current(restaurantId, userId) {
  return AttendanceRecord.findOne({
    where: { restaurantId, userId, checkOutAt: null },
    include: [{ model: Branch, as: 'branch', attributes: ['id', 'name', 'code'] }],
    order: [['checkInAt', 'DESC']],
  });
}
async function listMine(restaurantId, userId, query = {}) {
  const from = query.from || new Date(Date.now() + 5 * 60 * 60 * 1000 - 30 * 86400000).toISOString().slice(0, 10);
  const to = query.to || new Date(Date.now() + 5 * 60 * 60 * 1000).toISOString().slice(0, 10);
  const valid = (value) => {
    if (!/^\d{4}-\d{2}-\d{2}$/.test(value)) return false;
    const date = new Date(value + 'T00:00:00Z');
    return !Number.isNaN(date.getTime()) && date.toISOString().slice(0, 10) === value;
  };
  if (!valid(from) || !valid(to) || from > to) throw fail('Use valid from/to dates in YYYY-MM-DD format.');
  const start = new Date(from + 'T00:00:00+05:00');
  const end = new Date(new Date(to + 'T00:00:00+05:00').getTime() + 86400000);
  return AttendanceRecord.findAll({
    where: { restaurantId, userId, checkInAt: { [Op.gte]: start, [Op.lt]: end } },
    include: [{ model: Branch, as: 'branch', attributes: ['id', 'name', 'code'] }],
    order: [['checkInAt', 'DESC']],
    limit: Math.min(Math.max(Number(query.limit) || 100, 1), 200),
  });
}

async function list(restaurantId, query = {}, actor = {}) {
  const where = { restaurantId };
  const isAdmin = (actor.roles || []).includes('admin');
  const allowedBranches = (actor.branchIds || []).map(Number);
  if (query.branchId) {
    const branchId = Number(query.branchId);
    if (!Number.isSafeInteger(branchId) || branchId < 1) throw fail('Invalid branchId.');
    if (!isAdmin && !allowedBranches.includes(branchId)) throw fail('You are not assigned to this branch.', 403, 'BRANCH_FORBIDDEN');
    where.branchId = branchId;
  } else if (!isAdmin) {
    where.branchId = { [Op.in]: allowedBranches.length ? allowedBranches : [-1] };
  }
  if (query.userId) where.userId = Number(query.userId);
  if (query.from || query.to) {
    const from = query.from || query.to; const to = query.to || query.from;
    if (!/^\d{4}-\d{2}-\d{2}$/.test(from) || !/^\d{4}-\d{2}-\d{2}$/.test(to) || from > to) throw fail('Use valid YYYY-MM-DD from/to dates.');
    const start = new Date(from + 'T00:00:00+05:00');
    const end = new Date(new Date(to + 'T00:00:00+05:00').getTime() + 86400000);
    where.checkInAt = { [Op.gte]: start, [Op.lt]: end };
  }
  return AttendanceRecord.findAll({
    where, include: [
      { model: User, as: 'staff', attributes: ['id', 'name', 'email', 'phone'] },
      { model: Branch, as: 'branch', attributes: ['id', 'name', 'code'] },
    ], order: [['checkInAt', 'DESC']], limit: Math.min(Math.max(Number(query.limit) || 100, 1), 500),
  });
}


async function analytics(restaurantId, actor, query = {}) {
  const now = new Date(Date.now() + 5 * 60 * 60 * 1000);
  const year = Number(query.year || now.getUTCFullYear());
  const month = Number(query.month || now.getUTCMonth() + 1);
  if (!Number.isInteger(year) || year < 2020 || year > 2100 || !Number.isInteger(month) || month < 1 || month > 12) {
    throw fail('Provide a valid year and month.');
  }
  const monthStart = String(year).padStart(4, '0') + '-' + String(month).padStart(2, '0') + '-01';
  const monthEnd = new Date(Date.UTC(year, month, 0)).toISOString().slice(0, 10);
  const isAdmin = (actor.roles || []).includes('admin');
  const allowedBranches = (actor.branchIds || []).map(Number);
  const branchId = query.branchId ? Number(query.branchId) : null;
  if (branchId !== null && (!Number.isSafeInteger(branchId) || branchId < 1)) throw fail('Invalid branchId.');
  if (branchId !== null && !isAdmin && !allowedBranches.includes(branchId)) throw fail('You are not assigned to this branch.', 403, 'BRANCH_FORBIDDEN');
  const branchWhere = branchId !== null ? { branchId } : (!isAdmin ? { branchId: { [Op.in]: allowedBranches.length ? allowedBranches : [-1] } } : {});
  const attendanceStart = new Date(monthStart + 'T00:00:00+05:00');
  const attendanceEnd = new Date(new Date(monthEnd + 'T00:00:00+05:00').getTime() + 86400000);
  const baseWhere = { restaurantId, ...branchWhere };
  const [shifts, records, leaves] = await Promise.all([
    EmployeeShift.findAll({
      where: { ...baseWhere, shiftDate: { [Op.between]: [monthStart, monthEnd] }, status: 'scheduled' },
      include: [{ model: User, as: 'staff', attributes: ['id', 'name', 'email'] }],
      order: [['shiftDate', 'ASC'], ['startTime', 'ASC']],
    }),
    AttendanceRecord.findAll({
      where: { ...baseWhere, checkInAt: { [Op.gte]: attendanceStart, [Op.lt]: attendanceEnd } },
      include: [{ model: User, as: 'staff', attributes: ['id', 'name', 'email'] }],
      order: [['checkInAt', 'ASC']],
    }),
    EmployeeLeave.findAll({
      where: { ...baseWhere, status: 'approved', startDate: { [Op.lte]: monthEnd }, endDate: { [Op.gte]: monthStart } },
      include: [{ model: User, as: 'employee', attributes: ['id', 'name', 'email'] }],
    }),
  ]);
  const policies = await AttendancePolicy.findAll({ where: { restaurantId, ...branchWhere } });
  const policyByBranch = new Map(policies.map((row) => [Number(row.branchId), row]));
  const employees = new Map();
  const getEmployee = (user, branch) => {
    if (!user) return null;
    const key = String(user.id) + ':' + String(branch.id);
    if (!employees.has(key)) employees.set(key, {
      userId: Number(user.id), employeeName: user.name, email: user.email || null,
      branchId: Number(branch.id), branchName: branch.name,
      scheduledDays: 0, presentDays: 0, absentDays: 0, paidLeaveDays: 0,
      unpaidLeaveDays: 0, lateArrivals: 0, lateMinutes: 0,
      workedMinutes: 0, overtimeMinutes: 0,
    });
    return employees.get(key);
  };
  // Some Sequelize associations expose branch on the shift/record only when explicitly included.
  const branchLookupWhere = branchId !== null
    ? { id: branchId }
    : (!isAdmin ? { id: { [Op.in]: allowedBranches.length ? allowedBranches : [-1] } } : {});
  const branchRows = await Branch.findAll({ where: { restaurantId, ...branchLookupWhere }, attributes: ['id', 'name'] });
  const branches = new Map(branchRows.map((row) => [Number(row.id), row]));
  const scheduledByEmployee = new Map();
  for (const shift of shifts) {
    const employee = getEmployee(shift.staff, branches.get(Number(shift.branchId)));
    if (!employee) continue;
    const key = employee.userId + ':' + employee.branchId;
    const day = String(shift.shiftDate).slice(0, 10);
    if (!scheduledByEmployee.has(key)) scheduledByEmployee.set(key, new Map());
    const byDate = scheduledByEmployee.get(key);
    const existing = byDate.get(day);
    if (!existing || String(shift.startTime) < String(existing.startTime)) byDate.set(day, shift);
  }
  const attendanceByEmployee = new Map();
  const workedByEmployeeDate = new Map();
  for (const record of records) {
    const branch = branches.get(Number(record.branchId));
    const employee = getEmployee(record.staff, branch);
    if (!employee) continue;
    const key = employee.userId + ':' + employee.branchId;
    const date = new Date(new Date(record.checkInAt).getTime() + 5 * 60 * 60 * 1000).toISOString().slice(0, 10);
    if (!attendanceByEmployee.has(key)) attendanceByEmployee.set(key, new Map());
    const byDate = attendanceByEmployee.get(key);
    if (!byDate.has(date)) byDate.set(date, []);
    byDate.get(date).push(record);
    if (record.checkOutAt) {
      const minutes = Math.max(0, Math.floor((new Date(record.checkOutAt) - new Date(record.checkInAt)) / 60000));
      employee.workedMinutes += minutes;
      const workKey = key + ':' + date;
      workedByEmployeeDate.set(workKey, (workedByEmployeeDate.get(workKey) || 0) + minutes);
    }
  }
  const leavesByEmployee = new Map();
  for (const leave of leaves) {
    const branch = branches.get(Number(leave.branchId));
    const employee = getEmployee(leave.employee, branch);
    if (!employee) continue;
    const key = employee.userId + ':' + employee.branchId;
    if (!leavesByEmployee.has(key)) leavesByEmployee.set(key, new Map());
    for (let day = String(leave.startDate); day <= String(leave.endDate); day = new Date(new Date(day + 'T00:00:00Z').getTime() + 86400000).toISOString().slice(0, 10)) {
      if (day >= monthStart && day <= monthEnd) leavesByEmployee.get(key).set(day, leave.leaveType);
    }
  }
  for (const [key, byDate] of scheduledByEmployee) {
    const employee = employees.get(key);
    const attendanceDates = attendanceByEmployee.get(key) || new Map();
    const leaveDates = leavesByEmployee.get(key) || new Map();
    const policy = policyByBranch.get(employee.branchId);
    const grace = Number(policy?.lateGraceMinutes ?? 10);
    for (const [date, shift] of byDate) {
      employee.scheduledDays++;
      const leaveType = leaveDates.get(date);
      if (leaveType === 'paid') { employee.paidLeaveDays++; continue; }
      if (leaveType === 'unpaid') { employee.unpaidLeaveDays++; employee.absentDays++; continue; }
      const dayRecords = attendanceDates.get(date) || [];
      if (!dayRecords.length) { employee.absentDays++; continue; }
      employee.presentDays++;
      const earliest = dayRecords.reduce((value, item) => new Date(item.checkInAt) < value ? new Date(item.checkInAt) : value, new Date(dayRecords[0].checkInAt));
      const [hour, minute] = String(shift.startTime).slice(0, 5).split(':').map(Number);
      const scheduledAt = new Date(date + 'T00:00:00+05:00');
      scheduledAt.setUTCHours(scheduledAt.getUTCHours() + hour, scheduledAt.getUTCMinutes() + minute, 0, 0);
      const late = Math.max(0, Math.floor((earliest - scheduledAt) / 60000) - grace);
      if (late > 0) { employee.lateArrivals++; employee.lateMinutes += late; }
    }
  }
  for (const [workKey, minutes] of workedByEmployeeDate) {
    const separator = workKey.lastIndexOf(':');
    const employeeKey = workKey.slice(0, separator);
    const employee = employees.get(employeeKey);
    if (employee) employee.overtimeMinutes += Math.max(0, minutes - 8 * 60);
  }
  const rows = [...employees.values()].map((row) => ({
    ...row,
    attendancePercentage: row.scheduledDays ? Number(((row.presentDays + row.paidLeaveDays) / row.scheduledDays * 100).toFixed(1)) : 0,
    workedHours: Number((row.workedMinutes / 60).toFixed(2)),
    overtimeHours: Number((row.overtimeMinutes / 60).toFixed(2)),
  })).sort((a, b) => a.branchName.localeCompare(b.branchName) || a.employeeName.localeCompare(b.employeeName));
  const totals = rows.reduce((sum, row) => {
    for (const field of ['scheduledDays', 'presentDays', 'absentDays', 'paidLeaveDays', 'unpaidLeaveDays', 'lateArrivals', 'lateMinutes', 'workedMinutes', 'overtimeMinutes']) sum[field] += row[field];
    return sum;
  }, { scheduledDays: 0, presentDays: 0, absentDays: 0, paidLeaveDays: 0, unpaidLeaveDays: 0, lateArrivals: 0, lateMinutes: 0, workedMinutes: 0, overtimeMinutes: 0 });
  return {
    year, month, monthStart, monthEnd,
    totals: { ...totals, attendancePercentage: totals.scheduledDays ? Number(((totals.presentDays + totals.paidLeaveDays) / totals.scheduledDays * 100).toFixed(1)) : 0, workedHours: Number((totals.workedMinutes / 60).toFixed(2)), overtimeHours: Number((totals.overtimeMinutes / 60).toFixed(2)) },
    employees: rows,
  };
}

module.exports = { checkIn, checkOut, createManual, current, list, listMine, analytics };
