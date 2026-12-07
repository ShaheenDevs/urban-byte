'use strict';

const service = require('../services/attendance-service');
const policyService = require('../services/attendance-policy-service');
const overtimeService = require('../services/attendance-overtime-service');
const { success } = require('../utils/api-response');

function restaurantId(req) {
  const id = Number(req.auth?.restaurantId);
  if (!Number.isSafeInteger(id) || id < 1) throw Object.assign(new Error('Staff account is not assigned to a restaurant.'), { statusCode: 403 });
  return id;
}
module.exports = {
  overtime(req, res, next) {
    overtimeService.list(restaurantId(req), { id: req.auth.sub, roles: req.user?.roles || [], branchIds: req.user?.branchIds || [] }, req.query)
      .then((data) => success(res, data, 'Employee overtime requests loaded.')).catch(next);
  },
  decideOvertime(req, res, next) {
    overtimeService.decide(restaurantId(req), { id: req.auth.sub, roles: req.user?.roles || [], branchIds: req.user?.branchIds || [] }, req.params.overtimeId, req.body || {})
      .then((data) => success(res, data, 'Overtime review saved.')).catch(next);
  },
  myLeaves(req, res, next) {
    policyService.listLeaves(restaurantId(req), { id: req.auth.sub, roles: req.user?.roles || [], branchIds: req.user?.branchIds || [] }, { mine: 'true' })
      .then((data) => success(res, data, 'Your leave requests loaded.')).catch(next);
  },
  requestLeave(req, res, next) {
    policyService.requestLeave(restaurantId(req), req.auth.sub, req.body || {}, req.ip)
      .then((data) => success(res, data, 'Leave request submitted.', 201)).catch(next);
  },
  leaves(req, res, next) {
    policyService.listLeaves(restaurantId(req), { id: req.auth.sub, roles: req.user?.roles || [], branchIds: req.user?.branchIds || [] }, req.query)
      .then((data) => success(res, data, 'Leave requests loaded.')).catch(next);
  },
  decideLeave(req, res, next) {
    policyService.decideLeave(restaurantId(req), { id: req.auth.sub, roles: req.user?.roles || [], branchIds: req.user?.branchIds || [] }, req.params.leaveId, req.body?.decision, req.ip)
      .then((data) => success(res, data, 'Leave request reviewed.')).catch(next);
  },
  policy(req, res, next) {
    policyService.getPolicy(restaurantId(req), { id: req.auth.sub, roles: req.user?.roles || [], branchIds: req.user?.branchIds || [] }, req.query.branchId)
      .then((data) => success(res, data, 'Attendance policy loaded.')).catch(next);
  },
  savePolicy(req, res, next) {
    policyService.savePolicy(restaurantId(req), { id: req.auth.sub, roles: req.user?.roles || [], branchIds: req.user?.branchIds || [] }, req.body || {}, req.ip)
      .then((data) => success(res, data, 'Attendance policy saved.')).catch(next);
  },
  checkIn(req, res, next) {
    service.checkIn(restaurantId(req), req.auth.sub, req.body || {}, req.ip)
      .then((data) => success(res, data, 'Attendance check-in recorded.', 201)).catch(next);
  },
  checkOut(req, res, next) {
    service.checkOut(restaurantId(req), req.auth.sub, req.body || {}, req.ip)
      .then((data) => success(res, data, 'Attendance check-out recorded.')).catch(next);
  },
  analytics(req, res, next) {
    service.analytics(restaurantId(req), { id: req.auth.sub, roles: req.user?.roles || [], branchIds: req.user?.branchIds || [] }, req.query)
      .then((data) => success(res, data, 'Employee attendance analytics loaded.')).catch(next);
  },
  myHistory(req, res, next) {
    service.listMine(restaurantId(req), req.auth.sub, req.query)
      .then((data) => success(res, data, 'Your attendance history loaded.')).catch(next);
  },
  current(req, res, next) {
    service.current(restaurantId(req), req.auth.sub)
      .then((data) => success(res, data, 'Current attendance loaded.')).catch(next);
  },
  createManual(req, res, next) {
    service.createManual(restaurantId(req), { id: req.auth.sub, roles: req.user?.roles || [], branchIds: req.user?.branchIds || [] }, req.body || {}, req.ip)
      .then((data) => success(res, data, 'Manual attendance entry created.', 201)).catch(next);
  },
  list(req, res, next) {
    service.list(restaurantId(req), req.query, req.user || req.auth)
      .then((data) => success(res, data, 'Attendance history loaded.')).catch(next);
  },
};
