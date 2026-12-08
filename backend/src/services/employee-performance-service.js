'use strict';
const {Op}=require('sequelize');
const {Order,KitchenTicket,EmployeePerformanceTarget,User,Role,UserRole,UserBranch,Branch,AuditLog,sequelize}=require('../models');
function fail(message,status=400,code='PERFORMANCE_ERROR'){const e=new Error(message);e.statusCode=status;e.code=code;return e;}
function positiveId(value){const id=Number(value);if(!Number.isSafeInteger(id)||id<1)throw fail('A valid positive ID is required.');return id;}
function actorBranchIds(actor){return (actor.branchIds||[]).map(Number).filter(id=>Number.isSafeInteger(id)&&id>0);}
function isAdmin(actor){return (actor.roles||[]).includes('admin');}
function assertBranch(actor,branchId){if(!isAdmin(actor)&&!actorBranchIds(actor).includes(Number(branchId)))throw fail('You are not assigned to this branch.',403,'BRANCH_FORBIDDEN');}
async function validateEmployee(restaurantId,userId,branchId,roleSlug,t){
 const user=await User.findOne({where:{id:userId,restaurantId,isActive:true},attributes:['id','name'],include:[{model:Role,as:'roles',attributes:['slug'],through:{attributes:[]}}],transaction:t});
 if(!user)throw fail('Selected employee is not active in this restaurant.',404,'EMPLOYEE_NOT_FOUND');
 const roles=(user.roles||[]).map(row=>row.slug);
 if(!roles.includes(roleSlug))throw fail('Selected employee must have the '+roleSlug+' role.',400,'EMPLOYEE_ROLE_REQUIRED');
 const assigned=await UserBranch.findOne({where:{userId,branchId},transaction:t});
 if(!assigned)throw fail('Selected employee is not assigned to this branch.',403,'EMPLOYEE_BRANCH_REQUIRED');
 return user;
}
async function assignWaiter(restaurantId,orderId,actor,input={}){
 const targetId=positiveId(input.userId);
 return sequelize.transaction(async t=>{
  const order=await Order.findOne({where:{id:positiveId(orderId),restaurantId},transaction:t,lock:t.LOCK.UPDATE});
  if(!order)throw fail('Order not found.',404,'ORDER_NOT_FOUND');
  assertBranch(actor,order.branchId);
  if(['completed','cancelled'].includes(order.status))throw fail('Completed or cancelled orders cannot be reassigned.',409,'ORDER_CLOSED');
  const employee=await validateEmployee(restaurantId,targetId,order.branchId,'waiter',t);
  const previous=order.assignedWaiterUserId;
  await order.update({assignedWaiterUserId:targetId},{transaction:t});
  await AuditLog.create({restaurantId,actorUserId:actor.id,entityType:'order',entityId:String(order.id),action:'order.waiter_assigned',metadata:{previousUserId:previous||null,userId:targetId},ipAddress:actor.ipAddress||null},{transaction:t});
  return {orderId:String(order.id),assignedWaiter:{id:String(employee.id),name:employee.name}};
 });
}
async function assignKitchen(restaurantId,ticketId,actor,input={}){
 const targetId=positiveId(input.userId);
 return sequelize.transaction(async t=>{
  const ticket=await KitchenTicket.findOne({where:{id:positiveId(ticketId),restaurantId},transaction:t,lock:t.LOCK.UPDATE});
  if(!ticket)throw fail('Kitchen ticket not found.',404,'TICKET_NOT_FOUND');
  assertBranch(actor,ticket.branchId);
  if(['ready','cancelled'].includes(ticket.status))throw fail('Ready or cancelled tickets cannot be reassigned.',409,'TICKET_CLOSED');
  const employee=await validateEmployee(restaurantId,targetId,ticket.branchId,'kitchen',t);
  const previous=ticket.assignedToUserId;
  await ticket.update({assignedToUserId:targetId},{transaction:t});
  await AuditLog.create({restaurantId,actorUserId:actor.id,entityType:'kitchen_ticket',entityId:String(ticket.id),action:'kitchen.ticket_assigned',metadata:{previousUserId:previous||null,userId:targetId},ipAddress:actor.ipAddress||null},{transaction:t});
  return {ticketId:String(ticket.id),assignedEmployee:{id:String(employee.id),name:employee.name}};
 });
}
function validMonth(value){return typeof value==='string'&&/^\d{4}-(0[1-9]|1[0-2])$/.test(value);}
async function listTargets(restaurantId,query={},actor={}){
 if(!validMonth(query.periodMonth))throw fail('periodMonth must use YYYY-MM format.');
 const where={restaurantId,periodMonth:query.periodMonth};
 if(query.branchId){where.branchId=positiveId(query.branchId);assertBranch(actor,where.branchId);}
 else if(!isAdmin(actor))where.branchId={[Op.in]:actorBranchIds(actor).length?actorBranchIds(actor):[-1]};
 return EmployeePerformanceTarget.findAll({where,include:[{model:User,as:'employee',attributes:['id','name']},{model:Branch,as:'branch',attributes:['id','name']}],order:[['targetType','ASC'],['userId','ASC']]});
}
async function setTarget(restaurantId,actor,input={}){
 const branchId=positiveId(input.branchId),userId=positiveId(input.userId),periodMonth=input.periodMonth,targetType=input.targetType,targetValue=Number(input.targetValue);
 if(!validMonth(periodMonth))throw fail('periodMonth must use YYYY-MM format.');
 if(!['orders','sales','kitchen_prep_minutes','delivery_count'].includes(targetType))throw fail('Unsupported target type.');
 if(!Number.isFinite(targetValue)||targetValue<=0||targetValue>999999999999)throw fail('Target must be greater than zero.');
 assertBranch(actor,branchId);
 const roleSlug=targetType==='kitchen_prep_minutes'?'kitchen':targetType==='delivery_count'?'delivery':'waiter';
 return sequelize.transaction(async t=>{
  const branch=await Branch.findOne({where:{id:branchId,restaurantId,isActive:true},transaction:t});
  if(!branch)throw fail('Branch not found.',404,'BRANCH_NOT_FOUND');
  await validateEmployee(restaurantId,userId,branchId,roleSlug,t);
  const [row,created]=await EmployeePerformanceTarget.findOrCreate({where:{restaurantId,branchId,userId,periodMonth,targetType},defaults:{restaurantId,branchId,userId,periodMonth,targetType,targetValue:targetValue.toFixed(2),createdByUserId:actor.id},transaction:t});
  if(!created)await row.update({targetValue:targetValue.toFixed(2),createdByUserId:actor.id},{transaction:t});
  await AuditLog.create({restaurantId,actorUserId:actor.id,entityType:'employee_performance_target',entityId:String(row.id),action:created?'performance.target_created':'performance.target_updated',metadata:{branchId,userId,periodMonth,targetType,targetValue},ipAddress:actor.ipAddress||null},{transaction:t});
  return row;
 });
}
module.exports={assignWaiter,assignKitchen,listTargets,setTarget};