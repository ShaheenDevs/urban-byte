'use strict';
module.exports = (sequelize, DataTypes) => sequelize.define('AttendancePolicy', {
  id: { type: DataTypes.BIGINT.UNSIGNED, primaryKey: true, autoIncrement: true },
  restaurantId: { type: DataTypes.BIGINT.UNSIGNED, allowNull: false, field: 'restaurant_id' },
  branchId: { type: DataTypes.BIGINT.UNSIGNED, allowNull: false, field: 'branch_id' },
  lateGraceMinutes: { type: DataTypes.INTEGER.UNSIGNED, allowNull: false, defaultValue: 10, field: 'late_grace_minutes' },
  lateDeductionPerMinute: { type: DataTypes.DECIMAL(10, 2), allowNull: false, defaultValue: 0, field: 'late_deduction_per_minute' },
  deductAbsence: { type: DataTypes.BOOLEAN, allowNull: false, defaultValue: true, field: 'deduct_absence' },
}, { tableName: 'attendance_policies', underscored: true });
