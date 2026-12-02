// Actual isolated Chrome rendering; synthetic WhatsApp structure and runtime.
import {createRequire} from 'node:module';
import {mkdir,writeFile} from 'node:fs/promises';
import path from 'node:path';
import assert from 'node:assert/strict';
import {mountWhatsAppFilesButton} from '../extensions/fly-chrome/desktop-files.js';
const {chromium}=createRequire(import.meta.url)(process.env.PLAYWRIGHT_MODULE??'playwright');
const output=path.resolve('build/chrome-6e/ui/desktop-files');await mkdir(output,{recursive:true});
const browser=await chromium.launch({executablePath:'C:/Program Files/Google/Chrome/Application/chrome.exe',headless:true}),evidence=[];
try{for(const width of [1280,760]){
 const context=await browser.newContext({viewport:{width,height:800}}),page=await context.newPage(),errors=[];page.on('pageerror',e=>errors.push(e.message));
 await context.route('**/*',route=>route.request().url()==='https://web.whatsapp.com/'?route.fulfill({contentType:'text/html',body:'<style>body{font:16px system-ui;margin:0;background:#e9efea}#main{margin-left:24%;height:100vh;background:#f6f7f3}header{background:#fff;padding:24px}footer{position:fixed;bottom:0;left:24%;right:0;height:76px;background:#fff;display:flex;align-items:center;padding:0 20px}input{width:100%;border:1px solid #ccc;border-radius:20px;padding:14px}</style><main id="main"><header>Synthetic conversation · no account</header><footer><input placeholder="Message"></footer></main>'}):route.abort());
 await page.addInitScript(()=>{globalThis.calls=[];globalThis.listeners=new Set();globalThis.chrome={runtime:{sendMessage:async value=>{calls.push(value);return {state:'ready',data:{opened:true}};},onMessage:{addListener:fn=>listeners.add(fn),removeListener:fn=>listeners.delete(fn)}}};});
 await page.goto('https://web.whatsapp.com/');await page.evaluate(mountWhatsAppFilesButton,true);
 const button=page.locator('[data-fly-desktop-files]');await button.waitFor({state:'visible'});await button.click();assert.deepEqual(await page.evaluate(()=>calls),[{op:'openDesktopFiles'}]);
 await page.screenshot({path:path.join(output,`${width}-button.png`)});
 await page.evaluate(()=>document.querySelector('footer').remove());await page.waitForTimeout(300);assert.equal(await button.isVisible(),false);
 await page.evaluate(()=>{for(const fn of [...listeners])fn({op:'flyDisposePlatform'});});assert.equal(await button.count(),0);assert.equal(await page.evaluate(()=>listeners.size),0);assert.deepEqual(errors,[]);
 evidence.push({width,syntheticPage:true,trustedClick:true,fixedOpenOnly:true,footerRemovalHides:true,revocationDisposes:true,noRealAccount:true});await context.close();
}}finally{await browser.close();}
await writeFile('docs/verification/chrome6e_desktop_files_ui.json',JSON.stringify({date:new Date().toISOString(),evidence},null,2));console.log('Desktop file shortcut UI passed',evidence.length);
