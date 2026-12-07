import {inspectPublicContact} from './public-contact.js';
import {detectPlatform,platforms} from './platform-registry.js';
import {inspectPlatform} from './platform-runtime.js';
import { validatePageRequest, decodeReply } from './bridge-protocol.js';
import { inspectWhatsApp, installWhatsAppShortcut } from './whatsapp-adapter.js';
import {capturePublicSelection} from './page-capture.js';
import {BrowserBehavior} from './browser-behavior.js';
const behavior=new BrowserBehavior(chrome);
chrome.runtime.onStartup.addListener(()=>{behavior.startup().catch(()=>{});behavior.refreshTabs().catch(()=>{});});
chrome.sidePanel.setOptions({enabled:false}).catch(()=>{});

const hostName = 'com.flyproduct.workspace.dev';
const protocol = 1;
const trustedPages = new Set(['popup.html', 'sidepanel.html', 'workspace.html']);
const pending = new Map();
let port;
let profilePromise;
let chatPort;
let filePort;
let toolsPort;
let workspacePort;

// Explicit selection intents live only briefly in extension session memory.
// No page listener, all-sites permission or automatic model invocation.
chrome.runtime.onInstalled.addListener(()=>{
 chrome.contextMenus.removeAll(()=>{
  for(const [id,title]of [['fly-translate','Translate selection with Fly / 翻译选中文字'],['fly-polish','Polish selection with Fly / 润色选中文字']])chrome.contextMenus.create({id,title,contexts:['selection']});
 });
 chrome.storage.session.setAccessLevel({accessLevel:'TRUSTED_CONTEXTS'});
});
chrome.contextMenus.onClicked.addListener((info,tab)=>{
 if(!['fly-translate','fly-polish'].includes(info.menuItemId)||info.editable||!tab?.active||!Number.isInteger(tab.id)||!Number.isInteger(tab.windowId)||typeof info.selectionText!=='string'||!info.selectionText.trim()||info.selectionText.length>8000)return;
 const configured=chrome.sidePanel.setOptions({tabId:tab.id,path:'sidepanel.html',enabled:true});
 const opened=chrome.sidePanel.open({tabId:tab.id});
 configured.catch(()=>{});
 const intent={task:info.menuItemId==='fly-translate'?'translation':'writing_polish',text:info.selectionText,windowId:tab.windowId,tabId:tab.id,at:Date.now()};
 opened.then(()=>chrome.storage.session.set({quickIntent:intent})).catch(()=>{});
});

function randomId() {
  return crypto.randomUUID().replaceAll('-', '');
}

function getProfile() {
  return profilePromise ??= (async () => {
    const stored = await chrome.storage.local.get('profile');
    if (/^[0-9a-f]{32}$/.test(stored.profile)) return stored.profile;
    const profile = randomId();
    await chrome.storage.local.set({ profile });
    return profile;
  })().catch(error => {
    profilePromise = undefined;
    throw error;
  });
}

function clearPort(previous, state) {
  if (port !== previous) return;
  port = undefined;
  chatPort=undefined;filePort=undefined;toolsPort=undefined;
  workspacePort=undefined;
  for (const request of pending.values()) request.finish({ state });
  previous.disconnect();
}

function connect() {
  if (port) return port;
  const next = chrome.runtime.connectNative(hostName);
  port = next;
  next.onDisconnect.addListener(() => {
    const error = chrome.runtime.lastError?.message ?? '';
    clearPort(next, /not found|not registered/i.test(error) ? 'host_missing' : 'host_disconnected');
  });
  next.onMessage.addListener(message => {
    if (port !== next) return;
    const request = pending.get(message?.id);
    if (!request) return;
    request.finish(decodeReply(message, request.op, request.data, protocol));
  });
  return next;
}

async function send(op, data) {
  if(op==='workspace'&&data?.view==='desktop_files_open'){
    const status=await send('status');if(status.state!=='connected')return status;
  }
  const platform=data?.platform??data?.payload?.context?.platform??data?.payload?.target?.platform;
  if(platform&&platform!=='whatsapp'){
    const status=await send('status');if(!status.chatPlatforms?.includes(platform))return {state:'version_mismatch'};
  }
  const profile = await getProfile();
  if (pending.size >= 4) return { state: 'busy' };
  const current = connect();
  if(op==='chat' && chatPort!==current) {
    const features=await send('ping');
    if(features.chatHistory!==true || port!==current) return {state:'version_mismatch'};
    chatPort=current;
  }
  if(op==='files' && filePort!==current){const features=await send('ping');if(port!==current)return {state:'host_disconnected'};if(features.state!=='host_ready')return features;if(features.fileBridge!==1)return {state:'host_update_required'};filePort=current;}
  if(op==='tools' && toolsPort!==current){const features=await send('ping');if(port!==current)return {state:'host_disconnected'};if(features.state!=='host_ready')return features;if(features.quickTools!==1)return {state:'host_update_required'};toolsPort=current;}
  if(op==='workspace'&&['workspace_preferences','workspace_preferences_save','business_detail','business_options','business_preview','business_commit'].includes(data?.view)&&workspacePort!==current){const features=await send('ping');if(port!==current)return {state:'host_disconnected'};if(features.state!=='host_ready')return features;if(features.workspaceBridge!==1)return {state:'host_update_required'};workspacePort=current;}
  const id = randomId();
  return new Promise(resolve => {
    function finish(result) {
      clearTimeout(timer);
      pending.delete(id);
      resolve(result);
    }
    const timer = setTimeout(() => finish({ state: 'request_timeout' }),
      { ping: 2500, status: 12000, pair: 8000, workspace: 18000, chat:18000,files:18000,tools:18000 }[op]);
    pending.set(id, { finish, op, data });
    try {
      current.postMessage({ id, op, profile, protocol, ...(data ? { data } : {}) });
    } catch {
      clearPort(current, 'host_disconnected');
    }
  });
}

chrome.runtime.onMessage.addListener((message, sender, respond) => {
  if (message?.op === 'openDesktopFiles' && sender.tab) {
    if (sender.id !== chrome.runtime.id || detectPlatform(sender.url)!=='whatsapp' ||
        !sender.documentId || sender.frameId !== 0 || !sender.tab.active ||
        new URL(sender.url).origin !== sender.origin ||
        behavior.panels.get(sender.tab.id)!==true || Object.keys(message).length!==1) return false;
    chrome.permissions.contains({origins:[platforms.whatsapp.origin]}).then(async allowed=>{
      if(!allowed)return {state:'site_permission_required'};
      const current=await chrome.tabs.get(sender.tab.id);
      if(!current.active||current.url!==sender.url)return {state:'stale_page'};
      const ready=await chrome.tabs.sendMessage(sender.tab.id,{op:'flyDesktopFilesReady'},{documentId:sender.documentId});
      if(ready?.ready!==true)return {state:'stale_page'};
      return send('workspace',{view:'desktop_files_open'});
    }).then(respond,()=>respond({state:'open_failed'}));return true;
  }
  if (message?.op === 'openCopilot') {
    if (sender.id !== chrome.runtime.id || !detectPlatform(sender.url) ||
        !sender.documentId || sender.frameId !== 0 || !sender.tab?.active ||
        !sender.url || new URL(sender.url).origin !== sender.origin || behavior.panels.get(sender.tab.id)!==true) return false;
    chrome.sidePanel.open({ tabId: sender.tab.id }).then(
      () => respond({ state: 'opened' }), () => respond({ state: 'open_failed' }));
    return true;
  }
  if(message?.op==='dismissCopilot'){
    const platform=detectPlatform(sender.url);
    if(sender.id!==chrome.runtime.id||!platform||!sender.documentId||sender.frameId!==0||!sender.tab?.active||new URL(sender.url).origin!==sender.origin)return false;
    behavior.read().then(p=>behavior.update({dismissedSites:[...p.dismissedSites,platform]})).then(()=>respond({state:'dismissed'}),()=>respond({state:'failed'}));return true;
  }
  if (sender.id !== chrome.runtime.id || sender.origin !== chrome.runtime.getURL('').slice(0, -1) ||
      ![...trustedPages].some(page => sender.url === chrome.runtime.getURL(page)) ||
      typeof message?.op !== 'string') return false;
  const page = new URL(sender.url).pathname.slice(1);
  if(message.op==='browserPreferences'){
    const task=message.data===undefined?behavior.read():behavior.update(message.data);
    task.then(data=>respond({state:'ready',data}),()=>respond({state:'invalid_request'}));return true;
  }
  if(message.op==='captureScreenshot'&&page==='popup.html'){
    const windowId=message.data?.windowId;if(!Number.isInteger(windowId)||windowId<0)return false;
    captureScreenshot(windowId).then(respond,()=>respond({state:'screenshot_permission_required'}));return true;
  }
  if(message.op==='takeScreenshot'&&page==='sidepanel.html'){
    const windowId=message.data?.windowId, item=screenshotIntents.get(windowId);
    screenshotIntents.delete(windowId);
    respond(item&&Date.now()-item.at<60000?{state:'screenshot_ready',...item}:{state:'screenshot_expired'});return false;
  }
  if(message.op==='diagnosePage'&&['popup.html','sidepanel.html'].includes(page)){
    const windowId=message.data?.windowId;if(!Number.isInteger(windowId)||windowId<0)return false;
    diagnosePage(windowId).then(respond,()=>respond({state:'failed',error:'DIAGNOSTIC_UNAVAILABLE'}));return true;
  }
  if(message.op==='capturePage'&&page==='popup.html'){
   const windowId=message.data?.windowId;if(!Number.isInteger(windowId)||windowId<0)return false;
   capturePage(windowId).then(respond,()=>respond({state:'page_permission'}));return true;
  }
  if (message.op === 'installChatShortcut' && page === 'popup.html') {
    const windowId = message.data?.windowId;
    if (!Number.isInteger(windowId) || windowId < 0) return false;
    installShortcut(windowId).then(respond, () => respond({ state: 'page_permission' }));
    return true;
  }
  if (message.op === 'inspectChat' && ['popup.html', 'sidepanel.html'].includes(page)) {
    const { windowId, selection } = message.data ?? {};
    if (!Number.isInteger(windowId) || windowId < 0 || ![true,false,'rendered','contact'].includes(selection)) return false;
    inspectChat(windowId, selection).then(respond, () => respond({ state: 'adapter_unavailable' }));
    return true;
  }
  const input = validatePageRequest(page, message);
  if (input === false) return false;
  send(message.op, input).then(respond, () => respond({ state: 'host_disconnected' }));
  return true;
});
// Content stays in bounded worker memory; session storage receives only a timestamp.
const screenshotIntents=new Map();
async function captureScreenshot(windowId){
 const [tab]=await chrome.tabs.query({active:true,windowId});
 if(!Number.isInteger(tab?.id)||!/^https?:\/\//.test(tab.url??''))return {state:'unsupported_page'};
 const image=await chrome.tabs.captureVisibleTab(windowId,{format:'png'});
 const [current]=await chrome.tabs.query({active:true,windowId});
 if(current?.id!==tab.id||current?.url!==tab.url)return {state:'stale_page'};
 if(typeof image!=='string'||!image.startsWith('data:image/png;base64,')||image.length>9800000)return {state:'screenshot_too_large'};
 screenshotIntents.set(windowId,{image,at:Date.now(),tabId:tab.id});
 while(screenshotIntents.size>2)screenshotIntents.delete(screenshotIntents.keys().next().value);
 setTimeout(()=>{const value=screenshotIntents.get(windowId);if(value&&Date.now()-value.at>=60000)screenshotIntents.delete(windowId);},61000);
 await chrome.storage.session.set({screenshotIntent:{windowId,at:Date.now()}});
 return {state:'screenshot_ready'};
}

async function installShortcut(windowId) {
  const [tab] = await chrome.tabs.query({ active: true, windowId });
  if (tab?.id === undefined || !tab.url || new URL(tab.url).origin !== 'https://web.whatsapp.com') {
    return { state: 'unsupported_page' };
  }
  if(!await chrome.permissions.contains({origins:[platforms.whatsapp.origin]}))return {state:'site_permission_required'};
  await behavior.apply(tab);
  if(!behavior.panels.get(tab.id))return {state:'disabled_by_user'};
  const [result] = await chrome.scripting.executeScript({
    target: { tabId: tab.id, frameIds: [0] }, func: installWhatsAppShortcut,
  });
  return { state: result?.result === true ? 'shortcut_ready' : 'no_chat' };
}

async function capturePage(windowId){
 const [tab]=await chrome.tabs.query({active:true,windowId});if(!tab?.id||!tab.url||!/^https?:\/\//.test(tab.url))return {state:'unsupported_page'};
 const [shot]=await chrome.scripting.executeScript({target:{tabId:tab.id,frameIds:[0]},func:capturePublicSelection});
 const [current]=await chrome.tabs.query({active:true,windowId});
 if(current?.id!==tab.id||current.url!==tab.url||shot?.frameId!==0||!shot.documentId||shot.result?.state!=='capture_ready')return {state:'stale_page'};
 const data=shot.result;if(typeof data.pageTitle!=='string'||data.pageTitle.length>250||typeof data.pageUrl!=='string'||data.pageUrl.length>1000||typeof data.selection!=='string'||data.selection.length>2000)return {state:'unsupported_page'};
 await chrome.storage.session.set({captureIntent:{...data,tabId:tab.id,windowId,documentId:shot.documentId,at:Date.now()}});
 return {state:'capture_ready'};
}

async function inspectChat(windowId, selection) {
  const [tab]=await chrome.tabs.query({active:true,windowId});
  const platform=detectPlatform(tab?.url);if(!platform)return {state:'unsupported_page'};
  const allowed=await chrome.permissions.contains({origins:[platforms[platform].origin]});
  if(!allowed)return {state:'site_permission_required',platform};
  try{
    if(selection==='contact'){
      const [identity]=await chrome.scripting.executeScript({target:{tabId:tab.id,frameIds:[0]},world:'ISOLATED',func:inspectPublicContact});
      const [active]=await chrome.tabs.query({active:true,windowId});
      if(active?.id!==tab.id||active.url!==tab.url||identity?.frameId!==0)return {state:'stale_chat'};
      if(identity?.result?.state==='stale_chat')return {state:'stale_chat'};
    }
    let handshake;
    try{handshake=await chrome.tabs.sendMessage(tab.id,{op:'flyPlatformHandshake'},{frameId:0});}catch{}
    const [snapshot]=await chrome.scripting.executeScript({target:{tabId:tab.id,frameIds:[0]},world:'ISOLATED',func:inspectPlatform,args:[selection]});
    const [current]=await chrome.tabs.query({active:true,windowId});
    if(current?.id!==tab.id||current.url!==tab.url||snapshot?.frameId!==0||!snapshot.documentId)return {state:'stale_chat'};
    if(!await chrome.permissions.contains({origins:[platforms[platform].origin]}))return {state:'site_permission_required',platform};
    await rememberSite(tab.id,platform,snapshot.documentId);
    const result=snapshot.result;
    if(!result||result.platform!==platform)return {state:'adapter_unavailable',platform};
    const confirmation=await chrome.tabs.sendMessage(tab.id,{op:'flyPlatformHandshake'},{frameId:0,documentId:snapshot.documentId});
    if(confirmation?.adapterVersion!==result.adapterVersion||confirmation?.documentGeneration!==result.documentGeneration||confirmation?.platform!==platform)return {state:'adapter_unavailable',platform};
    const [confirmedTab]=await chrome.tabs.query({active:true,windowId});
    if(confirmedTab?.id!==tab.id||confirmedTab.url!==tab.url)return {state:'stale_chat'};
    if(!['chat_ready','chat_unverified'].includes(result.state))return {state:result.state,platform,handshakeReady:true,adapterVersion:result.adapterVersion,hasHeader:result.hasHeader,hasEditor:result.hasEditor,hasMessageRegion:result.hasMessageRegion,hasConversationAnchor:result.hasConversationAnchor,structure:result.structure};
    if(typeof result.label!=='string'||result.label.length>200||(result.state==='chat_ready'&&(typeof result.token!=='string'||result.token.length!==36))||typeof result.text!=='string'||result.text.length>12000)return {state:'adapter_unavailable',platform};
    if(result.messages!==undefined&&(!Array.isArray(result.messages)||result.messages.length>100||new TextEncoder().encode(JSON.stringify(result.messages)).length>32000||result.messages.some(m=>typeof m.rawText!=='string'||m.rawText.length>8000)))return {state:'adapter_unavailable',platform};
    return {...result,tabId:tab.id,documentId:snapshot.documentId,handshakeReady:true,handshakeRestored:handshake?.adapterVersion===result.adapterVersion&&handshake?.documentGeneration===result.documentGeneration};
  }catch(error){return {state:/cannot access|permission|policy|denied/i.test(error?.message??'')?'site_permission_restricted':'adapter_unavailable',platform};}
}
async function diagnosePage(windowId){
 const [tab]=await chrome.tabs.query({active:true,windowId}),platform=detectPlatform(tab?.url);
 const snapshot=await inspectChat(windowId,false),bridge=await send('status'),features=await send('ping');
 // Deliberately omit URL path/query, title, account/contact and message contents.
 return {extensionVersion:chrome.runtime.getManifest().version,domain:platform?new URL(tab.url).hostname:null,
  platform,supported:!!platform,siteGranted:platform?await chrome.permissions.contains({origins:[platforms[platform].origin]}):false,
  state:snapshot.state,adapterInitialized:!!snapshot.adapterVersion,handshakeReady:!!snapshot.handshakeReady,handshakeRestored:!!snapshot.handshakeRestored,adapterVersion:snapshot.adapterVersion??null,headerFound:!!snapshot.hasHeader,
  messageRegionFound:!!snapshot.hasMessageRegion,conversationAnchorFound:!!snapshot.hasConversationAnchor,editorFound:!!snapshot.hasEditor,identityConfirmed:false,
  serviceConnection:bridge.state,serviceVersion:bridge.serviceVersion??null,nativeHostVersion:features.nativeHostVersion??null,structure:snapshot.structure??null,nativeCapabilities:{protocol:features.state==='host_ready'?1:null,state:features.state,fileBridge:features.fileBridge??null,workspaceBridge:features.workspaceBridge??null,parentProof:features.parentProof??null,hostDigest:features.hostDigest??null,quickTools:features.quickTools??null},
  permissionsSeparate:true,redacted:true};
}
async function updatePanel(tab){
 try{await behavior.apply(tab);}catch{}
}
chrome.storage.onChanged.addListener((changes,area)=>{if(area==='local'&&changes.browserBehavior)behavior.refreshTabs().catch(()=>{});});
chrome.permissions.onAdded.addListener(()=>behavior.refreshTabs().catch(()=>{}));
chrome.tabs.onUpdated.addListener((id,info,tab)=>{if(info.status==='complete'||info.url)updatePanel(tab);});
chrome.tabs.onActivated.addListener(async({tabId})=>{try{await updatePanel(await chrome.tabs.get(tabId));}catch{}});
let siteRecordQueue=Promise.resolve();
function rememberSite(tabId,platform,documentId){
 const write=siteRecordQueue.then(async()=>{const old=(await chrome.storage.session.get('siteDocuments')).siteDocuments??[];
  const valid=old.filter(r=>Number.isInteger(r.tabId)&&platforms[r.platform]&&r.tabId!==tabId).slice(-63);
  valid.push({tabId,platform,documentId});await chrome.storage.session.set({siteDocuments:valid});});
 siteRecordQueue=write.catch(()=>{});return write;
}
chrome.permissions.onRemoved.addListener(async removed=>{
 await behavior.refreshTabs().catch(()=>{});
 await siteRecordQueue;
 const origins=removed.origins??[],saved=(await chrome.storage.session.get('siteDocuments')).siteDocuments??[];
 const revoked=saved.filter(r=>platforms[r.platform]&&origins.includes(platforms[r.platform].origin));
 for(const record of revoked){try{await chrome.tabs.sendMessage(record.tabId,{op:'flyDisposePlatform'},{frameId:0});}catch{}}
 await chrome.storage.session.set({siteDocuments:saved.filter(r=>!revoked.includes(r))});
});
chrome.tabs.onRemoved.addListener(id=>{siteRecordQueue=siteRecordQueue.then(async()=>{
 behavior.forget(id);
 const saved=(await chrome.storage.session.get('siteDocuments')).siteDocuments??[];
 await chrome.storage.session.set({siteDocuments:saved.filter(r=>r.tabId!==id)});
}).catch(()=>{});});
