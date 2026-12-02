import test from 'node:test';import assert from 'node:assert/strict';
import {validBusinessRequest,validBusinessReply} from '../workspace-business-protocol.js';
const request={view:'business_preview',payload:{kind:'orders',id:'order',expectedVersion:2,fields:{statusId:'order-production'},requestId:'11111111-1111-1111-1111-111111111111'}};
test('order writes cannot modify amounts, parent, payment or arbitrary fields',()=>{
 assert.equal(validBusinessRequest('workspace.html',request),request);
 for(const fields of [{salesAmount:100},{customerId:'other'},{payment:'x'},{orderNumber:'changed'},{path:'C:/secret'}])assert.equal(validBusinessRequest('workspace.html',{...request,payload:{...request.payload,fields}}),false);
 assert.equal(validBusinessRequest('sidepanel.html',request),false);
 assert.equal(validBusinessRequest('workspace.html',{view:'business_options',payload:{kind:'orders',query:'Harbor'}}).payload.query,'Harbor');
});
test('restricted finance is explicit; unknown exchange conversion remains null',()=>{
 const detail={kind:'orders',id:'order',version:1,fields:{statusId:'order-production',deliveryDate:null},truncated:[],orderNumber:'PI-1',customerId:'customer',financialRestricted:true};
 assert.equal(validBusinessReply('business_detail',detail),true);
 const financial={salesCurrency:'USD',profitCurrency:'CNY',salesMinor:8000,receivedMinor:null,outstandingMinor:null,estimatedProfitMinor:null,receivedByCurrency:{EUR:3000},costByCurrency:{CNY:2000},hasCostRecords:true};
 assert.equal(validBusinessReply('business_detail',{...detail,financialRestricted:false,financial}),true);
 assert.equal(validBusinessReply('business_detail',{...detail,financialRestricted:false,financial:{...financial,outstandingMinor:NaN}}),false);
});
