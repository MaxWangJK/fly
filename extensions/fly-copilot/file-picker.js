import {FileReceiver,fileRpc,smallFileLimit} from './file-transfer.js';
const t=(en,zh)=>navigator.language.startsWith('zh')?zh:en;
const el=(tag,text,cls)=>{const n=document.createElement(tag);if(text!==undefined)n.textContent=text;if(cls)n.className=cls;return n;};
export const fileSize=bytes=>bytes<1024?`${bytes} B`:bytes<1048576?`${(bytes/1024).toFixed(1)} KB`:`${(bytes/1048576).toFixed(1)} MB`;
function folderArt(){const ns='http://www.w3.org/2000/svg',svg=document.createElementNS(ns,'svg');svg.setAttribute('viewBox','0 0 80 62');svg.setAttribute('aria-hidden','true');svg.classList.add('fp-folder-art');
 for(const [shape,attrs]of [['path',{d:'M3 12Q3 5 10 5H29L36 12H69Q77 12 77 20V51H3Z',fill:'currentColor',opacity:'.7'}],['rect',{x:'10',y:'17',width:'59',height:'32',rx:'4',fill:'#ffffff',opacity:'.9'}],['rect',{x:'7',y:'22',width:'65',height:'30',rx:'4',fill:'#ffffff',opacity:'.65'}],['path',{d:'M3 29Q3 24 9 24H71Q77 24 77 30V53Q77 59 70 59H10Q3 59 3 53Z',fill:'currentColor'}]]){const node=document.createElementNS(ns,shape);for(const [key,value]of Object.entries(attrs))node.setAttribute(key,value);svg.append(node);}return svg;}
let bridgeState;
document.addEventListener('fly:bridge',event=>{bridgeState=event.detail;});

/** One component for Workspace and Copilot; no second index or disk scanning. */
export class FilePicker {
 constructor(root,{rpc=fileRpc,context=null,verifyTarget=async()=>true}={}) {
  this.root=root;this.rpc=rpc;this.context=context;this.verifyTarget=verifyTarget;this.selected=new Map();this.thumbnails=new Map();this.view='all';this.path=[];this.query='';this.offset=0;this.nextOffset=null;this.generation=0;this.contextGeneration=0;this.disposed=false;this.queueStopped=false;this.mode='grid';this.scopes=new Set(bridgeState?.scopes??[]);this.thumbQueue=Promise.resolve();this.dialogs=new Set();
  this.onBridge=e=>{this.scopes=new Set(e.detail?.scopes??[]);if(e.detail?.state!=='connected'){this.stop();this.status(t('Connection lost. Choose files again after reconnecting.','连接已断开，重连后重新选择文件。'));}};
  document.addEventListener('fly:bridge',this.onBridge);
  this.build();
 }
 button(text,action,cls){const b=el('button',text,cls);b.type='button';b.addEventListener('click',()=>Promise.resolve(action()).catch(e=>this.status(e.message)));return b;}
 status(text){if(!this.disposed)this.message.textContent=text;}
 build(){
  const r=this.root;r.classList.add('fly-file-picker');r.replaceChildren();
  const heading=el('div',undefined,'fp-heading');const intro=el('div');intro.append(el('small',t('YOUR LIBRARY · LOCAL FIRST','你的文件库 · 本地优先')),el('h2',t('Files for your next conversation','让资料随沟通而来')));heading.append(intro);
  const modes=el('div',undefined,'fp-modes');for(const [mode,label] of [['grid',t('Grid','网格')],['list',t('List','列表')]]){const b=this.button(label,()=>{this.mode=mode;this.render();});b.setAttribute('aria-label',label);b.dataset.mode=mode;modes.append(b);}modes.append(this.button(t('Reload','刷新'),()=>this.load(0)));heading.append(modes);
  this.customer=el('p',undefined,'fp-customer');
  const search=el('form',undefined,'fp-search');this.input=el('input');this.input.type='search';this.input.maxLength=120;this.input.placeholder=t('Search files or existing tags','搜索文件名或已有标签');this.input.setAttribute('aria-label',this.input.placeholder);
  const submit=el('button',t('Search','搜索'));search.append(this.input,submit);search.addEventListener('submit',e=>{e.preventDefault();this.query=this.input.value.trim();this.load(0);});
  this.categories=el('div',undefined,'fp-categories');
  for(const [view,label] of [['all',t('All','全部')],['customer',t('Customer','当前客户')],['recent',t('Recent use','最近使用')],['favorites',t('Favorites','常用')],['image',t('Images','图片')],['document',t('Documents','文档')],['video',t('Videos','视频')],['product',t('Products','产品资料')]]){
   const b=this.button(label,()=>{if(view==='customer'&&!this.context)return this.status(t('Confirm a customer in Copilot first.','请先在 Copilot 确认并绑定客户。'));this.view=view;this.path=[];this.load(0);});b.dataset.category=view;this.categories.append(b);
  }
  this.breadcrumbs=el('nav',undefined,'fp-path');this.breadcrumbs.setAttribute('aria-label',t('File path','文件路径'));
  this.message=el('p',t('Load your library to begin.','加载文件库后开始选择。'),'fp-status');this.message.setAttribute('role','status');
  this.items=el('div',undefined,'fp-grid');
  const pages=el('div',undefined,'fp-pages');this.previous=this.button(t('Previous','上一页'),()=>this.load(Math.max(0,this.offset-20)));this.next=this.button(t('Next','下一页'),()=>this.load(this.nextOffset));pages.append(this.previous,this.next);
  this.summary=el('strong');this.progress=el('progress');this.progress.max=1;this.progress.value=0;this.progress.setAttribute('aria-label',t('File transfer progress','文件传输进度'));
  this.download=this.button(t('Download files','下载文件'),()=>this.transfer(),'fp-primary');
  this.stopButton=this.button(t('Stop','停止'),()=>this.stop());
  const bar=el('div',undefined,'fp-selection');this.bar=bar;bar.append(this.summary,this.button(t('Clear','清空'),()=>{this.selected.clear();this.render();}),this.download,this.stopButton,this.progress);
  this.queue=el('ul',undefined,'fp-queue');
  this.manual=el('details',undefined,'fp-manual');this.manual.append(el('summary',t('Add attachments safely','如何添加附件')),
   el('p',t('Download, review the file and target chat, then add it with the platform’s normal attachment picker. Fly never clicks Send. Attachment injection has not passed live account acceptance and is disabled.','先下载并核对文件及目标聊天，再使用平台原生附件按钮添加，最后由你点击发送。附件注入尚未通过真实账号验收，保持关闭。')));
  r.append(heading,this.customer,search,this.categories,this.breadcrumbs,this.message,this.items,pages,bar,this.queue,this.manual);this.renderSelection();
 }
 setContext(context){if(this.context===context)return;this.contextGeneration++;this.stop();for(const d of this.dialogs)d.close();this.context=context;this.selected.clear();this.queue.replaceChildren();this.progress.value=0;this.path=[];this.generation++;this.renderSelection();if(this.view==='customer')this.load(0);}
 async load(offset=0){
  if(this.disposed)return;for(const [key,value]of this.thumbnails)if(value===null)this.thumbnails.delete(key);const run=++this.generation;this.offset=offset;this.status(t('Loading local files…','正在读取本机文件…'));this.previous.disabled=this.next.disabled=true;
  try{
   const payload={offset,limit:20,query:this.query};
   if(this.view==='all'&&(!this.query||this.path.length))payload.folderId=this.path.at(-1)?.id??null;
   if(this.view==='customer'){if(!this.context)throw Error(t('Confirm a customer first.','请先确认客户。'));payload.customerId=this.context.customer.id;}
   if(['image','document','video','product'].includes(this.view))payload.type=this.view;
   const view=['favorites','recent'].includes(this.view)?this.view:'list';
   const data=await this.rpc(view,payload);let folders={items:[],nextOffset:null};
   if(this.view==='all'&&!this.query&&offset===0)folders=await this.rpc('folders',{parentId:this.path.at(-1)?.id??null,offset:0,limit:50});
   if(run!==this.generation||this.disposed)return;
   this.files=data.items;this.folders=folders.items;this.folderNext=folders.nextOffset;this.nextOffset=data.nextOffset;this.previous.disabled=offset===0;this.next.disabled=data.nextOffset===null;
   this.status(t(`${data.total} indexed files · no content downloaded`,`${data.total} 个索引文件 · 尚未下载内容`));this.render();
  }catch(e){if(run!==this.generation||this.disposed)return;this.files=[];this.folders=[];this.items.replaceChildren();this.status(this.error(e.message));}
 }
 error(code){return ({scope_required:t('Approve the corresponding file permission in Fly Desktop.','请在 Fly 桌面端授予对应文件权限。'),host_update_required:t('The registered Host lacks File Bridge. Use Fly’s component upgrade tool.','当前注册的 Host 缺少文件桥接，请使用 Fly 配套组件升级入口。'),service_update_required:t('The running Service lacks File Bridge. Save work and switch to the complete new Fly package.','正在运行的后台缺少文件桥接，请保存工作后切换到完整新版 Fly。'),version_mismatch:t('The connection protocol is incompatible. Check component versions.','连接协议不兼容，请检查组件版本。'),invalid_response:t('The file response could not be validated. Reconnect or copy diagnostics.','文件响应校验失败，请重新连接或复制诊断。'),host_missing:t('Open Fly and install its browser bridge.','请打开 Fly 并安装浏览器桥接。'),unpaired:t('Enable the browser connection in Fly Desktop.','请在 Fly 桌面端启用浏览器连接。'),service_stopped:t('Open Fly to start its background service.','请打开 Fly 启动后台服务。'),FILE_CONTENT_MISSING:t('The file is indexed but its local content is unavailable.','索引存在，但本机实体文件尚不可用。'),FILE_CHANGED:t('The source changed. Select its latest version again.','源文件已变化，请重新选择最新版。')})[code]??code;}
 render(){
  this.items.className=this.mode==='list'?'fp-list':'fp-grid';this.items.replaceChildren();
  this.categories.querySelectorAll('button').forEach(b=>b.setAttribute('aria-pressed',String(b.dataset.category===this.view)));
  this.root.querySelectorAll('[data-mode]').forEach(b=>b.setAttribute('aria-pressed',String(b.dataset.mode===this.mode)));
  this.breadcrumbs.replaceChildren(this.button(t('Home','主页'),()=>{this.path=[];this.view='all';this.load(0);}));
  for(const [index,folder]of this.path.entries())this.breadcrumbs.append(el('span','/'),this.button(folder.name,()=>{this.path=this.path.slice(0,index+1);this.load(0);}));
  for(const folder of this.folders??[]){const tile=this.button('',()=>{this.path.push(folder);this.load(0);},'fp-folder');tile.append(folderArt(),el('strong',folder.name));tile.title=folder.name;this.items.append(tile);}
  if(this.folderNext!==null&&this.folderNext!==undefined){this.items.append(this.button(t('More folders','更多文件夹'),async()=>{const data=await this.rpc('folders',{parentId:this.path.at(-1)?.id??null,offset:this.folderNext,limit:50});this.folders.push(...data.items);this.folderNext=data.nextOffset;this.render();}));}
  for(const file of this.files??[]){
   const tile=el('article',undefined,'fp-tile');tile.classList.toggle('is-selected',this.selected.has(file.id));
   const select=el('input');select.type='checkbox';select.checked=this.selected.has(file.id);select.setAttribute('aria-label',`${t('Select','选择')} ${file.name}`);
   const toggle=()=>{if(this.selected.has(file.id))this.selected.delete(file.id);else{if(this.selected.size>=20)return this.status(t('Select up to 20 files.','最多选择 20 个文件。'));this.selected.set(file.id,file);}this.render();};select.addEventListener('change',toggle);
   const visual=this.button('',toggle,'fp-visual');visual.setAttribute('aria-label',file.name);
   const thumb=this.thumbnails.get(`${file.id}:${file.version}`);
   if(thumb){const img=el('img');img.alt=file.name;img.src=thumb;visual.append(img);}else visual.append(el('span',file.mime.startsWith('image/')?'IMG':file.mime.startsWith('video/')?'▶':file.name.split('.').at(-1)?.slice(0,5).toUpperCase()||'FILE','fp-type'));
   const name=el('strong',undefined,'fp-name');if(file.name.length>18){name.append(el('span',file.name.slice(0,-9)),el('span',file.name.slice(-9)));}else name.textContent=file.name;name.title=file.name;
   const info=el('small',`${fileSize(file.size)}${file.customerName?` · ${file.customerName}`:''}`,'fp-meta');
   const favorite=this.button(file.favorite?'★':'☆',async()=>{const result=await this.rpc('favorite',{fileId:file.id,favorite:!file.favorite});file.favorite=result.favorite;this.render();},'fp-favorite');favorite.setAttribute('aria-label',t('Toggle favorite','收藏或取消收藏'));
   const details=this.button(t('Details','详情'),()=>this.details(file),'fp-detail');tile.append(select,visual,name,info,favorite,details);this.items.append(tile);
   if(!thumb&&file.mime.startsWith('image/')&&this.scopes.has('files.preview'))this.thumbnail(file);
  }
  if(!this.items.childElementCount)this.items.append(el('p',t('No files here. Try another folder or search.','这里没有文件，可切换目录或搜索。'),'fp-empty'));
  this.renderSelection();
 }
 async thumbnail(file){
  const key=`${file.id}:${file.version}`;if(this.thumbnails.has(key))return;this.thumbnails.set(key,null);
  if(this.thumbnails.size>60)this.thumbnails.delete(this.thumbnails.keys().next().value);
  const generation=this.generation;this.thumbQueue=this.thumbQueue.then(async()=>{if(this.disposed||generation!==this.generation)return;try{const result=await this.rpc('thumbnail',{fileId:file.id});if(this.disposed||generation!==this.generation||result.unavailable)return;this.thumbnails.set(key,`data:image/png;base64,${result.data}`);this.render();}catch{/* Browsing does not require previews. */}});
 }
 renderSelection(){this.customer.textContent=this.context?t(`For ${this.context.customer.name} · confirm the chat before attaching`,`当前客户：${this.context.customer.name} · 添加前核对聊天`):t('Workspace files · no target chat selected','工作台文件 · 未选择目标聊天');
  const size=[...this.selected.values()].reduce((n,f)=>n+f.size,0);this.summary.textContent=t(`${this.selected.size} selected · ${fileSize(size)}`,`已选 ${this.selected.size} 项 · ${fileSize(size)}`);this.download.disabled=this.selected.size===0||this.running;this.stopButton.disabled=!this.running;this.stopButton.hidden=!this.running;this.progress.hidden=!this.running;this.bar.hidden=this.selected.size===0&&!this.running;}
 async details(file){const generation=this.contextGeneration;const data=await this.rpc('metadata',{fileId:file.id});if(this.disposed||generation!==this.contextGeneration)return;const d=el('dialog',undefined,'fp-dialog');d.append(el('h2',data.name),el('p',`${data.mime} · ${fileSize(data.size)}`),el('p',data.customerName??t('My library','我的文件')),this.button(t('Copy file name','复制文件名'),()=>navigator.clipboard.writeText(data.name)),this.button(t('Close','关闭'),()=>d.close()));this.dialogs.add(d);document.body.append(d);d.addEventListener('close',()=>{this.dialogs.delete(d);d.remove();},{once:true});d.showModal();}
 async confirmFiles(files){
  const context=this.context;const d=el('dialog',undefined,'fp-dialog'),list=el('ul');for(const file of files)list.append(el('li',`${file.name} · ${fileSize(file.size)}${file.customerName?` · ${file.customerName}`:''}`));
  d.append(el('small',t('REVIEW BEFORE TRANSFER','传输前核对')),el('h2',context?t(`For ${context.customer.name}`,`目标：${context.customer.name}`):t('Download local copies','下载本地副本')));
  if(context)d.append(el('p',`WhatsApp · ${context.label??context.customer.name}`),el('p',t('Recheck your account and contact in the original chat. Preparing a download never sends it.','请再次核对原聊天中的账号和联系人，准备下载不会发送文件。')));
  d.append(list);
  const cross=files.some(f=>f.customerId&&context&&f.customerId!==context.customer.id);
  if(cross)d.append(el('p',t('Warning: some files belong to another customer. Verify the original owner and target; do not share another customer’s quote.','警告：部分文件属于其他客户，请核对原关联客户及目标，避免误发其他客户报价。'),'fp-warning'));
  const form=el('form');form.method='dialog';const cancel=el('button',t('Cancel','取消'));cancel.value='cancel';const ok=el('button',t('Confirm selected files','确认这些文件'));ok.value='confirm';form.append(cancel,ok);d.append(form);this.dialogs.add(d);document.body.append(d);
  const result=await new Promise(resolve=>{d.addEventListener('close',()=>resolve(d.returnValue==='confirm'),{once:true});d.showModal();});this.dialogs.delete(d);d.remove();return {confirmed:result,cross};
 }
 async transfer(){
  if(this.running)return;const files=[...this.selected.values()];if(!files.length)return;
  // File System Access must be requested during this explicit button gesture.
  // Large multi-file queues are split, avoiding multiple lost-gesture dialogs.
  let writer;
  if(files.some(f=>f.size>smallFileLimit)){
   if(files.length!==1||typeof showSaveFilePicker!=='function')return this.status(t('For large files, select one file and a supported save location, or locate it in Fly Desktop and add it manually.','大文件请单独选择并使用支持的保存位置，或在 Fly 桌面定位文件后手动添加。'));
   try{const handle=await showSaveFilePicker({suggestedName:files[0].name});writer=await handle.createWritable();}catch(e){return this.status(e.name==='AbortError'?t('Download cancelled.','已取消下载。'):e.message);}
  }
  const generation=this.contextGeneration,context=this.context;
  const confirmation=await this.confirmFiles(files);
  if(!confirmation.confirmed||generation!==this.contextGeneration){if(writer)await writer.abort();return;}
  if(context&&!await this.verifyTarget(context)){if(writer)await writer.abort();return this.status(t('The target chat changed. Confirm it again.','目标聊天已改变，请重新确认。'));}
  this.running=true;this.queueStopped=false;this.queue.replaceChildren();this.renderSelection();
  const target=context?{...(context.platform&&context.platform!=='whatsapp'?{platform:context.platform}:{}),account:context.account,conversation:context.conversation,bindingVersion:context.bindingVersion,customerId:context.customer.id,contextGeneration:context.contextGeneration,tabId:context.tabId,documentId:context.documentId}:null;
  try{
   for(const file of files){if(this.queueStopped||generation!==this.contextGeneration)break;const item=el('li',file.name);this.queue.append(item);const receiver=new FileReceiver(this.rpc);this.receiver=receiver;
    try{await receiver.receive(file,{target,crossCustomerConfirmed:confirmation.cross,writer,
     valid:()=>!this.queueStopped&&!this.disposed&&generation===this.contextGeneration,
     progress:p=>{this.progress.value=p.total?p.bytes/p.total:1;item.textContent=`${file.name} · ${p.phase} · ${fileSize(p.bytes)} / ${fileSize(p.total)}`;},
     accept:blob=>this.downloadBlob(blob,file.name,receiver.abort.signal)});
     item.textContent=`✓ ${file.name} · ${t('Downloaded; sending remains manual','已下载，发送仍需手动确认')}`;this.selected.delete(file.id);
    }catch(e){item.textContent=`${file.name} · ${this.error(e.message)} · ${t('Keep selected to retry','保留选择以重试')}`;}
   }
   if(generation!==this.contextGeneration||this.disposed)return;this.manual.open=true;this.status(t('Review the original chat and use its attachment picker. Nothing was sent by Fly.','请核对原聊天并用其附件按钮添加。Fly 没有发送任何内容。'));
  }finally{this.receiver=null;this.running=false;this.render();}
 }
 async downloadBlob(blob,name,signal){const url=URL.createObjectURL(blob);try{
  const id=await chrome.downloads.download({url,filename:name,saveAs:true,conflictAction:'uniquify'});
  await new Promise((resolve,reject)=>{let settled=false;const timer=setTimeout(()=>finish(Error('DOWNLOAD_TIMEOUT')),120000);const abort=()=>{chrome.downloads.cancel(id).catch(()=>{});finish(Error('FILE_CONTEXT_CHANGED_OR_CANCELLED'));};const changed=delta=>{if(delta.id===id&&delta.state?.current==='complete')finish();else if(delta.id===id&&delta.state?.current==='interrupted')finish(Error('DOWNLOAD_INTERRUPTED'));};const finish=error=>{if(settled)return;settled=true;clearTimeout(timer);signal?.removeEventListener('abort',abort);chrome.downloads.onChanged.removeListener(changed);error?reject(error):resolve();};chrome.downloads.onChanged.addListener(changed);signal?.addEventListener('abort',abort,{once:true});if(signal?.aborted)return abort();chrome.downloads.search({id}).then(([entry])=>{if(entry?.state==='complete')finish();else if(entry?.state==='interrupted')finish(Error('DOWNLOAD_INTERRUPTED'));},finish);});
 }finally{URL.revokeObjectURL(url);}}
 stop(){this.queueStopped=true;this.receiver?.cancel().catch(()=>{});}
 destroy(){this.disposed=true;this.generation++;this.contextGeneration++;this.stop();for(const d of this.dialogs)d.close();document.removeEventListener('fly:bridge',this.onBridge);this.thumbnails.clear();this.root.classList.remove('fly-file-picker');}
}
