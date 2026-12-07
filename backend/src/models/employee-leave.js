'use strict';
module.exports = (sequelize, DataTypes) => {
  const EmployeeLeave = sequelize.define('EmployeeLeave', {
    id: { type: DataTypes.BIGINT.UNSIGNED, primaryKey: true, autoIncrement: true },
    restaurantId: { type: DataTypes.BIGINT.UNSIGNED, allowNull: false, field: 'restaurant_id' },
    branchId: { type: DataTypes.BIGINT.UNSIGNED, allowNull: false, field: 'branch_id' },
    userId: { type: DataTypes.BIGINT.UNSIGNED, allowNull: false, field: 'user_id' },
    startDate: { type: DataTypes.DATEONLY, allowNull: false, field: 'start_date' },
    endDate: { type: DataTypes.DATEONLY, allowNull: false, field: 'end_date' },
    leaveType: { type: DataTypes.ENUM('paid', 'unpaid'), allowNull: false, field: 'leave_type' },
    reason: { type: DataTypes.STRING(500), allowNull: false },
    status: { type: DataTypes.ENUM('pending', 'approved', 'rejected'), allowNull: false, defaultValue: 'pending' },
    requestedByUserId: { type: DataTypes.BIGINT.UNSIGNED, allowNull: false, field: 'requested_by_user_id' },
    reviewedByUserId: { type: DataTypes.BIGINT.UNSIGNED, allowNull: true, field: 'reviewed_by_user_id' },
    reviewedAt: { type: DataTypes.DATE, allowNull: true, field: 'reviewed_at' },
  }, { tableName: 'employee_leaves', underscored: true });
  EmployeeLeave.associate = (models) => {
    EmployeeLeave.belongsTo(models.User, { foreignKey: 'userId', as: 'employee' });
    EmployeeLeave.belongsTo(models.Branch, { foreignKey: 'branchId', as: 'branch' });
    EmployeeLeave.belongsTo(models.User, { foreignKey: 'reviewedByUserId', as: 'reviewer' });
  };
  return EmployeeLeave;
};
