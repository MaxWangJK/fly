const chatPlatforms=new Set(['whatsapp','messenger','facebook','facebook_business']);
import {preferenceViews,validPreferenceRequest,validPreferenceReply} from './workspace-preferences-protocol.js';
import {businessViews as workspaceBusinessViews,validBusinessRequest,validBusinessReply} from './workspace-business-protocol.js';
import {fileScopes,validFileRequest,validFileReply} from './file-protocol.js';
import {toolScopes,validToolRequest,validToolReply} from './tools-protocol.js';
const scopes = new Set(['orders.create','orders.update','orders.financial.read','workspace.business.read','customers.update','tasks.update','workspace.preferences.read','workspace.preferences.write','customers.read', 'tasks.read', 'orders.read', 'files.list',
  'chat.bindings.read', 'chat.bindings.write','chat.messages.read','chat.messages.write','chat.capture',
  'chat.analysis.read','chat.analysis.invoke','memory.read','memory.confirm','customers.followups.read',...fileScopes,...toolScopes]);
const states = new Set(['connected', 'unpaired', 'pending', 'maintenance', 'desktop_setup_required',
  'version_mismatch', 'service_unavailable', 'host_ready', 'ready', 'service_stopped',
  'discovery_credential_missing', 'scope_required', 'browser_unpaired', 'invalid_view',
  'invalid_page', 'invalid_query', 'invalid_request', 'binding_conflict', 'customer_not_found',
  'pairing_busy','busy','chat_error','host_update_required','service_update_required','invalid_response','authentication_failed','disabled_by_user','invalid_preferences','version_conflict','idempotency_conflict','preview_expired','not_found','invalid_field','invalid_date','unknown_field','customer_name_exists','order_number_exists','category_not_found','status_not_found','list_not_found']);
const businessViews = new Set(['chat_sources','chat_channels','history_status','history_messages','history_save','history_delete','analysis_models',
  'analysis_preview','analysis_start','analysis_job','analysis_history','analysis_cancel','analysis_delete','chat_memories','chat_memory_update','chat_customer','background_get','background_save','analysis_usage','analysis_compare','prompt_get','prompt_save','followup_create']);
const chatViews = new Set(['chat_lookup', 'chat_bind', 'chat_unbind', 'chat_resolve', 'chat_register']);
const listViews = new Set(['customers', 'followups', 'tasks', 'today', 'orders', 'files']);
const hex = /^[0-9a-f]{32}$/;
const textFields = new Set(['id','name','company_name','country','status','title','priority',
  'order_number','mime_type','updated_at','category','next_action']);
const integerFields = new Set(['next_follow_up_date','due_date','order_date','delivery_date',
  'file_size','last_follow_up_at']);

function validRow(row) {
  return row && typeof row.id === 'string' && Object.entries(row).every(([key, value]) =>
    ((textFields.has(key) && (value === null || (typeof value === 'string' && value.length <= 250))) ||
    (integerFields.has(key) && (value === null || Number.isSafeInteger(value)))));
}

export function validatePageRequest(page, message) {
  if (['status', 'pair', 'ping'].includes(message.op)) return undefined;
  if(message.op==='files') return validFileRequest(page,message.data);
  if(message.op==='tools') return validToolRequest(page,message.data);
  if(message.op==='chat') {
    const v=message.data;
    if(page!=='sidepanel.html' || !v || !businessViews.has(v.view) || (v.platform!==undefined&&!chatPlatforms.has(v.platform)) || !hex.test(v.account??'') || !hex.test(v.conversation??'') ||
      !Number.isSafeInteger(v.bindingVersion) || v.bindingVersion<1 || !v.payload || typeof v.payload!=='object' || Array.isArray(v.payload) ||
      new TextEncoder().encode(JSON.stringify(v)).length>32000 || Object.keys(v).some(k=>!['view','platform','account','conversation','bindingVersion','payload'].includes(k))) return false;
    return v;
  }
  if (message.op !== 'workspace' || !['workspace.html', 'sidepanel.html'].includes(page)) return false;
  const value = message.data ?? {};
  if(value.view==='desktop_files_open')return Object.keys(value).length===1?{view:'desktop_files_open'}:false;
  if(preferenceViews.has(value.view))return validPreferenceRequest(page,value);
  if(workspaceBusinessViews.has(value.view))return validBusinessRequest(page,value);
  const { view, query, offset, limit, account, conversation, version, command, confirmed, customerId } = value;
  if(['chat_resolve','chat_register'].includes(view)){
    if(page!=='sidepanel.html'||!chatPlatforms.has(value.platform)||!hex.test(value.account??'')||!value.contact||typeof value.contact!=='object'||
      Object.keys(value).some(k=>!['view','platform','account','contact','confirmed','categoryId','command'].includes(k))||
      Object.keys(value.contact).some(k=>!['kind','value','name'].includes(k))||!['phone','facebook_thread','facebook_profile'].includes(value.contact.kind)||
      typeof value.contact.value!=='string'||value.contact.value.length>180||typeof value.contact.name!=='string'||!value.contact.name||value.contact.name.length>200||
      (view==='chat_register'&&(value.confirmed!==true||!hex.test(value.command??'')||(value.categoryId!=null&&(typeof value.categoryId!=='string'||value.categoryId.length>128)))))return false;
    return value;
  }

  if (chatViews.has(view)) {
    if(value.platform!==undefined&&!chatPlatforms.has(value.platform))return false;
    const platform=value.platform===undefined?{}:{platform:value.platform};
    if (page !== 'sidepanel.html' || typeof account !== 'string' || typeof conversation !== 'string' ||
        !hex.test(account) || !hex.test(conversation)) return false;
    if (view === 'chat_lookup') return { view, ...platform, account, conversation };
    if (typeof command !== 'string' || !hex.test(command) || !Number.isSafeInteger(version) || version < 0 || confirmed !== true) return false;
    if (view === 'chat_bind' && (typeof customerId !== 'string' || !customerId || customerId.length > 128)) return false;
    return { view, ...platform, account, conversation, version, command, confirmed, ...(view === 'chat_bind' ? { customerId } : {}) };
  }
  if (!listViews.has(view) || (page === 'sidepanel.html' && view !== 'customers') ||
      typeof query !== 'string' || query.length > 120 || !Number.isSafeInteger(offset) ||
      offset < 0 || offset > 100000 || !Number.isSafeInteger(limit) || limit < 1 || limit > 20) return false;
  if(value.status!==undefined&&(view!=='orders'||typeof value.status!=='string'||value.status.length>128))return false;
  return { view, query, offset, limit,...(value.status!==undefined?{status:value.status}:{}) };
}

export function decodeReply(message, op, sent, protocol) {
  const invalid = { state: 'invalid_response' };
  if (message.protocol !== protocol) return {state:'version_mismatch'};
  if (!states.has(message.state)) return invalid;
  if (message.state === 'ready') {
    const data = message.data;
    if(op==='files') return validFileReply(sent?.view,data)?{state:'ready',data}:invalid;
    if(op==='tools') return validToolReply(sent?.view,data)?{state:'ready',data}:invalid;
    if(op==='chat') return validChatReply(sent?.view,data) ? {state:'ready',data}:invalid;
    if (op !== 'workspace' || !data) return invalid;
    if(sent.view==='desktop_files_open')return data.opened===true&&Object.keys(data).length===1?{state:'ready',data}:invalid;
    if(preferenceViews.has(sent.view))return validPreferenceReply(data)?{state:'ready',data}:invalid;
    if(workspaceBusinessViews.has(sent.view))return validBusinessReply(sent.view,data)?{state:'ready',data}:invalid;
    if (chatViews.has(sent.view)) {
      if(['chat_resolve','chat_register'].includes(sent.view)&&(!hex.test(data.account??'')||!hex.test(data.conversation??'')||typeof data.registered!=='boolean'))return invalid;
      return Number.isSafeInteger(data.version) && data.version >= 0 && typeof data.missingCustomer === 'boolean' &&
        (data.customer === null || validRow(data.customer)) ? { state: 'ready', data } : invalid;
    }
    return Array.isArray(data.items) && data.items.length <= sent.limit && data.items.every(validRow) &&
      Number.isSafeInteger(data.total) && data.total >= 0 &&
      (data.nextOffset === null || (Number.isSafeInteger(data.nextOffset) && data.nextOffset > sent.offset))
      ? { state: 'ready', data } : invalid;
  }
  if (message.state === 'pending' && !/^[A-F0-9]{8}$/.test(message.code)) return invalid;
  return { state: message.state,
    ...(message.state==='chat_error' && typeof message.error==='string' && /^[A-Z0-9_]{1,80}$/.test(message.error)?{error:message.error}:{}),
    ...(typeof message.nativeHostVersion==='string'&&/^\d+\.\d+\.\d+$/.test(message.nativeHostVersion)?{nativeHostVersion:message.nativeHostVersion}:{}),
    ...(message.fileBridge===1?{fileBridge:1}:{}),
    ...(message.quickTools===1?{quickTools:1}:{}),
    ...(message.workspacePreferences===1?{workspacePreferences:1}:{}),
    ...(message.workspaceBusiness===1?{workspaceBusiness:1}:{}),
    ...(message.workspaceBridge===1?{workspaceBridge:1}:{}),
    ...(['not_checked','verified','parent_not_chrome','signature_not_valid','signer_not_matched','inspection_timeout','inspection_failed'].includes(message.parentProof)||typeof message.parentProof==='string'&&/^inspection_(?:error\|[A-Za-z0-9_.,| -]{1,180}|failed_[A-Za-z]{1,64})$/.test(message.parentProof)?{parentProof:message.parentProof}:{}),
    ...(typeof message.hostDigest==='string'&&/^[0-9a-f]{64}$/.test(message.hostDigest)?{hostDigest:message.hostDigest}:{}),
    ...(Array.isArray(message.chatPlatforms)?{chatPlatforms:message.chatPlatforms.filter(p=>chatPlatforms.has(p))}:{}),
    ...(typeof message.serviceVersion==='string'&&/^\d+\.\d+\.\d+$/.test(message.serviceVersion)?{serviceVersion:message.serviceVersion}:{}),
    ...(message.chatHistory===true?{chatHistory:true}:{}),
    ...(message.chatBindings === true ? { chatBindings: true } : {}),
    ...(Array.isArray(message.scopes) ? { scopes: message.scopes.filter(scope => scopes.has(scope)) } : {}),
    ...(message.state === 'pending' ? { code: message.code } : {}),
  };
}

export function validChatReply(view,data) {
  if(!data || typeof data!=='object' || Array.isArray(data) || new TextEncoder().encode(JSON.stringify(data)).length>50000) return false;
  switch(view) {
    case 'chat_channels': return Array.isArray(data.items)&&data.items.length<=20&&data.items.every(c=>chatPlatforms.has(c.platform)&&Number.isSafeInteger(c.bindingVersion));
    case 'history_status': return Number.isSafeInteger(data.saved)&&data.saved>=0&&Number.isSafeInteger(data.pending)&&data.pending>=0&&Array.isArray(data.analysisCursors);
    case 'chat_sources': case 'history_messages': return Array.isArray(data.items)&&data.items.length<=30&&data.items.every(m=>typeof m.id==='string'&&Number.isSafeInteger(m.revision)&&m.message&&typeof m.message.rawText==='string');
    case 'history_save': return typeof data.sessionId==='string'&&Number.isSafeInteger(data.saved)&&Number.isSafeInteger(data.added)&&typeof data.gap==='boolean';
    case 'analysis_models': return Array.isArray(data.providers)&&Array.isArray(data.models);
    case 'analysis_usage': return data.byTask&&typeof data.byTask==='object'&&Array.isArray(data.localCacheHits);
    case 'analysis_compare': return data.left&&data.right&&Array.isArray(data.added)&&Array.isArray(data.removed);
    case 'prompt_get': case 'prompt_save': return Number.isSafeInteger(data.version)&&typeof data.text==='string';
    case 'followup_create':return typeof data.taskId==='string'&&typeof data.due==='string'&&data.confirmed===true;
    case 'background_get': case 'background_save': return typeof data.text==='string'&&data.text.length<=2000&&Number.isSafeInteger(data.version)&&data.version>=0;
    case 'analysis_preview': return data.cached===true?typeof data.jobId==='string':typeof data.previewId==='string'&&Number.isSafeInteger(data.selected)&&data.requests===1&&data.context&&Array.isArray(data.sources);
    case 'analysis_start': return typeof data.jobId==='string'&&typeof data.status==='string';
    case 'analysis_job': case 'analysis_cancel': return typeof data.id==='string'&&typeof data.status==='string'&&typeof data.valid==='boolean';
    case 'analysis_history': return Array.isArray(data.items)&&data.items.length<=30;
    case 'chat_memories': return Array.isArray(data.items)&&Number.isSafeInteger(data.total);
    case 'chat_customer': return data.customer&&typeof data.customer.id==='string'&&Array.isArray(data.followups)&&Array.isArray(data.orders)&&typeof data.followupsRestricted==='boolean'&&typeof data.ordersRestricted==='boolean';
    default: return 'deleted' in data || typeof data.id==='string';
  }
}
