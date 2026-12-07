'use strict';
module.exports = (sequelize, DataTypes) => {
  const EmployeeSalarySetting = sequelize.define('EmployeeSalarySetting', {
  id: { type: DataTypes.BIGINT.UNSIGNED, primaryKey: true, autoIncrement: true },
  restaurantId: { type: DataTypes.BIGINT.UNSIGNED, allowNull: false, field: 'restaurant_id' },
  userId: { type: DataTypes.BIGINT.UNSIGNED, allowNull: false, field: 'user_id' },
  salaryType: { type: DataTypes.ENUM('monthly', 'daily', 'hourly'), allowNull: false, defaultValue: 'monthly', field: 'salary_type' },
  baseSalary: { type: DataTypes.DECIMAL(12, 2), allowNull: false, field: 'base_salary' },
  monthlyAllowances: { type: DataTypes.DECIMAL(12, 2), allowNull: false, defaultValue: 0, field: 'monthly_allowances' },
  overtimeHourlyRate: { type: DataTypes.DECIMAL(10, 2), allowNull: false, defaultValue: 0, field: 'overtime_hourly_rate' },
  effectiveFrom: { type: DataTypes.DATEONLY, allowNull: false, field: 'effective_from' },
  isActive: { type: DataTypes.BOOLEAN, allowNull: false, defaultValue: true, field: 'is_active' },
}, { tableName: 'employee_salary_settings', underscored: true });
  EmployeeSalarySetting.associate = (models) => EmployeeSalarySetting.belongsTo(models.User, { foreignKey: 'userId', as: 'employee' });
  return EmployeeSalarySetting;
};
