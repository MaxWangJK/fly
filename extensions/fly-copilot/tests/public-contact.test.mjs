import {test} from 'node:test';
import assert from 'node:assert/strict';
import {inspectPublicContact} from '../public-contact.js';

// Public DOM contract fixture only; not an assertion about a live account.
function fixture(stale=false){
 const heading={getAttribute:()=> 'Synthetic buyer',textContent:'Synthetic buyer'};
 const phone={textContent:'+61 412 345 678',isConnected:true};let opened=false;
 const button={click(){opened=true;if(stale)root.isConnected=false;}};
 const header={contains:n=>n===button,querySelector:s=>s.includes('conversation-info-header-button')?button:heading};
 const peer={getAttribute:()=> 'false_987654321012@lid_message'};
 const root={isConnected:true,querySelector:s=>s==='header'?header:peer};
 globalThis.location={origin:'https://web.whatsapp.com'};
 globalThis.document={querySelector:s=>s==='#main'?root:s.includes('contact-info-secondary-title')?(opened?phone:null):s.includes('contact-info-subtitle')?(opened?{textContent:'Synthetic buyer'}:null):null};
 delete globalThis.__flyPublicContactProof;
 return {root,header,button};
}
test('explicit public contact action opens drawer and keeps proof tied to same root/header/peer',async()=>{
 const f=fixture(),result=await inspectPublicContact();assert.equal(result.state,'contact_ready');assert.equal(result.contact.value,'+61412345678');assert.equal(globalThis.__flyPublicContactProof.root,f.root);assert.equal(globalThis.__flyPublicContactProof.peer,'987654321012@lid');
});
test('conversation switched during opening drawer cannot return the other contact',async()=>{
 fixture(true);assert.equal((await inspectPublicContact()).state,'stale_chat');assert.equal(globalThis.__flyPublicContactProof,undefined);
});
