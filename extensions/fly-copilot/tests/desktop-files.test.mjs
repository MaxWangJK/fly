import {test} from 'node:test';import assert from 'node:assert/strict';
import {validatePageRequest,decodeReply} from '../bridge-protocol.js';
import {BrowserBehavior} from '../browser-behavior.js';
test('desktop file entry admits only a fixed action from trusted extension pages',()=>{
 for(const page of ['sidepanel.html','workspace.html'])assert.deepEqual(validatePageRequest(page,{op:'workspace',data:{view:'desktop_files_open'}}),{view:'desktop_files_open'});
 for(const page of ['popup.html','content-script','https://web.whatsapp.com'])assert.equal(validatePageRequest(page,{op:'workspace',data:{view:'desktop_files_open'}}),false);
 for(const extra of [{path:'C:/anything'},{command:'shell'},{fileId:'secret'}])assert.equal(validatePageRequest('workspace.html',{op:'workspace',data:{view:'desktop_files_open',...extra}}),false);
 assert.equal(decodeReply({protocol:1,state:'ready',data:{opened:true}},'workspace',{view:'desktop_files_open'},1).state,'ready');
 assert.equal(decodeReply({protocol:1,state:'ready',data:{opened:true,path:'C:/secret'}},'workspace',{view:'desktop_files_open'},1).state,'invalid_response');
});
test('WhatsApp file button requires website grant and disappears when grant is revoked',async()=>{
 let granted=true;const injected=[],removed=[];const api={storage:{local:{get:async()=>({})}},permissions:{contains:async()=>granted},sidePanel:{setOptions:async()=>{}},scripting:{executeScript:async value=>injected.push(value)},tabs:{sendMessage:async(...args)=>removed.push(args)}};
 const behavior=new BrowserBehavior(api),tab={id:7,url:'https://web.whatsapp.com/'};await behavior.apply(tab);assert.equal(injected.at(-1).func.name,'mountWhatsAppFilesButton');assert.deepEqual(injected.at(-1).args,[true]);
 granted=false;await behavior.apply(tab);assert.equal(injected.length,2);assert.equal(removed[0][1].op,'flyDisposeDesktopFiles');
});
