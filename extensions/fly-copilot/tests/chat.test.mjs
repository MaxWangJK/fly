import assert from 'node:assert/strict';
import {test} from 'node:test';
import {parseChatImport,messageBatches,CaptureSession} from '../chat-capture.js';
import {validatePageRequest,decodeReply} from '../bridge-protocol.js';

test('repeat OKs preserve occurrences and repeated same export yields stable IDs',async()=>{
  const text='[30/11/2026, 10:00] Customer: OK\n[30/11/2026, 10:00] Customer: OK';
  const a=await parseChatImport(text,{sourceType:'import'}),b=await parseChatImport(text,{sourceType:'import'});
  assert.equal(a.length,2);assert.notEqual(a[0].sourceId,a[1].sourceId);assert.deepEqual(a,b);
  assert.equal(a[0].direction,'unknown');assert.equal(a[0].timestamp,null);
});
test('UTF8 batch limits and terminal capture transitions',()=>{
  const messages=Array.from({length:100},(_,i)=>({rawText:'中文'.repeat(100),observedOrder:i}));
  const batches=messageBatches(messages);assert.ok(batches.length>1);
  assert.equal(batches.flat().length,100);assert.ok(batches.every(b=>new TextEncoder().encode(JSON.stringify(b)).length<=23000));
  const c=new CaptureSession({tabId:1,documentId:'A',customer:'A'});
  assert.equal(c.matches({tabId:1,documentId:'B',customer:'A'}),false);
  assert.throws(()=>c.transition('saving_batch'));
  c.transition('identifying');c.transition('previewing');c.transition('capturing');c.stop('interrupted');
  assert.throws(()=>c.transition('capturing'));
});
test('chat operations stay in trusted side panel; response shape and protocol checked',()=>{
  const data={view:'history_save',account:'1'.repeat(32),conversation:'2'.repeat(32),bindingVersion:1,payload:{}};
  assert.equal(validatePageRequest('workspace.html',{op:'chat',data}),false);
  assert.equal(validatePageRequest('sidepanel.html',{op:'chat',data:{...data,sql:'DROP'}}),false);
  assert.deepEqual(validatePageRequest('sidepanel.html',{op:'chat',data}),data);
  assert.equal(decodeReply({protocol:1,state:'ready',data:{saved:'100'}},'chat',{view:'history_status'},1).state,'invalid_response');
  assert.deepEqual(decodeReply({protocol:1,state:'chat_error',error:'CHAT_SOURCE_CHANGED'},'chat',{},1),{state:'chat_error',error:'CHAT_SOURCE_CHANGED'});
});
