'use strict';
module.exports = {
  async up(queryInterface, Sequelize) {
    await queryInterface.createTable('employee_advances', {
      id: { type: Sequelize.BIGINT.UNSIGNED, autoIncrement: true, primaryKey: true },
      restaurant_id: { type: Sequelize.BIGINT.UNSIGNED, allowNull: false, references: { model: 'restaurants', key: 'id' }, onUpdate: 'CASCADE', onDelete: 'CASCADE' },
      branch_id: { type: Sequelize.BIGINT.UNSIGNED, allowNull: false, references: { model: 'branches', key: 'id' }, onUpdate: 'CASCADE', onDelete: 'RESTRICT' },
      user_id: { type: Sequelize.BIGINT.UNSIGNED, allowNull: false, references: { model: 'users', key: 'id' }, onUpdate: 'CASCADE', onDelete: 'RESTRICT' },
      amount: { type: Sequelize.DECIMAL(12, 2), allowNull: false },
      balance: { type: Sequelize.DECIMAL(12, 2), allowNull: false },
      monthly_deduction: { type: Sequelize.DECIMAL(12, 2), allowNull: false },
      purpose: { type: Sequelize.STRING(250), allowNull: false },
      status: { type: Sequelize.ENUM('pending', 'approved', 'rejected', 'closed'), allowNull: false, defaultValue: 'pending' },
      requested_by_user_id: { type: Sequelize.BIGINT.UNSIGNED, allowNull: false, references: { model: 'users', key: 'id' }, onUpdate: 'CASCADE', onDelete: 'RESTRICT' },
      approved_by_user_id: { type: Sequelize.BIGINT.UNSIGNED, allowNull: true, references: { model: 'users', key: 'id' }, onUpdate: 'CASCADE', onDelete: 'SET NULL' },
      approved_at: { type: Sequelize.DATE, allowNull: true },
      start_month: { type: Sequelize.STRING(7), allowNull: false },
      created_at: { type: Sequelize.DATE, allowNull: false, defaultValue: Sequelize.literal('CURRENT_TIMESTAMP') },
      updated_at: { type: Sequelize.DATE, allowNull: false, defaultValue: Sequelize.literal('CURRENT_TIMESTAMP') },
    });
    await queryInterface.addIndex('employee_advances', ['restaurant_id', 'branch_id', 'user_id', 'status'], { name: 'idx_employee_advances_scope_status' });
    await queryInterface.createTable('employee_advance_repayments', {
      id: { type: Sequelize.BIGINT.UNSIGNED, autoIncrement: true, primaryKey: true },
      restaurant_id: { type: Sequelize.BIGINT.UNSIGNED, allowNull: false, references: { model: 'restaurants', key: 'id' }, onUpdate: 'CASCADE', onDelete: 'CASCADE' },
      advance_id: { type: Sequelize.BIGINT.UNSIGNED, allowNull: false, references: { model: 'employee_advances', key: 'id' }, onUpdate: 'CASCADE', onDelete: 'RESTRICT' },
      payroll_record_id: { type: Sequelize.BIGINT.UNSIGNED, allowNull: false, references: { model: 'payroll_records', key: 'id' }, onUpdate: 'CASCADE', onDelete: 'RESTRICT' },
      user_id: { type: Sequelize.BIGINT.UNSIGNED, allowNull: false, references: { model: 'users', key: 'id' }, onUpdate: 'CASCADE', onDelete: 'RESTRICT' },
      amount: { type: Sequelize.DECIMAL(12, 2), allowNull: false },
      created_at: { type: Sequelize.DATE, allowNull: false, defaultValue: Sequelize.literal('CURRENT_TIMESTAMP') },
      updated_at: { type: Sequelize.DATE, allowNull: false, defaultValue: Sequelize.literal('CURRENT_TIMESTAMP') },
    });
    await queryInterface.addConstraint('employee_advance_repayments', { fields: ['advance_id', 'payroll_record_id'], type: 'unique', name: 'uq_advance_payroll_repayment' });
  },
  async down(queryInterface) {
    await queryInterface.dropTable('employee_advance_repayments');
    await queryInterface.dropTable('employee_advances');
  },
};
