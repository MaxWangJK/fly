import {test} from 'node:test';
import assert from 'node:assert/strict';
import {detectPlatform,platforms} from '../platform-registry.js';
test('platform registry is exact HTTPS and Business Inbox is path scoped',()=>{
 for(const [url,id]of [['https://web.whatsapp.com/','whatsapp'],['https://www.messenger.com/t/1','messenger'],['https://www.facebook.com/messages/t/1','facebook'],['https://business.facebook.com/latest/inbox/?x=1','facebook_business']])assert.equal(detectPlatform(url),id);
 for(const url of ['http://web.whatsapp.com/','https://web.whatsapp.com.evil.invalid/','https://user:pass@web.whatsapp.com/','https://business.facebook.com/latest/home/','https://www.facebook.com/','https://www.facebook.com/messages-lookalike/','chrome-extension://abc/workspace.html'])assert.equal(detectPlatform(url),null);
 assert.equal(Object.values(platforms).some(p=>p.origin.includes('<all_urls>')),false);
});
test('site access is independent of Service, bounded injection rechecks active document and revocation',async()=>{
 let listener;const removed=[];let active={id:10,windowId:3,active:true,url:'https://web.whatsapp.com/'};let allowed=false,calls=0,fail=false,switched=false;
 const event=()=>({addListener(fn){removed.push(fn);}});
 globalThis.chrome={runtime:{id:'fixture',getURL:p=>'chrome-extension://fixture/'+p,onMessage:{addListener:fn=>listener=fn},onInstalled:event(),onStartup:event()},sidePanel:{setOptions:async()=>{}},
 contextMenus:{onClicked:event()},storage:{onChanged:event(),local:{get:async()=>({profile:'1'.repeat(32)})},session:{get:async()=>({}),set:async()=>{}}},
 permissions:{contains:async()=>allowed,onRemoved:event(),onAdded:event()},
 tabs:{query:async q=>{assert.ok(q.windowId===3||Object.keys(q).length===0);return [active];},sendMessage:async()=>{if(!calls||brokenHandshake)throw Error('Receiving end does not exist');return {adapterVersion:'6e.1',platform:'whatsapp',documentGeneration:'generation1'};},onUpdated:event(),onActivated:event(),onRemoved:event()},
 scripting:{executeScript:async()=>{calls++;if(fail)throw Error('Cannot access contents of the page');const snapshot={frameId:0,documentId:'doc',result:{state:'chat_ready',platform:'whatsapp',label:'Fixture',token:'a'.repeat(36),text:'',adapterVersion:'6e.1',documentGeneration:'generation1'}};if(switched)active={...active,id:11};return [snapshot];}}};
 let brokenHandshake=false;
 await import('../background.js?site-fixture');
 const sender={id:'fixture',origin:'chrome-extension://fixture',url:'chrome-extension://fixture/sidepanel.html'};
 const inspect=()=>new Promise(resolve=>listener({op:'inspectChat',data:{windowId:3,selection:false}},sender,resolve));
 assert.equal((await inspect()).state,'site_permission_required');assert.equal(calls,0);
 allowed=true;assert.equal((await inspect()).state,'chat_ready');assert.equal(calls,1);
 fail=true;assert.equal((await inspect()).state,'site_permission_restricted');fail=false;
 switched=true;assert.equal((await inspect()).state,'stale_chat');switched=false;
 brokenHandshake=true;assert.equal((await inspect()).state,'adapter_unavailable');brokenHandshake=false;
 allowed=false;assert.equal((await inspect()).state,'site_permission_required');
 assert.equal(listener({op:'inspectChat',data:{windowId:3,selection:false}},{...sender,origin:'https://web.whatsapp.com'},()=>assert.fail()),false);
 active={...active,url:'https://example.invalid/'};assert.equal((await inspect()).state,'unsupported_page');
});
