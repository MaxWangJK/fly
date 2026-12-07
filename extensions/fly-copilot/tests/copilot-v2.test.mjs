import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {captureStats} from '../copilot-task-ui.js';
import {validatePageRequest,decodeReply} from '../bridge-protocol.js';

test('capture statistics distinguish both senders and unknown direction/time',()=>{
 const stats=captureStats([
  {direction:'incoming',timestamp:'2026-12-01T10:00:00+08:00'},
  {direction:'outgoing',timestamp:'2026-12-01T09:00:00+08:00'},
  {direction:'unknown',timestamp:null},
  {direction:'incoming',timestamp:'2026-12-01T12:00:00'},
 ]);
 assert.deepEqual(stats,{total:4,incoming:2,outgoing:1,unknownDirection:1,unknownTime:2,earliest:'2026-12-01T09:00:00+08:00',latest:'2026-12-01T10:00:00+08:00'});
 assert.equal(captureStats([]).earliest,null);
});
test('background RPC retains trusted page, identity and response bounds',()=>{
 const data={view:'background_save',account:'1'.repeat(32),conversation:'2'.repeat(32),bindingVersion:1,payload:{text:'User context'}};
 assert.ok(validatePageRequest('sidepanel.html',{op:'chat',data}));
 assert.equal(validatePageRequest('workspace.html',{op:'chat',data}),false);
 assert.equal(validatePageRequest('sidepanel.html',{op:'chat',data:{...data,account:'display-name'}}),false);
 assert.equal(decodeReply({protocol:1,state:'ready',data:{version:1,text:'saved'}},'chat',data,1).state,'ready');
 assert.equal(decodeReply({protocol:1,state:'ready',data:{version:-1,text:'saved'}},'chat',data,1).state,'invalid_response');
});
test('V2 UI keeps fixed extension identity and three task buttons, incremental in More',async()=>{
 const base=new URL('../',import.meta.url);
 const manifest=JSON.parse(await readFile(new URL('manifest.json',base),'utf8'));
 const html=await readFile(new URL('sidepanel.html',base),'utf8');
 assert.equal(manifest.version,'0.6.0');assert.ok(manifest.key);
 assert.equal((html.match(/data-task=/g)??[]).length,3);
 assert.match(html,/id="incremental-mode"/);assert.match(html,/class="retention" hidden/);
 assert.equal(manifest.host_permissions,undefined);
});
