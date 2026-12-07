'use strict';
module.exports = (sequelize, DataTypes) => {
  const PayrollRecord = sequelize.define('PayrollRecord', {
    id: { type: DataTypes.BIGINT.UNSIGNED, primaryKey: true, autoIncrement: true },
    restaurantId: { type: DataTypes.BIGINT.UNSIGNED, allowNull: false, field: 'restaurant_id' },
    branchId: { type: DataTypes.BIGINT.UNSIGNED, allowNull: false, field: 'branch_id' },
    userId: { type: DataTypes.BIGINT.UNSIGNED, allowNull: false, field: 'user_id' },
    periodMonth: { type: DataTypes.STRING(7), allowNull: false, field: 'period_month' },
    presentDays: { type: DataTypes.DECIMAL(7, 2), allowNull: false, defaultValue: 0, field: 'present_days' },
    scheduledDays: { type: DataTypes.DECIMAL(7, 2), allowNull: false, defaultValue: 0, field: 'scheduled_days' },
    absentDays: { type: DataTypes.DECIMAL(7, 2), allowNull: false, defaultValue: 0, field: 'absent_days' },
    paidLeaveDays: { type: DataTypes.DECIMAL(7, 2), allowNull: false, defaultValue: 0, field: 'paid_leave_days' },
    unpaidLeaveDays: { type: DataTypes.DECIMAL(7, 2), allowNull: false, defaultValue: 0, field: 'unpaid_leave_days' },
    lateMinutes: { type: DataTypes.INTEGER.UNSIGNED, allowNull: false, defaultValue: 0, field: 'late_minutes' },
    workedHours: { type: DataTypes.DECIMAL(9, 2), allowNull: false, defaultValue: 0, field: 'worked_hours' },
    overtimeHours: { type: DataTypes.DECIMAL(9, 2), allowNull: false, defaultValue: 0, field: 'overtime_hours' },
    baseAmount: { type: DataTypes.DECIMAL(12, 2), allowNull: false, field: 'base_amount' },
    allowanceAmount: { type: DataTypes.DECIMAL(12, 2), allowNull: false, defaultValue: 0, field: 'allowance_amount' },
    overtimeAmount: { type: DataTypes.DECIMAL(12, 2), allowNull: false, defaultValue: 0, field: 'overtime_amount' },
    deductions: { type: DataTypes.DECIMAL(12, 2), allowNull: false, defaultValue: 0 },
    advanceDeduction: { type: DataTypes.DECIMAL(12, 2), allowNull: false, defaultValue: 0, field: 'advance_deduction' },
    netAmount: { type: DataTypes.DECIMAL(12, 2), allowNull: false, field: 'net_amount' },
    status: { type: DataTypes.ENUM('draft', 'approved', 'paid'), allowNull: false, defaultValue: 'draft' },
    approvedByUserId: { type: DataTypes.BIGINT.UNSIGNED, allowNull: true, field: 'approved_by_user_id' },
    approvedAt: { type: DataTypes.DATE, allowNull: true, field: 'approved_at' },
    paidByUserId: { type: DataTypes.BIGINT.UNSIGNED, allowNull: true, field: 'paid_by_user_id' },
    paidAt: { type: DataTypes.DATE, allowNull: true, field: 'paid_at' },
    paymentMethod: { type: DataTypes.ENUM('cash', 'bank_transfer', 'easypaisa', 'jazzcash'), allowNull: true, field: 'payment_method' },
    paymentReference: { type: DataTypes.STRING(120), allowNull: true, field: 'payment_reference' },
  }, { tableName: 'payroll_records', underscored: true });
  PayrollRecord.associate = (models) => {
    PayrollRecord.belongsTo(models.User, { foreignKey: 'userId', as: 'employee' });
    PayrollRecord.belongsTo(models.Branch, { foreignKey: 'branchId', as: 'branch' });
  };
  return PayrollRecord;
};
