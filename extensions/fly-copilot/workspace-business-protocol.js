export const businessViews=new Set(['business_detail','business_options','business_preview','business_commit']);
const kinds=['customers','tasks','orders'],uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const id=value=>typeof value==='string'&&value.length>0&&value.length<=128;
const object=value=>value&&typeof value==='object'&&!Array.isArray(value);
const keys=(value,allowed)=>object(value)&&Object.keys(value).every(key=>allowed.includes(key));
export const businessFields={orders:['statusId','deliveryDate'],customers:['name','companyName','country','website','categoryId','statusId','nextAction','nextFollowUpDate'],tasks:['title','description','dueDate','listId','importance','urgency','completed']};
function validFields(value,kind,create=false){
 const allowed=create?kind==='orders'?['customerId','orderNumber','statusId']:kind==='customers'?['name','country','categoryId','statusId','source']:['title','description','listId','dueDate','importance','urgency']:businessFields[kind];
 return keys(value,allowed)&&Object.entries(value).every(([key,v])=>['importance','urgency','completed'].includes(key)?typeof v==='boolean':v===null?['categoryId','statusId','dueDate','nextFollowUpDate','deliveryDate'].includes(key):typeof v==='string'&&v.length<=(key==='description'?4000:500)&&!v.includes('\0'));
}
export function validBusinessRequest(page,value){
 if(page!=='workspace.html'||!keys(value,['view','payload'])||!businessViews.has(value.view)||!object(value.payload))return false;
 const p=value.payload;
 if(value.view==='business_commit')return keys(p,['previewId','confirmed'])&&/^[0-9a-f]{32}$/.test(p.previewId??'')&&p.confirmed===true?value:false;
 if(!kinds.includes(p.kind))return false;
 if(value.view==='business_options')return keys(p,p.kind==='orders'?['kind','query']:['kind'])&&(p.query===undefined||typeof p.query==='string'&&p.query.length<=120)?value:false;
 if(value.view==='business_detail')return keys(p,['kind','id'])&&id(p.id)?value:false;
 return keys(p,['kind','id','expectedVersion','fields','requestId'])&&(p.id===null||id(p.id))&&Number.isSafeInteger(p.expectedVersion)&&p.expectedVersion>=0&&(p.id!==null||p.expectedVersion===0)&&uuid.test(p.requestId??'')&&validFields(p.fields,p.kind,p.id===null)&&Object.keys(p.fields).length>0&&new TextEncoder().encode(JSON.stringify(p.fields)).length<=16000?value:false;
}
export function validBusinessReply(view,value){
 if(!object(value)||!kinds.includes(value.kind)||new TextEncoder().encode(JSON.stringify(value)).length>40000)return false;
 if(view==='business_options')return (value.kind==='orders'?['customers','statuses']:value.kind==='customers'?['categories','statuses']:['lists']).every(key=>Array.isArray(value[key])&&value[key].length<=100&&value[key].every(row=>id(row.id)&&typeof row.name==='string'&&row.name.length<=250));
 if(view==='business_preview')return /^[0-9a-f]{32}$/.test(value.previewId??'')&&typeof value.expiresAt==='string'&&value.expiresAt.length<=40&&(value.id===null||id(value.id))&&Number.isSafeInteger(value.expectedVersion)&&value.expectedVersion>=0&&validFields(value.fields,value.kind,value.id===null);
 if(!id(value.id)||!Number.isSafeInteger(value.version)||value.version<1)return false;
 if(view==='business_commit')return value.committed===true;
 if(value.kind==='orders'&&(typeof value.orderNumber!=='string'||value.orderNumber.length>120||value.customerId!==null&&!id(value.customerId)||typeof value.financialRestricted!=='boolean'||!value.financialRestricted&&!validFinancial(value.financial)))return false;
 return validFields(value.fields,value.kind)&&Array.isArray(value.truncated)&&value.truncated.every(field=>businessFields[value.kind].includes(field));
}

function validFinancial(value){
 if(!object(value))return false;if(value.unavailable==='record_limit')return true;
 const currency=c=>typeof c==='string'&&/^[A-Z]{3}$/.test(c),amount=v=>v===null||Number.isSafeInteger(v);
 return currency(value.salesCurrency)&&currency(value.profitCurrency)&&['salesMinor','receivedMinor','outstandingMinor','estimatedProfitMinor'].every(k=>amount(value[k]))&&typeof value.hasCostRecords==='boolean'&&['receivedByCurrency','costByCurrency'].every(k=>object(value[k])&&Object.entries(value[k]).length<=50&&Object.entries(value[k]).every(([c,n])=>currency(c)&&Number.isSafeInteger(n)));
}
