import {mountSiteConnections,siteMessages} from './site-permissions.js';
import {platforms} from './platform-registry.js';
import {FilePicker} from './file-picker.js';
import {QuickTools} from './quick-tools.js';
import {BusinessActions} from './business-actions.js';
import { labels as connectionLabels } from './bridge.js';
import { initializeCopilot } from './copilot-business.js';
import {localizeCopilot,translate} from './copilot-i18n.js';
localizeCopilot();

const byId = id => document.getElementById(id);
const identity = byId('identity');
const search = byId('search');
const labels = {
  ...connectionLabels,
  page_permission: 'Click the Fly icon in Chrome’s toolbar on this WhatsApp tab to grant access.',
  unsupported_page: 'Switch to WhatsApp Web to open a chat in Fly.',
  no_chat: 'Open a conversation in WhatsApp Web.',
  stale_chat: 'The active tab changed. Check the current chat again.',
  scope_required: 'Enable customer and chat binding permissions in Fly Desktop.',
  browser_unpaired: 'Pair the browser with Fly Desktop first.',
  binding_conflict: 'The binding changed. Confirm the current chat identity again.',
  customer_not_found: 'This Fly customer has been deleted or is unavailable.',
};
let currentWindow;
let current;
let credentials;
let version = 0;
let generation = 0;
let searchGeneration = 0;
let watching = false;
let navigation = 0;
let canWrite = false;
let bindingAvailability = 'Pair the browser with Fly Desktop to use customer bindings.';
let bridgeStamp;
const key = snap => [snap.platform,snap.documentGeneration,snap.tabId, snap.documentId, snap.token, snap.label].join('|');

function clearPreview() {
  byId('pasted').value = '';
  byId('preview-lines').replaceChildren();
  byId('preview-status').textContent = '';
}

function resetBinding() {
  document.dispatchEvent(new CustomEvent('fly:chat-context',{detail:null}));
  generation++;
  credentials = undefined;
  version = 0;
  identity.reset();
  search.reset();
  search.hidden = true;
  byId('unbind').hidden = true;
  for (const id of ['matches', 'customer-details', 'binding-status']) byId(id).replaceChildren();
  clearPreview();
}

async function call(op, data) {
  try { return await chrome.runtime.sendMessage({ op, data }) ?? { state: 'service_unavailable' }; }
  catch { return { state: 'service_unavailable' }; }
}

async function inspect(selection = false) {
  if (currentWindow === undefined) return { state: 'stale_chat' };
  return call('inspectChat', { windowId: currentWindow, selection });
}

function useSnapshot(snapshot) {
  if (snapshot.state === 'chat_ready' && current && key(current) === key(snapshot)) return;
  resetBinding();
  current = snapshot.state === 'chat_ready' ? snapshot : undefined;
  byId('chat-title').textContent = current?.label ?? translate('Current chat');
  byId('platform-name').textContent=platforms[snapshot.platform]?.name??translate('Website connections');
  byId('hero-name').textContent=current?.label??translate('Connect a chat');
  byId('hero-binding').textContent=current?translate('Confirm identity'):translate('Local first · manual control');
  byId('chat-status').textContent = current
    ? 'Confirm both phone numbers to look up this chat’s saved binding.'
    : siteMessages[snapshot.state] ?? labels[snapshot.state] ?? translate('The chat could not be detected.');
  byId('chat-status').textContent=translate(byId('chat-status').textContent);
  if(!current) byId('chat-status').closest('details').open=true;
  byId('binding').hidden = !current;
  identity.hidden = !!bindingAvailability;
  if (bindingAvailability) byId('binding-status').textContent = bindingAvailability;
  byId('preview-panel').hidden = !current;
}

async function refreshChat() {
  if (watching) return;
  watching = true;
  const request = navigation;
  try {
    const snapshot = await inspect();
    if (request === navigation) useSnapshot(snapshot);
  } finally {
    watching = false;
    if (request !== navigation) refreshChat();
  }
}

function tabChanged() {
  navigation++;
  useSnapshot({state:'stale_chat'});
  refreshChat();
}
async function fingerprint(value) {
  const result = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(value));
  return [...new Uint8Array(result).slice(0,16)].map(x => x.toString(16).padStart(2,'0')).join('');
}

function phone(value) {
  const cleaned = value.trim().replace(/[\s()-]/g, '');
  return /^\+?[1-9][0-9]{6,14}$/.test(cleaned) ? cleaned.replace(/^\+/, '') : null;
}

async function stillCurrent(expected) {
  const checked = await inspect();
  if (generation !== expected) return false;
  if (!current || checked.state !== 'chat_ready' || key(checked) !== key(current)) {
    useSnapshot(checked);
    return false;
  }
  return true;
}

function showBinding(answer) {
  const details = byId('customer-details');
  details.replaceChildren();
  if (answer.state !== 'ready') {
    byId('binding-status').textContent = labels[answer.state] ?? 'Could not read this binding. Refresh the Fly connection and retry.';
    search.hidden = byId('unbind').hidden = true;
    return;
  }
  version = answer.data.version;
  const customer = answer.data.customer;
  search.hidden = !canWrite;
  byId('unbind').hidden = !canWrite || (!customer && !answer.data.missingCustomer);
  byId('binding-status').textContent = answer.data.missingCustomer ? labels.customer_not_found
    : customer ? 'Bound to Fly customer' : 'No customer is bound.';
  if (!customer) return;
  document.dispatchEvent(new CustomEvent('fly:chat-context',{detail:{...current,...credentials,bindingVersion:version,customer,contextGeneration:generation}}));
  for (const [field, label] of Object.entries({ name:'Name', company_name:'Company', country:'Country',
    category:'Category', status:'Status', priority:'Priority', last_follow_up_at:'Last follow-up',
    next_follow_up_date:'Next follow-up', next_action:'Next action' })) {
    const value = customer[field];
    if (value == null || value === '') continue;
    const dt = document.createElement('dt');
    const dd = document.createElement('dd');
    dt.textContent = label;
    dd.textContent = typeof value === 'number' ? new Date(value * 1000).toLocaleDateString() : value;
    details.append(dt, dd);
  }
}

async function bindingRequest(view, parameters = {}) {
  if (!credentials) return;
  const active = ++generation;
  byId('matches').replaceChildren();
  if (!await stillCurrent(active)) return;
  const data = { view, ...credentials, ...parameters };
  if (view !== 'chat_lookup') Object.assign(data, {
    version, confirmed: true, command: crypto.randomUUID().replaceAll('-', ''),
  });
  const answer = await call('workspace', data);
  if (await stillCurrent(active)) showBinding(answer);
}

identity.addEventListener('submit', async event => {
  event.preventDefault();
  const inputs = new FormData(identity);
  const account = phone(inputs.get('account'));
  const contact = phone(inputs.get('contact'));
  if (!account || !contact) {
    byId('binding-status').textContent = 'Enter two valid international phone numbers.';
    return;
  }
  resetBinding();
  const active = generation;
  const [accountHash, conversation] = await Promise.all([
    fingerprint('fly-wa-account:' + account), fingerprint('fly-wa-contact:' + account + ':' + contact),
  ]);
  if (active !== generation) return;
  credentials = { account: accountHash, conversation };
  await bindingRequest('chat_lookup');
});

search.addEventListener('submit', async event => {
  event.preventDefault();
  if (!credentials) return;
  const active = generation;
  const searchId = ++searchGeneration;
  const query = new FormData(search).get('query').trim();
  const result = await call('workspace', { view: 'customers', query, offset: 0, limit: 12 });
  if (searchId !== searchGeneration || !await stillCurrent(active) || searchId !== searchGeneration) return;
  const matches = byId('matches');
  matches.replaceChildren();
  if (result.state !== 'ready' || !result.data.items.length) {
    byId('binding-status').textContent = labels[result.state] ?? (result.state === 'ready' ? 'No matching customers.' : 'Could not search customers.');
    return;
  }
  for (const customer of result.data.items) {
    const li = document.createElement('li');
    const button = document.createElement('button');
    button.textContent = [customer.name, customer.company_name, customer.country].filter(Boolean).join(' · ');
    button.addEventListener('click', () => {
      if (window.confirm(`Bind ${current.label} to ${customer.name}?`)) bindingRequest('chat_bind', { customerId: customer.id });
    });
    li.append(button);
    matches.append(li);
  }
  if (result.data.nextOffset !== null) byId('binding-status').textContent = 'Refine the search to see a specific customer.';
});
byId('unbind').addEventListener('click', () => {
  if (window.confirm(`Remove the saved customer binding for ${current.label}?`)) bindingRequest('chat_unbind');
});

byId('cancel').addEventListener('click', clearPreview);
byId('inspect').addEventListener('click', refreshChat);
document.addEventListener('fly:bridge', event => {
  const stamp=JSON.stringify([event.detail?.state,event.detail?.scopes,event.detail?.chatBindings]);
  if(stamp===bridgeStamp)return;
  bridgeStamp=stamp;
  canWrite = event.detail?.scopes?.includes('chat.bindings.write') ?? false;
  const connected = event.detail?.state === 'connected';
  const connection = byId('connection-label');
  connection.textContent = connected ? 'Fly connected' : 'Fly Service setup';
  if (!connected) connection.closest('details').open = true;
  bindingAvailability = !connected ? (labels[event.detail?.state] ?? labels.browser_unpaired)
    : !event.detail.chatBindings ? 'Update Fly Desktop and Service to Stage 6A to enable chat bindings.'
    : !event.detail.scopes?.includes('chat.bindings.read') || !event.detail.scopes.includes('customers.read') ? labels.scope_required
    : '';
  identity.hidden = !!bindingAvailability;
  if (bindingAvailability) {
    resetBinding();
    byId('binding-status').textContent = bindingAvailability;
  } else if (credentials) {
    bindingRequest('chat_lookup');
  } else {
    byId('binding-status').textContent = '';
  }
});
currentWindow = (await chrome.windows.getCurrent()).id;
chrome.tabs.onActivated.addListener(event => {
  if (event.windowId === currentWindow) tabChanged();
});
chrome.tabs.onUpdated.addListener((id, info, tab) => {
  if (tab.active && tab.windowId === currentWindow && ['loading','complete'].includes(info.status)) tabChanged();
});
chrome.tabs.onRemoved.addListener(id => {
  if (id === current?.tabId) tabChanged();
});
const siteConnections=mountSiteConnections(byId('site-connections'),{refresh:tabChanged});
window.addEventListener('pagehide',()=>siteConnections.destroy(),{once:true});
refreshChat();
setInterval(() => { if (!document.hidden) refreshChat(); }, 5000);
initializeCopilot({call,inspect,stillCurrent,getGeneration:()=>generation});

const filePicker=new FilePicker(document.getElementById('file-picker'),{verifyTarget:expected=>stillCurrent(expected.contextGeneration)});
document.addEventListener('fly:chat-context',e=>filePicker.setContext(e.detail));
document.querySelector('[data-tab=files]').addEventListener('click',()=>filePicker.load(0));
window.addEventListener('pagehide',()=>filePicker.destroy(),{once:true});

const quickTools=new QuickTools(document.getElementById('quick-tools'),{verifyContext:c=>stillCurrent(c.contextGeneration),onAdopt:text=>{const draft=byId('reply-draft');if(!draft.value||confirm('Replace the current Fly draft? / 替换当前 Fly 草稿？')){draft.value=text;draft.dispatchEvent(new Event('input',{bubbles:true}));}}});
document.addEventListener('fly:chat-context',e=>quickTools.setContext(e.detail));
window.addEventListener('pagehide',()=>quickTools.destroy(),{once:true});
async function consumeQuickIntent(){
 const {quickIntent}=await chrome.storage.session.get('quickIntent');
 if(!quickIntent||quickIntent.windowId!==currentWindow||Date.now()-quickIntent.at>60000)return;
 await chrome.storage.session.remove('quickIntent');
 const [tab]=await chrome.tabs.query({active:true,windowId:currentWindow});
 if(tab?.id!==quickIntent.tabId)return;
 document.querySelector('[data-tab=reply]').click();quickTools.intent(quickIntent);
}
chrome.storage.onChanged.addListener((changes,area)=>{if(area==='session'&&changes.quickIntent?.newValue)consumeQuickIntent();});
consumeQuickIntent();

const businessActions=new BusinessActions(document.getElementById('quick-actions'),{verifyContext:c=>stillCurrent(c.contextGeneration)});
const captureActions=new BusinessActions(document.getElementById('capture-actions'),{capture:true});
document.addEventListener('fly:chat-context',e=>businessActions.setContext(e.detail));
async function consumeCaptureIntent(){
 const {captureIntent}=await chrome.storage.session.get('captureIntent');if(!captureIntent||captureIntent.windowId!==currentWindow)return;
 await chrome.storage.session.remove('captureIntent');if(Date.now()-captureIntent.at>60000)return;
 const [tab]=await chrome.tabs.query({active:true,windowId:currentWindow});if(tab?.id!==captureIntent.tabId)return;
 document.querySelector('[data-tab=customer]').click();document.getElementById('capture-details').open=true;captureActions.intent(captureIntent);
}
chrome.storage.onChanged.addListener((changes,area)=>{if(area==='session'&&changes.captureIntent?.newValue)consumeCaptureIntent();});consumeCaptureIntent();
window.addEventListener('pagehide',()=>{businessActions.destroy();captureActions.destroy();},{once:true});
