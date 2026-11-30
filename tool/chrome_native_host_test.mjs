import {spawn} from 'node:child_process';
import {mkdir,writeFile,readFile} from 'node:fs/promises';
import path from 'node:path';
import assert from 'node:assert/strict';
const host=path.resolve('build/chrome-6c/host-final/bundle/bin/fly_chrome_host.exe');
const base=path.resolve('build/chrome-6c/host-diagnostics',crypto.randomUUID());await mkdir(base,{recursive:true});
const extension='aedkbfkpaakddjnknbdaehlnlcbfkeia';
function frame(value){const text=Buffer.from(JSON.stringify(value)),header=Buffer.alloc(4);header.writeUInt32LE(text.length);return Buffer.concat([header,text]);}
async function run(bytes,appData,args=[`chrome-extension://${extension}/`]) {
 const child=spawn(host,args,{windowsHide:true,env:{...process.env,APPDATA:appData}});const out=[],err=[];
 child.stdout.on('data',b=>out.push(b));child.stderr.on('data',b=>err.push(b));child.stdin.on('error',()=>{});child.stdin.end(bytes);
 const timeout=setTimeout(()=>child.kill(),10000);const code=await new Promise(r=>child.on('exit',r));clearTimeout(timeout);
 const buffer=Buffer.concat(out);let offset=0;const frames=[];
 while(offset<buffer.length){assert.ok(offset+4<=buffer.length);const length=buffer.readUInt32LE(offset);offset+=4;assert.ok(length<=65536&&offset+length<=buffer.length);frames.push(JSON.parse(buffer.subarray(offset,offset+length)));offset+=length;}
 assert.equal(Buffer.concat(err).length,0);return {code,frames};
}
const request=op=>({id:crypto.randomUUID().replaceAll('-',''),profile:'1'.repeat(32),protocol:1,op});
const reports=[];
const missing=path.join(base,'missing');await mkdir(missing,{recursive:true});
let r=await run(Buffer.concat([frame(request('ping')),frame(request('status'))]),missing);assert.equal(r.code,0);assert.equal(r.frames[0].state,'host_ready');assert.equal(r.frames[0].chatHistory,true);assert.equal(r.frames[0].fileBridge,1);assert.equal(r.frames[0].quickTools,1);assert.equal(r.frames[1].state,'desktop_setup_required');reports.push('multiple frame correlation and Protocol1 feature negotiation');
const configured=path.join(base,'configured'),root=path.join(base,'isolated-root');await mkdir(path.join(configured,'FlyBrowserBridge'),{recursive:true});await mkdir(root,{recursive:true});await writeFile(path.join(configured,'FlyBrowserBridge/workspace-v1.txt'),root);
r=await run(frame(request('status')),configured);assert.equal(r.frames[0].state,'service_stopped');reports.push('stopped Service');
await writeFile(path.join(root,'.fly-service.json'),JSON.stringify({protocol:99}));
r=await run(frame(request('status')),configured);assert.equal(r.frames[0].state,'version_mismatch');reports.push('mismatched discovery');
await writeFile(path.join(root,'.fly-service.json'),JSON.stringify({protocol:1,browserInstance:'2'.repeat(32),endpoint:'http://127.0.0.1:1'}));
r=await run(frame(request('status')),configured);assert.equal(r.frames[0].state,'discovery_credential_missing');reports.push('missing scoped OS credential');
await writeFile(path.join(root,'.fly-service.json'),JSON.stringify({protocol:1,schema:25,browserInstance:'2'.repeat(32),endpoint:'http://127.0.0.1:1'}));
r=await run(frame({...request('chat'),data:{}}),configured);assert.equal(r.frames[0].state,'version_mismatch');reports.push('new chat rejects old Service schema while Protocol1 remains compatible');
await writeFile(path.join(root,'.fly-service.json'),JSON.stringify({protocol:1,schema:26,browserInstance:'2'.repeat(32),endpoint:'http://127.0.0.1:1'}));
for(const op of ['files','tools']){r=await run(frame({...request(op),data:{view:'list',payload:{}}}),configured);assert.equal(r.frames[0].state,'version_mismatch');reports.push(op+' rejects missing 6C capability without attempting a legacy request');}
r=await run(frame(request('ping')),missing,['chrome-extension://'+'a'.repeat(32)+'/']);assert.equal(r.code,64);assert.equal(r.frames.length,0);reports.push('wrong extension denied');
const header=Buffer.alloc(4);header.writeUInt32LE(65537);r=await run(header,missing);assert.equal(r.code,65);reports.push('oversized frame rejected');
r=await run(frame(request('ping')).subarray(0,12),missing);assert.equal(r.code,65);reports.push('truncated frame rejected');
await writeFile('docs/verification/chrome6c_host_diagnostics.json',JSON.stringify({date:'2026-11-30',host,protocol:1,checks:reports,registrationChanged:false},null,2));console.log(JSON.stringify(reports));
