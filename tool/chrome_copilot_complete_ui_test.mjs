// Browser rendering/interaction fixture. The synthetic transport below is NOT
// Chrome -> Native Host -> Service acceptance. Native/SQLite tests are separate.
import {createRequire} from 'node:module';
import {createServer} from 'node:http';
import {readFile,mkdir,writeFile} from 'node:fs/promises';
import path from 'node:path';
import assert from 'node:assert/strict';
const require=createRequire(import.meta.url);
const {chromium}=require(process.env.PLAYWRIGHT_MODULE??'playwright');
const root=path.resolve('extensions/fly-copilot');
const output=path.resolve('build/copilot-complete/ui');await mkdir(output,{recursive:true});
const server=createServer(async(req,res)=>{
  try{const name=new URL(req.url,'http://localhost').pathname.slice(1)||'sidepanel.html';
    if(name.includes('..')||!/^[-a-z0-9.]+$/.test(name))throw Error('path');
    const bytes=await readFile(path.join(root,name));res.setHeader('Content-Type',name.endsWith('.js')?'text/javascript':name.endsWith('.css')?'text/css':'text/html');res.end(bytes);
  }catch{res.writeHead(404);res.end();}
});
await new Promise(r=>server.listen(0,'127.0.0.1',r));
const browser=await chromium.launch({headless:true,executablePath:process.env.CHROME_BINARY??'C:/Program Files/Google/Chrome/Application/chrome.exe'});
const reports=[];
try {
 for(const [theme,width,language] of [['light',280,'zh-CN'],['dark',380,'zh-CN'],['light',600,'en-US']]) {
  const context=await browser.newContext({viewport:{width,height:950},colorScheme:theme,locale:language});
  const page=await context.newPage();const errors=[];page.on('pageerror',e=>errors.push(e.stack));
  await page.addInitScript(()=>{
    const event={addListener(){},removeListener(){}};
    const customer={id:'synthetic-customer',name:'Harbor Materials',country:'Australia',status:'Developing',category:'B'};
    const snapshot={publicContact:{kind:'phone',value:'+61412345678',name:'Harbor Materials'},platform:'whatsapp',documentGeneration:'synthetic-generation',state:'chat_ready',messages:[{platformMessageId:'v2-1',rawText:'Could you confirm the specification?',observedOrder:0,direction:'incoming',timestamp:null,timestampPrecision:'unknown'}],label:'Harbor Materials',token:'12345678-1234-1234-1234-123456789abc',text:'PVC panels 200 mm. Target USD 15.00. Please confirm lead time.',tabId:1,documentId:'synthetic-document'};
    let saved=0;let preferences={startupWorkspace:false,activateWorkspace:false,chatAssistant:true,lightShortcut:false,dismissedSites:[]};
    globalThis.chrome={permissions:{contains:async()=>true,onAdded:event,onRemoved:event,request:async()=>true},storage:{local:{get:async()=>({profile:'1'.repeat(32)}),set:async()=>{}},session:{get:async()=>({}),remove:async()=>{}},onChanged:event},windows:{getCurrent:async()=>({id:1})},tabs:{onActivated:event,onUpdated:event,onRemoved:event,query:async()=>[{id:1}]},runtime:{
      sendMessage:async({op,data})=>{
        if(op==='browserPreferences'){preferences={...preferences,...data};return {state:'ready',data:preferences};}
        if(op==='inspectChat')return snapshot;
        if(op==='status'||op==='pair')return {state:'connected',chatBindings:true,chatHistory:true,chatPlatforms:['whatsapp','messenger','facebook','facebook_business'],serviceVersion:'1.8.0',scopes:['customers.read','chat.bindings.read','chat.bindings.write','chat.messages.read','chat.messages.write','chat.capture','chat.analysis.read','chat.analysis.invoke','memory.read','memory.confirm']};
        if(op==='workspace')return {state:'ready',data:{version:1,missingCustomer:false,customer,registered:true,platform:'whatsapp',account:'2'.repeat(32),conversation:'3'.repeat(32)}};
        if(op==='chat') {
          const p=data.payload;let result;
          switch(data.view){
            case 'followup_create':result={taskId:'synthetic-task',due:'2026-12-10',confirmed:true};break;
            case 'analysis_usage':result={month:'2026-12',byTask:{quick_reply:{requests:1,succeeded:1,failed:0,costByCurrency:{},costMissing:1}},localCacheHits:[{task:'quick_reply',hits:1}]};break;
            case 'prompt_get':result={version:0,text:'',builtin:'Synthetic fixed rules',history:[]};break;
            case 'prompt_save':result={version:1,text:p.text};break;
            case 'chat_channels':result={items:[{platform:'whatsapp'}]};break;
            case 'history_status':result={saved,pending:saved,analysisCursors:[],captureCursor:saved?{continuity:'unknown',gap:false}:null};break;
            case 'chat_customer':result={customer,followupsRestricted:true,ordersRestricted:true,followups:[],orders:[]};break;
            case 'history_save':saved+=p.messages.length;result={sessionId:p.commandId,saved:p.messages.length,added:p.messages.length,gap:false};break;
            case 'history_messages':result={items:[{id:'synthetic-message',revision:1,message:{rawText:snapshot.text,timestamp:null}}]};break;
            case 'background_get':result={version:0,text:''};break;
            case 'background_save':result={version:1,text:p.text};break;
            case 'analysis_models':result={copilotTasks:['quick_reply','smart_analysis','deep_analysis','incremental_analysis'],providers:[{id:'deepseek',enabled:true,hasKey:true}],models:[{id:'synthetic-model',provider:'deepseek',capabilities:['textGeneration']}]};break;
            case 'analysis_preview':result={previewId:'synthetic-preview',selected:saved,pending:saved,requests:1,inputBytes:580,context:{messages:[{rawText:snapshot.text}]},sources:[]};break;
            case 'analysis_start':result={jobId:'synthetic-job',status:'succeeded'};break;
            case 'analysis_job':result={id:p.jobId,status:'succeeded',valid:true,intelligence:{reply:{should_send_now:true,language:'English',content:'Could you confirm the required quantity?',translation:'请确认所需数量。'},intelligence:{sales_stage:'S2',purchase_intent:'unknown',main_obstacle:'Quantity not confirmed',current_strategy:null,next_action:'Confirm quantity',risk:'unknown',confidence:'low'},coaching:null},usage_json:JSON.stringify({input:80,output:70}),cost:null,result:{summary:'Specifications received; price and delivery remain unconfirmed.',findings:[{kind:'fact',topic:'Specifications',content:'PVC panels · 200 mm. Target USD 15.00 is a request, not an agreed price.',sources:['synthetic-message']}],reply:'Thank you. Could you confirm the quantity and required delivery date?'}};break;
            case 'analysis_history':result={items:[{id:'synthetic-job',status:'succeeded',created_at:'2026-12-01'}]};break;
            case 'chat_memories':result={total:1,items:[{id:'synthetic-memory',version:1,title:'Panel requirements',content:'Customer asked about 200 mm panels; no order confirmed.',confirmation:'proposed',freshness:'current',sources:[{source:{id:'synthetic-message',version:1}}]}]};break;
            default:result={id:'synthetic-result'};
          }
          return {state:'ready',data:result};
        }
        if(op==='tools'&&data.view==='phrases.folders_list')return {state:'ready',data:{items:[{id:'folder',name:'Sales',parentId:null,version:1}]}};
        if(op==='tools'&&data.view==='phrases.list')return {state:'ready',data:{items:[],categories:[],nextOffset:null}};
        return {state:'unsupported_page'};
      }
    }};
  });
  await page.goto(`http://127.0.0.1:${server.address().port}/sidepanel.html`);
  page.on('dialog',dialog=>dialog.accept());
  await page.evaluate(()=>{const p=document.createElement('p');p.textContent='SYNTHETIC UI FIXTURE · No live account / no AI call';p.style.cssText='font:10px system-ui;margin:8px;color:#9f4835';document.body.prepend(p);});
  assert.equal(await page.locator('#copilot-settings').evaluate(n=>n.open),false);
  await page.locator('#copilot-settings>summary').click();
  const preferences=page.locator('#site-connections>details').last();await preferences.locator('summary').click();
  assert.equal(await preferences.locator('input[type=checkbox]').count(),4);
  await preferences.locator('input').first().check();
  await page.screenshot({path:path.join(output,`${width}-${theme}-settings.png`),fullPage:true});
  await page.locator('#copilot-settings>summary').click();
  const headerHeight=await page.locator('.copilot-header').evaluate(n=>n.getBoundingClientRect().height);assert.ok(headerHeight<=60);
  await page.waitForFunction(()=>!document.querySelector('#business').hidden);
  await page.evaluate(()=>scrollTo(0,0));await page.screenshot({path:path.join(output,`${width}-${theme}-binding.png`),fullPage:true});
  await page.locator('[data-tab="analysis"]').click();await page.locator('#preview-panel>details>summary').click();await page.locator('#pasted').fill('PVC panels 200 mm. Target USD 15.00. Please confirm lead time.');await page.locator('#preview').click();
  await page.waitForFunction(()=>document.querySelector('#preview-lines input'));
  await page.evaluate(()=>scrollTo(0,0));await page.screenshot({path:path.join(output,`${width}-${theme}-preview.png`),fullPage:true});
  await page.locator('#save-chat').click();await page.waitForFunction(()=>document.querySelector('#hero-counts').textContent.includes('1'));
  // The primary analysis action loads local model metadata when needed; no paid call in this fixture.
  await page.locator('#analyze-preview').click();await page.locator('#analysis-confirm').waitFor({state:'visible'});
  await page.evaluate(()=>scrollTo(0,0));await page.screenshot({path:path.join(output,`${width}-${theme}-confirmation.png`),fullPage:true});
  await page.locator('#analysis-confirm').click();await page.waitForFunction(()=>document.querySelector('#analysis-result h3'));
  await page.evaluate(()=>scrollTo(0,0));await page.screenshot({path:path.join(output,`${width}-${theme}-result.png`),fullPage:true});
  await page.locator('[data-tab="customer"]').click();await page.locator('#customer-memory>summary').click();await page.locator('#load-memory').click();await page.waitForFunction(()=>document.querySelector('#memory-items h3'));
  await page.evaluate(()=>scrollTo(0,0));await page.screenshot({path:path.join(output,`${width}-${theme}-memory.png`),fullPage:true});
  await page.locator('[data-tab="reply"]').click();await page.locator('#reply-draft').evaluate(n=>n.closest('details').open=true);assert.ok((await page.locator('#reply-draft').inputValue()).includes('quantity'));
  assert.equal(await page.locator('[data-tab-panel]:visible').count(),1);
  await page.evaluate(()=>scrollTo(0,0));await page.screenshot({path:path.join(output,`${width}-${theme}-reply.png`),fullPage:true});
  await page.locator('[data-tab=customer]').click();await page.locator('#customer-background').fill('No credit, confirm requirements');await page.locator('#save-background').click();await page.waitForFunction(()=>document.querySelector('#background-status').textContent.length>0);
  await page.locator('[data-tab=analysis]').click();await page.locator('[data-task=smart_analysis]').click();assert.equal(await page.locator('#analysis-mode').inputValue(),'smart_analysis');assert.equal(await page.locator('#analysis-confirm').isVisible(),false);
  await page.locator('#capture-latest').click();await page.waitForFunction(()=>document.querySelector('#capture-statistics').textContent.length>0);assert.ok((await page.locator('#capture-statistics').textContent()).includes('1'));
  await page.screenshot({path:path.join(output,`${width}-${theme}-capture.png`),fullPage:true});
  await page.locator('#followup-presets button').first().click();await page.waitForFunction(()=>document.querySelector('#business-status').textContent.includes('2026'));
  await page.locator('[data-tab=phrases]').click();await page.locator('#phrase-library button').filter({hasText:/Search \/ Refresh|搜索 \/ 刷新/}).click();await page.locator('#phrase-library').getByText('Sales',{exact:false}).first().waitFor();
  await page.screenshot({path:path.join(output,`${width}-${theme}-phrases.png`),fullPage:true});
  await page.locator('#copilot-management').evaluate(n=>n.closest('details').open=true);await page.locator('#copilot-management button').first().click();await page.waitForFunction(()=>document.querySelector('#copilot-management').textContent.includes('2026-12'));
  await page.screenshot({path:path.join(output,`${width}-${theme}-usage.png`),fullPage:true});
  const overflow=await page.evaluate(()=>document.documentElement.scrollWidth>innerWidth);
  assert.equal(overflow,false);assert.deepEqual(errors,[]);reports.push({theme,width,language,overflow,errors,transport:'synthetic UI fixture, not end-to-end'});
  await context.close();
 }
 await writeFile('docs/verification/copilot_complete_ui.json',JSON.stringify({date:'2026-12-07',reports},null,2));
 console.log(JSON.stringify(reports));
} finally {await browser.close();await new Promise(r=>server.close(r));}
