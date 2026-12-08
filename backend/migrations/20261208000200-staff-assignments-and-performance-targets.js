'use strict';
module.exports = {
 async up(queryInterface, Sequelize) {
  await queryInterface.addColumn('orders','assigned_waiter_user_id',{
   type:Sequelize.BIGINT.UNSIGNED,allowNull:true,
   references:{model:'users',key:'id'},onUpdate:'CASCADE',onDelete:'SET NULL'
  });
  await queryInterface.addIndex('orders',['restaurant_id','branch_id','assigned_waiter_user_id','placed_at'],{name:'idx_orders_waiter_assignment'});
  await queryInterface.addColumn('kitchen_tickets','assigned_to_user_id',{
   type:Sequelize.BIGINT.UNSIGNED,allowNull:true,
   references:{model:'users',key:'id'},onUpdate:'CASCADE',onDelete:'SET NULL'
  });
  await queryInterface.addColumn('kitchen_tickets','preparation_started_at',{type:Sequelize.DATE,allowNull:true});
  await queryInterface.addColumn('kitchen_tickets','ready_at',{type:Sequelize.DATE,allowNull:true});
  await queryInterface.addIndex('kitchen_tickets',['restaurant_id','branch_id','assigned_to_user_id','created_at'],{name:'idx_kitchen_ticket_assignment'});
  await queryInterface.createTable('employee_performance_targets',{
   id:{type:Sequelize.BIGINT.UNSIGNED,autoIncrement:true,primaryKey:true},
   restaurant_id:{type:Sequelize.BIGINT.UNSIGNED,allowNull:false,references:{model:'restaurants',key:'id'},onUpdate:'CASCADE',onDelete:'CASCADE'},
   branch_id:{type:Sequelize.BIGINT.UNSIGNED,allowNull:false,references:{model:'branches',key:'id'},onUpdate:'CASCADE',onDelete:'CASCADE'},
   user_id:{type:Sequelize.BIGINT.UNSIGNED,allowNull:false,references:{model:'users',key:'id'},onUpdate:'CASCADE',onDelete:'CASCADE'},
   period_month:{type:Sequelize.STRING(7),allowNull:false},
   target_type:{type:Sequelize.ENUM('orders','sales','kitchen_prep_minutes','delivery_count'),allowNull:false},
   target_value:{type:Sequelize.DECIMAL(12,2),allowNull:false},
   created_by_user_id:{type:Sequelize.BIGINT.UNSIGNED,allowNull:true,references:{model:'users',key:'id'},onUpdate:'CASCADE',onDelete:'SET NULL'},
   created_at:{type:Sequelize.DATE,allowNull:false,defaultValue:Sequelize.literal('CURRENT_TIMESTAMP')},
   updated_at:{type:Sequelize.DATE,allowNull:false,defaultValue:Sequelize.literal('CURRENT_TIMESTAMP')}
  });
  await queryInterface.addConstraint('employee_performance_targets',{fields:['restaurant_id','branch_id','user_id','period_month','target_type'],type:'unique',name:'uq_employee_performance_target'});
  await queryInterface.addIndex('employee_performance_targets',['restaurant_id','branch_id','period_month'],{name:'idx_employee_performance_period'});
 },
 async down(queryInterface) {
  await queryInterface.dropTable('employee_performance_targets');
  await queryInterface.removeIndex('kitchen_tickets','idx_kitchen_ticket_assignment');
  await queryInterface.removeColumn('kitchen_tickets','ready_at');
  await queryInterface.removeColumn('kitchen_tickets','preparation_started_at');
  await queryInterface.removeColumn('kitchen_tickets','assigned_to_user_id');
  await queryInterface.removeIndex('orders','idx_orders_waiter_assignment');
  await queryInterface.removeColumn('orders','assigned_waiter_user_id');
 }
};