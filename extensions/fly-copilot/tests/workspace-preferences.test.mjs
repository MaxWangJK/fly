import {test} from 'node:test';
import assert from 'node:assert/strict';
import {validatePageRequest,decodeReply} from '../bridge-protocol.js';
import {widgetIds,validWorkspacePreferences} from '../workspace-preferences-protocol.js';
const value=()=>({widgets:widgetIds.map(id=>({id,size:'normal',visible:true})),websites:[{id:'mail',title:'Mail',url:'https://example.invalid/mail'}]});
test('workspace preference routes are trusted Workspace only and validate bounded data',()=>{
 const request={op:'workspace',data:{view:'workspace_preferences_save',expectedVersion:0,value:value()}};
 assert.deepEqual(validatePageRequest('workspace.html',request),request.data);
 for(const page of ['sidepanel.html','popup.html','https://web.whatsapp.com/'])assert.equal(validatePageRequest(page,request),false);
 assert.deepEqual(decodeReply({protocol:1,state:'ready',data:{version:1,value:value()}},'workspace',request.data,1).state,'ready');
 assert.equal(validWorkspacePreferences({...value(),apiKey:'forbidden'}),false);
 for(const url of ['javascript:alert(1)','file:///private','https://user:pass@example.invalid/']){const v=value();v.websites[0].url=url;assert.equal(validWorkspacePreferences(v),false);}
 const duplicate=value();duplicate.widgets[1].id=duplicate.widgets[0].id;assert.equal(validWorkspacePreferences(duplicate),false);
 const tooMany=value();tooMany.websites=Array.from({length:25},(_,i)=>({id:`site${i}`,title:'Site',url:'https://example.invalid/'}));assert.equal(validWorkspacePreferences(tooMany),false);
 const encoded=value();encoded.websites[0].url='https://example.invalid/'+ '图'.repeat(200);assert.equal(validWorkspacePreferences(encoded),false);
 const oversized=value();oversized.websites=Array.from({length:24},(_,i)=>({id:`site${i}${'x'.repeat(50)}`,title:'图'.repeat(80),url:`https://example.invalid/${'a'.repeat(970)}`}));assert.equal(validWorkspacePreferences(oversized),false);
});
