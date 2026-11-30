import { validatePageRequest, decodeReply } from './bridge-protocol.js';
import { inspectWhatsApp, installWhatsAppShortcut } from './whatsapp-adapter.js';
import {capturePublicSelection} from './page-capture.js';

const hostName = 'com.flyproduct.workspace.dev';
const protocol = 1;
const trustedPages = new Set(['popup.html', 'sidepanel.html', 'workspace.html']);
const pending = new Map();
let port;
let profilePromise;
let chatPort;
let filePort;
let toolsPort;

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
 const opened=chrome.sidePanel.open({windowId:tab.windowId});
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
  const profile = await getProfile();
  if (pending.size >= 4) return { state: 'busy' };
  const current = connect();
  if(op==='chat' && chatPort!==current) {
    const features=await send('ping');
    if(features.chatHistory!==true || port!==current) return {state:'version_mismatch'};
    chatPort=current;
  }
  if(op==='files' && filePort!==current){const features=await send('ping');if(features.fileBridge!==1||port!==current)return {state:'version_mismatch'};filePort=current;}
  if(op==='tools' && toolsPort!==current){const features=await send('ping');if(features.quickTools!==1||port!==current)return {state:'version_mismatch'};toolsPort=current;}
  const id = randomId();
  return new Promise(resolve => {
    function finish(result) {
      clearTimeout(timer);
      pending.delete(id);
      resolve(result);
    }
    const timer = setTimeout(() => finish({ state: 'request_timeout' }),
      { ping: 2500, status: 6500, pair: 8000, workspace: 18000, chat:18000,files:18000,tools:18000 }[op]);
    pending.set(id, { finish, op, data });
    try {
      current.postMessage({ id, op, profile, protocol, ...(data ? { data } : {}) });
    } catch {
      clearPort(current, 'host_disconnected');
    }
  });
}

chrome.runtime.onMessage.addListener((message, sender, respond) => {
  if (message?.op === 'openCopilot') {
    if (sender.id !== chrome.runtime.id || sender.origin !== 'https://web.whatsapp.com' ||
        !sender.documentId || sender.frameId !== 0 || !sender.tab?.active ||
        !sender.url || new URL(sender.url).origin !== sender.origin) return false;
    chrome.sidePanel.open({ windowId: sender.tab.windowId }).then(
      () => respond({ state: 'opened' }), () => respond({ state: 'open_failed' }));
    return true;
  }
  if (sender.id !== chrome.runtime.id || sender.origin !== chrome.runtime.getURL('').slice(0, -1) ||
      ![...trustedPages].some(page => sender.url === chrome.runtime.getURL(page)) ||
      typeof message?.op !== 'string') return false;
  const page = new URL(sender.url).pathname.slice(1);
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
    if (!Number.isInteger(windowId) || windowId < 0 || ![true,false,'rendered'].includes(selection)) return false;
    inspectChat(windowId, selection).then(respond, () => respond({ state: 'page_permission' }));
    return true;
  }
  const input = validatePageRequest(page, message);
  if (input === false) return false;
  send(message.op, input).then(respond, () => respond({ state: 'host_disconnected' }));
  return true;
});
async function installShortcut(windowId) {
  const [tab] = await chrome.tabs.query({ active: true, windowId });
  if (tab?.id === undefined || !tab.url || new URL(tab.url).origin !== 'https://web.whatsapp.com') {
    return { state: 'unsupported_page' };
  }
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
  const [tab] = await chrome.tabs.query({ active: true, windowId });
  if (tab?.id === undefined) return { state: 'no_chat' };
  if (!tab.url) return { state: 'page_permission' };
  if (new URL(tab.url).origin !== 'https://web.whatsapp.com') return { state: 'unsupported_page' };
  const [snapshot] = await chrome.scripting.executeScript({
    target: { tabId: tab.id, frameIds: [0] }, func: inspectWhatsApp, args: [selection],
  });
  const [current] = await chrome.tabs.query({ active: true, windowId });
  if (current?.id !== tab.id || current.url !== tab.url || !snapshot?.documentId ||
      snapshot.frameId !== 0) return { state: 'stale_chat' };
  const result = snapshot.result;
  if (result?.state === 'no_chat') return { state: 'no_chat' };
  if (result?.state !== 'chat_ready' || typeof result.label !== 'string' || result.label.length > 200 ||
      typeof result.token !== 'string' || result.token.length !== 36 ||
      typeof result.text !== 'string' || result.text.length > 12000) return { state: 'unsupported_page' };
  if(result.messages!==undefined && (!Array.isArray(result.messages) || result.messages.length>100 ||
    new TextEncoder().encode(JSON.stringify(result.messages)).length>32000 ||
    result.messages.some(m=>typeof m.platformMessageId!=='string'||m.platformMessageId.length>250||typeof m.rawText!=='string'||m.rawText.length>8000)))return {state:'unsupported_page'};
  return { state: result.state, label: result.label, token: result.token, text: result.text,
    ...(Array.isArray(result.messages)?{messages:result.messages}:{}),
    tabId: tab.id, documentId: snapshot.documentId };
}
