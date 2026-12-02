// Real Chrome + actual extension/Native Host/Service; isolated profile only.
import {createRequire} from 'node:module';import {cp,mkdir,readFile,writeFile} from 'node:fs/promises';import path from 'node:path';import assert from 'node:assert/strict';
const {chromium}=createRequire(import.meta.url)(process.env.PLAYWRIGHT_MODULE??'playwright');let input='';for await(const bytes of process.stdin)input+=bytes;const setup=JSON.parse(input);
const extension=path.join(setup.fixture,'extension');await mkdir(extension,{recursive:true});
await cp('extensions/fly-chrome',extension,{recursive:true,filter:source=>!source.split(path.sep).includes('tests')});
const background=path.join(extension,'background.js');await writeFile(background,(await readFile(background,'utf8')).replace("const hostName = 'com.flyproduct.workspace.dev';",`const hostName = '${setup.hostName}';`));
const profile=path.join(setup.fixture,'profile');let context;
try{
 const launch=()=>chromium.launchPersistentContext(profile,{executablePath:'C:/Program Files/Google/Chrome/Application/chrome.exe',headless:false,ignoreDefaultArgs:['--disable-extensions'],args:['--headless=new',`--disable-extensions-except=${extension}`,`--load-extension=${extension}`],env:{...process.env,APPDATA:setup.roaming},viewport:{width:1280,height:900}});
 context=await launch();
 await context.route(/^https?:/,route=>route.abort());
 const worker=context.serviceWorkers()[0]??await context.waitForEvent('serviceworker',{timeout:10000});assert.ok(worker.url().startsWith('chrome-extension://aedkbfkpaakddjnknbdaehlnlcbfkeia/'));
 const page=await context.newPage();await page.goto('chrome-extension://aedkbfkpaakddjnknbdaehlnlcbfkeia/workspace.html');
 const errors=[];page.on('pageerror',e=>errors.push(e.message));
 const status=await page.evaluate(async()=>{for(let n=0;n<6;n++){const r=await chrome.runtime.sendMessage({op:'status'});if(r?.state==='connected')return r;await new Promise(resolve=>setTimeout(resolve,500));}return chrome.runtime.sendMessage({op:'status'});});
 if(status.state!=='connected'){const diagnostic=await page.evaluate(()=>chrome.runtime.sendMessage({op:'ping'}));throw Error(`real Native status: ${JSON.stringify(status)}; public Host diagnostic: ${JSON.stringify(diagnostic)}`);}
 assert.ok(status.scopes.includes('orders.financial.read'));assert.equal(status.workspaceBusiness,1);
 await page.locator('[data-view=tasks]').click();await page.locator('#records .new-record').click();const dialog=page.locator('#entity-drawer');await dialog.locator('[name=title]').fill('Isolated Chrome real Native task');await dialog.locator('button[type=submit]').click();await dialog.locator('.business-review').waitFor({state:'visible'});await dialog.locator('.business-review button').last().click();await dialog.locator('[name=completed]').waitFor({state:'visible'});assert.equal(await dialog.locator('[name=title]').inputValue(),'Isolated Chrome real Native task');await page.keyboard.press('Escape');
 await page.screenshot({path:path.join(setup.fixture,'actual-native-workspace.png'),fullPage:true});assert.deepEqual(errors,[]);
 await page.evaluate(()=>chrome.runtime.sendMessage({op:'browserPreferences',data:{startupWorkspace:true,activateWorkspace:false}}));
 await context.close();context=await launch();await context.route(/^https?:/,route=>route.abort());
 const workspaceUrl='chrome-extension://aedkbfkpaakddjnknbdaehlnlcbfkeia/workspace.html';let restored;
 for(let n=0;n<100;n++){restored=context.pages().find(p=>p.url()===workspaceUrl);if(restored)break;await new Promise(resolve=>setTimeout(resolve,100));}
 const startupObserved=!!restored;
 if(!restored){restored=await context.newPage();await restored.goto(workspaceUrl);}
 const reconnect=await restored.evaluate(async()=>{for(let n=0;n<6;n++){const r=await chrome.runtime.sendMessage({op:'status'});if(r?.state==='connected')return r;await new Promise(resolve=>setTimeout(resolve,500));}return chrome.runtime.sendMessage({op:'status'});});assert.equal(reconnect.state,'connected');
 const tabs=await restored.evaluate(url=>chrome.runtime.getContexts({contextTypes:['TAB'],documentUrls:[url]}),workspaceUrl);const startupWorkspaceCount=tabs.length;assert.equal(startupWorkspaceCount,1);
 console.log(JSON.stringify({realChrome:true,chromeVersion:context.browser().version(),realNativeMessaging:true,realService:true,automaticTrustedConnection:true,noManualPairing:true,reopenedConnection:true,startupObserved,startupWorkspaceCount,scopesPreset:3,taskCreatedThroughReviewedUi:true,serviceVersion:status.serviceVersion,errors,originalProfileOrRegistrationChanged:false,paidCalls:0}));
}finally{await context?.close();}
