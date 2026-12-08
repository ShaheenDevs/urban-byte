'use strict';
module.exports=(sequelize,DataTypes)=>sequelize.define('EmployeePerformanceTarget',{
 id:{type:DataTypes.BIGINT.UNSIGNED,primaryKey:true,autoIncrement:true},
 restaurantId:{type:DataTypes.BIGINT.UNSIGNED,allowNull:false,field:'restaurant_id'},
 branchId:{type:DataTypes.BIGINT.UNSIGNED,allowNull:false,field:'branch_id'},
 userId:{type:DataTypes.BIGINT.UNSIGNED,allowNull:false,field:'user_id'},
 periodMonth:{type:DataTypes.STRING(7),allowNull:false,field:'period_month'},
 targetType:{type:DataTypes.ENUM('orders','sales','kitchen_prep_minutes','delivery_count'),allowNull:false,field:'target_type'},
 targetValue:{type:DataTypes.DECIMAL(12,2),allowNull:false,field:'target_value'},
 createdByUserId:{type:DataTypes.BIGINT.UNSIGNED,allowNull:true,field:'created_by_user_id'}
},{tableName:'employee_performance_targets',underscored:true});
const model=sequelize.models.EmployeePerformanceTarget;
model.associate=m=>{model.belongsTo(m.User,{foreignKey:'userId',as:'employee'});model.belongsTo(m.Branch,{foreignKey:'branchId',as:'branch'});};
return model;