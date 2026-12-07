import {ConnectionMonitor} from './connection-monitor.js';
import {translate} from './copilot-i18n.js';
const state = document.querySelector('#state');
const code = document.querySelector('#code');
const scopes = document.querySelector('#scopes');
const pair = document.querySelector('#pair');
const refresh = document.querySelector('#refresh');
const panel = document.querySelector('#panel');
export const labels = {
  connected: 'Connected to Fly Service.',
  unpaired: 'Browser profile is ready to pair.',
  pending: 'In Fly Desktop, open Local Service and approve the matching pairing code.',
  desktop_setup_required: 'Open Local Service settings in Fly Desktop and enable browser discovery.',
  discovery_credential_missing: 'In Fly Desktop, enable browser discovery again for the current workspace.',
  service_stopped: 'Fly Service is stopped. Open Fly Desktop and start the background service.',
  host_missing: 'Install the Fly Native Host for this extension.',
  host_disconnected: 'The Fly Native Host disconnected.',
  host_timeout: 'The Fly Native Host did not respond.',
  request_timeout: 'This request timed out. Refresh to retry.',
  service_unavailable: 'Fly Service is unavailable. Open Fly Desktop or retry the connection.',
  maintenance: 'Fly Service is in maintenance. Try again when it finishes.',
  version_mismatch: 'Update Fly Service and the Fly Native Host to compatible versions.',
  busy: 'The connection is busy. Try again.',
  authentication_failed: 'The browser installation could not be verified. Check the Fly components or use manual pairing.',
  disabled_by_user: 'This browser connection was revoked. Enable it again in Fly Desktop.',
  host_update_required: 'The registered Native Host is too old. Use the Fly component upgrade tool.',
  service_update_required: 'The running Fly Service lacks this capability. Save work and use the complete new Fly package.',
  invalid_response: 'Fly returned an invalid response. Recheck the connection; see component diagnostics.',
};
let pendingCode;
async function run(op) {
  if (refresh.disabled) return;
  state.textContent = 'Connecting to Fly…';
  pair.disabled = refresh.disabled = true;
  try {
    const result = await chrome.runtime.sendMessage({ op });
    pendingCode = result?.state === 'pending' ? result.code : undefined;
    state.textContent = translate(labels[result?.state] ?? labels.host_disconnected);
    code.hidden = !pendingCode;
    code.textContent = pendingCode ?? '';
    scopes.hidden = result?.state !== 'connected' || !result.scopes?.length;
    scopes.textContent = result?.state === 'connected' ? (result.scopes ?? []).join(' · ') : '';
    pair.hidden = result?.state === 'connected';
    document.dispatchEvent(new CustomEvent('fly:bridge', { detail: result }));
    return result;
  } catch {
    state.textContent = labels.host_disconnected;
    pendingCode = undefined;
    code.hidden = scopes.hidden = true;
    pair.hidden = false;
    document.dispatchEvent(new CustomEvent('fly:bridge', { detail: { state: 'host_disconnected' } }));
    return {state:'host_disconnected'};
  } finally {
    pair.disabled = refresh.disabled = false;
  }
}
pair.addEventListener('click', () => run('pair'));
const monitor=new ConnectionMonitor(()=>run('status'),{visible:()=>!document.hidden});
refresh.addEventListener('click', () => monitor.refresh(true));
document.addEventListener('visibilitychange',()=>{if(!document.hidden)monitor.refresh(true);});
window.addEventListener('pagehide',()=>monitor.dispose(),{once:true});
if (panel) {
  const currentWindow = await chrome.windows.getCurrent();
  // Opening the toolbar popup is an explicit user action. Prepare this tab
  // before the next click; ordinary tabs remain hidden on navigation/activation.
  const [popupTab]=await chrome.tabs.query({active:true,windowId:currentWindow.id});
  if(Number.isInteger(popupTab?.id))await chrome.sidePanel.setOptions({tabId:popupTab.id,path:'sidepanel.html',enabled:true}).catch(()=>{});
  const panelTarget=Number.isInteger(popupTab?.id)?{tabId:popupTab.id}:{windowId:currentWindow.id};
  panel.addEventListener('click', () => {
    chrome.sidePanel.open(panelTarget).catch(() => {
      state.textContent = 'Chrome could not open the side panel.';
    });
  });
  document.querySelector('#capture-screenshot')?.addEventListener('click',()=>{
    chrome.sidePanel.open(panelTarget).then(async()=>{const result=await chrome.runtime.sendMessage({op:'captureScreenshot',data:{windowId:currentWindow.id}});state.textContent=result?.state==='screenshot_ready'?translate('Review and crop in Fly before saving.'):translate('Click the Fly toolbar icon on the page and retry the screenshot.');}).catch(()=>{state.textContent=translate('Could not open Fly.');});
  });
  const shortcut = document.querySelector('#chat-shortcut');
  document.querySelector('#capture-page')?.addEventListener('click',()=>{
    // Keep open() in the direct gesture, before the asynchronous capture.
    chrome.sidePanel.open(panelTarget).then(async()=>{
      const result=await chrome.runtime.sendMessage({op:'capturePage',data:{windowId:currentWindow.id}});
      if(result?.state!=='capture_ready')state.textContent='Select public page text, click Fly, and retry / 请主动选择公开网页文字后重试';
    }).catch(()=>state.textContent='Could not open Fly / 无法打开 Fly');
  });
  const [tab] = await chrome.tabs.query({ active: true, windowId: currentWindow.id });
  if (shortcut && tab?.url && new URL(tab.url).origin === 'https://web.whatsapp.com') {
    shortcut.hidden = false;
    shortcut.addEventListener('click', async () => {
      const result = await chrome.runtime.sendMessage({ op: 'installChatShortcut', data: { windowId: currentWindow.id } });
      state.textContent = result?.state === 'shortcut_ready'
        ? 'Fly shortcut added to this page.' : 'Open a WhatsApp chat, then try again.';
    });
  }
}
if (state) queueMicrotask(() => monitor.refresh());
