'use strict';

module.exports = {
  async up(queryInterface, Sequelize) {
    await queryInterface.createTable('employee_salary_settings', {
      id: { type: Sequelize.BIGINT.UNSIGNED, autoIncrement: true, primaryKey: true },
      restaurant_id: { type: Sequelize.BIGINT.UNSIGNED, allowNull: false, references: { model: 'restaurants', key: 'id' }, onUpdate: 'CASCADE', onDelete: 'CASCADE' },
      user_id: { type: Sequelize.BIGINT.UNSIGNED, allowNull: false, references: { model: 'users', key: 'id' }, onUpdate: 'CASCADE', onDelete: 'CASCADE' },
      salary_type: { type: Sequelize.ENUM('monthly', 'daily', 'hourly'), allowNull: false, defaultValue: 'monthly' },
      base_salary: { type: Sequelize.DECIMAL(12, 2), allowNull: false },
      monthly_allowances: { type: Sequelize.DECIMAL(12, 2), allowNull: false, defaultValue: 0 },
      overtime_hourly_rate: { type: Sequelize.DECIMAL(10, 2), allowNull: false, defaultValue: 0 },
      effective_from: { type: Sequelize.DATEONLY, allowNull: false },
      is_active: { type: Sequelize.BOOLEAN, allowNull: false, defaultValue: true },
      created_at: { type: Sequelize.DATE, allowNull: false, defaultValue: Sequelize.literal('CURRENT_TIMESTAMP') },
      updated_at: { type: Sequelize.DATE, allowNull: false, defaultValue: Sequelize.literal('CURRENT_TIMESTAMP') },
    });
    await queryInterface.addConstraint('employee_salary_settings', { fields: ['restaurant_id', 'user_id'], type: 'unique', name: 'uq_employee_salary_settings_restaurant_user' });
    await queryInterface.createTable('payroll_records', {
      id: { type: Sequelize.BIGINT.UNSIGNED, autoIncrement: true, primaryKey: true },
      restaurant_id: { type: Sequelize.BIGINT.UNSIGNED, allowNull: false, references: { model: 'restaurants', key: 'id' }, onUpdate: 'CASCADE', onDelete: 'CASCADE' },
      branch_id: { type: Sequelize.BIGINT.UNSIGNED, allowNull: false, references: { model: 'branches', key: 'id' }, onUpdate: 'CASCADE', onDelete: 'RESTRICT' },
      user_id: { type: Sequelize.BIGINT.UNSIGNED, allowNull: false, references: { model: 'users', key: 'id' }, onUpdate: 'CASCADE', onDelete: 'RESTRICT' },
      period_month: { type: Sequelize.STRING(7), allowNull: false },
      present_days: { type: Sequelize.DECIMAL(7, 2), allowNull: false, defaultValue: 0 },
      worked_hours: { type: Sequelize.DECIMAL(9, 2), allowNull: false, defaultValue: 0 },
      overtime_hours: { type: Sequelize.DECIMAL(9, 2), allowNull: false, defaultValue: 0 },
      base_amount: { type: Sequelize.DECIMAL(12, 2), allowNull: false },
      allowance_amount: { type: Sequelize.DECIMAL(12, 2), allowNull: false, defaultValue: 0 },
      overtime_amount: { type: Sequelize.DECIMAL(12, 2), allowNull: false, defaultValue: 0 },
      deductions: { type: Sequelize.DECIMAL(12, 2), allowNull: false, defaultValue: 0 },
      advance_deduction: { type: Sequelize.DECIMAL(12, 2), allowNull: false, defaultValue: 0 },
      net_amount: { type: Sequelize.DECIMAL(12, 2), allowNull: false },
      status: { type: Sequelize.ENUM('draft', 'approved', 'paid'), allowNull: false, defaultValue: 'draft' },
      approved_by_user_id: { type: Sequelize.BIGINT.UNSIGNED, allowNull: true, references: { model: 'users', key: 'id' }, onUpdate: 'CASCADE', onDelete: 'SET NULL' },
      approved_at: { type: Sequelize.DATE, allowNull: true },
      paid_by_user_id: { type: Sequelize.BIGINT.UNSIGNED, allowNull: true, references: { model: 'users', key: 'id' }, onUpdate: 'CASCADE', onDelete: 'SET NULL' },
      paid_at: { type: Sequelize.DATE, allowNull: true },
      payment_method: { type: Sequelize.ENUM('cash', 'bank_transfer', 'easypaisa', 'jazzcash'), allowNull: true },
      payment_reference: { type: Sequelize.STRING(120), allowNull: true },
      created_at: { type: Sequelize.DATE, allowNull: false, defaultValue: Sequelize.literal('CURRENT_TIMESTAMP') },
      updated_at: { type: Sequelize.DATE, allowNull: false, defaultValue: Sequelize.literal('CURRENT_TIMESTAMP') },
    });
    await queryInterface.addConstraint('payroll_records', { fields: ['restaurant_id', 'user_id', 'period_month'], type: 'unique', name: 'uq_payroll_employee_month' });
    await queryInterface.addIndex('payroll_records', ['restaurant_id', 'branch_id', 'period_month'], { name: 'idx_payroll_branch_period' });
  },
  async down(queryInterface) {
    await queryInterface.dropTable('payroll_records');
    await queryInterface.dropTable('employee_salary_settings');
  },
};
