'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const {summarizeProductivity}=require('../src/services/report-service');

test('waiter productivity attributes completed sales and cancellation to order creator',()=>{
 const result=summarizeProductivity([
  {id:1,createdByUserId:7,status:'completed',grandTotal:'1000.00',completedAt:'2026-12-08T08:00:00Z'},
  {id:2,createdByUserId:7,status:'cancelled',grandTotal:'500.00',completedAt:null},
  {id:3,createdByUserId:8,status:'completed',grandTotal:'500.00',completedAt:'2026-12-08T09:00:00Z'}
 ],[],[{id:7,name:'Waiter A'},{id:8,name:'Waiter B'}]);
 assert.equal(result.waiters[0].employeeName,'Waiter A');
 assert.equal(result.waiters[0].orders,2);
 assert.equal(result.waiters[0].completedOrders,1);
 assert.equal(result.waiters[0].cancelledOrders,1);
 assert.equal(result.waiters[0].sales,1000);
 assert.equal(result.waiters[0].salesContributionPercent,66.67);
});

test('kitchen prep time is measured from preparing to ready and credited to ready actor',()=>{
 const result=summarizeProductivity([],[
  {orderId:10,assignedToUserId:4,status:'ready',preparationStartedAt:'2026-12-08T10:00:00Z',readyAt:'2026-12-08T10:18:00Z'}
 ],[{id:4,name:'Kitchen lead'}]);
 assert.equal(result.kitchenStaff[0].employeeId,'4');
 assert.equal(result.kitchenStaff[0].employeeName,'Kitchen lead');
 assert.equal(result.kitchenStaff[0].assignedTickets,1);
 assert.equal(result.kitchenStaff[0].readyTickets,1);
 assert.equal(result.kitchenStaff[0].averagePrepMinutes,18);
});

test('unmatched kitchen events do not invent preparation duration',()=>{
 const result=summarizeProductivity([],[
  {orderId:11,assignedToUserId:null,status:'ready',preparationStartedAt:null,readyAt:'2026-12-08T10:18:00Z'}
 ],[{id:4,name:'Kitchen lead'}]);
 assert.equal(result.kitchenStaff.length,0);
});
