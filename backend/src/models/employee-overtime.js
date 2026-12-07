'use strict';

module.exports = (sequelize, DataTypes) => {
  const EmployeeOvertime = sequelize.define('EmployeeOvertime', {
    id: { type: DataTypes.BIGINT.UNSIGNED, primaryKey: true, autoIncrement: true },
    restaurantId: { type: DataTypes.BIGINT.UNSIGNED, allowNull: false, field: 'restaurant_id' },
    branchId: { type: DataTypes.BIGINT.UNSIGNED, allowNull: false, field: 'branch_id' },
    userId: { type: DataTypes.BIGINT.UNSIGNED, allowNull: false, field: 'user_id' },
    workDate: { type: DataTypes.DATEONLY, allowNull: false, field: 'work_date' },
    workedMinutes: { type: DataTypes.INTEGER.UNSIGNED, allowNull: false },
    overtimeMinutes: { type: DataTypes.INTEGER.UNSIGNED, allowNull: false },
    status: { type: DataTypes.ENUM('pending', 'approved', 'rejected'), allowNull: false, defaultValue: 'pending' },
    reviewedByUserId: { type: DataTypes.BIGINT.UNSIGNED, allowNull: true, field: 'reviewed_by_user_id' },
    reviewedAt: { type: DataTypes.DATE, allowNull: true, field: 'reviewed_at' },
    reviewNote: { type: DataTypes.STRING(500), allowNull: true, field: 'review_note' },
  }, { tableName: 'employee_overtimes', underscored: true });
  EmployeeOvertime.associate = (models) => {
    EmployeeOvertime.belongsTo(models.User, { foreignKey: 'userId', as: 'employee' });
    EmployeeOvertime.belongsTo(models.User, { foreignKey: 'reviewedByUserId', as: 'reviewer' });
    EmployeeOvertime.belongsTo(models.Branch, { foreignKey: 'branchId', as: 'branch' });
  };
  return EmployeeOvertime;
};
