import {test} from 'node:test';
import assert from 'node:assert/strict';


test('Worker negotiates actual Host Workspace capability before new RPC, reconnect resets caches',async()=>{
 let listener,receive,disconnected;const posted=[],event={addListener(){}};let workspace=false;

 const port={onMessage:{addListener(fn){receive=fn;}},onDisconnect:{addListener(fn){disconnected=fn;}},disconnect(){},postMessage(request){
  posted.push(request);
  const data={version:0,value:{widgets:['overview','followups','today','orders','files','shortcuts'].map(id=>({id,size:'normal',visible:true})),websites:[]}};
  queueMicrotask(()=>receive({id:request.id,protocol:1,...(request.op==='ping'?{state:'host_ready',fileBridge:1,...workspace?{workspaceBridge:1}:{}}:{state:'ready',data})}));
 }};
 const origin='chrome-extension://fixture';globalThis.chrome={runtime:{id:'fixture',getURL:p=>`${origin}/${p}`,onMessage:{addListener:fn=>listener=fn},onStartup:event,onInstalled:event,connectNative:()=>port},storage:{local:{get:async()=>({profile:'1'.repeat(32)})},onChanged:event,session:{get:async()=>({}),set:async()=>{}}},sidePanel:{setOptions:async()=>{}},contextMenus:{onClicked:event},tabs:{onUpdated:event,onActivated:event,onRemoved:event},permissions:{onAdded:event,onRemoved:event}};
 await import('../background.js?capability-fixture');
 const sender={id:'fixture',origin,url:`${origin}/workspace.html`};const call=message=>new Promise(resolve=>listener(message,sender,resolve));
 const preferences={op:'workspace',data:{view:'workspace_preferences'}};
 assert.equal((await call(preferences)).state,'host_update_required');assert.equal(posted.some(r=>r.op==='workspace'),false);
 workspace=true;assert.equal((await call(preferences)).state,'ready');
 disconnected();assert.equal((await call(preferences)).state,'ready');
 assert.equal(posted.filter(r=>r.op==='workspace').length,2);
});
