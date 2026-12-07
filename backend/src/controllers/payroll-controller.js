'use strict';
const service = require('../services/payroll-service');
const { success } = require('../utils/api-response');
function restaurant(req) {
  const id = Number(req.auth?.restaurantId);
  if (!Number.isSafeInteger(id) || id < 1) throw Object.assign(new Error('Restaurant context missing.'), { statusCode: 403 });
  return id;
}
function actor(req) {
  return { id: req.auth?.sub, roles: req.user?.roles || [], branchIds: req.user?.branchIds || [], ipAddress: req.ip };
}
const wrap = (fn, message, status = 200) => (req, res, next) => Promise.resolve().then(() => fn(req)).then((data) => success(res, data, message, status)).catch(next);
module.exports = {
  mine: wrap((req) => service.myPayroll(restaurant(req), req.auth.sub), 'Your payroll information loaded.'),
  salaries: wrap((req) => service.listSalaries(restaurant(req), actor(req), req.query), 'Employee salary settings loaded.'),
  setSalary: wrap((req) => service.setSalary(restaurant(req), actor(req), req.params.userId, req.body || {}), 'Employee salary settings saved.'),
  generate: wrap((req) => service.generate(restaurant(req), actor(req), req.body || {}), 'Payroll generated.', 201),
  list: wrap((req) => service.listPayroll(restaurant(req), actor(req), req.query), 'Payroll records loaded.'),
  advances: wrap((req) => service.listAdvances(restaurant(req), actor(req), req.query), 'Employee advances loaded.'),
  createAdvance: wrap((req) => service.createAdvance(restaurant(req), actor(req), req.body || {}), 'Employee advance request created.', 201),
  decideAdvance: wrap((req) => service.decideAdvance(restaurant(req), actor(req), req.params.advanceId, req.body?.decision), 'Employee advance decision saved.'),
  adjust: wrap((req) => service.adjustDraft(restaurant(req), actor(req), req.params.payrollId, req.body || {}), 'Draft payroll adjusted.'),
  approve: wrap((req) => service.approve(restaurant(req), actor(req), req.params.payrollId), 'Payroll approved.'),
  pay: wrap((req) => service.markPaid(restaurant(req), actor(req), req.params.payrollId, req.body || {}), 'Salary payment recorded.'),
};
