'use strict';
const {Op}=require('sequelize');
const {MenuCategory,Product,ProductVariant,BranchProductPrice,Deal,DealItem,DealPrice,Branch,sequelize}=require('../models');
function err(message,statusCode=400,code='VALIDATION_ERROR'){const e=new Error(message);e.statusCode=statusCode;e.code=code;return e;}
function id(v){const n=Number(v);if(!Number.isSafeInteger(n)||n<1)throw err('A valid numeric ID is required.');return n;}
function slug(v){return String(v).toLowerCase().trim().replace(/[^a-z0-9]+/g,'-').replace(/^-|-$/g,'');}
function money(v){const n=Number(v);if(!Number.isFinite(n)||n<0||n>9999999999.99)throw err('Price must be a valid non-negative amount.');return n.toFixed(2);}
async function branch(restaurantId,branchId,transaction){const b=await Branch.findOne({where:{id:id(branchId),restaurantId,isActive:true},transaction});if(!b)throw err('Branch not found for this restaurant.',404,'BRANCH_NOT_FOUND');return b;}
async function listCategories(restaurantId){return MenuCategory.findAll({where:{restaurantId},order:[['sortOrder','ASC'],['name','ASC']]});}
async function createCategory(restaurantId,input){if(typeof input.name!=='string'||!input.name.trim()||input.name.length>100)throw err('Category name is required (maximum 100 characters).');const s=slug(input.slug||input.name);if(!s)throw err('Category slug is invalid.');return MenuCategory.create({restaurantId,name:input.name.trim(),slug:s,description:input.description||null,sortOrder:Number(input.sortOrder||0)});}
async function updateCategory(restaurantId,categoryId,input){const c=await MenuCategory.findOne({where:{id:id(categoryId),restaurantId}});if(!c)throw err('Category not found.',404,'CATEGORY_NOT_FOUND');const p={};if(input.name!==undefined){if(typeof input.name!=='string'||!input.name.trim())throw err('Category name is invalid.');p.name=input.name.trim();}if(input.slug!==undefined)p.slug=slug(input.slug);if(input.description!==undefined)p.description=input.description;if(input.sortOrder!==undefined){const n=Number(input.sortOrder);if(!Number.isInteger(n)||n<0)throw err('sortOrder must be a non-negative integer.');p.sortOrder=n;}if(input.isActive!==undefined){if(typeof input.isActive!=='boolean')throw err('isActive must be boolean.');p.isActive=input.isActive;}await c.update(p);return c;}
async function listProducts(restaurantId,filters={}){if(filters.branchId)await branch(restaurantId,filters.branchId);const where={restaurantId};if(filters.categoryId)where.categoryId=id(filters.categoryId);if(filters.search)where.name={[Op.like]:`%${String(filters.search).slice(0,80)}%`};if(filters.active!==undefined)where.isActive=filters.active==='true';return Product.findAll({where,include:[{model:MenuCategory,as:'category',attributes:['id','name']},{model:ProductVariant,as:'variants',where:{isActive:true},required:false,attributes:['id','name','sku','basePrice','isDefault'],include:filters.branchId?[{model:BranchProductPrice,as:'branchPrices',where:{branchId:id(filters.branchId)},required:false,attributes:['branchId','salePrice','isAvailable']}]:[]}],order:[['name','ASC']]});}
async function createProduct(restaurantId,input){if(typeof input.name!=='string'||!input.name.trim()||input.name.length>160)throw err('Product name is required (maximum 160 characters).');const category=await MenuCategory.findOne({where:{id:id(input.categoryId),restaurantId,isActive:true}});if(!category)throw err('Active category not found.',404,'CATEGORY_NOT_FOUND');if(!Array.isArray(input.variants)||!input.variants.length||input.variants.length>30)throw err('Provide between 1 and 30 variants.');const s=slug(input.slug||input.name);if(!s)throw err('Product slug is invalid.');return sequelize.transaction(async t=>{const p=await Product.create({restaurantId,categoryId:category.id,name:input.name.trim(),slug:s,description:input.description||null,imageUrl:input.imageUrl||null,productType:input.productType||'prepared'},{transaction:t});const vs=input.variants.map((v,i)=>({productId:p.id,name:String(v.name||'').trim(),sku:v.sku||null,basePrice:money(v.basePrice),isDefault:v.isDefault===true||(i===0&&!input.variants.some(x=>x.isDefault===true))}));if(vs.some(v=>!v.name||v.name.length>100)||vs.filter(v=>v.isDefault).length!==1)throw err('Each variant needs a name and exactly one variant must be default.');await ProductVariant.bulkCreate(vs,{transaction:t});return Product.findByPk(p.id,{include:[{model:ProductVariant,as:'variants'}],transaction:t});});}

async function updateProduct(restaurantId,productId,input){
 const product=await Product.findOne({where:{id:id(productId),restaurantId}});
 if(!product)throw err('Product not found.',404,'PRODUCT_NOT_FOUND');
 const patch={};
 if(input.name!==undefined){if(typeof input.name!=='string'||!input.name.trim()||input.name.length>160)throw err('Product name is invalid.');patch.name=input.name.trim();}
 if(input.slug!==undefined){patch.slug=slug(input.slug);if(!patch.slug)throw err('Product slug is invalid.');}
 if(input.description!==undefined)patch.description=input.description;
 if(input.imageUrl!==undefined)patch.imageUrl=input.imageUrl||null;
 if(input.productType!==undefined){if(!['prepared','ingredient','retail'].includes(input.productType))throw err('Invalid product type.');patch.productType=input.productType;}
 if(input.categoryId!==undefined){const category=await MenuCategory.findOne({where:{id:id(input.categoryId),restaurantId,isActive:true}});if(!category)throw err('Active category not found.',404,'CATEGORY_NOT_FOUND');patch.categoryId=category.id;}
 if(input.isAvailable!==undefined){if(typeof input.isAvailable!=='boolean')throw err('isAvailable must be boolean.');patch.isAvailable=input.isAvailable;}
 if(input.isActive!==undefined){if(typeof input.isActive!=='boolean')throw err('isActive must be boolean.');patch.isActive=input.isActive;}
 return sequelize.transaction(async t=>{
  await product.update(patch,{transaction:t});
  if(Array.isArray(input.variants)){
   if(!input.variants.length||input.variants.length>30)throw err('Provide between 1 and 30 variants.');
   const existing=await ProductVariant.findAll({where:{productId:product.id},transaction:t});
   const existingById=new Map(existing.map(v=>[String(v.id),v]));
   const seen=new Set();
   const prepared=input.variants.map((v,i)=>{
    const variantName=String(v.name||'').trim();
    if(!variantName||variantName.length>100)throw err('Each variant needs a valid name.');
    const variantId=v.id==null?null:id(v.id);
    if(variantId!==null&&(!existingById.has(String(variantId))||seen.has(String(variantId))))throw err('Variant does not belong to this product.',404,'VARIANT_NOT_FOUND');
    if(variantId!==null)seen.add(String(variantId));
    return {variantId,name:variantName,sku:v.sku||null,basePrice:money(v.basePrice),isDefault:v.isDefault===true||(i===0&&!input.variants.some(x=>x.isDefault===true)),isActive:v.isActive!==false};
   });
   if(prepared.filter(v=>v.isDefault).length!==1)throw err('Exactly one variant must be the default.');
   for(const v of prepared){
    const values={name:v.name,sku:v.sku,basePrice:v.basePrice,isDefault:v.isDefault,isActive:v.isActive};
    if(v.variantId!==null)await existingById.get(String(v.variantId)).update(values,{transaction:t});
    else await ProductVariant.create({productId:product.id,...values},{transaction:t});
   }
   const retained=new Set(prepared.filter(v=>v.variantId!==null).map(v=>String(v.variantId)));
   for(const old of existing)if(!retained.has(String(old.id)))await old.update({isActive:false,isDefault:false},{transaction:t});
  }
  return Product.findByPk(product.id,{include:[{model:ProductVariant,as:'variants'}],transaction:t});
 });
}
async function deactivateProduct(restaurantId,productId){
 const product=await Product.findOne({where:{id:id(productId),restaurantId}});
 if(!product)throw err('Product not found.',404,'PRODUCT_NOT_FOUND');
 return sequelize.transaction(async t=>{
  await product.update({isActive:false,isAvailable:false},{transaction:t});
  await ProductVariant.update({isActive:false},{where:{productId:product.id},transaction:t});
  return {id:product.id,isActive:false};
 });
}
async function deactivateCategory(restaurantId,categoryId){
 const category=await MenuCategory.findOne({where:{id:id(categoryId),restaurantId}});
 if(!category)throw err('Category not found.',404,'CATEGORY_NOT_FOUND');
 const count=await Product.count({where:{restaurantId,categoryId:category.id,isActive:true}});
 if(count)throw err('Move or deactivate the active products in this category before deleting it.',409,'CATEGORY_HAS_PRODUCTS');
 await category.update({isActive:false});
 return {id:category.id,isActive:false};
}

async function setBranchPrice(restaurantId,branchId,variantId,input){const price=money(input.salePrice);return sequelize.transaction(async t=>{await branch(restaurantId,branchId,t);const v=await ProductVariant.findOne({where:{id:id(variantId),isActive:true},include:[{model:Product,as:'product',where:{restaurantId}}],transaction:t});if(!v)throw err('Product variant not found.',404,'VARIANT_NOT_FOUND');const [row]=await BranchProductPrice.findOrCreate({where:{branchId:id(branchId),variantId:v.id},defaults:{salePrice:price,isAvailable:input.isAvailable!==false},transaction:t});await row.update({salePrice:price,isAvailable:input.isAvailable!==false},{transaction:t});return row;});}
async function listDeals(restaurantId,branchId){const where={restaurantId,isActive:true,[Op.and]:[{[Op.or]:[{startsAt:null},{startsAt:{[Op.lte]:new Date()}}]},{[Op.or]:[{endsAt:null},{endsAt:{[Op.gte]:new Date()}}]}]};const include=[{model:DealItem,as:'items',include:[{model:ProductVariant,as:'variant',include:[{model:Product,as:'product',attributes:['id','name']}]}]}];if(branchId){await branch(restaurantId,branchId);include.push({model:DealPrice,as:'branchPrices',where:{branchId:id(branchId),isAvailable:true},required:false});}return Deal.findAll({where,include,order:[['name','ASC']]});}
async function createDeal(restaurantId,input){if(typeof input.name!=='string'||!input.name.trim()||!Array.isArray(input.items)||!input.items.length||input.items.length>30)throw err('Deal name and 1 to 30 items are required.');if(input.startsAt&&Number.isNaN(Date.parse(input.startsAt)))throw err('Invalid deal start date.');if(input.endsAt&&Number.isNaN(Date.parse(input.endsAt)))throw err('Invalid deal end date.');if(input.startsAt&&input.endsAt&&new Date(input.startsAt)>new Date(input.endsAt))throw err('Deal end date must be after its start date.');return sequelize.transaction(async t=>{const d=await Deal.create({restaurantId,name:input.name.trim(),description:input.description||null,startsAt:input.startsAt||null,endsAt:input.endsAt||null},{transaction:t});for(const item of input.items){const v=await ProductVariant.findOne({where:{id:id(item.variantId),isActive:true},include:[{model:Product,as:'product',where:{restaurantId}}],transaction:t});if(!v)throw err('Deal item variant not found in this restaurant.',404,'VARIANT_NOT_FOUND');const q=Number(item.quantity||1);if(!Number.isFinite(q)||q<=0||q>999)throw err('Deal item quantity must be greater than zero.');await DealItem.create({dealId:d.id,variantId:v.id,quantity:q},{transaction:t});}if(Array.isArray(input.branchPrices))for(const p of input.branchPrices){await branch(restaurantId,p.branchId,t);await DealPrice.create({dealId:d.id,branchId:id(p.branchId),salePrice:money(p.salePrice)},{transaction:t});}return Deal.findByPk(d.id,{include:[{model:DealItem,as:'items'},{model:DealPrice,as:'branchPrices'}],transaction:t});});}
module.exports={listCategories,createCategory,updateCategory,deactivateCategory,listProducts,createProduct,updateProduct,deactivateProduct,setBranchPrice,listDeals,createDeal};