// Real isolated Chrome rendering, synthetic Service transport, no user Profile.
import {createRequire} from 'node:module';
import {createServer} from 'node:http';
import {readFile,mkdir,writeFile} from 'node:fs/promises';
import path from 'node:path';
import assert from 'node:assert/strict';
const require=createRequire(import.meta.url),{chromium}=require(process.env.PLAYWRIGHT_MODULE??'playwright');
const root=path.resolve('extensions/fly-chrome'),output=path.resolve('build/chrome-6e/ui/workspace');await mkdir(output,{recursive:true});
const server=createServer(async(req,res)=>{try{const name=new URL(req.url,'http://localhost').pathname.slice(1)||'workspace.html';if(!/^[-a-z0-9.]+$/.test(name)||name.includes('..'))throw Error('path');const data=await readFile(path.join(root,name));res.setHeader('Content-Type',name.endsWith('.js')?'text/javascript':name.endsWith('.css')?'text/css':'text/html');res.end(data);}catch{res.writeHead(404);res.end();}});
await new Promise(r=>server.listen(0,'127.0.0.1',r));
const browser=await chromium.launch({headless:true,executablePath:process.env.CHROME_BINARY??'C:/Program Files/Google/Chrome/Application/chrome.exe'}),reports=[];
try{for(const [width,theme,locale] of [[1280,'light','en-US'],[1000,'dark','en-US'],[600,'light','zh-CN']]){
 const context=await browser.newContext({viewport:{width,height:900},colorScheme:theme,locale}),page=await context.newPage(),errors=[];page.on('pageerror',e=>errors.push(e.stack));
 await page.addInitScript(()=>{
  const event={addListener(){},removeListener(){}};const defaults=()=>({widgets:['overview','followups','today','orders','files','shortcuts'].map(id=>({id,size:id==='overview'?'wide':'normal',visible:true})),websites:[]});
  const prefs=()=>JSON.parse(localStorage.getItem('fixture.preferences')??'null')??{version:0,value:defaults()};
  globalThis.chrome={storage:{session:{get:async()=>({})},onChanged:event},runtime:{sendMessage:async({op,data})=>{
   if(op==='status')return {state:'connected',workspacePreferences:1,workspaceBusiness:1,serviceVersion:'1.8.0',scopes:['orders.create','orders.update','orders.financial.read','customers.read','customers.create','customers.update','tasks.read','tasks.create','tasks.update','orders.read','files.list','workspace.preferences.read','workspace.preferences.write','workspace.business.read']};
   if(op==='browserPreferences')return {state:'ready',data:{startupWorkspace:false,activateWorkspace:false,chatAssistant:true,lightShortcut:false}};
   if(op!=='workspace')return {state:'invalid_request'};
   if(data.view==='business_options')return {state:'ready',data:{kind:data.payload.kind,customers:[{id:'synthetic-customer',name:'Harbor Materials'}],categories:[{id:'level-b',name:'B'}],statuses:data.payload.kind==='orders'?[{id:'order-awaiting-deposit',name:'Awaiting payment'},{id:'order-production',name:'In production'}]:[{id:'developing',name:'Developing'}],lists:[{id:'inbox',name:'Inbox',parentId:null}]}};
   if(data.view==='business_detail'&&data.payload.kind==='orders')return {state:'ready',data:{kind:'orders',id:data.payload.id,version:1+(globalThis.fixtureBusinessWrites??0),orderNumber:'PI-2026-104',customerId:'synthetic-customer',fields:{statusId:globalThis.fixtureEntities?.[`orders:${data.payload.id}`]?.statusId??'order-awaiting-deposit',deliveryDate:null},truncated:[],financialRestricted:false,financial:{salesCurrency:'USD',salesMinor:8000,receivedMinor:3000,outstandingMinor:5000,profitCurrency:'CNY',estimatedProfitMinor:37600,hasCostRecords:true}}};
   if(data.view==='business_detail')return {state:'ready',data:{kind:data.payload.kind,id:data.payload.id,version:1+(globalThis.fixtureBusinessWrites??0),fields:globalThis.fixtureEntities?.[`${data.payload.kind}:${data.payload.id}`]??(data.payload.kind==='customers'?{name:'Harbor Materials',country:'Australia',categoryId:'level-b',statusId:'developing'}:{title:'Confirm dimensions',description:'',listId:'inbox',completed:false,importance:false,urgency:false}),truncated:[]}};
   if(data.view==='business_preview'){globalThis.fixturePlan=data.payload;return {state:'ready',data:{previewId:'1'.repeat(32),expiresAt:'2026-12-02T00:05:00Z',...data.payload}};}
   if(data.view==='business_commit'){globalThis.fixtureBusinessWrites=(globalThis.fixtureBusinessWrites??0)+1;const p=globalThis.fixturePlan,id=p.id??'new-synthetic',key=`${p.kind}:${id}`;globalThis.fixtureEntities??={};globalThis.fixtureEntities[key]={...globalThis.fixtureEntities[key],...p.fields};return {state:'ready',data:{committed:true,kind:p.kind,id,version:1+globalThis.fixtureBusinessWrites}};}
   if(data.view==='workspace_preferences')return {state:'ready',data:prefs()};
   if(data.view==='workspace_preferences_save'){
    if(globalThis.fixtureConflict||data.expectedVersion!==prefs().version)return {state:'binding_conflict'};
    const next={version:data.expectedVersion+1,value:data.value};localStorage.setItem('fixture.preferences',JSON.stringify(next));return {state:'ready',data:next};
   }
   const titles={customers:'Harbor Materials',followups:'Harbor Materials',today:'Confirm panel specification',tasks:'Confirm panel specification',orders:'PI-2026-104',files:'Product catalogue.pdf'};
   return {state:'ready',data:{items:Array.from({length:Math.min(data.limit,3)},(_,i)=>({id:`synthetic-${i}`,name:`${titles[data.view]} ${i+1}`,title:`${titles[data.view]} ${i+1}`,order_number:`PI-2026-${104+i}`,country:'Australia',status:'In progress',mime_type:'application/pdf',file_size:204800})),total:3,nextOffset:null}};
  }}};
 });
 await page.goto(`http://127.0.0.1:${server.address().port}/workspace.html`);await page.waitForFunction(()=>document.querySelector('#orders-items').children.length===3);
 await page.screenshot({path:path.join(output,`${width}-${theme}-home.png`),fullPage:true});
 await page.locator('#edit-layout').click();const dialog=page.locator('#layout-editor');await dialog.waitFor({state:'visible'});
 const overview=dialog.locator('[data-layout-widget=overview]');await overview.locator('button').last().click();
 await dialog.locator('[data-layout-widget=files] input').uncheck();
 await dialog.locator('button').filter({hasText:/Add website|添加网站/}).click();
 await dialog.locator('[name=siteTitle]').fill('Business mail');await dialog.locator('[name=siteUrl]').fill('https://example.invalid/mail');
 await page.screenshot({path:path.join(output,`${width}-${theme}-editor.png`),fullPage:true});
 await dialog.locator('button').filter({hasText:/Save to local Fly|保存到本机/}).click();await dialog.waitFor({state:'hidden'});
 assert.equal(await page.locator('[data-widget=files]').isVisible(),false);
 assert.equal(await page.locator('.shortcuts-list a').textContent(),'BBusiness mail');
 await page.reload();await page.waitForFunction(()=>document.querySelector('.shortcuts-list a'));
 assert.equal(await page.locator('[data-widget=files]').isVisible(),false);assert.equal(await page.locator('#dashboard>[data-widget]').first().getAttribute('data-widget'),'followups');
 await page.locator('#edit-layout').click();await dialog.locator('[name=siteTitle]').fill('Unsaved edit');await page.evaluate(()=>globalThis.fixtureConflict=true);
 await dialog.locator('button').filter({hasText:/Save to local Fly|保存到本机/}).click();await page.waitForFunction(()=>document.querySelector('#layout-editor [role=status]').textContent.length>10);
 assert.equal(await dialog.isVisible(),true);assert.equal(await dialog.locator('[name=siteTitle]').inputValue(),'Unsaved edit');await page.keyboard.press('Escape');
 assert.equal(await page.locator('.shortcuts-list a').textContent(),'BBusiness mail');
 await page.locator('[data-view=customers]').click();await page.waitForFunction(()=>document.querySelector('#records li'));assert.equal(await page.locator('#dashboard').isVisible(),false);await page.screenshot({path:path.join(output,`${width}-${theme}-customers.png`),fullPage:true});
 await page.locator('#records .record-title').first().click();const entity=page.locator('#entity-drawer');await entity.locator('[name=country]').fill('Canada');
 await entity.locator('button[type=submit]').click();await entity.locator('.business-review').waitFor({state:'visible'});
 assert.equal(await page.evaluate(()=>globalThis.fixtureBusinessWrites??0),0);
 await page.screenshot({path:path.join(output,`${width}-${theme}-customer-confirm.png`),fullPage:true});
 await entity.locator('.business-review button').last().click();await page.waitForFunction(()=>document.querySelector('#entity-drawer [name=country]')?.value==='Canada'&&!document.querySelector('#entity-drawer [name=country]').disabled);
 assert.equal(await page.evaluate(()=>globalThis.fixtureBusinessWrites),1);await page.keyboard.press('Escape');
 await page.locator('[data-view=tasks]').click();await page.locator('#records .new-record').click();await entity.locator('[name=title]').fill('Send revised specifications');
 await entity.locator('button[type=submit]').click();await entity.locator('.business-review').waitFor({state:'visible'});await entity.locator('.business-review button').last().click();
 await entity.locator('[name=completed]').waitFor({state:'visible'});assert.equal(await entity.locator('[name=title]').inputValue(),'Send revised specifications');
 await entity.locator('[name=completed]').check();await entity.locator('button[type=submit]').click();await entity.locator('.business-review').waitFor({state:'visible'});await entity.locator('.business-review button').last().click();
 await page.waitForFunction(()=>document.querySelector('#entity-drawer [name=completed]')?.checked&&!document.querySelector('#entity-drawer [name=completed]').disabled);
 assert.equal(await page.evaluate(()=>globalThis.fixtureBusinessWrites),3);await page.screenshot({path:path.join(output,`${width}-${theme}-task-completed.png`),fullPage:true});await page.keyboard.press('Escape');
 await page.locator('[data-view=orders]').click();await page.locator('#records .record-title').first().click();await entity.locator('[name=statusId]').waitFor();await page.screenshot({path:path.join(output,`${width}-${theme}-order-finances.png`),fullPage:true});assert.match(await entity.textContent(),/USD 50[.,]00/);await page.keyboard.press('Escape');
 await page.locator('#records .new-record').click();await entity.locator('[name=customerId]').selectOption('synthetic-customer');await entity.locator('[name=orderNumber]').fill('PI-BROWSER-105');await entity.locator('button[type=submit]').click();await entity.locator('.business-review').last().waitFor({state:'visible'});assert.equal(await page.evaluate(()=>globalThis.fixtureBusinessWrites),3);await entity.locator('.business-review button').last().click();await entity.locator('[name=deliveryDate]').waitFor();assert.equal(await page.evaluate(()=>globalThis.fixtureBusinessWrites),4);await page.keyboard.press('Escape');
 const overflow=await page.evaluate(()=>document.documentElement.scrollWidth>innerWidth);assert.equal(overflow,false);assert.deepEqual(errors,[]);reports.push({width,theme,locale,overflow,errors,transport:'synthetic Service; actual isolated Chrome; no Provider'});await context.close();
}
await writeFile('docs/verification/chrome6e_workspace_ui.json',JSON.stringify({date:'2026-12-02',reports},null,2));console.log(JSON.stringify(reports));
}finally{await browser.close();await new Promise(r=>server.close(r));}
