import {test} from 'node:test';
import assert from 'node:assert/strict';
import {inspectPlatform} from '../platform-runtime.js';

// Bounded DOM/API fixture, not proof of a third-party site's live selectors.
function node(text='',attrs={}){return {textContent:text,isConnected:true,queries:new Map(),getClientRects:()=>[{}],getAttribute:k=>attrs[k]??null,querySelector(s){return this.queries.get(s)?.[0]??null;},querySelectorAll(s){return this.queries.get(s)??[];},contains(n){return this===n||n?.parent===this;},closest(){return null;}};}
function setup(host='web.whatsapp.com'){
 const root=node(),header=node(),heading=node('Synthetic customer',{title:'Synthetic customer'}),region=node(),editor=node();
 root.queries.set('[data-id]',[node('',{'data-id':'false_100@c.us_seed'})]);region.queries.set('[data-message-id],[role="row"]',[node('',{'data-message-id':'meta-seed'})]);
 root.queries.set('header',[header]);header.queries.set('span[title], [role="heading"]',[heading]);
 root.queries.set('[contenteditable="true"][role="textbox"]',[editor]);root.queries.set('[role="log"],[data-pagelet="MWMessageList"],[role="grid"]',[region]);
 globalThis.location={protocol:'https:',hostname:host,pathname:'/'};globalThis.getComputedStyle=()=>({visibility:'visible'});
 globalThis.document={readyState:'complete',activeElement:null,querySelectorAll:s=>s==='#main'?[root]:[],querySelector:()=>null};
 const listeners=new Set();globalThis.chrome={runtime:{id:'fixture',onMessage:{addListener:f=>listeners.add(f),removeListener:f=>listeners.delete(f),hasListener:f=>listeners.has(f)}}};globalThis.window={getSelection:()=>null};
 delete globalThis.__flyPlatformRuntime;
 return {root,header,heading,region,editor};
}
test('WhatsApp heading reuse, selected scope and explicit rendered read do not guess historical coverage',()=>{
 const f=setup(),first=inspectPlatform(false);assert.equal(first.state,'chat_ready');assert.equal(first.text,'');assert.equal(first.messages,undefined);
 f.heading.textContent='Next customer';f.heading.getAttribute=()=>null;assert.notEqual(inspectPlatform(false).token,first.token);
 const outside=node();window.getSelection=()=>({rangeCount:1,anchorNode:outside,focusNode:outside,toString:()=> 'private unrelated text'});assert.equal(inspectPlatform(true).text,'');
 const inside={parent:f.root,parentElement:null};window.getSelection=()=>({rangeCount:1,anchorNode:inside,focusNode:inside,toString:()=> 'User selected older message'});assert.equal(inspectPlatform(true).text,'User selected older message');
 const message=node('',{'data-id':'visible-message'}),body=node('Original visible text');message.queries.set('.copyable-text .selectable-text',[body]);f.root.queries.set('[data-id]',[message]);
 const rendered=inspectPlatform('rendered');assert.equal(rendered.messages.length,1);assert.equal(rendered.visibleHistoryOnly,true);assert.equal(rendered.continuity,'unknown');assert.equal(rendered.messages[0].timestamp,null);
 assert.equal(rendered.capabilities.draftInsertion,false);assert.equal(rendered.capabilities.attachmentInsertion,false);
});
test('Meta multiple chat dialogs require explicit focus; no arbitrary first chat or feed scan',()=>{
 const f=setup('www.facebook.com'),second=node();
 f.root.querySelector=s=>s==='[contenteditable="true"][role="textbox"]'?f.editor:s==='header,[role="banner"],h1,h2,[role="heading"]'?f.header:s==='[role="log"],[data-pagelet="MWMessageList"],[role="grid"]'?f.region:null;
 f.header.querySelector=()=>f.heading;second.querySelector=()=>f.editor;
 document.querySelectorAll=s=>s==='[role="dialog"]'?[f.root,second]:[];
 assert.equal(inspectPlatform(false).state,'ambiguous_conversation');
 document.activeElement={parent:f.root};assert.equal(inspectPlatform(false).state,'chat_ready');
 document.querySelectorAll=()=>[];assert.equal(inspectPlatform(false).state,'platform_structure_changed');
 location.hostname='business.facebook.com';location.pathname='/latest/home';assert.equal(inspectPlatform(false).state,'unsupported_page');
});

test('same-name chats and unidentifiable empty regions cannot silently reuse a binding token',()=>{
 const f=setup(),one=inspectPlatform(false);assert.equal(one.state,'chat_ready');
 f.root.queries.set('[data-id]',[node('',{'data-id':'false_200@c.us_next'})]);
 const two=inspectPlatform(false);assert.equal(two.label,one.label);assert.notEqual(two.token,one.token);
 // A new message in the same independently anchored conversation is stable.
 f.root.queries.set('[data-id]',[node('',{'data-id':'true_200@c.us_another-message'})]);assert.equal(inspectPlatform(false).token,two.token);
 f.root.queries.set('[data-id]',[]);assert.equal(inspectPlatform(false).state,'chat_unverified');
});

test('invalidated old extension context is replaced while a healthy page handshake survives worker checks',()=>{
 setup();const first=inspectPlatform(false);assert.equal(inspectPlatform(false).documentGeneration,first.documentGeneration);
 const old=globalThis.__flyPlatformRuntime;old.dispose=()=>{throw Error('Extension context invalidated');};chrome.runtime.onMessage.hasListener=()=>false;
 const fresh=inspectPlatform(false);assert.equal(fresh.state,'chat_ready');assert.notEqual(fresh.documentGeneration,first.documentGeneration);
});

test('visible heading without identity anchor is display-only and cannot supply a binding token',()=>{
 const f=setup();f.root.queries.set('[data-id]',[]);
 const result=inspectPlatform(false);assert.equal(result.state,'chat_unverified');assert.equal(result.label,'Synthetic customer');assert.equal(result.token,undefined);assert.equal(result.identityConfirmed,false);
 assert.equal(result.structure.rejection,'identity_anchor_missing');assert.equal(JSON.stringify(result.structure).includes('Synthetic customer'),false);
});
test('semantic conversation panel and header title fallback stay bounded to its own editor',()=>{
 const f=setup();document.querySelectorAll=s=>s==='[data-testid="conversation-panel-wrapper"],main,[role="main"]'?[f.root]:[];
 f.root.queries.set('footer [contenteditable="true"], [contenteditable="true"][role="textbox"]',[f.editor]);
 f.header.queries.delete('span[title], [role="heading"]');f.header.queries.set('[data-testid="conversation-info-header-chat-title"],h1,h2,[dir="auto"]',[f.heading]);
 assert.equal(inspectPlatform(false).state,'chat_ready');
 f.root.queries.delete('footer [contenteditable="true"], [contenteditable="true"][role="textbox"]');assert.equal(inspectPlatform(false).state,'no_active_conversation');
});

// Route is a thread anchor, never a verified person ID.
test('Facebook independent thread routes remain stable across rendered history changes',()=>{
 const f=setup('www.facebook.com');location.pathname='/messages/e2ee/t/thread-one';
 f.root.querySelector=s=>s==='[contenteditable="true"][role="textbox"]'?f.editor:s==='header,[role="banner"],h1,h2,[role="heading"]'?f.header:s==='[role="log"],[data-pagelet="MWMessageList"],[role="grid"]'?f.region:null;
 f.header.querySelector=()=>f.heading;document.querySelectorAll=s=>s==='[role="dialog"]'?[f.root]:[];
 const first=inspectPlatform(false);assert.equal(first.state,'chat_ready');
 f.region.queries.set('[data-message-id],[role="row"]',[node('',{'data-message-id':'older-page'})]);
 assert.equal(inspectPlatform(false).token,first.token);
 location.pathname='/messages/e2ee/t/thread-two';assert.notEqual(inspectPlatform(false).token,first.token);
});


test('public phone is exact only; LID and same-name titles do not guess phone or self account',()=>{
 const f=setup();f.root.queries.set('[data-id]',[node('',{'data-id':'false_61412345678@c.us_seed'})]);
 const found=inspectPlatform(false);assert.deepEqual(found.publicContact,{kind:'phone',value:'+61412345678',name:'Synthetic customer'});assert.equal(found.selfIdentity.verified,false);
 f.root.queries.set('[data-id]',[node('',{'data-id':'false_987654321012@lid_seed'})]);assert.equal(inspectPlatform(false).publicContact,undefined);
});
