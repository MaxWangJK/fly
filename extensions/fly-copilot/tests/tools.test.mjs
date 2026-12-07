import assert from 'node:assert/strict';
import {test} from 'node:test';
import {validatePageRequest,decodeReply} from '../bridge-protocol.js';
test('quick tools use fixed trusted-page routes and bounded payloads without inheriting chat capabilities',()=>{
 const request={op:'tools',data:{view:'ai.preview',payload:{task:'translation',input:'USD 15.00, 30%',provider:'configured',model:'text'}}};
 for(const page of ['workspace.html','sidepanel.html'])assert.deepEqual(validatePageRequest(page,request),request.data);
 for(const page of ['popup.html','https://web.whatsapp.com','background.js'])assert.equal(validatePageRequest(page,request),false);
 assert.equal(validatePageRequest('sidepanel.html',{...request,data:{...request.data,payload:{sql:'SELECT * FROM customers'}}}),false);
 assert.equal(validatePageRequest('sidepanel.html',{...request,data:{view:'ai.sql',payload:{}}}),false);
 assert.equal(validatePageRequest('sidepanel.html',{...request,data:{...request.data,payload:{input:'字'.repeat(12000)}}}),false);
 assert.equal(decodeReply({protocol:1,state:'ready',data:{jobId:'job',requests:0,cached:true}},'tools',request.data,1).state,'ready');
 assert.equal(decodeReply({protocol:1,state:'ready',data:{items:Array(21).fill({})}},'tools',{view:'phrases.list'},1).state,'invalid_response');
 assert.equal(decodeReply({protocol:1,state:'connected',quickTools:1,scopes:['ai.quick.read','sql','phrases.write']},'status',null,1).quickTools,1);
 assert.deepEqual(decodeReply({protocol:1,state:'connected',scopes:['ai.quick.read','sql','phrases.write']},'status',null,1).scopes,['ai.quick.read','phrases.write']);
 assert.equal(decodeReply({protocol:1,state:'busy'},'files',{view:'transfer_read'},1).state,'busy');
});
