import {createRequire} from 'node:module';
import {mkdir,writeFile} from 'node:fs/promises';
import path from 'node:path';
import assert from 'node:assert/strict';
const {chromium}=createRequire(import.meta.url)(process.env.PLAYWRIGHT_MODULE??'playwright');
const extension=path.resolve('extensions/fly-chrome');const profile=path.resolve('build/chrome-6b/chrome-load-profile');await mkdir(profile,{recursive:true});
const context=await chromium.launchPersistentContext(profile,{headless:false,executablePath:'C:/Program Files/Google/Chrome/Application/chrome.exe',
  ignoreDefaultArgs:['--disable-extensions'],viewport:{width:390,height:844},args:['--headless=new',`--disable-extensions-except=${extension}`,`--load-extension=${extension}`]});
try {
 const first=await context.newPage();await first.goto('chrome-extension://aedkbfkpaakddjnknbdaehlnlcbfkeia/sidepanel.html');
 const worker=context.serviceWorkers()[0]??await context.waitForEvent('serviceworker',{timeout:12000});
 const id=new URL(worker.url()).host;assert.equal(id,'aedkbfkpaakddjnknbdaehlnlcbfkeia');
 const page=await context.newPage();const errors=[];page.on('pageerror',e=>errors.push(e.message));
 await page.goto(`chrome-extension://${id}/sidepanel.html`);await page.waitForTimeout(1800);
 const info=await page.evaluate(()=>({id:chrome.runtime.id,version:chrome.runtime.getManifest().version,state:document.querySelector('#state').textContent}));
 assert.equal(info.version,'0.2.0');assert.ok(info.state);assert.deepEqual(errors,[]);
 assert.equal(await page.locator('#chat-status').isVisible(),true);
 await page.screenshot({path:'docs/chrome/screenshots/chrome-extension-loaded-disconnected.png',fullPage:true});
 await writeFile('docs/verification/chrome6b_extension_load.json',JSON.stringify({date:'2026-11-30',...info,errors,hostRegistrationChanged:false,realAccount:false},null,2));console.log(JSON.stringify(info));
}finally{await context.close();}
