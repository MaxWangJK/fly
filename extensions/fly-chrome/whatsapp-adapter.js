// Serialized by Chrome into an isolated world after the user clicks the
// toolbar action. Keep all site selectors and access here.
export function inspectWhatsApp(includeSelection) {
  if (location.origin !== 'https://web.whatsapp.com') return { state: 'unsupported_page' };
  const conversation = document.querySelector('#main');
  const header = conversation?.querySelector('header');
  const heading = header?.querySelector('span[title]');
  const label = (heading?.getAttribute('title') || heading?.textContent || '').trim().slice(0, 200);
  if (!label) return { state: 'no_chat' };
  const ids = globalThis.flyConversationHeaders ??= new WeakMap();
  if (!ids.has(heading)) ids.set(heading, crypto.randomUUID());
  const selection = window.getSelection();
  const text = includeSelection===true && selection?.anchorNode && selection.focusNode &&
    selection.rangeCount === 1 && conversation.contains(selection.anchorNode) &&
    conversation.contains(selection.focusNode)
    ? selection.toString().trim().slice(0, 12000) : '';
  const messages=[];
  if(includeSelection==='rendered') {
    let bytes=0;
    for(const node of [...conversation.querySelectorAll('[data-id]')].slice(-100)) {
      const content=node.querySelector('.copyable-text .selectable-text');
      const id=node.getAttribute('data-id');
      if(!content || !id || id.length>250 || !content.textContent?.trim()) continue;
      const rawText=content.textContent.trim().slice(0,8000);
      const size=new TextEncoder().encode(rawText).length+500;
      if(bytes+size>23000)break;bytes+=size;
      messages.push({platformMessageId:id,rawText,observedOrder:messages.length,direction:'unknown',timestamp:null,timestampPrecision:'unknown'});
      if(messages.length>=100) break;
    }
  }
  return { state: 'chat_ready', label, token: ids.get(heading), text,...(includeSelection==='rendered'?{messages}: {}) };
}

export function installWhatsAppShortcut() {
  if (location.origin !== 'https://web.whatsapp.com') return false;
  const header = document.querySelector('#main > header');
  if (!header) return false;
  if (header.querySelector('[data-fly-copilot-shortcut]')) return true;
  const mount = document.createElement('span');
  mount.dataset.flyCopilotShortcut = '';
  const shadow = mount.attachShadow({ mode: 'closed' });
  const style = document.createElement('style');
  style.textContent = ':host{display:inline-flex;margin-inline:6px}button{font:600 12px system-ui;border:1px solid #bbdcc8;background:#183b32;color:#fff;border-radius:12px;padding:5px 8px;cursor:pointer}';
  const open = document.createElement('button');
  open.type = 'button';
  open.textContent = 'Fly';
  open.setAttribute('aria-label', 'Open Fly Copilot');
  open.addEventListener('click', async event => {
    if (!event.isTrusted) return;
    try {
      const result = await chrome.runtime.sendMessage({ op: 'openCopilot' });
      if (result?.state !== 'opened') open.title = 'Open Fly from the Chrome toolbar';
    } catch {
      open.title = 'Open Fly from the Chrome toolbar';
    }
  });
  const dismiss = document.createElement('button');
  dismiss.type = 'button';
  dismiss.textContent = '×';
  dismiss.setAttribute('aria-label', 'Remove Fly shortcut');
  dismiss.addEventListener('click', event => { if (event.isTrusted) mount.remove(); });
  shadow.append(style, open, dismiss);
  header.append(mount);
  return true;
}
