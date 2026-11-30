import assert from 'node:assert/strict';import {test} from 'node:test';import {capturePublicSelection} from '../page-capture.js';
test('capture reads only explicit non-form selection/title and removes URL secrets',()=>{
 globalThis.location={protocol:'https:',href:'https://public.invalid/company?token=secret#private'};globalThis.document={title:'Public company'};
 const node={nodeType:1,closest:()=>null};globalThis.getSelection=()=>({rangeCount:1,anchorNode:node,focusNode:node,toString:()=>'<untrusted> Public selected text'});
 assert.deepEqual(capturePublicSelection(),{state:'capture_ready',pageTitle:'Public company',pageUrl:'https://public.invalid/company',selection:'<untrusted> Public selected text'});
 node.closest=()=>({});assert.equal(capturePublicSelection().selection,'');
 location.protocol='file:';assert.deepEqual(capturePublicSelection(),{state:'unsupported_page'});
 delete globalThis.location;delete globalThis.document;delete globalThis.getSelection;
});
