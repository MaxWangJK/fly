// Opens the existing Desktop workspace. No file index or bytes enter this page.
export class DesktopFilesShortcut {
 constructor(root){
  this.root=root;const zh=navigator.language.startsWith('zh');root.replaceChildren();
  const title=document.createElement('h2');title.textContent=zh?'Fly 文件库':'Fly files';
  const note=document.createElement('p');note.textContent=zh?'打开桌面文件库，将文件直接拖到聊天窗口，核对后发送。':'Open your desktop files, drag them into the chat, then review and send.';
  const button=document.createElement('button');button.textContent=zh?'打开 Fly 文件库':'Open Fly files';const status=document.createElement('p');status.setAttribute('role','status');
  button.addEventListener('click',async()=>{button.disabled=true;try{const result=await chrome.runtime.sendMessage({op:'workspace',data:{view:'desktop_files_open'}});status.textContent=result?.state==='ready'?(zh?'正在打开桌面文件库…':'Opening desktop files…'):(zh?'请先打开完整新版 Fly，并在设置中启用浏览器连接。':'Open the complete updated Fly app and enable its browser connection in Settings.');}catch{status.textContent=zh?'无法连接 Fly，请打开桌面软件后重试。':'Cannot connect. Open Fly and retry.';}finally{button.disabled=false;}});
  root.append(title,note,button,status);
 }
 destroy(){this.root.replaceChildren();}
}

// Self-contained ISOLATED mount. Observes structure only, never chat contents.
export function mountWhatsAppFilesButton(enabled){
 const key='__flyDesktopFilesButton';globalThis[key]?.dispose();
 if(!enabled||location.origin!=='https://web.whatsapp.com')return;
 const zh=navigator.language.startsWith('zh'),mount=document.createElement('div');mount.dataset.flyDesktopFiles='';
 const shadow=mount.attachShadow({mode:'closed'}),style=document.createElement('style'),button=document.createElement('button');
 style.textContent=':host{all:initial;position:fixed;z-index:2147482900}:host([hidden]){display:none!important}button{font:600 12px system-ui;display:flex;align-items:center;gap:6px;padding:8px 12px;border:1px solid #9bb4a5;border-radius:10px;background:#f3f8f3;color:#183b32;box-shadow:0 2px 8px #10241f18;cursor:pointer}button:hover{background:#e6f1e8}button:focus-visible{outline:2px solid #256c50;outline-offset:2px}button:disabled{opacity:.65}';
 button.textContent=zh?'▱ Fly 文件库':'▱ Fly files';button.title=zh?'打开桌面文件库，拖拽文件到聊天窗口':'Open desktop files and drag into this chat';
 let disposed=false,timer,queued=false,reset;
 const update=()=>{queued=false;if(disposed)return;const footer=document.querySelector('#main footer')??document.querySelector('[role="main"] footer');const rect=footer?.getBoundingClientRect();mount.hidden=!rect||rect.width<100||rect.height<10;if(!mount.hidden){mount.style.right=`${Math.max(12,innerWidth-rect.right+16)}px`;mount.style.top=`${Math.max(8,rect.top-40)}px`;}};
 const schedule=()=>{if(!queued&&!disposed){queued=true;timer=setTimeout(update,250);}};
 button.addEventListener('click',async event=>{if(!event.isTrusted||disposed)return;button.disabled=true;try{const result=await chrome.runtime.sendMessage({op:'openDesktopFiles'});if(disposed)return;button.textContent=result?.state==='ready'?(zh?'已打开 Fly 文件库':'Opened Fly files'):(zh?'请先打开新版 Fly':'Open updated Fly first');}catch{if(!disposed)button.textContent=zh?'连接失败，请重试':'Connection failed · retry';}finally{if(!disposed){button.disabled=false;reset=setTimeout(()=>{button.textContent=zh?'▱ Fly 文件库':'▱ Fly files';},2500);}}});
 shadow.append(style,button);document.documentElement.append(mount);const observer=new MutationObserver(schedule);observer.observe(document.body,{childList:true,subtree:true});addEventListener('resize',schedule);addEventListener('scroll',schedule,true);
 const receive=(message,_sender,respond)=>{if(message?.op==='flyDesktopFilesReady')respond({ready:!disposed&&document.visibilityState==='visible'});if(message?.op==='flyDisposeDesktopFiles'||message?.op==='flyDisposePlatform')globalThis[key]?.dispose();};chrome.runtime.onMessage.addListener(receive);
 globalThis[key]={dispose(){disposed=true;observer.disconnect();clearTimeout(timer);clearTimeout(reset);removeEventListener('resize',schedule);removeEventListener('scroll',schedule,true);chrome.runtime.onMessage.removeListener(receive);mount.remove();delete globalThis[key];}};update();
}
