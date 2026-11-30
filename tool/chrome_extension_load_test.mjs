import {createRequire} from 'node:module';
import {mkdir,writeFile} from 'node:fs/promises';
import path from 'node:path';
import assert from 'node:assert/strict';
const {chromium}=createRequire(import.meta.url)(process.env.PLAYWRIGHT_MODULE??'playwright');
const extension=path.resolve('extensions/fly-chrome');const profile=path.resolve('build/chrome-6c/chrome-load-profile');await mkdir(profile,{recursive:true});
const context=await chromium.launchPersistentContext(profile,{headless:false,executablePath:'C:/Program Files/Google/Chrome/Application/chrome.exe',
  ignoreDefaultArgs:['--disable-extensions'],viewport:{width:390,height:844},args:['--headless=new',`--disable-extensions-except=${extension}`,`--load-extension=${extension}`]});
try {
 const first=await context.newPage();await first.goto('chrome-extension://aedkbfkpaakddjnknbdaehlnlcbfkeia/sidepanel.html');
 const worker=context.serviceWorkers()[0]??await context.waitForEvent('serviceworker',{timeout:12000});
 const id=new URL(worker.url()).host;assert.equal(id,'aedkbfkpaakddjnknbdaehlnlcbfkeia');
 const page=await context.newPage();const errors=[];page.on('pageerror',e=>errors.push(e.message));
 await page.goto(`chrome-extension://${id}/sidepanel.html`);await page.waitForTimeout(1800);
 const info=await page.evaluate(()=>({id:chrome.runtime.id,version:chrome.runtime.getManifest().version,state:document.querySelector('#state').textContent}));
 assert.equal(info.version,'0.3.0');assert.ok(info.state);assert.deepEqual(errors,[]);
 assert.equal(await page.locator('#chat-status').isVisible(),true);
 await page.screenshot({path:'docs/chrome/screenshots-6c/chrome-extension-loaded-disconnected.png',fullPage:true});
 const zoomChecks=[];
 for(const [width,zoom]of [[390,1.25],[1100,2]]){
  await page.setViewportSize({width,height:950});await page.evaluate(async zoom=>{const tab=await chrome.tabs.getCurrent();await chrome.tabs.setZoom(tab.id,zoom);},zoom);
  await page.locator('[data-tab=reply]').click();await page.waitForTimeout(300);
  const check=await page.evaluate(()=>({cssWidth:innerWidth,overflow:document.documentElement.scrollWidth>innerWidth,
   clippedControls:[...document.querySelectorAll('button,input,select,textarea,summary')].filter(n=>{const r=n.getBoundingClientRect();return r.width>0&&(r.left<-.5||r.right>document.documentElement.clientWidth+.5);}).map(n=>n.id||n.textContent.slice(0,60))}));
  assert.equal(check.overflow,false);assert.deepEqual(check.clippedControls,[]);
  // Full-page capture changes the layout viewport under Chrome's native zoom,
  // producing a second zoom/cropped image. Capture the actual viewport instead.
  await page.screenshot({path:`docs/chrome/screenshots-6c/extension-zoom-${width}-${zoom}.png`,fullPage:false});
  zoomChecks.push({width,zoom,...check});
 }
 await writeFile('docs/verification/chrome6c_extension_load.json',JSON.stringify({date:'2026-11-30',...info,errors,zoomChecks,hostRegistrationChanged:false,realAccount:false},null,2));console.log(JSON.stringify({...info,zoomChecks}));
}finally{await context.close();}
