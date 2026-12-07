'use strict';
module.exports = {
  async up(queryInterface, Sequelize) {
    await queryInterface.createTable('attendance_policies', {
      id: { type: Sequelize.BIGINT.UNSIGNED, autoIncrement: true, primaryKey: true },
      restaurant_id: { type: Sequelize.BIGINT.UNSIGNED, allowNull: false, references: { model: 'restaurants', key: 'id' }, onUpdate: 'CASCADE', onDelete: 'CASCADE' },
      branch_id: { type: Sequelize.BIGINT.UNSIGNED, allowNull: false, references: { model: 'branches', key: 'id' }, onUpdate: 'CASCADE', onDelete: 'CASCADE' },
      late_grace_minutes: { type: Sequelize.INTEGER.UNSIGNED, allowNull: false, defaultValue: 10 },
      late_deduction_per_minute: { type: Sequelize.DECIMAL(10, 2), allowNull: false, defaultValue: 0 },
      deduct_absence: { type: Sequelize.BOOLEAN, allowNull: false, defaultValue: true },
      created_at: { type: Sequelize.DATE, allowNull: false, defaultValue: Sequelize.literal('CURRENT_TIMESTAMP') },
      updated_at: { type: Sequelize.DATE, allowNull: false, defaultValue: Sequelize.literal('CURRENT_TIMESTAMP') },
    });
    await queryInterface.addConstraint('attendance_policies', { fields: ['restaurant_id', 'branch_id'], type: 'unique', name: 'uq_attendance_policy_branch' });
    await queryInterface.createTable('employee_leaves', {
      id: { type: Sequelize.BIGINT.UNSIGNED, autoIncrement: true, primaryKey: true },
      restaurant_id: { type: Sequelize.BIGINT.UNSIGNED, allowNull: false, references: { model: 'restaurants', key: 'id' }, onUpdate: 'CASCADE', onDelete: 'CASCADE' },
      branch_id: { type: Sequelize.BIGINT.UNSIGNED, allowNull: false, references: { model: 'branches', key: 'id' }, onUpdate: 'CASCADE', onDelete: 'RESTRICT' },
      user_id: { type: Sequelize.BIGINT.UNSIGNED, allowNull: false, references: { model: 'users', key: 'id' }, onUpdate: 'CASCADE', onDelete: 'RESTRICT' },
      start_date: { type: Sequelize.DATEONLY, allowNull: false },
      end_date: { type: Sequelize.DATEONLY, allowNull: false },
      leave_type: { type: Sequelize.ENUM('paid', 'unpaid'), allowNull: false },
      reason: { type: Sequelize.STRING(500), allowNull: false },
      status: { type: Sequelize.ENUM('pending', 'approved', 'rejected'), allowNull: false, defaultValue: 'pending' },
      requested_by_user_id: { type: Sequelize.BIGINT.UNSIGNED, allowNull: false, references: { model: 'users', key: 'id' }, onUpdate: 'CASCADE', onDelete: 'RESTRICT' },
      reviewed_by_user_id: { type: Sequelize.BIGINT.UNSIGNED, allowNull: true, references: { model: 'users', key: 'id' }, onUpdate: 'CASCADE', onDelete: 'SET NULL' },
      reviewed_at: { type: Sequelize.DATE, allowNull: true },
      created_at: { type: Sequelize.DATE, allowNull: false, defaultValue: Sequelize.literal('CURRENT_TIMESTAMP') },
      updated_at: { type: Sequelize.DATE, allowNull: false, defaultValue: Sequelize.literal('CURRENT_TIMESTAMP') },
    });
    await queryInterface.addIndex('employee_leaves', ['restaurant_id', 'branch_id', 'start_date', 'end_date'], { name: 'idx_employee_leaves_branch_dates' });
    await queryInterface.addIndex('employee_leaves', ['restaurant_id', 'user_id', 'status'], { name: 'idx_employee_leaves_user_status' });
    await queryInterface.addColumn('payroll_records', 'scheduled_days', { type: Sequelize.DECIMAL(7, 2), allowNull: false, defaultValue: 0 });
    await queryInterface.addColumn('payroll_records', 'absent_days', { type: Sequelize.DECIMAL(7, 2), allowNull: false, defaultValue: 0 });
    await queryInterface.addColumn('payroll_records', 'paid_leave_days', { type: Sequelize.DECIMAL(7, 2), allowNull: false, defaultValue: 0 });
    await queryInterface.addColumn('payroll_records', 'unpaid_leave_days', { type: Sequelize.DECIMAL(7, 2), allowNull: false, defaultValue: 0 });
    await queryInterface.addColumn('payroll_records', 'late_minutes', { type: Sequelize.INTEGER.UNSIGNED, allowNull: false, defaultValue: 0 });
  },
  async down(queryInterface) {
    for (const column of ['late_minutes', 'unpaid_leave_days', 'paid_leave_days', 'absent_days', 'scheduled_days']) await queryInterface.removeColumn('payroll_records', column);
    await queryInterface.dropTable('employee_leaves');
    await queryInterface.dropTable('attendance_policies');
  },
};
