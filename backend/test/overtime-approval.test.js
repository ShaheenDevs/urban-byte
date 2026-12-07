'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { calculateOvertimeMinutes } = require('../src/services/attendance-overtime-service');

test('daily overtime starts only after eight completed hours', () => {
  assert.equal(calculateOvertimeMinutes(0), 0);
  assert.equal(calculateOvertimeMinutes(7 * 60 + 59), 0);
  assert.equal(calculateOvertimeMinutes(8 * 60), 0);
  assert.equal(calculateOvertimeMinutes(8 * 60 + 1), 1);
  assert.equal(calculateOvertimeMinutes(10 * 60 + 30), 150);
});

test('daily overtime calculation floors partial minutes and rejects invalid totals safely', () => {
  assert.equal(calculateOvertimeMinutes(8 * 60 + 1.9), 1);
  assert.equal(calculateOvertimeMinutes(-20), 0);
  assert.equal(calculateOvertimeMinutes('invalid'), 0);
});
