import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash,webcrypto} from 'node:crypto';
import {StreamSha256,FileReceiver,smallFileLimit} from '../file-transfer.js';
import {validFileRequest,validFileReply} from '../file-protocol.js';
globalThis.crypto??=webcrypto;
test('file operations stay in trusted extension pages, with fixed payloads and bounded replies',()=>{
 const request={view:'metadata',payload:{fileId:'a'}};
 assert.equal(validFileRequest('sidepanel.html',request),request);
 assert.equal(validFileRequest('workspace.html',request),request);
 for(const page of ['popup.html','https://example.com','content-script'])assert.equal(validFileRequest(page,request),false);
 assert.equal(validFileRequest('sidepanel.html',{view:'metadata',payload:{fileId:'a',path:'C:/secret'}}),false);
 assert.equal(validFileRequest('sidepanel.html',{view:'executeSql',payload:{}}),false);
 assert.equal(validFileReply('transfer_read',{transferId:'a',offset:0,chunkIndex:0,data:'a'.repeat(22000),checksum:'0'.repeat(64),endOfFile:false}),false);
});
test('stream SHA256 matches platform hash across empty, padding and arbitrary chunks',()=>{
 for(const length of [0,1,55,56,63,64,65,127,128,1024*1024+3]) {
  const bytes=Uint8Array.from({length},(_,i)=>i%251),hash=new StreamSha256();
  for(let i=0;i<length;i+=137)hash.update(bytes.subarray(i,i+137));
  assert.equal(hash.digest(),createHash('sha256').update(bytes).digest('hex'));
  assert.throws(()=>hash.update(new Uint8Array()),/HASH_FINISHED/);
 }
});
test('receiver checks real bytes, bounded chunks and full checksum before accepting',async()=>{
 const bytes=Uint8Array.from({length:100003},(_,i)=>i%251);const digest=createHash('sha256').update(bytes).digest('hex');
 const operations=[];let received;
 const rpc=async(view,body)=>{operations.push(view);if(view==='transfer_create')return {transferId:'a'.repeat(32),state:'authorized',totalBytes:bytes.length,chunkSize:16384,checksum:digest};
  if(view==='transfer_read'){const part=bytes.subarray(body.offset,body.offset+16384);return {offset:body.offset,chunkIndex:body.offset/16384,data:Buffer.from(part).toString('base64'),checksum:createHash('sha256').update(part).digest('hex'),endOfFile:body.offset+part.length===bytes.length};}
  if(view==='transfer_complete'){assert.equal(body.checksum,digest);assert.equal(body.purpose,'download');return {state:'completed'};}return {};};
 const result=await new FileReceiver(rpc).receive({id:'file',version:'v',size:bytes.length,mime:'application/pdf'},{accept:async blob=>{received=new Uint8Array(await blob.arrayBuffer());}});
 assert.deepEqual(received,bytes);assert.equal(result.sendState,'unknown');assert.equal(operations.filter(v=>v==='transfer_read').length,7);
});
test('corrupt chunks, context switch and large file without streaming destination fail closed',async()=>{
 let completed=false,cancelled=false;
 const rpc=async(view)=>{if(view==='transfer_create')return {transferId:'a'.repeat(32),state:'authorized',totalBytes:1,chunkSize:16384,checksum:'0'.repeat(64)};if(view==='transfer_read')return {offset:0,chunkIndex:0,data:'QQ==',checksum:'0'.repeat(64),endOfFile:true};if(view==='transfer_complete')completed=true;if(view==='transfer_cancel')cancelled=true;return {};};
 await assert.rejects(new FileReceiver(rpc).receive({id:'f',version:'v',size:1},{accept:()=>{throw Error('must not accept');}}),/INTEGRITY/);
 assert.equal(completed,false);assert.equal(cancelled,true);
 await assert.rejects(new FileReceiver(rpc).receive({size:smallFileLimit+1}),/STREAMING/);
 await assert.rejects(new FileReceiver(rpc).receive({size:1},{valid:()=>false}),/CONTEXT/);
});
