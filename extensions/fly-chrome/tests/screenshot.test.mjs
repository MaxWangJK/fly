import assert from 'node:assert/strict';
import {test} from 'node:test';
import {cropRectangle,ScreenshotEditor} from '../screenshot-editor.js';
import {validatePageRequest,decodeReply} from '../bridge-protocol.js';
test('screenshot crop is bounded and screenshot route never grants AI or paths',()=>{
 assert.deepEqual(cropRectangle(100,80,['10','20','50','40']),[10,20,50,40]);
 for(const values of [[-1,0,1,1],[0,0,101,80],[0,0,0,1],[1.1,0,2,2],[0,0,8193,1]])assert.throws(()=>cropRectangle(100,80,values));
 const data={view:'screenshots.begin',payload:{name:'sample.png',confirmed:true}};
 assert.deepEqual(validatePageRequest('sidepanel.html',{op:'tools',data}),data);
 assert.equal(validatePageRequest('popup.html',{op:'tools',data}),false);
 assert.equal(validatePageRequest('sidepanel.html',{op:'tools',data:{...data,payload:{...data.payload,path:'C:/private'}}}),false);
 assert.equal(decodeReply({protocol:1,state:'ready',data:{id:'file',saved:true}},'tools',{view:'screenshots.save'},1).state,'ready');
});
test('screenshot RPC accepts actual ready envelope and fails closed for other states',async()=>{
 const previous=globalThis.chrome;globalThis.chrome={runtime:{sendMessage:async()=>({state:'ready',data:{saved:true}})}};
 try{const editor=new ScreenshotEditor({});assert.deepEqual(await editor.rpc('save',{}),{saved:true});globalThis.chrome.runtime.sendMessage=async()=>({state:'scope_required'});await assert.rejects(editor.rpc('save',{}),/scope_required/);}finally{globalThis.chrome=previous;}
});

test('static UI localization does not rewrite business strings',async()=>{
 const {ui}=await import('../ui-language.js');
 assert.equal(ui('USD 15.00 / product A'),'USD 15.00 / product A');
 assert.equal(ui('whatsapp'),'whatsapp');assert.equal(ui('14 / 20'),'14 / 20');
 assert.ok(['Preview','预览'].includes(ui('Preview / 预览')));
});
