'use strict';
module.exports = (sequelize, DataTypes) => {
  const EmployeeAdvance = sequelize.define('EmployeeAdvance', {
    id: { type: DataTypes.BIGINT.UNSIGNED, primaryKey: true, autoIncrement: true },
    restaurantId: { type: DataTypes.BIGINT.UNSIGNED, allowNull: false, field: 'restaurant_id' },
    branchId: { type: DataTypes.BIGINT.UNSIGNED, allowNull: false, field: 'branch_id' },
    userId: { type: DataTypes.BIGINT.UNSIGNED, allowNull: false, field: 'user_id' },
    amount: { type: DataTypes.DECIMAL(12, 2), allowNull: false },
    balance: { type: DataTypes.DECIMAL(12, 2), allowNull: false },
    monthlyDeduction: { type: DataTypes.DECIMAL(12, 2), allowNull: false, field: 'monthly_deduction' },
    purpose: { type: DataTypes.STRING(250), allowNull: false },
    status: { type: DataTypes.ENUM('pending', 'approved', 'rejected', 'closed'), allowNull: false, defaultValue: 'pending' },
    requestedByUserId: { type: DataTypes.BIGINT.UNSIGNED, allowNull: false, field: 'requested_by_user_id' },
    approvedByUserId: { type: DataTypes.BIGINT.UNSIGNED, allowNull: true, field: 'approved_by_user_id' },
    approvedAt: { type: DataTypes.DATE, allowNull: true, field: 'approved_at' },
    startMonth: { type: DataTypes.STRING(7), allowNull: false, field: 'start_month' },
  }, { tableName: 'employee_advances', underscored: true });
  EmployeeAdvance.associate = (models) => {
    EmployeeAdvance.belongsTo(models.User, { foreignKey: 'userId', as: 'employee' });
    EmployeeAdvance.belongsTo(models.Branch, { foreignKey: 'branchId', as: 'branch' });
  };
  return EmployeeAdvance;
};
