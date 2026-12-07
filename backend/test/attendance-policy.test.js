'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { summarizePayrollAttendance } = require('../src/services/attendance-policy-service');

const policy = { lateGraceMinutes: 10, lateDeductionPerMinute: '2.00', deductAbsence: true };
const range = { monthStart: '2026-12-01', monthEnd: '2026-12-31' };

test('no scheduled shifts means no automatic absence deduction', () => {
  const result = summarizePayrollAttendance({ shifts: [], attendance: [], leaves: [], policy, ...range });
  assert.equal(result.scheduledDays, 0);
  assert.equal(result.absentDays, 0);
});

test('absence is counted only for scheduled work dates', () => {
  const result = summarizePayrollAttendance({
    shifts: [{ shiftDate: '2026-12-02', startTime: '09:00:00', status: 'scheduled' }],
    attendance: [], leaves: [], policy, ...range,
  });
  assert.equal(result.scheduledDays, 1);
  assert.equal(result.absentDays, 1);
});

test('approved paid leave is payable and approved unpaid leave is an absence', () => {
  const shifts = [
    { shiftDate: '2026-12-02', startTime: '09:00:00', status: 'scheduled' },
    { shiftDate: '2026-12-03', startTime: '09:00:00', status: 'scheduled' },
  ];
  const leaves = [
    { startDate: '2026-12-02', endDate: '2026-12-02', leaveType: 'paid' },
    { startDate: '2026-12-03', endDate: '2026-12-03', leaveType: 'unpaid' },
  ];
  const result = summarizePayrollAttendance({ shifts, attendance: [], leaves, policy, ...range });
  assert.equal(result.paidLeaveDays, 1);
  assert.equal(result.unpaidLeaveDays, 1);
  assert.equal(result.absentDays, 1);
});

test('late minutes apply only after configured grace and calculate deduction', () => {
  const result = summarizePayrollAttendance({
    shifts: [{ shiftDate: '2026-12-02', startTime: '09:00:00', status: 'scheduled' }],
    attendance: [{ checkInAt: new Date('2026-12-02T04:25:00.000Z') }],
    leaves: [], policy, ...range,
  });
  assert.equal(result.lateMinutes, 15);
  assert.equal(result.lateDeduction, 30);
  const withinGrace = summarizePayrollAttendance({
    shifts: [{ shiftDate: '2026-12-02', startTime: '09:00:00', status: 'scheduled' }],
    attendance: [{ checkInAt: new Date('2026-12-02T04:08:00.000Z') }],
    leaves: [], policy, ...range,
  });
  assert.equal(withinGrace.lateMinutes, 0);
  assert.equal(withinGrace.lateDeduction, 0);
});

test('multiple shifts on one date count as one scheduled day', () => {
  const result = summarizePayrollAttendance({
    shifts: [
      { shiftDate: '2026-12-02', startTime: '14:00:00', status: 'scheduled' },
      { shiftDate: '2026-12-02', startTime: '09:00:00', status: 'scheduled' },
    ],
    attendance: [], leaves: [], policy, ...range,
  });
  assert.equal(result.scheduledDays, 1);
  assert.equal(result.absentDays, 1);
});
