import {createRequire} from 'node:module';
import {mkdir,readFile,writeFile} from 'node:fs/promises';
import path from 'node:path';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {execFile} from 'node:child_process';
import {promisify} from 'node:util';
const run=promisify(execFile);
const {chromium}=createRequire(import.meta.url)(process.env.PLAYWRIGHT_MODULE??'playwright');
const output=path.resolve('build/chrome-6c/browser-downloads');
await mkdir(output,{recursive:true});
const extension=path.resolve('extensions/fly-chrome');
const context=await chromium.launchPersistentContext(path.resolve('build/chrome-6c/download-profile'),{
 headless:false,executablePath:'C:/Program Files/Google/Chrome/Application/chrome.exe',
 ignoreDefaultArgs:['--disable-extensions'],acceptDownloads:true,
 args:['--headless=new',`--disable-extensions-except=${extension}`,`--load-extension=${extension}`]
});
let timer;
try{
 const page=await context.newPage();await page.goto('chrome-extension://aedkbfkpaakddjnknbdaehlnlcbfkeia/sidepanel.html');
 const cdp=await context.browser().newBrowserCDPSession();
 const samples=[];let sampling=false;
 const sample=async()=>{if(sampling)return;sampling=true;try{
  const {processInfo}=await cdp.send('SystemInfo.getProcessInfo');
  const ids=processInfo.map(p=>p.id).filter(id=>Number.isSafeInteger(id)&&id>0);
  assert.ok(ids.length);
  const {stdout}=await run('powershell.exe',['-NoProfile','-NonInteractive','-Command',`Get-Process -Id ${ids.join(',')} -ErrorAction SilentlyContinue | Select-Object Id,CPU,WorkingSet64,PrivateMemorySize64 | ConvertTo-Json -Compress`]);
  const rows=JSON.parse(stdout);const processes=Array.isArray(rows)?rows:[rows];
  samples.push({at:new Date().toISOString(),processes,workingSetBytes:processes.reduce((n,p)=>n+p.WorkingSet64,0)});
 }finally{sampling=false;}};
 await sample();timer=setInterval(()=>sample().catch(e=>console.error(e.message)),1000);
 // Playwright's headless download policy accepts the save without a physical
 // dialog. Its actual temporary download is then saved for independent hashing.
 const matrix=[];
 for(const size of [102400,1048576,20971520]){
  const name=`headless-file-picker-${size}.bin`;
  const pendingDownload=page.waitForEvent('download');
  const hash=await page.evaluate(async({size,name})=>{
   const {FilePicker}=await import('./file-picker.js');
   const data=Uint8Array.from({length:size},(_,i)=>i%251);
   const root=document.createElement('div');document.body.append(root);
   const picker=new FilePicker(root);
   try{await picker.downloadBlob(new Blob([data]),name,new AbortController().signal);}
   finally{picker.destroy();root.remove();}
   return Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',data)),x=>x.toString(16).padStart(2,'0')).join('');
  },{size,name});
  const download=await pendingDownload;
  assert.equal(await download.failure(),null);
  await download.saveAs(path.join(output,name));
  const bytes=await readFile(path.join(output,name));
  assert.equal(bytes.length,size);assert.equal(createHash('sha256').update(bytes).digest('hex'),hash);
  matrix.push({bytes:size,sha256:hash,actualChromeDownloadsApi:true,diskVerified:true});
 }
 clearInterval(timer);timer=undefined;while(sampling)await new Promise(r=>setTimeout(r,25));await sample();
 const result={date:new Date().toISOString(),matrix,headlessSavePolicy:true,physicalSaveDialogVerified:false,
  serviceToRegisteredChromeVerified:false,largeFileSystemAccessVerified:false,platformAttachmentVerified:false,
  hostRegistrationChanged:false,realAccount:false,paidCalls:0,
  resources:{scope:'whole isolated Chrome process tree; not extension-only or large-file streaming',sampleIntervalMs:1000,
   baselineWorkingSetBytes:samples[0].workingSetBytes,sampledPeakWorkingSetBytes:Math.max(...samples.map(s=>s.workingSetBytes)),samples}};
 await writeFile('docs/verification/chrome6c_browser_download.json',JSON.stringify(result,null,2));
 console.log(JSON.stringify(result));
}finally{clearInterval(timer);await context.close();}
