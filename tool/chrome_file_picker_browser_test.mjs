// Explicit synthetic transport UI fixture. It does NOT claim real platform,
// native transport, download-to-disk or live model acceptance.
import {createRequire} from 'node:module';
import {createServer} from 'node:http';
import {readFile,mkdir,writeFile} from 'node:fs/promises';
import path from 'node:path';
import assert from 'node:assert/strict';
const {chromium}=createRequire(import.meta.url)(process.env.PLAYWRIGHT_MODULE??'playwright');
const root=path.resolve('extensions/fly-chrome'),output=path.resolve('docs/chrome/screenshots-6c');await mkdir(output,{recursive:true});
const fixture=`<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><link rel="stylesheet" href="bridge.css"><link rel="stylesheet" href="file-picker.css"></head><body><p style="font:11px system-ui;color:#9f4835;padding:8px">SYNTHETIC FILE UI FIXTURE · no live account / no AI / no native transfer</p><main id="files"></main><script type="module">
import {FilePicker} from './file-picker.js';import {StreamSha256} from './file-transfer.js';
const bytes=Uint8Array.from({length:40960},(_,i)=>i%251),checksum=new StreamSha256().update(bytes).digest();
const records=[['image-a','Modern timber door – customer approved sample.jpg','image/jpeg','customer-a','Harbor Materials'],['image-b','Installation details.png','image/png',null,null],['catalog','PVC catalog 2026.pdf','application/pdf',null,null],['video','Installation guide.mp4','video/mp4','customer-b','Other customer']].map(([id,name,mime,customerId,customerName])=>({id,name,mime,customerId,customerName,size:bytes.length,version:'a'.repeat(64),folderId:null,favorite:false}));
let transferred=0,fail=false,delay=30;const sessions=new Map();globalThis.operations=[];
const rpc=async(view,p)=>{operations.push({view,...p});if(fail&&view==='list')throw Error('scope_required');
if(['list','recent','favorites'].includes(view)){let items=records.filter(f=>(!p.customerId||f.customerId===p.customerId)&&(!p.query||f.name.toLowerCase().includes(p.query.toLowerCase()))&&(!p.type||p.type==='all'||(p.type==='document'?!f.mime.startsWith('image/')&&!f.mime.startsWith('video/'):f.mime.startsWith(p.type+'/')))&&(view!=='favorites'||f.favorite));if(p.folderId)items=[];return {items,total:items.length,nextOffset:null};}
if(view==='folders')return {items:p.parentId?[]:[{id:'catalogues',name:'Product catalogues'},{id:'doors',name:'Door collections'}],nextOffset:null};
if(view==='favorite'){records.find(f=>f.id===p.fileId).favorite=p.favorite;return {id:p.fileId,favorite:p.favorite};}
if(view==='thumbnail'){const canvas=document.createElement('canvas');canvas.width=240;canvas.height=180;const c=canvas.getContext('2d');c.fillStyle='#e6e0d3';c.fillRect(0,0,240,180);c.fillStyle='#a58d70';c.fillRect(74,10,92,158);c.fillStyle='#d2b89a';c.fillRect(81,17,78,144);c.fillStyle='#b69874';c.fillRect(89,27,61,51);c.fillRect(89,91,61,59);c.fillStyle='#383e35';c.fillRect(145,84,12,4);return {mime:'image/png',data:canvas.toDataURL('image/png').split(',')[1]};}
if(view==='metadata')return records.find(f=>f.id===p.fileId);
if(view==='transfer_create'){const id=String(sessions.size).padStart(32,'a');sessions.set(id,{id:p.fileId,offset:0});return {transferId:id,state:'authorized',totalBytes:bytes.length,chunkSize:16384,checksum};}
if(view==='transfer_read'){await new Promise(r=>setTimeout(r,delay));const part=bytes.subarray(p.offset,p.offset+16384);return {transferId:p.transferId,offset:p.offset,chunkIndex:p.offset/16384,data:btoa(String.fromCharCode(...part)),checksum:new StreamSha256().update(part).digest(),endOfFile:p.offset+part.length===bytes.length};}
if(view==='transfer_complete'){transferred++;return {state:'completed'};}return {state:'cancelled'};};
const context={account:'1'.repeat(32),conversation:'2'.repeat(32),bindingVersion:1,contextGeneration:1,tabId:1,documentId:'synthetic-document',customer:{id:'customer-a',name:'Harbor Materials'}};
const picker=new FilePicker(document.getElementById('files'),{rpc,context,verifyTarget:async()=>true});
picker.downloadBlob=async blob=>{const b=new Uint8Array(await blob.arrayBuffer());if(new StreamSha256().update(b).digest()!==checksum)throw Error('fixture digest mismatch');};
document.dispatchEvent(new CustomEvent('fly:bridge',{detail:{state:'connected',scopes:['files.preview','files.transfer']}}));
globalThis.fixture={picker,records,get transferred(){return transferred},setFail:value=>{fail=value},setDelay:value=>{delay=value},context};
await picker.load();globalThis.ready=true;
</script></body></html>`;
const server=createServer(async(req,res)=>{try{const name=new URL(req.url,'http://localhost').pathname.slice(1);if(!name||name==='fixture'){res.setHeader('content-type','text/html');res.end(fixture);return;}if(!/^[-a-z0-9.]+$/.test(name))throw Error('path');res.setHeader('content-type',name.endsWith('.js')?'text/javascript':name.endsWith('.css')?'text/css':'text/plain');res.end(await readFile(path.join(root,name)));}catch{res.writeHead(404);res.end();}});
await new Promise(r=>server.listen(0,'127.0.0.1',r));
const browser=await chromium.launch({headless:true,executablePath:'C:/Program Files/Google/Chrome/Application/chrome.exe'});const reports=[];
try{
for(const [width,theme,locale]of [[390,'light','en-US'],[320,'dark','zh-CN'],[1100,'light','en-US']]){
 const context=await browser.newContext({viewport:{width,height:950},colorScheme:theme,locale});const page=await context.newPage(),errors=[];page.on('pageerror',e=>errors.push(e.message));await page.goto('http://127.0.0.1:'+server.address().port+'/fixture');await page.waitForFunction(()=>globalThis.ready===true);
 const shot=async name=>{await page.evaluate(()=>scrollTo(0,0));await page.screenshot({path:path.join(output,`files-${width}-${theme}-${name}.png`),fullPage:true});};
 assert.equal(await page.locator('.fp-folder').count(),2);assert.equal(await page.locator('.fp-tile').count(),4);await page.waitForFunction(()=>[...document.querySelectorAll('.fp-visual img')].filter(i=>i.naturalWidth===240).length===2);await shot('grid');
 await page.locator('[data-mode=list]').click();await shot('list');await page.locator('[data-mode=grid]').click();
 await page.locator('.fp-favorite').first().click();await page.locator('[data-category=favorites]').click();await page.waitForFunction(()=>document.querySelectorAll('.fp-tile').length===1);await shot('favorites');
 await page.locator('[data-category=customer]').click();await page.waitForFunction(()=>document.querySelectorAll('.fp-tile').length===1);await shot('customer');
 await page.locator('[data-category=all]').click();await page.waitForFunction(()=>document.querySelectorAll('.fp-tile').length===4);await page.locator('.fp-tile input').nth(0).check();await page.locator('.fp-tile input').nth(1).check();assert.match(await page.locator('.fp-selection strong').textContent(),/2/);await shot('multi');
 await page.locator('.fp-selection .fp-primary').click();await page.locator('dialog').waitFor();await shot('confirmation');await page.locator('dialog form button[value=confirm]').click();await page.waitForFunction(()=>fixture.transferred===2);await page.waitForFunction(()=>!fixture.picker.running);await shot('downloaded');
 await page.evaluate(()=>{fixture.setFail(true);return fixture.picker.load();});await shot('failure');
 await page.evaluate(()=>{fixture.setFail(false);fixture.setDelay(200);return fixture.picker.load();});
 await page.locator('.fp-tile input').first().check();await page.locator('.fp-selection .fp-primary').click();await page.locator('dialog form button[value=confirm]').click();
 await page.waitForFunction(()=>fixture.picker.running);await page.evaluate(()=>fixture.picker.setContext({...fixture.context,contextGeneration:2,customer:{id:'customer-b',name:'Other customer'}}));
 await page.waitForFunction(()=>!fixture.picker.running);assert.equal(await page.evaluate(()=>fixture.transferred),2);assert.equal(await page.locator('.fp-queue li').count(),0);await shot('context-changed');
 const overflow=await page.evaluate(()=>document.documentElement.scrollWidth>innerWidth);assert.equal(overflow,false);assert.deepEqual(errors,[]);
 reports.push({width,theme,locale,overflow,errors,renderedScreenshots:9,transport:'synthetic fixture; not native/account acceptance'});await context.close();
}
await writeFile('docs/verification/chrome6c_file_picker_ui.json',JSON.stringify({date:'2026-11-30',reports},null,2));console.log(JSON.stringify(reports));
}finally{await browser.close();await new Promise(r=>server.close(r));}
