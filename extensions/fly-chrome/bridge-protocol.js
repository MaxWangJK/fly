const scopes = new Set(['customers.read', 'tasks.read', 'orders.read', 'files.list',
  'chat.bindings.read', 'chat.bindings.write']);
const states = new Set(['connected', 'unpaired', 'pending', 'maintenance', 'desktop_setup_required',
  'version_mismatch', 'service_unavailable', 'host_ready', 'ready', 'service_stopped',
  'discovery_credential_missing', 'scope_required', 'browser_unpaired', 'invalid_view',
  'invalid_page', 'invalid_query', 'invalid_request', 'binding_conflict', 'customer_not_found',
  'pairing_busy']);
const chatViews = new Set(['chat_lookup', 'chat_bind', 'chat_unbind']);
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
  if (message.op !== 'workspace' || !['workspace.html', 'sidepanel.html'].includes(page)) return false;
  const value = message.data ?? {};
  const { view, query, offset, limit, account, conversation, version, command, confirmed, customerId } = value;
  if (chatViews.has(view)) {
    if (page !== 'sidepanel.html' || typeof account !== 'string' || typeof conversation !== 'string' ||
        !hex.test(account) || !hex.test(conversation)) return false;
    if (view === 'chat_lookup') return { view, account, conversation };
    if (typeof command !== 'string' || !hex.test(command) || !Number.isSafeInteger(version) || version < 0 || confirmed !== true) return false;
    if (view === 'chat_bind' && (typeof customerId !== 'string' || !customerId || customerId.length > 128)) return false;
    return { view, account, conversation, version, command, confirmed, ...(view === 'chat_bind' ? { customerId } : {}) };
  }
  if (!listViews.has(view) || (page === 'sidepanel.html' && view !== 'customers') ||
      typeof query !== 'string' || query.length > 120 || !Number.isSafeInteger(offset) ||
      offset < 0 || offset > 100000 || !Number.isSafeInteger(limit) || limit < 1 || limit > 20) return false;
  return { view, query, offset, limit };
}

export function decodeReply(message, op, sent, protocol) {
  const invalid = { state: 'version_mismatch' };
  if (message.protocol !== protocol || !states.has(message.state)) return invalid;
  if (message.state === 'ready') {
    const data = message.data;
    if (op !== 'workspace' || !data) return invalid;
    if (chatViews.has(sent.view)) {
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
    ...(message.chatBindings === true ? { chatBindings: true } : {}),
    ...(Array.isArray(message.scopes) ? { scopes: message.scopes.filter(scope => scopes.has(scope)) } : {}),
    ...(message.state === 'pending' ? { code: message.code } : {}),
  };
}
