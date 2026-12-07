'use strict';

const { Op } = require('sequelize');
const { EmployeeSalarySetting, PayrollRecord, AttendanceRecord, User, UserBranch, Branch, AuditLog, sequelize } = require('../models');

function fail(message, status = 400, code = 'PAYROLL_ERROR') {
  return Object.assign(new Error(message), { statusCode: status, code });
}
function money(value, label) {
  const n = Number(value);
  if (!Number.isFinite(n) || n < 0 || n > 9999999999.99) throw fail(label + ' must be a valid non-negative amount.');
  return Number(n.toFixed(2));
}
function assertBranch(user, branchId) {
  if ((user.roles || []).includes('admin')) return;
  if (!(user.branchIds || []).map(Number).includes(Number(branchId))) throw fail('You are not assigned to this branch.', 403, 'BRANCH_FORBIDDEN');
}
function monthRange(month) {
  if (!/^\d{4}-(0[1-9]|1[0-2])$/.test(String(month || ''))) throw fail('periodMonth must use YYYY-MM format.');
  const [year, m] = month.split('-').map(Number);
  const days = new Date(Date.UTC(year, m, 0)).getUTCDate();
  return {
    days,
    start: new Date(`${month}-01T00:00:00+05:00`),
    end: new Date(m === 12 ? `${year + 1}-01-01T00:00:00+05:00` : `${year}-${String(m + 1).padStart(2, '0')}-01T00:00:00+05:00`),
  };
}
async function audit(transaction, restaurantId, actorId, record, action, metadata = {}) {
  await AuditLog.create({
    restaurantId, branchId: record.branchId, actorUserId: actorId,
    entityType: 'payroll', entityId: String(record.id), action,
    metadata: { userId: record.userId, periodMonth: record.periodMonth, netAmount: record.netAmount, status: record.status, ...metadata },
    afterData: { userId: record.userId, branchId: record.branchId, periodMonth: record.periodMonth, netAmount: record.netAmount, status: record.status, ...metadata },
  }, { transaction });
}
async function setSalary(restaurantId, actor, userId, input = {}) {
  const employeeId = Number(userId);
  if (!Number.isSafeInteger(employeeId) || employeeId < 1) throw fail('Invalid employee id.');
  const salaryType = input.salaryType || 'monthly';
  if (!['monthly', 'daily', 'hourly'].includes(salaryType)) throw fail('Salary type must be monthly, daily or hourly.');
  const baseSalary = money(input.baseSalary, 'Base salary');
  if (baseSalary <= 0) throw fail('Base salary must be greater than zero.');
  const monthlyAllowances = money(input.monthlyAllowances || 0, 'Monthly allowances');
  const overtimeHourlyRate = money(input.overtimeHourlyRate || 0, 'Overtime hourly rate');
  const effectiveFrom = input.effectiveFrom || new Date().toISOString().slice(0, 10);
  if (!/^\d{4}-\d{2}-\d{2}$/.test(effectiveFrom) || Number.isNaN(Date.parse(effectiveFrom)) || new Date(effectiveFrom).toISOString().slice(0, 10) !== effectiveFrom) throw fail('effectiveFrom must be a real YYYY-MM-DD date.');
  return sequelize.transaction(async (transaction) => {
    const employee = await User.findOne({ where: { id: employeeId, restaurantId, isActive: true }, transaction });
    if (!employee) throw fail('Active employee not found.', 404, 'STAFF_NOT_FOUND');
    if (!(actor.roles || []).includes('admin')) {
      const assignments = await UserBranch.findAll({ where: { userId: employeeId, branchId: { [Op.in]: (actor.branchIds || []).map(Number) } }, transaction, limit: 1 });
      if (!assignments.length) throw fail('Employee is not assigned to one of your branches.', 403, 'BRANCH_FORBIDDEN');
    }
    const [setting, created] = await EmployeeSalarySetting.findOrCreate({
      where: { restaurantId, userId: employeeId },
      defaults: { restaurantId, userId: employeeId, salaryType, baseSalary, monthlyAllowances, overtimeHourlyRate, effectiveFrom, isActive: true },
      transaction,
    });
    if (!created) await setting.update({ salaryType, baseSalary, monthlyAllowances, overtimeHourlyRate, effectiveFrom, isActive: true }, { transaction });
    await AuditLog.create({
      restaurantId, actorUserId: actor.id, entityType: 'employee_salary', entityId: String(employeeId),
      action: created ? 'payroll.salary_created' : 'payroll.salary_updated',
      metadata: { salaryType, baseSalary, monthlyAllowances, overtimeHourlyRate, effectiveFrom },
      afterData: { salaryType, baseSalary, monthlyAllowances, overtimeHourlyRate, effectiveFrom },
      ipAddress: actor.ipAddress || null,
    }, { transaction });
    return { ...setting.get({ plain: true }), employee: { id: String(employee.id), name: employee.name } };
  });
}
async function listSalaries(restaurantId, user, query = {}) {
  const where = { restaurantId };
  if (query.active !== undefined) where.isActive = query.active !== 'false';
  const branchId = query.branchId ? Number(query.branchId) : null;
  if (branchId) assertBranch(user, branchId);
  const settings = await EmployeeSalarySetting.findAll({
    where, include: [{ model: User, as: 'employee', attributes: ['id', 'name', 'email', 'phone', 'isActive'] }],
    order: [['updatedAt', 'DESC']], limit: 200,
  });
  const assignments = await UserBranch.findAll({
    where: branchId ? { branchId } : (user.roles || []).includes('admin') ? {} : { branchId: { [Op.in]: (user.branchIds || []).map(Number) } },
    attributes: ['userId'],
  });
  if (!(user.roles || []).includes('admin') || branchId) {
    const ids = new Set(assignments.map((row) => String(row.userId)));
    return settings.filter((row) => ids.has(String(row.userId)));
  }
  return settings;
}
async function generate(restaurantId, actor, input = {}) {
  const branchId = Number(input.branchId);
  if (!Number.isSafeInteger(branchId) || branchId < 1) throw fail('Valid branchId required.');
  assertBranch(actor, branchId);
  const { days, start, end } = monthRange(input.periodMonth);
  const deductions = 0;
  const advanceDeduction = 0;
  const branch = await Branch.findOne({ where: { id: branchId, restaurantId, isActive: true } });
  if (!branch) throw fail('Branch not found or inactive.', 404, 'BRANCH_NOT_FOUND');
  const assignments = await UserBranch.findAll({ where: { branchId }, attributes: ['userId'] });
  const userIds = assignments.map((row) => row.userId);
  if (!userIds.length) throw fail('No employees are assigned to this branch.');
  const employees = await User.findAll({ where: { id: userIds, restaurantId, isActive: true }, attributes: ['id', 'name'] });
  const created = [];
  for (const employee of employees) {
    const setting = await EmployeeSalarySetting.findOne({ where: { restaurantId, userId: employee.id, isActive: true } });
    if (!setting) continue;
    const existing = await PayrollRecord.findOne({ where: { restaurantId, userId: employee.id, periodMonth: input.periodMonth } });
    if (existing) continue;
    const effectiveStart = setting.effectiveFrom > input.periodMonth + '-31'
      ? null
      : new Date(Math.max(start.getTime(), new Date(setting.effectiveFrom + 'T00:00:00+05:00').getTime()));
    if (!effectiveStart || effectiveStart >= end) continue;
    const attendance = await AttendanceRecord.findAll({
      where: { restaurantId, branchId, userId: employee.id, checkInAt: { [Op.gte]: effectiveStart, [Op.lt]: end }, checkOutAt: { [Op.ne]: null } },
      attributes: ['checkInAt', 'checkOutAt'],
    });
    const presentDays = new Set(attendance.map((row) => {
      const date = new Date(new Date(row.checkInAt).getTime() + 5 * 60 * 60 * 1000);
      return date.toISOString().slice(0, 10);
    })).size;
    const workedHours = attendance.reduce((sum, row) => sum + Math.max(0, (new Date(row.checkOutAt) - new Date(row.checkInAt)) / 3600000), 0);
    const overtimeHours = attendance.reduce((sum, row) => sum + Math.max(0, ((new Date(row.checkOutAt) - new Date(row.checkInAt)) / 3600000) - 8), 0);
    const baseSalary = Number(setting.baseSalary);
    const monthlyAllowances = Number(setting.monthlyAllowances);
    const divisor = setting.salaryType === 'monthly' ? days : 1;
    const baseAmount = setting.salaryType === 'hourly' ? baseSalary * workedHours : setting.salaryType === 'daily' ? baseSalary * presentDays : (baseSalary / divisor) * presentDays;
    const allowanceAmount = (monthlyAllowances / days) * presentDays;
    const overtimeAmount = overtimeHours * Number(setting.overtimeHourlyRate);
    const gross = baseAmount + allowanceAmount + overtimeAmount;
    if (deductions + advanceDeduction > gross) throw fail('Deductions cannot exceed gross salary for ' + employee.name + '.');
    const record = await PayrollRecord.create({
      restaurantId, branchId, userId: employee.id, periodMonth: input.periodMonth,
      presentDays, workedHours: workedHours.toFixed(2), overtimeHours: overtimeHours.toFixed(2),
      baseAmount: baseAmount.toFixed(2), allowanceAmount: allowanceAmount.toFixed(2),
      overtimeAmount: overtimeAmount.toFixed(2), deductions: deductions.toFixed(2),
      advanceDeduction: advanceDeduction.toFixed(2), netAmount: (gross - deductions - advanceDeduction).toFixed(2), status: 'draft',
    });
    created.push(record);
  }
  return { periodMonth: input.periodMonth, branchId: String(branchId), generatedCount: created.length, skippedWithoutSalaryOrExistingPayroll: employees.length - created.length, records: created };
}
async function listPayroll(restaurantId, user, query = {}) {
  const where = { restaurantId };
  if (query.periodMonth) { monthRange(query.periodMonth); where.periodMonth = query.periodMonth; }
  if (query.status) {
    if (!['draft', 'approved', 'paid'].includes(query.status)) throw fail('Invalid payroll status.');
    where.status = query.status;
  }
  if (query.branchId) { where.branchId = Number(query.branchId); assertBranch(user, where.branchId); }
  else if (!(user.roles || []).includes('admin')) where.branchId = { [Op.in]: (user.branchIds || []).map(Number) };
  return PayrollRecord.findAll({
    where, include: [
      { model: User, as: 'employee', attributes: ['id', 'name', 'email', 'phone'] },
      { model: Branch, as: 'branch', attributes: ['id', 'name', 'code'] },
    ], order: [['periodMonth', 'DESC'], ['createdAt', 'DESC']], limit: 300,
  });
}

async function myPayroll(restaurantId, userId) {
  const salary = await EmployeeSalarySetting.findOne({
    where: { restaurantId, userId, isActive: true },
    attributes: ['salaryType', 'baseSalary', 'monthlyAllowances', 'overtimeHourlyRate', 'effectiveFrom'],
  });
  const records = await PayrollRecord.findAll({
    where: { restaurantId, userId },
    include: [{ model: Branch, as: 'branch', attributes: ['id', 'name', 'code'] }],
    order: [['periodMonth', 'DESC']],
    limit: 24,
  });
  return { salary, records };
}

async function adjustDraft(restaurantId, actor, id, input = {}) {
  return sequelize.transaction(async (transaction) => {
    const record = await PayrollRecord.findOne({
      where: { id: Number(id), restaurantId },
      transaction,
      lock: transaction.LOCK.UPDATE,
    });
    if (!record) throw fail('Payroll record not found.', 404, 'PAYROLL_NOT_FOUND');
    assertBranch(actor, record.branchId);
    if (record.status !== 'draft') throw fail('Only draft payroll can be adjusted.', 409, 'PAYROLL_STATUS_INVALID');

    const deductions = money(input.deductions === undefined ? record.deductions : input.deductions, 'Deductions');
    const advanceDeduction = money(input.advanceDeduction === undefined ? record.advanceDeduction : input.advanceDeduction, 'Advance deduction');
    const gross = Number(record.baseAmount) + Number(record.allowanceAmount) + Number(record.overtimeAmount);
    if (deductions + advanceDeduction > gross) throw fail('Total deductions cannot exceed gross salary.');

    const before = {
      deductions: Number(record.deductions),
      advanceDeduction: Number(record.advanceDeduction),
      netAmount: Number(record.netAmount),
    };
    record.deductions = deductions.toFixed(2);
    record.advanceDeduction = advanceDeduction.toFixed(2);
    record.netAmount = (gross - deductions - advanceDeduction).toFixed(2);
    await record.save({ transaction });
    await audit(transaction, restaurantId, actor.id, record, 'payroll.adjusted', {
      before,
      after: { deductions, advanceDeduction, netAmount: Number(record.netAmount) },
      reason: input.reason ? String(input.reason).trim().slice(0, 250) : null,
    });
    return record;
  });
}

async function decide(restaurantId, actor, id, action, input = {}) {
  return sequelize.transaction(async (transaction) => {
    const record = await PayrollRecord.findOne({ where: { id: Number(id), restaurantId }, transaction, lock: transaction.LOCK.UPDATE });
    if (!record) throw fail('Payroll record not found.', 404, 'PAYROLL_NOT_FOUND');
    assertBranch(actor, record.branchId);
    if (action === 'approve') {
      if (record.status !== 'draft') throw fail('Only draft payroll can be approved.', 409, 'PAYROLL_STATUS_INVALID');
      record.status = 'approved'; record.approvedByUserId = actor.id; record.approvedAt = new Date();
    } else {
      if (record.status !== 'approved') throw fail('Only approved payroll can be marked paid.', 409, 'PAYROLL_STATUS_INVALID');
      const method = input.paymentMethod;
      if (!['cash', 'bank_transfer', 'easypaisa', 'jazzcash'].includes(method)) throw fail('Select a valid salary payment method.');
      record.status = 'paid'; record.paidByUserId = actor.id; record.paidAt = new Date();
      record.paymentMethod = method;
      record.paymentReference = input.paymentReference ? String(input.paymentReference).trim().slice(0, 120) : null;
    }
    await record.save({ transaction });
    await audit(transaction, restaurantId, actor.id, record, action === 'approve' ? 'payroll.approved' : 'payroll.paid', { paymentMethod: record.paymentMethod, paymentReference: record.paymentReference });
    return record;
  });
}
module.exports = {
  setSalary, listSalaries, generate, listPayroll, myPayroll, adjustDraft,
  approve: (restaurantId, actor, id) => decide(restaurantId, actor, id, 'approve'),
  markPaid: (restaurantId, actor, id, input) => decide(restaurantId, actor, id, 'pay', input),
};
