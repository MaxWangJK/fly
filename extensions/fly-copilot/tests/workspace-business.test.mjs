import {test} from 'node:test';
import assert from 'node:assert/strict';
import {validatePageRequest,decodeReply} from '../bridge-protocol.js';
const request=()=>({op:'workspace',data:{view:'business_preview',payload:{kind:'customers',id:'customer-id',expectedVersion:1,fields:{country:'Canada'},requestId:'11111111-1111-1111-1111-111111111111'}}});
test('Workspace business routes are fixed, bounded and isolated from pages/AI/sidepanel',()=>{
 const req=request();assert.deepEqual(validatePageRequest('workspace.html',req),req.data);
 for(const page of ['popup.html','sidepanel.html','https://www.facebook.com/'])assert.equal(validatePageRequest(page,req),false);
 for(const fields of [{deletedAt:'now'},{version:99},{sql:'DELETE FROM customers'},{path:'C:/private'},{email:'not permitted'}]){const r=request();r.data.payload.fields=fields;assert.equal(validatePageRequest('workspace.html',r),false);}
 const unknown=request();unknown.data.payload.kind='family_finance';assert.equal(validatePageRequest('workspace.html',unknown),false);
 const malformed=request();malformed.data.payload.fields.country='x'.repeat(501);assert.equal(validatePageRequest('workspace.html',malformed),false);
 const view={view:'business_detail',payload:{kind:'customers',id:'customer-id'}};
 assert.equal(decodeReply({protocol:1,state:'ready',data:{kind:'customers',id:'customer-id',version:1,fields:{country:'Canada'},truncated:[]}},'workspace',view,1).state,'ready');
 assert.equal(decodeReply({protocol:1,state:'ready',data:{kind:'customers',id:'customer-id',version:1,fields:{email:'unapproved'},truncated:[]}},'workspace',view,1).state,'invalid_response');
 assert.equal(decodeReply({protocol:1,state:'version_conflict'},'workspace',req.data,1).state,'version_conflict');
});
