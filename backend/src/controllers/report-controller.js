'use strict';
const service=require('../services/report-service');const {success}=require('../utils/api-response');
function overview(req,res,next){
 const restaurantId=Number(req.auth?.restaurantId);
 if(!Number.isSafeInteger(restaurantId)||restaurantId<1){const e=new Error('Staff account is not assigned to a restaurant.');e.statusCode=403;return next(e);}
 return service.overview(restaurantId,req.query,req.user).then(data=>success(res,data,'Sales report loaded.')).catch(next);
}
function financial(req,res,next){const restaurantId=Number(req.auth?.restaurantId);if(!Number.isSafeInteger(restaurantId)||restaurantId<1){const e=new Error('Staff account is not assigned to a restaurant.');e.statusCode=403;return next(e);}return service.financial(restaurantId,req.query,req.user).then(data=>success(res,data,'Financial report loaded.')).catch(next);}
function analytics(req,res,next){const restaurantId=Number(req.auth?.restaurantId);if(!Number.isSafeInteger(restaurantId)||restaurantId<1){const e=new Error('Staff account is not assigned to a restaurant.');e.statusCode=403;return next(e);}return service.analytics(restaurantId,req.query,req.user).then(data=>success(res,data,'Analytics report loaded.')).catch(next);}

const exporter=require('../utils/report-export');
function exportFile(res,buffer,filename,type){res.setHeader('Content-Type',type);res.setHeader('Content-Disposition',`attachment; filename="${filename}"`);res.setHeader('Cache-Control','no-store');return res.status(200).send(buffer);}
async function financialCsv(req,res,next){try{const data=await service.financial(Number(req.auth?.restaurantId),req.query,req.user);const rows=[];for(const [key,value] of Object.entries({collections:data.collections,expenses:data.approvedExpenses,purchases:data.purchases,supplierPayments:data.supplierPayments,cashFlow:data.cashFlow,profitability:data.profitability})){if(value&&typeof value==='object')for(const [name,amount] of Object.entries(value))if(typeof amount!=='object')rows.push({section:key,name,value:amount,status:data.profitability?.status||''});}for(const p of data.productProfitability||[])rows.push({section:'product',name:p.productName,quantity:p.quantity,revenue:p.revenue,cost:p.cogs,profit:p.grossProfit,status:p.status});const csv=exporter.toCsv(['section','name','value','quantity','revenue','cost','profit','status'],rows);return exportFile(res,csv,`urban-byte-financial-${data.period.from}-to-${data.period.to}.csv`,'text/csv; charset=utf-8');}catch(e){next(e);}}
async function analyticsCsv(req,res,next){try{const data=await service.analytics(Number(req.auth?.restaurantId),req.query,req.user);const rows=[];for(const x of data.dailySales||[])rows.push({section:'daily_sales',name:x.date,quantity:x.orders,revenue:x.revenue});for(const x of data.bestSellingProducts||[])rows.push({section:'best_selling',name:x.productName,quantity:x.quantity,revenue:x.revenue,cost:x.cogs,profit:x.grossProfit,status:x.costStatus});for(const x of data.lowestMarginProducts||[])rows.push({section:'lowest_margin',name:x.productName,quantity:x.quantity,revenue:x.revenue,cost:x.cogs,profit:x.grossProfit,status:x.marginPercent});for(const x of data.branchComparison||[])rows.push({section:'branch',name:x.branchName,quantity:x.orders,revenue:x.revenue,cost:x.estimatedCogs,profit:x.grossProfit,status:x.costStatus});rows.push({section:'wastage',name:'Recorded wastage',quantity:data.wastage.totalQuantity,cost:data.wastage.estimatedCost,status:data.wastage.costStatus});const csv=exporter.toCsv(['section','name','quantity','revenue','cost','profit','status'],rows);return exportFile(res,csv,`urban-byte-analytics-${data.period.from}-to-${data.period.to}.csv`,'text/csv; charset=utf-8');}catch(e){next(e);}}
async function financialPdf(req,res,next){try{const data=await service.financial(Number(req.auth?.restaurantId),req.query,req.user);const pdf=exporter.createPdf('Financial Report',exporter.financialLines(data));return exportFile(res,pdf,`urban-byte-financial-${data.period.from}-to-${data.period.to}.pdf`,'application/pdf');}catch(e){next(e);}}
async function analyticsPdf(req,res,next){try{const data=await service.analytics(Number(req.auth?.restaurantId),req.query,req.user);const pdf=exporter.createPdf('Restaurant Analytics',exporter.analyticsLines(data));return exportFile(res,pdf,`urban-byte-analytics-${data.period.from}-to-${data.period.to}.pdf`,'application/pdf');}catch(e){next(e);}}

async function consolidated(req,res,next){
 const restaurantId=Number(req.auth?.restaurantId);
 if(!Number.isSafeInteger(restaurantId)||restaurantId<1){const e=new Error('Staff account is not assigned to a restaurant.');e.statusCode=403;return next(e);}
 try{return success(res,await service.consolidated(restaurantId,req.query,req.user),'Consolidated owner report loaded.');}catch(error){return next(error);}
}
function employeeProductivity(req,res,next){
 const restaurantId=Number(req.auth?.restaurantId);
 if(!Number.isSafeInteger(restaurantId)||restaurantId<1){const e=new Error('Staff account is not assigned to a restaurant.');e.statusCode=403;return next(e);}
 return service.employeeProductivity(restaurantId,req.query,req.user).then(data=>success(res,data,'Employee productivity report loaded.')).catch(next);
}

function performanceTargets(req,res,next){
 const restaurantId=Number(req.auth?.restaurantId);
 if(!Number.isSafeInteger(restaurantId)||restaurantId<1){const e=new Error('Staff account is not assigned to a restaurant.');e.statusCode=403;return next(e);}
 return require('../services/employee-performance-service').listTargets(restaurantId,req.query,req.user).then(data=>success(res,data,'Performance targets loaded.')).catch(next);
}
function setPerformanceTarget(req,res,next){
 const restaurantId=Number(req.auth?.restaurantId);
 if(!Number.isSafeInteger(restaurantId)||restaurantId<1){const e=new Error('Staff account is not assigned to a restaurant.');e.statusCode=403;return next(e);}
 return require('../services/employee-performance-service').setTarget(restaurantId,{id:req.auth.sub,roles:req.user.roles,branchIds:req.user.branchIds,ipAddress:req.ip},req.body||{}).then(data=>success(res,data,'Performance target saved.')).catch(next);
}
module.exports={overview,financial,analytics,consolidated,financialCsv,analyticsCsv,financialPdf,analyticsPdf,employeeProductivity,performanceTargets,setPerformanceTarget};