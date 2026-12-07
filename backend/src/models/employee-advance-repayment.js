'use strict';
module.exports = (sequelize, DataTypes) => {
  const EmployeeAdvanceRepayment = sequelize.define('EmployeeAdvanceRepayment', {
    id: { type: DataTypes.BIGINT.UNSIGNED, primaryKey: true, autoIncrement: true },
    restaurantId: { type: DataTypes.BIGINT.UNSIGNED, allowNull: false, field: 'restaurant_id' },
    advanceId: { type: DataTypes.BIGINT.UNSIGNED, allowNull: false, field: 'advance_id' },
    payrollRecordId: { type: DataTypes.BIGINT.UNSIGNED, allowNull: false, field: 'payroll_record_id' },
    userId: { type: DataTypes.BIGINT.UNSIGNED, allowNull: false, field: 'user_id' },
    amount: { type: DataTypes.DECIMAL(12, 2), allowNull: false },
  }, { tableName: 'employee_advance_repayments', underscored: true });
  EmployeeAdvanceRepayment.associate = (models) => {
    EmployeeAdvanceRepayment.belongsTo(models.EmployeeAdvance, { foreignKey: 'advanceId', as: 'advance' });
    EmployeeAdvanceRepayment.belongsTo(models.PayrollRecord, { foreignKey: 'payrollRecordId', as: 'payroll' });
  };
  return EmployeeAdvanceRepayment;
};
