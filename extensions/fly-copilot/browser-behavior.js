import {detectPlatform,platforms} from './platform-registry.js';
import {mountWhatsAppFilesButton} from './desktop-files.js';

export const behaviorDefaults=Object.freeze({startupWorkspace:false,activateWorkspace:false,chatAssistant:true,lightShortcut:false,dismissedSites:[]});
export function normalizeBehavior(value){
 const source=value&&typeof value==='object'?value:{};
 return Object.fromEntries(Object.entries(behaviorDefaults).map(([key,fallback])=>[key,key==='dismissedSites'?[...new Set((Array.isArray(source[key])?source[key]:[]).filter(id=>Object.hasOwn(platforms,id)))]:typeof source[key]==='boolean'?source[key]:fallback]));
}

// No Provider calls, business reads or credential handling in browser preferences.
export class BrowserBehavior {
 constructor(api){this.api=api;this.queue=Promise.resolve();this.starting=null;this.panels=new Map();this.generations=new Map();}
 async read(){return normalizeBehavior((await this.api.storage.local.get('browserBehavior')).browserBehavior);}
 update(patch){
  const next=this.queue.then(async()=>{if(!patch||typeof patch!=='object'||Object.keys(patch).some(k=>!Object.hasOwn(behaviorDefaults,k)))throw Error('invalid_preferences');
   const value=normalizeBehavior({...await this.read(),...patch});await this.api.storage.local.set({browserBehavior:value});await this.refreshTabs();return value;});
  this.queue=next.catch(()=>{});return next;
 }
 startup(){
  if(this.starting)return this.starting;
  this.starting=this.onStartup().finally(()=>{this.starting=null;});return this.starting;
 }
 async onStartup(){
  const prefs=await this.read();if(!prefs.startupWorkspace)return;
  // session survives ordinary worker suspension; only runtime.onStartup calls this.
  if((await this.api.storage.session.get('workspaceStartupHandled')).workspaceStartupHandled)return;
  const url=this.api.runtime.getURL('workspace.html');
  // Chrome may omit Tab.url without the broad tabs permission. Inspect only
  // this extension's own contexts instead of requesting access to all tab URLs.
  const existing=(await this.api.runtime.getContexts({contextTypes:['TAB'],documentUrls:[url]})).find(context=>context.tabId>=0);
  if(existing){if(prefs.activateWorkspace)await this.api.tabs.update(existing.tabId,{active:true});}
  else await this.api.tabs.create({url,active:prefs.activateWorkspace});
  await this.api.storage.session.set({workspaceStartupHandled:true});
 }
 async refreshTabs(){for(const tab of await this.api.tabs.query({}))await this.apply(tab).catch(()=>{});}
 forget(tabId){this.panels.delete(tabId);this.generations.delete(tabId);}
 async apply(tab){
  if(!Number.isInteger(tab?.id))return;
  const generation=(this.generations.get(tab.id)??0)+1;this.generations.set(tab.id,generation);this.panels.set(tab.id,false);
  const prefs=await this.read(),platform=detectPlatform(tab.url);
  const granted=!!platform&&await this.api.permissions.contains({origins:[platforms[platform].origin]});
  if(this.generations.get(tab.id)!==generation)return;
  const enabled=!!(granted&&prefs.chatAssistant&&!prefs.dismissedSites.includes(platform));
  this.panels.set(tab.id,enabled);while(this.panels.size>128)this.panels.delete(this.panels.keys().next().value);
  while(this.generations.size>128)this.generations.delete(this.generations.keys().next().value);
  await this.api.sidePanel.setOptions({tabId:tab.id,path:'sidepanel.html',enabled});
  if(this.generations.get(tab.id)!==generation)return;
  if(granted)await this.api.scripting.executeScript({target:{tabId:tab.id,frameIds:[0]},world:'ISOLATED',func:mountLightShortcut,args:[enabled&&prefs.lightShortcut]});
  if(platform==='whatsapp'&&granted)await this.api.scripting.executeScript({target:{tabId:tab.id,frameIds:[0]},world:'ISOLATED',func:mountWhatsAppFilesButton,args:[enabled]});
  if(platform==='whatsapp'&&!granted){try{await this.api.tabs.sendMessage(tab.id,{op:'flyDisposeDesktopFiles'},{frameId:0});}catch{/* The old document may already be gone. */}}
 }
}

// Self-contained ISOLATED function. Never reads messages, editor or account.
export function mountLightShortcut(enabled){
 const selector='[data-fly-light-shortcut]';document.querySelector(selector)?.remove();
 if(!enabled)return;
 const mount=document.createElement('div');mount.dataset.flyLightShortcut='';
 const shadow=mount.attachShadow({mode:'closed'}),style=document.createElement('style');
 style.textContent=':host{all:initial;position:fixed;right:20px;bottom:100px;z-index:2147483000}div{position:relative}button{cursor:pointer;font:600 13px system-ui}button:first-child{width:52px;height:52px;border-radius:50%;background:#eff9f2df;backdrop-filter:blur(12px);color:#164539;border:1px solid #ffffffb8;box-shadow:0 5px 22px #163c3428;transition:transform 160ms}button:first-child:hover{transform:translateY(-2px)}button:last-child{position:absolute;top:-6px;right:-6px;width:22px;height:22px;border-radius:50%;background:#f8faf8;color:#49665c;border:1px solid #cbd9cf}button:focus-visible{outline:2px solid #216c53;outline-offset:3px}@media(prefers-reduced-motion:reduce){button{transition:none!important;transform:none!important}}';
 const row=document.createElement('div'),open=document.createElement('button'),dismiss=document.createElement('button');
 open.textContent='Fly';open.setAttribute('aria-label','Open Fly Copilot / 打开 Fly 助手');
 dismiss.textContent='×';dismiss.setAttribute('aria-label','Hide on this platform / 在此平台隐藏');
 open.addEventListener('click',event=>{if(event.isTrusted)chrome.runtime.sendMessage({op:'openCopilot'}).catch(()=>{open.title='Open Fly from the toolbar / 请点击浏览器工具栏 Fly';});});
 dismiss.addEventListener('click',event=>{if(event.isTrusted){mount.remove();chrome.runtime.sendMessage({op:'dismissCopilot'}).catch(()=>{});}});
 row.append(open,dismiss);shadow.append(style,row);document.documentElement.append(mount);
}
