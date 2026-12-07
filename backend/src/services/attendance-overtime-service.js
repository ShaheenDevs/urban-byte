'use strict';

const { Op } = require('sequelize');
const { AttendanceRecord, EmployeeOvertime, User, Branch, AuditLog } = require('../models');

function fail(message, status = 400, code = 'OVERTIME_ERROR') {
  return Object.assign(new Error(message), { statusCode: status, code });
}

function calculateOvertimeMinutes(workedMinutes) {
  return Math.max(0, Math.floor(Number(workedMinutes) || 0) - 480);
}

function localDate(value) {
  return new Date(new Date(value).getTime() + 5 * 60 * 60 * 1000).toISOString().slice(0, 10);
}

async function refreshDailyOvertime(transaction, restaurantId, branchId, userId, referenceDate) {
  const workDate = localDate(referenceDate);
  const start = new Date(workDate + 'T00:00:00+05:00');
  const end = new Date(start.getTime() + 86400000);
  const records = await AttendanceRecord.findAll({
    where: { restaurantId, branchId, userId, checkInAt: { [Op.gte]: start, [Op.lt]: end }, checkOutAt: { [Op.ne]: null } },
    attributes: ['checkInAt', 'checkOutAt'],
    transaction,
  });
  const workedMinutes = records.reduce((sum, row) =>
    sum + Math.max(0, Math.floor((new Date(row.checkOutAt) - new Date(row.checkInAt)) / 60000)), 0);
  const overtimeMinutes = calculateOvertimeMinutes(workedMinutes);
  const where = { restaurantId, branchId, userId, workDate };
  const existing = await EmployeeOvertime.findOne({ where, transaction, lock: transaction.LOCK.UPDATE });
  if (overtimeMinutes === 0) {
    if (existing && existing.status === 'pending') await existing.destroy({ transaction });
    return null;
  }
  if (!existing) {
    const created = await EmployeeOvertime.create({
      ...where, workedMinutes, overtimeMinutes, status: 'pending',
    }, { transaction });
    await AuditLog.create({
      restaurantId, branchId, actorUserId: userId, entityType: 'employee_overtime',
      entityId: String(created.id), action: 'attendance.overtime_requested',
      metadata: { userId, workDate, workedMinutes, overtimeMinutes },
      afterData: { status: 'pending', workedMinutes, overtimeMinutes },
    }, { transaction });
    return created;
  }
  if (Number(existing.workedMinutes) !== workedMinutes || Number(existing.overtimeMinutes) !== overtimeMinutes) {
    const before = { status: existing.status, workedMinutes: existing.workedMinutes, overtimeMinutes: existing.overtimeMinutes };
    await existing.update({
      workedMinutes, overtimeMinutes, status: 'pending',
      reviewedByUserId: null, reviewedAt: null, reviewNote: null,
    }, { transaction });
    await AuditLog.create({
      restaurantId, branchId, actorUserId: userId, entityType: 'employee_overtime',
      entityId: String(existing.id), action: 'attendance.overtime_recalculated',
      metadata: { userId, workDate, before, workedMinutes, overtimeMinutes },
      beforeData: before,
      afterData: { status: 'pending', workedMinutes, overtimeMinutes },
    }, { transaction });
  }
  return existing;
}

async function list(restaurantId, actor, query = {}) {
  const where = { restaurantId };
  const isAdmin = (actor.roles || []).includes('admin');
  const branchIds = (actor.branchIds || []).map(Number);
  if (query.branchId) {
    const branchId = Number(query.branchId);
    if (!Number.isSafeInteger(branchId) || branchId < 1) throw fail('Invalid branchId.');
    if (!isAdmin && !branchIds.includes(branchId)) throw fail('You are not assigned to this branch.', 403, 'BRANCH_FORBIDDEN');
    where.branchId = branchId;
  } else if (!isAdmin) {
    where.branchId = { [Op.in]: branchIds.length ? branchIds : [-1] };
  }
  if (query.status) {
    if (!['pending', 'approved', 'rejected'].includes(query.status)) throw fail('Invalid overtime status.');
    where.status = query.status;
  }
  if (query.periodMonth) {
    if (!/^\d{4}-(0[1-9]|1[0-2])$/.test(query.periodMonth)) throw fail('periodMonth must use YYYY-MM format.');
    where.workDate = { [Op.between]: [query.periodMonth + '-01', query.periodMonth + '-31'] };
  }
  return EmployeeOvertime.findAll({
    where,
    include: [
      { model: User, as: 'employee', attributes: ['id', 'name', 'email'] },
      { model: Branch, as: 'branch', attributes: ['id', 'name', 'code'] },
      { model: User, as: 'reviewer', attributes: ['id', 'name'] },
    ],
    order: [['workDate', 'DESC'], ['createdAt', 'DESC']],
    limit: 500,
  });
}

async function decide(restaurantId, actor, overtimeId, input = {}) {
  const decision = input.decision;
  if (!['approve', 'reject'].includes(decision)) throw fail('Decision must be approve or reject.');
  const id = Number(overtimeId);
  if (!Number.isSafeInteger(id) || id < 1) throw fail('Invalid overtime record id.');
  const { sequelize } = require('../models');
  return sequelize.transaction(async (transaction) => {
    const record = await EmployeeOvertime.findOne({
      where: { id, restaurantId }, transaction, lock: transaction.LOCK.UPDATE,
    });
    if (!record) throw fail('Overtime record not found.', 404, 'OVERTIME_NOT_FOUND');
    if (!(actor.roles || []).includes('admin') && !(actor.branchIds || []).map(Number).includes(Number(record.branchId))) {
      throw fail('You are not assigned to this branch.', 403, 'BRANCH_FORBIDDEN');
    }
    if (record.status !== 'pending') throw fail('Only pending overtime can be reviewed.', 409, 'OVERTIME_ALREADY_REVIEWED');
    record.status = decision === 'approve' ? 'approved' : 'rejected';
    record.reviewedByUserId = actor.id;
    record.reviewedAt = new Date();
    record.reviewNote = String(input.note || '').trim().slice(0, 500) || null;
    await record.save({ transaction });
    await AuditLog.create({
      restaurantId, branchId: record.branchId, actorUserId: actor.id,
      entityType: 'employee_overtime', entityId: String(record.id),
      action: decision === 'approve' ? 'attendance.overtime_approved' : 'attendance.overtime_rejected',
      metadata: { userId: record.userId, workDate: record.workDate, workedMinutes: record.workedMinutes, overtimeMinutes: record.overtimeMinutes, decision },
      afterData: { status: record.status, reviewedByUserId: actor.id, reviewedAt: record.reviewedAt, reviewNote: record.reviewNote },
    }, { transaction });
    return record;
  });
}

module.exports = { calculateOvertimeMinutes, refreshDailyOvertime, list, decide };
