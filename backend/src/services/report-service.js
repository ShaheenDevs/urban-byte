'use strict';
const {Op}=require('sequelize');
const {Order,OrderItem,OrderStatusHistory,User,Payment,Expense,Purchase,PurchasePayment,Branch,StockMovement,sequelize}=require('../models');
function invalid(message){const e=new Error(message);e.statusCode=400;e.code='INVALID_REPORT_FILTER';return e;}

function branchScope(restaurantId, actor = {}, requestedBranchId) {
 const isAdmin=(actor.roles||[]).includes('admin');
 const allowed=(actor.branchIds||[]).map(Number).filter(id=>Number.isSafeInteger(id)&&id>0);
 if(requestedBranchId!==undefined&&requestedBranchId!==null&&requestedBranchId!==''){
  const id=Number(requestedBranchId);
  if(!Number.isSafeInteger(id)||id<1)throw invalid('Invalid branchId.');
  if(!isAdmin&&!allowed.includes(id)){const e=invalid('You are not assigned to this branch.');e.statusCode=403;e.code='BRANCH_FORBIDDEN';throw e;}
  return {branchId:id};
 }
 return isAdmin?{}:{branchId:{[Op.in]:allowed.length?allowed:[-1]}};
}

function range(query={}){
 const todayInPakistan=new Date(Date.now()+5*60*60*1000).toISOString().slice(0,10);
 const from=query.from||query.date||todayInPakistan;
 const to=query.to||query.date||from;
 const valid=value=>{
  if(typeof value!=='string'||!/^\d{4}-\d{2}-\d{2}$/.test(value))return false;
  const [year,month,day]=value.split('-').map(Number);
  const date=new Date(Date.UTC(year,month-1,day));
  return date.getUTCFullYear()===year&&date.getUTCMonth()===month-1&&date.getUTCDate()===day;
 };
 if(!valid(from)||!valid(to)||from>to)throw invalid('Use a valid YYYY-MM-DD date range.');
 const pakistanOffset=5*60*60*1000;
 const start=new Date(Date.parse(from+'T00:00:00.000Z')-pakistanOffset);
 const end=new Date(Date.parse(to+'T00:00:00.000Z')-pakistanOffset+24*60*60*1000);
 return {from,to,start,end};
}
async function overview(restaurantId,query={},actor={}){
 const {from,to,start,end}=range(query);const branchId=query.branchId?Number(query.branchId):null;
 if(branchId!==null&&(!Number.isSafeInteger(branchId)||branchId<1))throw invalid('Invalid branchId.');
 const scope={restaurantId,placedAt:{[Op.gte]:start,[Op.lt]:end},status:{[Op.ne]:'cancelled'},...branchScope(restaurantId,actor,branchId)};
 const [orders,payments,approvedExpenses]=await Promise.all([
  Order.findAll({where:scope,attributes:['id','grandTotal','paymentStatus','orderType','status'],raw:true}),
  Payment.findAll({where:{restaurantId,status:'verified',verifiedAt:{[Op.gte]:start,[Op.lt]:end},...branchScope(restaurantId,actor,branchId)},attributes:['method','amount'],raw:true}),
  Expense.findAll({where:{restaurantId,status:'approved',expenseDate:{[Op.gte]:from,[Op.lte]:to},...branchScope(restaurantId,actor,branchId)},attributes:['category','paymentMethod','amount'],raw:true})
 ]);
 const methods={cash:0,card:0,easypaisa:0,jazzcash:0,bank_transfer:0,cod:0};
 for(const p of payments)methods[p.method]=(methods[p.method]||0)+Number(p.amount);
 const typeCounts={dine_in:0,takeaway:0,delivery:0};
 for(const o of orders)typeCounts[o.orderType]=(typeCounts[o.orderType]||0)+1;
 const orderIds=orders.map(o=>o.id);
 let topProducts=[];
 if(orderIds.length){
  topProducts=await OrderItem.findAll({
   attributes:['productName',[sequelize.fn('SUM',sequelize.col('quantity')),'quantity'],[sequelize.fn('SUM',sequelize.col('line_total')),'revenue']],
   where:{orderId:{[Op.in]:orderIds}},group:['productName'],order:[[sequelize.literal('quantity'),'DESC']],limit:10,raw:true
  });
 }
 const gross=orders.reduce((s,o)=>s+Number(o.grandTotal),0);
 const paidOrderValue=orders.filter(o=>o.paymentStatus==='paid').reduce((s,o)=>s+Number(o.grandTotal),0);
 const expenseTotal=approvedExpenses.reduce((sum,row)=>sum+Number(row.amount),0);
 const expensesByCategory={};for(const expense of approvedExpenses)expensesByCategory[expense.category]=(expensesByCategory[expense.category]||0)+Number(expense.amount);
 return {period:{from,to},timezone:'Asia/Karachi',currency:'PKR',orders:{count:orders.length,grossSales:gross.toFixed(2),paidOrderValue:paidOrderValue.toFixed(2),averageOrderValue:orders.length?(gross/orders.length).toFixed(2):'0.00',byType:typeCounts},verifiedPayments:{count:payments.length,total:payments.reduce((s,p)=>s+Number(p.amount),0).toFixed(2),byMethod:Object.fromEntries(Object.entries(methods).map(([k,v])=>[k,v.toFixed(2)]))},bestSellingProducts:topProducts.map(p=>({name:p.productName,quantity:Number(p.quantity),revenue:Number(p.revenue).toFixed(2)})),expenses:{tracked:true,count:approvedExpenses.length,total:expenseTotal.toFixed(2),byCategory:Object.fromEntries(Object.entries(expensesByCategory).map(([key,value])=>[key,value.toFixed(2)]))}};
}

async function financial(restaurantId,query={},actor={}){
 const {from,to,start,end}=range(query);
 const branchId=query.branchId?Number(query.branchId):null;
 if(branchId!==null&&(!Number.isSafeInteger(branchId)||branchId<1))throw invalid('Invalid branchId.');
 if(branchId){const branch=await Branch.findOne({where:{id:branchId,restaurantId},attributes:['id']});if(!branch){const e=invalid('Branch not found for this restaurant.');e.statusCode=404;throw e;}}
 const base={restaurantId,...branchScope(restaurantId,actor,branchId)};
 const [payments,expenses,purchases,branchPurchases,completedOrders]=await Promise.all([
  Payment.findAll({where:{...base,status:'verified',verifiedAt:{[Op.gte]:start,[Op.lt]:end}},attributes:['method','amount'],raw:true}),
  Expense.findAll({where:{...base,status:'approved',expenseDate:{[Op.gte]:from,[Op.lte]:to}},attributes:['paymentMethod','amount'],raw:true}),
  Purchase.findAll({where:{...base,status:'received',receivedAt:{[Op.gte]:start,[Op.lt]:end}},attributes:['id','supplierId','totalCost'],raw:true}),
  Purchase.findAll({where:base,attributes:['id'],raw:true}),
  Order.findAll({where:{...base,status:'completed',completedAt:{[Op.gte]:start,[Op.lt]:end}},include:[{model:OrderItem,as:'items'}]})
 ]);
 const branchPurchaseIds=branchPurchases.map(p=>p.id);
 const supplierPayments=branchPurchaseIds.length?await PurchasePayment.findAll({where:{restaurantId,purchaseId:{[Op.in]:branchPurchaseIds},createdAt:{[Op.gte]:start,[Op.lt]:end}},attributes:['method','amount','purchaseId'],raw:true}):[];
 const sum=(rows,key)=>rows.reduce((n,x)=>n+Number(x[key]||0),0);
 const byMethod=(rows,key)=>Object.fromEntries([...new Set(rows.map(x=>x[key]))].map(m=>[m,rows.filter(x=>x[key]===m).reduce((n,x)=>n+Number(x.amount),0).toFixed(2)]));
 const purchaseIds=purchases.map(p=>p.id);
 const allPayments=purchaseIds.length?await PurchasePayment.findAll({where:{restaurantId,purchaseId:{[Op.in]:purchaseIds}},attributes:['purchaseId','amount'],raw:true}):[];
 const paidByPurchase=new Map();allPayments.forEach(p=>paidByPurchase.set(String(p.purchaseId),(paidByPurchase.get(String(p.purchaseId))||0)+Number(p.amount)));
 const receivedPurchaseCost=sum(purchases,'totalCost');
 const supplierPaidForReceived=purchases.reduce((n,p)=>n+Math.min(Number(p.totalCost),paidByPurchase.get(String(p.id))||0),0);
 const supplierDue=Math.max(0,receivedPurchaseCost-supplierPaidForReceived);
 const collected=sum(payments,'amount');
 const approvedExpenseTotal=sum(expenses,'amount');
 const cashIn=payments.filter(p=>p.method==='cash').reduce((n,p)=>n+Number(p.amount),0);
 const cashExpense=expenses.filter(e=>e.paymentMethod==='cash').reduce((n,e)=>n+Number(e.amount),0);
 const cashSupplierPayments=supplierPayments.filter(p=>p.method==='cash').reduce((n,p)=>n+Number(p.amount),0);
 const completedRevenue=completedOrders.reduce((n,o)=>n+Number(o.grandTotal),0);
 const completedLines=completedOrders.flatMap(o=>o.items||[]);
 const missingCostLines=completedLines.filter(line=>line.cogsStatus!=='estimated'||line.cogsTotal===null);
 const estimatedCogs=completedLines.reduce((n,line)=>n+(line.cogsStatus==='estimated'?Number(line.cogsTotal||0):0),0);
 const cogsComplete=missingCostLines.length===0;
 const productTotals=new Map();
 for(const line of completedLines){
  const key=line.productName;
  const entry=productTotals.get(key)||{productName:key,quantity:0,revenue:0,cogs:0,missingCost:false};
  entry.quantity+=Number(line.quantity||0);
  entry.revenue+=Number(line.lineTotal||0);
  if(line.cogsStatus==='estimated'&&line.cogsTotal!==null)entry.cogs+=Number(line.cogsTotal||0);else entry.missingCost=true;
  productTotals.set(key,entry);
 }
 const productProfitability=[...productTotals.values()].map(p=>({productName:p.productName,quantity:Number(p.quantity.toFixed(3)),revenue:p.revenue.toFixed(2),cogs:p.missingCost?null:p.cogs.toFixed(2),grossProfit:p.missingCost?null:(p.revenue-p.cogs).toFixed(2),status:p.missingCost?'incomplete':'complete'})).sort((a,b)=>Number(b.revenue)-Number(a.revenue));
 const grossProfit=cogsComplete?completedRevenue-estimatedCogs:null;
 const netProfit=cogsComplete?grossProfit-approvedExpenseTotal:null;
 return {period:{from,to},timezone:'Asia/Karachi',currency:'PKR',
  collections:{total:collected.toFixed(2),count:payments.length,byMethod:byMethod(payments,'method')},
  approvedExpenses:{total:approvedExpenseTotal.toFixed(2),count:expenses.length,byMethod:byMethod(expenses,'paymentMethod')},
  purchases:{receivedTotal:receivedPurchaseCost.toFixed(2),receivedCount:purchases.length,supplierPaidForReceived:Number(supplierPaidForReceived).toFixed(2),supplierOutstanding:Number(supplierDue).toFixed(2)},
  supplierPayments:{total:sum(supplierPayments,'amount').toFixed(2),count:supplierPayments.length},
  cashFlow:{cashCollections:cashIn.toFixed(2),cashExpenses:cashExpense.toFixed(2),cashSupplierPayments:cashSupplierPayments.toFixed(2),netCashMovement:(cashIn-cashExpense-cashSupplierPayments).toFixed(2)},
  productProfitability,
  profitability:{completedOrders:completedOrders.length,salesRevenue:completedRevenue.toFixed(2),estimatedCogs:estimatedCogs.toFixed(2),missingCostLines:missingCostLines.length,cogsComplete,grossProfit:grossProfit===null?null:grossProfit.toFixed(2),approvedOperatingExpenses:approvedExpenseTotal.toFixed(2),netProfit:netProfit===null?null:netProfit.toFixed(2),status:cogsComplete?'complete':'incomplete'},
  accountingNotes:{profitBasis:'Completed orders within selected period, recipe consumption COGS snapshots and approved expenses.',cogsMethod:'Weighted average of recorded purchase stock movements for each ingredient at the order branch.',supplierPaymentsExcludedFromProfit:true,purchasesExcludedFromProfit:true,warning:cogsComplete?null:'Profit is withheld until every completed order line has an estimated recipe cost. Configure recipes and receive purchases with unit costs, then complete orders with inventory auto-deduction enabled.'}
 };
}


async function analytics(restaurantId,query={},actor={}){
 const {from,to,start,end}=range(query);
 const branchId=query.branchId?Number(query.branchId):null;
 if(branchId!==null&&(!Number.isSafeInteger(branchId)||branchId<1))throw invalid('Invalid branchId.');
 if(branchId){const branch=await Branch.findOne({where:{id:branchId,restaurantId},attributes:['id']});if(!branch){const e=invalid('Branch not found for this restaurant.');e.statusCode=404;throw e;}}
 const scope={restaurantId,status:'completed',completedAt:{[Op.gte]:start,[Op.lt]:end},...branchScope(restaurantId,actor,branchId)};
 const [orders,branches,waste]=await Promise.all([
  Order.findAll({where:scope,include:[{model:OrderItem,as:'items'}],order:[['completedAt','ASC']]}),
  Branch.findAll({where:{restaurantId,isActive:true,...(branchId?{id:branchId}:((actor.roles||[]).includes('admin')?{}:{id:{[Op.in]:(actor.branchIds||[]).map(Number)}}))},attributes:['id','name'],raw:true}),
  StockMovement.findAll({where:{restaurantId,movementType:'waste',createdAt:{[Op.gte]:start,[Op.lt]:end},...branchScope(restaurantId,actor,branchId)},attributes:['branchId','inventoryItemId','quantityChange','unitCost'],raw:true})
 ]);
 const daily=new Map(),products=new Map(),branchStats=new Map();
 for(const order of orders){
  const d=new Date(new Date(order.completedAt).getTime()+5*60*60*1000).toISOString().slice(0,10);
  const day=daily.get(d)||{date:d,orders:0,revenue:0};
  day.orders++;day.revenue+=Number(order.grandTotal);daily.set(d,day);
  const b=branchStats.get(String(order.branchId))||{orders:0,revenue:0,cogs:0,missingCogs:0};
  b.orders++;b.revenue+=Number(order.grandTotal);
  if(!(order.items||[]).length)b.missingCogs++;
  for(const line of order.items||[]){
   const key=line.productName;
   const product=products.get(key)||{productName:key,quantity:0,revenue:0,cogs:0,missingCost:false};
   product.quantity+=Number(line.quantity);product.revenue+=Number(line.lineTotal);
   if(line.cogsStatus==='estimated'&&line.cogsTotal!==null){product.cogs+=Number(line.cogsTotal);b.cogs+=Number(line.cogsTotal);}else{product.missingCost=true;b.missingCogs++;}
   products.set(key,product);
  }
  branchStats.set(String(order.branchId),b);
 }
 const productRows=[...products.values()].map(p=>({productName:p.productName,quantity:Number(p.quantity.toFixed(3)),revenue:p.revenue.toFixed(2),cogs:p.missingCost?null:p.cogs.toFixed(2),grossProfit:p.missingCost?null:(p.revenue-p.cogs).toFixed(2),marginPercent:p.missingCost||p.revenue<=0?null:Number(((p.revenue-p.cogs)/p.revenue*100).toFixed(2)),costStatus:p.missingCost?'incomplete':'complete'}));
 const wasteQty=waste.reduce((n,x)=>n+Math.abs(Number(x.quantityChange)),0);
 const unpricedWaste=waste.filter(x=>x.unitCost===null||x.unitCost===undefined);
 const wasteCost=waste.filter(x=>x.unitCost!==null&&x.unitCost!==undefined).reduce((n,x)=>n+Math.abs(Number(x.quantityChange))*Number(x.unitCost),0);
 return {period:{from,to},timezone:'Asia/Karachi',currency:'PKR',
  dailySales:[...daily.values()].map(x=>({date:x.date,orders:x.orders,revenue:x.revenue.toFixed(2)})),
  bestSellingProducts:[...productRows].sort((a,b)=>b.quantity-a.quantity).slice(0,10),
  highestRevenueProducts:[...productRows].sort((a,b)=>Number(b.revenue)-Number(a.revenue)).slice(0,10),
  lowestMarginProducts:productRows.filter(p=>p.marginPercent!==null).sort((a,b)=>a.marginPercent-b.marginPercent).slice(0,10),
  wastage:{movementCount:waste.length,totalQuantity:Number(wasteQty.toFixed(3)),estimatedCost:unpricedWaste.length?null:wasteCost.toFixed(2),unpricedMovementCount:unpricedWaste.length,costStatus:unpricedWaste.length?'incomplete':'complete',note:'Wastage cost is estimated only where stock movement unitCost is populated.'},
  branchComparison:branches.map(b=>{const x=branchStats.get(String(b.id))||{orders:0,revenue:0,cogs:0,missingCogs:0};return {branchId:b.id,branchName:b.name,orders:x.orders,revenue:x.revenue.toFixed(2),estimatedCogs:x.missingCogs?null:x.cogs.toFixed(2),grossProfit:x.missingCogs?null:(x.revenue-x.cogs).toFixed(2),costStatus:x.missingCogs?'incomplete':'complete'};})
 };
}


async function consolidated(restaurantId,query={},actor={}) {
 if(!(actor.roles||[]).includes('admin')){const e=invalid('Only restaurant administrators can view the consolidated owner dashboard.');e.statusCode=403;e.code='OWNER_ACCESS_REQUIRED';throw e;}
 const {from,to}=range(query);
 const branches=await Branch.findAll({where:{restaurantId,isActive:true},attributes:['id','name','code'],order:[['name','ASC']],raw:true});
 const rows=await Promise.all(branches.map(async branch=>{
  const data=await financial(restaurantId,{from,to,branchId:branch.id},{...actor,branchIds:[branch.id]});
  return {branchId:branch.id,branchName:branch.name,branchCode:branch.code,ordersCompleted:data.profitability.completedOrders,salesRevenue:data.profitability.salesRevenue,estimatedCogs:data.profitability.estimatedCogs,grossProfit:data.profitability.grossProfit,operatingExpenses:data.profitability.approvedOperatingExpenses,netProfit:data.profitability.netProfit,profitabilityStatus:data.profitability.status,collections:data.collections.total,cashMovement:data.cashFlow.netCashMovement,purchaseReceivedTotal:data.purchases.receivedTotal,supplierOutstanding:data.purchases.supplierOutstanding};
 }));
 const total=(key)=>rows.reduce((sum,row)=>sum+(row[key]===null?0:Number(row[key]||0)),0);
 const allCostsComplete=rows.every(row=>row.profitabilityStatus==='complete');
 return {period:{from,to},timezone:'Asia/Karachi',currency:'PKR',branchCount:rows.length,totals:{ordersCompleted:rows.reduce((n,r)=>n+r.ordersCompleted,0),salesRevenue:total('salesRevenue').toFixed(2),estimatedCogs:total('estimatedCogs').toFixed(2),grossProfit:allCostsComplete?total('grossProfit').toFixed(2):null,operatingExpenses:total('operatingExpenses').toFixed(2),netProfit:allCostsComplete?total('netProfit').toFixed(2):null,profitabilityStatus:allCostsComplete?'complete':'incomplete',collections:total('collections').toFixed(2),cashMovement:total('cashMovement').toFixed(2),purchaseReceivedTotal:total('purchaseReceivedTotal').toFixed(2),supplierOutstanding:total('supplierOutstanding').toFixed(2)},branches:rows};
}


function summarizeProductivity(orders=[], kitchenEvents=[], users=[]) {
 const userMap=new Map(users.map(user=>[String(user.id),user.name]));
 const waiterMap=new Map();
 for(const order of orders){
  if(!order.createdByUserId)continue;
  const key=String(order.createdByUserId);
  const row=waiterMap.get(key)||{employeeId:key,employeeName:userMap.get(key)||'Former / unavailable staff',orders:0,completedOrders:0,cancelledOrders:0,openOrders:0,sales:0,averageOrderValue:0};
  row.orders++;
  if(order.status==='completed'){
   row.completedOrders++;
   const completedAt=order.completedAt?new Date(order.completedAt):null;
   if(completedAt&&Number.isFinite(completedAt.getTime()))row.sales+=Number(order.grandTotal||0);
  } else if(order.status==='cancelled')row.cancelledOrders++;
  else row.openOrders++;
  waiterMap.set(key,row);
 }
 const waiterRows=[...waiterMap.values()];
 const totalSales=waiterRows.reduce((sum,row)=>sum+row.sales,0);
 for(const row of waiterRows){
  row.averageOrderValue=row.completedOrders?Number((row.sales/row.completedOrders).toFixed(2)):0;
  row.sales=Number(row.sales.toFixed(2));
  row.salesContributionPercent=totalSales>0?Number((row.sales/totalSales*100).toFixed(2)):0;
 }
 waiterRows.sort((a,b)=>b.sales-a.sales||b.orders-a.orders);
 const eventsByOrder=new Map();
 for(const event of [...kitchenEvents].sort((a,b)=>new Date(a.createdAt)-new Date(b.createdAt))){
  const key=String(event.orderId);
  const list=eventsByOrder.get(key)||[];
  list.push(event);eventsByOrder.set(key,list);
 }
 const kitchenMap=new Map();
 for(const events of eventsByOrder.values()){
  let preparing=null;
  for(const event of events){
   if(event.toStatus==='preparing'&&!preparing)preparing=event;
   if(event.toStatus==='ready'&&preparing){
    const minutes=(new Date(event.createdAt)-new Date(preparing.createdAt))/60000;
    const key=String(event.changedByUserId||preparing.changedByUserId||'unassigned');
    const row=kitchenMap.get(key)||{employeeId:key,employeeName:userMap.get(key)||'Former / unavailable staff',startedTickets:0,readyTickets:0,measuredTickets:0,totalPrepMinutes:0,averagePrepMinutes:null};
    row.readyTickets++;
    if(Number.isFinite(minutes)&&minutes>=0){row.measuredTickets++;row.totalPrepMinutes+=minutes;}
    kitchenMap.set(key,row);preparing=null;
   } else if(event.toStatus==='preparing'&&preparing) {
    // A repeated preparing event starts a new measurement window.
    preparing=event;
   }
  }
 }
 const kitchenRows=[...kitchenMap.values()].map(row=>({
  employeeId:row.employeeId,employeeName:row.employeeName,startedTickets:row.startedTickets,
  readyTickets:row.readyTickets,measuredTickets:row.measuredTickets,
  averagePrepMinutes:row.measuredTickets?Number((row.totalPrepMinutes/row.measuredTickets).toFixed(1)):null
 })).sort((a,b)=>(b.readyTickets-a.readyTickets));
 return {waiters:waiterRows,kitchenStaff:kitchenRows,completedSales:totalSales.toFixed(2)};
}

async function employeeProductivity(restaurantId,query={},actor={}) {
 const {from,to,start,end}=range(query);
 const branchId=query.branchId?Number(query.branchId):null;
 if(branchId!==null&&(!Number.isSafeInteger(branchId)||branchId<1))throw invalid('Invalid branchId.');
 if(branchId){const branch=await Branch.findOne({where:{id:branchId,restaurantId},attributes:['id']});if(!branch){const e=invalid('Branch not found for this restaurant.');e.statusCode=404;throw e;}}
 const scopedBranch=branchScope(restaurantId,actor,branchId);
 const [orders,kitchenEvents]=await Promise.all([
  Order.findAll({where:{restaurantId,placedAt:{[Op.gte]:start,[Op.lt]:end},...scopedBranch},attributes:['id','branchId','createdByUserId','status','grandTotal','completedAt'],raw:true}),
  OrderStatusHistory.findAll({where:{createdAt:{[Op.gte]:start,[Op.lt]:end},toStatus:{[Op.in]:['preparing','ready']}},include:[{model:Order,as:'order',required:true,where:{restaurantId,...scopedBranch},attributes:[]}],attributes:['orderId','toStatus','changedByUserId','createdAt'],order:[['createdAt','ASC']],raw:true})
 ]);
 const ids=[...new Set([...orders.map(row=>row.createdByUserId),...kitchenEvents.map(row=>row.changedByUserId)].filter(Boolean).map(String))];
 const users=ids.length?await User.findAll({where:{id:{[Op.in]:ids},restaurantId},attributes:['id','name'],raw:true}):[];
 const summary=summarizeProductivity(orders,kitchenEvents,users);
 return {period:{from,to},timezone:'Asia/Karachi',currency:'PKR',
  basis:{waiters:'Orders attributed to the staff account that created them; completed sales use the recorded order grand total.',kitchen:'Preparation duration is measured from a recorded preparing event to the next ready event; the ready-action user receives credit.',delayTrackingAvailable:false,delayNote:'No configured kitchen SLA or promised-ready timestamp exists, so delayed-ticket counts are not reported.'},
  totals:{orders:orders.length,completedOrders:orders.filter(row=>row.status==='completed').length,cancelledOrders:orders.filter(row=>row.status==='cancelled').length,completedSales:summary.completedSales},
  waiters:summary.waiters,kitchenStaff:summary.kitchenStaff};
}

module.exports={overview,financial,analytics,consolidated,range,employeeProductivity,summarizeProductivity};