import assert from 'node:assert/strict';
import { test } from 'node:test';
import { decodeReply, validatePageRequest } from '../bridge-protocol.js';
import { normalizeChatPreview } from '../chat-preview.js';
import { inspectWhatsApp } from '../whatsapp-adapter.js';

test('only side panel can submit a confirmed binding write', () => {
  const data = { view: 'chat_bind', account: '1'.repeat(32), conversation: '2'.repeat(32),
    command: '3'.repeat(32), version: 0, confirmed: true, customerId: 'synthetic' };
  assert.equal(validatePageRequest('workspace.html', { op: 'workspace', data }), false);
  assert.equal(validatePageRequest('sidepanel.html', { op: 'workspace', data: { ...data, confirmed: false } }), false);
  assert.deepEqual(validatePageRequest('sidepanel.html', { op: 'workspace', data }), data);
  assert.equal(validatePageRequest('https://web.whatsapp.com/', { op: 'workspace', data }), false);
});

test('pagination can read beyond 100 and rejects malformed server data', () => {
  for (const total of [0, 1, 100, 101, 1000]) {
    const sent = { view: 'customers', offset: 100, limit: 20 };
    const nextOffset = total === 1000 ? 120 : null;
    const data = { total, items: total > 100 ? [{ id: 'a', name: 'Test' }] : [], nextOffset };
    assert.deepEqual(decodeReply({ protocol: 1, state: 'ready', data }, 'workspace', sent, 1), { state: 'ready', data });
    assert.equal(decodeReply({ protocol: 1, state: 'ready', data: { ...data, nextOffset: 20 } }, 'workspace', sent, 1).state, 'invalid_response');
  }
});

test('manual preview leaves sender and time unknown and preserves literal text', () => {
  assert.deepEqual(normalizeChatPreview(' \r\n<img src=x>\r\n hello '), [
    { content: '<img src=x>', direction: null, timestamp: null },
    { content: 'hello', direction: null, timestamp: null },
  ]);
});

test('WhatsApp adapter separates same-name headings and only returns selected chat text on demand', () => {
  const heading = () => ({ getAttribute: () => 'John' });
  let active = heading();
  const inside = {};
  const outside = {};
  let focus = inside;
  const chat = {
    querySelector: () => ({ querySelector: () => active }),
    contains: node => node === inside,
  };
  globalThis.location = { origin: 'https://web.whatsapp.com' };
  globalThis.document = { querySelector: () => chat };
  globalThis.window = { getSelection: () => ({
    anchorNode: inside, focusNode: focus, rangeCount: 1, toString: () => 'Synthetic line',
  }) };
  assert.equal(inspectWhatsApp(false).text, '');
  assert.equal(inspectWhatsApp(true).text, 'Synthetic line');
  focus = outside;
  assert.equal(inspectWhatsApp(true).text, '');
  const before = inspectWhatsApp(false);
  active = heading();
  assert.equal(inspectWhatsApp(false).label, before.label);
  assert.notEqual(inspectWhatsApp(false).token, before.token);
  active = null;
  assert.equal(inspectWhatsApp(false).state, 'no_chat');
});

test('a timed-out workspace request does not disconnect or cancel its sibling', async () => {
  const posted = [], timers = new Map();
  let handlePage, handleReply, handleDisconnect, disconnected = 0;
  const native = {
    onMessage: { addListener: listener => { handleReply = listener; } },
    onDisconnect: { addListener: listener => { handleDisconnect = listener; } },
    postMessage: request => posted.push(request),
    disconnect: () => { disconnected++; },
  };
  const origin = 'chrome-extension://synthetic';
  const page = { id: 'synthetic', origin, url: origin + '/workspace.html' };
  globalThis.chrome = {
    runtime: {
      id: page.id, getURL: path => origin + '/' + path,
      onMessage: { addListener: listener => { handlePage = listener; } },
      connectNative: () => native,
    },
    storage: { local: { get: async () => ({ profile: '1'.repeat(32) }) } },
  };
  chrome.runtime.onInstalled={addListener:()=>{}};
  chrome.runtime.onStartup={addListener:()=>{}};
  chrome.storage.onChanged={addListener:()=>{}};
  chrome.sidePanel={setOptions:async()=>{}};
  chrome.contextMenus={onClicked:{addListener:()=>{}}};
  chrome.tabs={onUpdated:{addListener:()=>{}},onActivated:{addListener:()=>{}},onRemoved:{addListener:()=>{}}};
  chrome.permissions={onRemoved:{addListener:()=>{}},onAdded:{addListener:()=>{}}};
  await import('../background.js');
  const realSet = globalThis.setTimeout, realClear = globalThis.clearTimeout;
  let timerId = 0;
  globalThis.setTimeout = callback => { timers.set(++timerId, callback); return timerId; };
  globalThis.clearTimeout = id => timers.delete(id);
  try {
    const request = { op: 'workspace', data: { view: 'customers', query: '', offset: 0, limit: 20 } };
    assert.equal(handlePage(request, { ...page, origin: 'https://web.whatsapp.com' }, assert.fail), false);
    const first = new Promise(resolve => handlePage(request, page, resolve));
    const second = new Promise(resolve => handlePage(request, page, resolve));
    await new Promise(setImmediate);
    timers.get(1)();
    assert.deepEqual(await first, { state: 'request_timeout' });
    assert.equal(disconnected, 0);
    handleReply({ id: posted[0].id, protocol: 1, state: 'scope_required' });
    handleReply({ id: posted[1].id, protocol: 1, state: 'scope_required' });
    assert.deepEqual(await second, { state: 'scope_required' });
    const third = new Promise(resolve => handlePage(request, page, resolve));
    await new Promise(setImmediate);
    handleDisconnect();
    assert.deepEqual(await third, { state: 'host_disconnected' });
  } finally {
    globalThis.setTimeout = realSet;
    globalThis.clearTimeout = realClear;
  }
});

test('component capability failures, protocol incompatibility and invalid data remain distinct',()=>{
 assert.equal(decodeReply({protocol:2,state:'host_ready'},'ping',null,1).state,'version_mismatch');
 assert.equal(decodeReply({protocol:1,state:'service_update_required'},'files',{},1).state,'service_update_required');
 assert.equal(decodeReply({protocol:1,state:'host_ready',nativeHostVersion:'1.1.0',fileBridge:1},'ping',null,1).nativeHostVersion,'1.1.0');
 assert.equal(decodeReply({protocol:1,state:'scope_required'},'files',{},1).state,'scope_required');
});
