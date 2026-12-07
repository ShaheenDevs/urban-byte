'use strict';

const router = require('express').Router();
const { authenticate } = require('../middleware/auth');
const { requirePermission } = require('../middleware/require-permission');
const controller = require('../controllers/attendance-controller');

router.use(authenticate);
router.get('/me', controller.current);
router.get('/me/history', controller.myHistory);
router.get('/analytics', requirePermission('staff.manage'), controller.analytics);
router.get('/overtime', requirePermission('staff.manage'), controller.overtime);
router.patch('/overtime/:overtimeId/decision', requirePermission('staff.manage'), controller.decideOvertime);
router.get('/leaves/me', controller.myLeaves);
router.post('/leaves', controller.requestLeave);
router.get('/leaves', requirePermission('staff.manage'), controller.leaves);
router.patch('/leaves/:leaveId/decision', requirePermission('staff.manage'), controller.decideLeave);
router.get('/policy', requirePermission('staff.manage'), controller.policy);
router.put('/policy', requirePermission('staff.manage'), controller.savePolicy);
router.post('/check-in', controller.checkIn);
router.post('/check-out', controller.checkOut);
router.get('/', requirePermission('staff.manage'), controller.list);
router.post('/manual', requirePermission('staff.manage'), controller.createManual);

module.exports = router;
