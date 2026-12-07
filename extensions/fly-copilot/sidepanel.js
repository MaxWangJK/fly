import {mountSiteConnections,mountCurrentSiteAccess,siteMessages} from './site-permissions.js';
import {mountBrowserPreferences} from './browser-preferences.js';
import {ScreenshotEditor} from './screenshot-editor.js';
import {platforms} from './platform-registry.js';
import {DesktopFilesShortcut} from './desktop-files.js';
import {QuickTools} from './quick-tools.js';
import {BusinessActions} from './business-actions.js';
import { labels as connectionLabels } from './bridge.js';
import { initializeCopilot } from './copilot-business.js';
import {localizeCopilot,translate} from './copilot-i18n.js';
localizeCopilot();

const byId = id => document.getElementById(id);
const zh=navigator.language.startsWith('zh');
byId('connection-label').textContent=zh?'正在连接':'Connecting';
byId('copilot-settings').querySelector('h2').textContent=zh?'设置':'Settings';
byId('show-customer').textContent=zh?'关联客户':'Link customer';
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
let sitesView;
let currentSiteView;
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
let servicePlatforms=[];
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
  const add=document.getElementById('add-crm');if(add)add.hidden=true;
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


// Display/preview without an identity anchor never creates a business context,
// writes chat history or accesses Memory/AI. Content stays in this panel only.
const temporaryPreview=document.createElement('section');temporaryPreview.className='panel';temporaryPreview.hidden=true;
byId('current-site-access').after(temporaryPreview);
function showTemporaryPreview(snapshot){
 temporaryPreview.replaceChildren();temporaryPreview.hidden=snapshot.state!=='chat_unverified';
 if(temporaryPreview.hidden)return;
 const note=document.createElement('p');note.textContent=translate('Chat title detected. Confirm identity through manual import before saving.');
 const button=document.createElement('button');button.textContent=navigator.language.startsWith('zh')?'临时预览当前可见消息':'Preview visible messages only';
 const text=document.createElement('pre');text.style.whiteSpace='pre-wrap';
 button.addEventListener('click',async()=>{button.disabled=true;try{
  const active=navigation,checked=await inspect('rendered');
  if(active!==navigation||checked.documentId!==snapshot.documentId||checked.tabId!==snapshot.tabId||checked.label!==snapshot.label||!['chat_unverified','chat_ready'].includes(checked.state))return;
  text.textContent=checked.messages?.map(m=>m.rawText).join('\n\n')||(navigator.language.startsWith('zh')?'没有可识别文字，请使用手动导入。':'No readable messages; use manual import.');
 }finally{button.disabled=false;}});
 temporaryPreview.append(note,button,text);
}

function useSnapshot(snapshot) {
  sitesView?.observe(snapshot);
  currentSiteView?.observe(snapshot);
  if (snapshot.state === 'chat_ready' && current && key(current) === key(snapshot)) {if(!credentials&&snapshot.publicContact&&!resolving)autoResolve();return;}
  resetBinding();
  current = snapshot.state === 'chat_ready' ? snapshot : undefined;
  byId('chat-title').textContent = current?.label ?? translate('Current chat');
  byId('platform-name').textContent=platforms[snapshot.platform]?.name??translate('Website connections');
  byId('hero-name').textContent=current?.label??snapshot.label??translate('Connect a chat');
  showTemporaryPreview(snapshot);
  byId('hero-binding').textContent=current?translate('Confirm identity'):translate('Local first · manual control');
  byId('chat-status').textContent = current
    ? (current.platform==='whatsapp'?'Confirm both phone numbers to look up this chat’s saved binding.':translate('Confirm the platform account and contact identifier manually.'))
    : siteMessages[snapshot.state] ?? labels[snapshot.state] ?? translate('The chat could not be detected.');
  byId('chat-status').textContent=translate(byId('chat-status').textContent);
  if(!current) byId('chat-status').closest('details').open=true;
  byId('binding').hidden = !current;
  for(const input of identity.querySelectorAll('input')){input.type=current?.platform==='whatsapp'?'tel':'text';input.placeholder=translate(current?.platform==='whatsapp'?'International phone number':'Manually verified account / thread identifier');}
  byId('account-label').textContent=translate(current?.platform==='whatsapp'?'Your WhatsApp account number':'Your verified platform account');
  byId('contact-label').textContent=translate(current?.platform==='whatsapp'?"Contact’s international number":'Verified contact / thread identifier');
  byId('identity-help').textContent=translate('Verify the account and contact yourself. Chat titles alone never establish identity.');
  identity.hidden = !!bindingAvailability || (!!current?.platform&&current.platform!=='whatsapp'&&!servicePlatforms.includes(current.platform));
  if (bindingAvailability) byId('binding-status').textContent = bindingAvailability;
  else if(identity.hidden)byId('binding-status').textContent=translate('Upgrade Fly Service to 1.7.0 for this platform.');
  byId('selected').disabled=byId('rendered').disabled=!!current?.manual;
  byId('preview-panel').hidden = !current;
  if(current?.publicContact&&!bindingAvailability)autoResolve();
}


let resolving=false;
const addCrm=document.createElement('button');addCrm.id='add-crm';addCrm.hidden=true;addCrm.textContent=zh?'添加到 Fly':'Add to Fly';byId('show-customer').after(addCrm);
addCrm.addEventListener('click',()=>autoResolve(false,true));
async function autoResolve(explicit=false,register=false){
 if(resolving)return false;resolving=true;
 try{
  if(explicit&&!current?.publicContact){const snap=await inspect('contact');useSnapshot(snap);}
  if(!current?.publicContact||bindingAvailability)return false;
  const expected=generation,snapshot=current;
  const stored=await chrome.storage.local.get('profile');
  if(!/^[a-f0-9]{32}$/.test(stored.profile??''))throw Error('browser_unpaired');
  const account=await fingerprint('fly-browser-account:'+stored.profile+':'+current.platform);
  let categoryId=null;
  if(register){
   if(!confirm(zh?`将 ${current.label} 添加到 Fly 客户？`:`Add ${current.label} to Fly CRM?`))return false;
   const options=await call('tools',{view:'actions.options',payload:{}});
   if(options.state!=='ready')throw Error(options.error??options.state);
   const categories=options.data.categories??[];
   const picker=document.createElement('dialog');picker.className='crm-picker';
   const title=document.createElement('h3');title.textContent=zh?'选择客户级别':'Customer category';
   const select=document.createElement('select'),fallback=document.createElement('option');fallback.value='';fallback.textContent=zh?'平台默认分类':'Platform default';select.append(fallback);
   for(const c of categories){const option=document.createElement('option');option.value=c.id;option.textContent=c.name;select.append(option);}
   const done=document.createElement('button'),cancel=document.createElement('button');done.textContent=zh?'添加':'Add';cancel.textContent=zh?'取消':'Cancel';picker.append(title,select,done,cancel);document.body.append(picker);
   const choice=await new Promise(resolve=>{done.onclick=()=>resolve(select.value);cancel.onclick=()=>resolve(null);picker.oncancel=e=>{e.preventDefault();resolve(null);};picker.showModal();});picker.remove();if(choice===null)return false;categoryId=choice||null;
  }
  if(generation!==expected||!await stillCurrent(expected))return false;
  const result=await call('workspace',{view:register?'chat_register':'chat_resolve',platform:snapshot.platform,account,contact:snapshot.publicContact,...(register?{confirmed:true,categoryId,command:crypto.randomUUID().replaceAll('-','')}:{})});
  if(generation!==expected||!await stillCurrent(expected))return false;
  if(result.state!=='ready')throw Error(result.error??result.state);
  credentials={platform:snapshot.platform,account:result.data.account,conversation:result.data.conversation};showBinding(result);return true;
 }catch(e){byId('business-status').textContent=e.message;return false;}finally{resolving=false;}
}

async function refreshChat() {
  if(current?.manual)return;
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
  if(current?.manual)return generation===expected;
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
  const customer = answer.data.customer??answer.data.contact;
  const automatic=!!current?.publicContact;
  identity.hidden=automatic;
  if(automatic)byId('chat-status').textContent=zh?'已识别联系人公开标识；本人平台账号尚未验证，更换账号后请重新核对。':'Public contact identifier found; your platform account is not verified. Reconfirm after switching accounts.';
  search.hidden = automatic||!canWrite;
  byId('unbind').hidden = automatic||!canWrite || (!customer && !answer.data.missingCustomer);
  byId('binding-status').textContent = answer.data.missingCustomer ? labels.customer_not_found
    : customer ? translate('Bound to Fly customer') : translate('No customer is bound.');
  if (!customer) return;
  byId('hero-binding').textContent=answer.data.customer?'CRM · '+customer.name:(zh?'未加入 CRM':'Not in CRM');
  byId('add-crm').hidden=!!answer.data.customer||!automatic||answer.data.ambiguous;
  if(answer.data.ambiguous)byId('binding-status').textContent=zh?'手机号对应多个客户，请在桌面修正重复号码':'Duplicate phone matches; resolve duplicates in Desktop';
  siteConnections.details.open=false;
  if(servicePlatforms.length){const expected=generation,expectedVersion=version;
    call('chat',{view:'chat_channels',...credentials,bindingVersion:version,payload:{}}).then(answer=>{
      if(generation!==expected||version!==expectedVersion||answer.state!=='ready')return;
      const label=document.createElement('dt'),channels=document.createElement('dd');label.textContent=translate('Linked channels');
      channels.textContent=[...new Set(answer.data.items.map(c=>platforms[c.platform]?.name??c.platform))].join(' · ');details.append(label,channels);
    });
  }
  document.dispatchEvent(new CustomEvent('fly:chat-context',{detail:{...current,...credentials,bindingVersion:version,customer,contextGeneration:generation}}));
  for (const [field, label] of Object.entries({ name:'Name', company_name:'Company', country:'Country',
    category:'Category', status:'Status', priority:'Priority', last_follow_up_at:'Last follow-up',
    next_follow_up_date:'Next follow-up', next_action:'Next action' })) {
    const value = customer[field];
    if (value == null || value === '') continue;
    const dt = document.createElement('dt');
    const dd = document.createElement('dd');
    dt.textContent = translate(label);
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
  const platform=current?.platform??'whatsapp';
  const account=platform==='whatsapp'?phone(inputs.get('account')):String(inputs.get('account')??'').trim();
  const contact=platform==='whatsapp'?phone(inputs.get('contact')):String(inputs.get('contact')??'').trim();
  if (!account || !contact || account.length>200 || contact.length>200) {
    byId('binding-status').textContent = translate(platform==='whatsapp'?'Enter two valid international phone numbers.':'Enter your verified account and contact identifiers (up to 200 characters).');
    return;
  }
  resetBinding();
  const active = generation;
  const [accountHash, conversation] = await Promise.all([
    fingerprint((platform==='whatsapp'?'fly-wa-account:':`fly-${platform}-account:`) + account), fingerprint((platform==='whatsapp'?'fly-wa-contact:':`fly-${platform}-contact:`) + account + ':' + contact),
  ]);
  if (active !== generation) return;
  credentials = { ...(platform!=='whatsapp'?{platform}:{}),account: accountHash, conversation };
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
  servicePlatforms=event.detail?.chatPlatforms??[];
  canWrite = event.detail?.scopes?.includes('chat.bindings.write') ?? false;
  const connected = event.detail?.state === 'connected';
  const connection = byId('connection-label');
  const needsUpdate=['host_update_required','service_update_required','version_mismatch'].includes(event.detail?.state);
  connection.textContent = zh?(connected?'已连接':needsUpdate?'需要更新':'未连接'):(connected?'Connected':needsUpdate?'Update':'Offline');
  connection.dataset.state=connected?'connected':event.detail?.state??'disconnected';
  connection.setAttribute('aria-label', translate(connected ? 'Fly connected' : 'Fly Service setup'));
  bindingAvailability = !connected ? (labels[event.detail?.state] ?? labels.browser_unpaired)
    : !event.detail.chatBindings ? 'Update Fly Desktop and Service to Stage 6A to enable chat bindings.'
    : !event.detail.scopes?.includes('chat.bindings.read') || !event.detail.scopes.includes('customers.read') ? labels.scope_required
    : '';
  identity.hidden = !!bindingAvailability || (!!current?.platform&&current.platform!=='whatsapp'&&!servicePlatforms.includes(current.platform));
  if (bindingAvailability) {
    resetBinding();
    byId('binding-status').textContent = bindingAvailability;
  } else if (identity.hidden) {
    byId('binding-status').textContent=translate('Upgrade Fly Service to 1.7.0 for this platform.');
  } else if (credentials) {
    bindingRequest('chat_lookup');
  } else {
    byId('binding-status').textContent = '';
    if(current?.publicContact)autoResolve();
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
byId('connection-label').addEventListener('click',()=>{byId('copilot-settings').open=!byId('copilot-settings').open;});
currentSiteView=mountCurrentSiteAccess(byId('current-site-access'),{refresh:tabChanged});
const siteConnections=mountSiteConnections(byId('site-connections'),{refresh:tabChanged});sitesView=siteConnections;
mountBrowserPreferences(byId('site-connections'));
window.addEventListener('pagehide',()=>siteConnections.destroy(),{once:true});
refreshChat();
setInterval(() => { if (!document.hidden) refreshChat(); }, 5000);
initializeCopilot({call,inspect,stillCurrent,getGeneration:()=>generation,crossPlatform:()=>servicePlatforms.length>0,ensureIdentity:()=>credentials?Promise.resolve(true):autoResolve(true)});

const filePicker=new DesktopFilesShortcut(document.getElementById('file-picker'));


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

byId('manual-start').addEventListener('click',()=>{
 const platform=byId('manual-platform').value;if(!platforms[platform])return;
 navigation++;useSnapshot({state:'chat_ready',platform,manual:true,label:translate('Manual imported conversation'),token:crypto.randomUUID(),tabId:0,documentId:'manual-'+crypto.randomUUID(),text:'',adapterVersion:'manual-import-v1'});
 document.querySelector('[data-tab=customer]').click();
 byId('chat-status').textContent=translate('Manual mode: verify account and contact, then bind a customer before importing.');
});
byId('manual-exit').addEventListener('click',()=>tabChanged());

const screenshotEditor=new ScreenshotEditor(byId('screenshot-editor'));
document.addEventListener('fly:chat-context',event=>screenshotEditor.setContext(event.detail));
async function consumeScreenshot(){
 const {screenshotIntent}=await chrome.storage.session.get('screenshotIntent');
 if(!screenshotIntent||screenshotIntent.windowId!==currentWindow)return;
 await chrome.storage.session.remove('screenshotIntent');
 const value=await call('takeScreenshot',{windowId:currentWindow});
 if(value?.state==='screenshot_ready')screenshotEditor.open(value.image);
}
chrome.storage.onChanged.addListener((changes,area)=>{if(area==='session'&&changes.screenshotIntent?.newValue)consumeScreenshot();});consumeScreenshot();
window.addEventListener('pagehide',()=>screenshotEditor.clear(),{once:true});

byId('show-customer').addEventListener('click',()=>{
 if(!current){byId('copilot-settings').open=true;byId('manual-settings').open=true;return;}
 document.querySelector('[data-tab="customer"]').click();identity.querySelector('input')?.focus();
});
for(const [mode,label] of [['translation',zh?'翻译':'Translate'],['writing_polish',zh?'润色':'Polish'],['phrases',zh?'话术':'Phrases'],['followup',zh?'跟进':'Follow-up']]){
 const button=document.createElement('button');button.textContent=label;
 button.addEventListener('click',()=>{
  if(mode==='followup'){document.querySelector('[data-tab="customer"]').click();byId('quick-actions').closest('details').open=true;byId('quick-actions').scrollIntoView({block:'start'});return;}
  const input=quickTools.text?.value??'';quickTools.invalidate();quickTools.mode=quickTools.modes.value=mode;quickTools.render();if(mode!=='phrases'&&quickTools.text)quickTools.text.value=input;
  document.querySelector('[data-tab="reply"]').click();
 });byId('copilot-shortcuts').append(button);
}
