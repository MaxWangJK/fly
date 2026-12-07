import {ui} from './ui-language.js';
import {StreamSha256} from './file-transfer.js';
const n=(tag,text)=>{const e=document.createElement(tag);if(text!=null)e.textContent=text;return e;};
const b=(text,run)=>{const e=n('button',text);e.type='button';e.addEventListener('click',run);return e;};
const mimes={png:'image/png',jpg:'image/jpeg',jpeg:'image/jpeg',gif:'image/gif',webp:'image/webp',wav:'audio/wav',mp3:'audio/mpeg'};
const hash=bytes=>new StreamSha256().update(bytes).digest();
// Optional independent media. No microphone or chat-media downloader.
export class MediaTools{
 constructor(root,{rpc,onText}={}){
  this.root=root;this.rpc=rpc;this.onText=onText;this.generation=0;this.job=null;this.running=false;this.busy=false;
  this.fileInput=n('input');this.fileInput.type='file';this.fileInput.accept='.png,.jpg,.jpeg,.gif,.webp,.wav,.mp3';this.fileInput.setAttribute('aria-label',ui('Selected media / 选择媒体'));this.fileInput.addEventListener('change',()=>this.choose(this.fileInput.files[0]));
  this.status=n('p');this.status.setAttribute('role','status');this.localPreview=n('div');this.localPreview.className='mt-preview';this.models=n('select');this.models.setAttribute('aria-label',ui('Media model / 媒体模型'));this.input=n('textarea');this.input.maxLength=2000;this.input.rows=2;this.input.placeholder=ui('Describe the image / extract visible specifications / translate visible text. No guessing. / 图片说明、可见规格、图片文字翻译，请勿猜测。');this.input.setAttribute('aria-label','Media instruction');
  this.output=n('textarea');this.output.rows=7;this.output.maxLength=12000;this.output.setAttribute('aria-label',ui('Media result / 识别结果'));this.output.addEventListener('input',()=>this.dirty=true);this.preview=n('pre');this.preview.className='qt-preview';this.confirm=b(ui('Confirm one media request / 确认本次识别调用'),()=>this.safe(()=>this.start()));this.confirm.hidden=true;this.historyList=n('div');
  root.replaceChildren(n('p',ui('Image & voice · 图片与语音')),n('small',ui('Independent selected-file mode. Model capability is checked; real Provider media quality is unverified. No chat history, recording or automatic sending. / 仅处理所选文件，真实服务商效果未验证，不录音、不读取聊天、不自动发送。')),this.fileInput,this.localPreview,this.status,b(ui('Load configured media models / 加载媒体模型'),()=>this.safe(()=>this.loadModels())),this.models,this.input,b(ui('Import selected file locally / 将所选文件存到本机AI附件'),()=>this.safe(()=>this.upload())),b(ui('Preview model request / 预览模型请求'),()=>this.safe(()=>this.prepare())),this.preview,this.confirm,b(ui('Cancel / 取消'),()=>this.cancel()),this.output,b(ui('Copy / 复制'),()=>this.safe(async()=>{if(this.output.value)await navigator.clipboard.writeText(this.output.value);})),b(ui('Translate / refine transcript / 翻译或润色转写文字'),()=>{if(this.output.value)this.onText?.(this.output.value);}),b(ui('Local media history / 本机媒体历史'),()=>this.safe(()=>this.history())),b(ui('Remove unused imported file / 删除未使用的导入附件'),()=>this.safe(()=>this.removeAsset())),this.historyList);
  for(const e of [this.models,this.input])e.addEventListener('input',()=>this.invalidate());
 }
 async safe(fn){if(this.busy)return;this.busy=true;try{await fn();}catch(e){this.status.textContent=e.message;}finally{this.busy=false;}}
 invalidate(){this.generation++;this.plan=null;this.confirm.hidden=true;}
 async choose(file){
  this.cancel();if(this.asset&&!this.job)this.rpc('media.asset_delete',{assetId:this.asset.id,confirmed:true}).catch(()=>{});this.asset=null;this.job=null;this.file=file;this.output.value='';this.localPreview.replaceChildren();if(this.url)URL.revokeObjectURL(this.url);this.url=null;if(!file)return;
  this.mime=mimes[file.name.split('.').pop().toLowerCase()];if(!this.mime||file.size>7*1024*1024||file.size<1){this.file=null;this.status.textContent=ui('Supported: PNG/JPEG/GIF/WebP or WAV/MP3, up to 7 MiB and audio up to 5 min. / 支持以上格式，最大7MiB，音频最长5分钟。');return;}
  this.url=URL.createObjectURL(file);const preview=n(this.mime.startsWith('image/')?'img':'audio');preview.src=this.url;if(preview.tagName==='AUDIO'){preview.controls=true;preview.preload='metadata';}else preview.alt=file.name;this.localPreview.append(preview,n('small',`${file.name} · ${(file.size/1024).toFixed(1)} KiB · local preview only / 仅本地预览`));this.status.textContent=ui('Not sent to any model / 尚未发送给模型');
  if(this.catalog)this.populateModels();
 }
 async loadModels(){const rev=this.generation,data=await this.rpc('media.models');if(rev!==this.generation)return;this.catalog=data;this.populateModels();this.status.textContent=this.models.options.length?ui('Registered capability; live quality remains unverified / 已登记能力，真实效果未验证'):ui('Configure a capable model in Fly Desktop / 请在桌面配置支持的模型');}
 populateModels(){
  this.models.replaceChildren();for(const m of this.catalog.models){const cap=this.mime?.startsWith('audio/')?'speechRecognition':'imageInput';if(!m.capabilities?.includes(cap))continue;const o=n('option',`${m.provider} · ${m.id}`);o.value=JSON.stringify({provider:m.provider,model:m.id});this.models.append(o);}
  const route=this.catalog.routes?.[this.mime?.startsWith('audio/')?'speech_recognition':'image_understanding'];if(route){const o=[...this.models.options].find(o=>{const m=JSON.parse(o.value);return m.provider===route.provider&&m.model===route.model;});if(o)this.models.value=o.value;}
 }
 async upload(){
  if(!this.file)throw Error(ui('Select a supported file / 请先选择支持的文件'));if(this.asset)return;
  if(!confirm(ui('Save only this selected file to the local Fly AI attachment store? No model call yet. / 仅将所选文件存入本机 AI 附件，不调用模型？')))return;
  const rev=this.generation,file=this.file,digest=new StreamSha256();for(let off=0;off<file.size;off+=16384){if(rev!==this.generation)return;digest.update(new Uint8Array(await file.slice(off,off+16384).arrayBuffer()));}
  const requestId=crypto.randomUUID();const created=await this.rpc('media.upload_create',{requestId,name:file.name,mime:this.mime,size:file.size,checksum:digest.digest(),confirmed:true});this.uploadId=created.uploadId;
  try{for(let off=created.offset;off<file.size;off+=16384){if(rev!==this.generation)return;const bytes=new Uint8Array(await file.slice(off,off+16384).arrayBuffer());await this.rpc('media.upload_chunk',{uploadId:this.uploadId,offset:off,data:btoa(String.fromCharCode(...bytes)),checksum:hash(bytes)});if(rev===this.generation)this.status.textContent=`Importing locally / 本机导入 ${Math.round((off+bytes.length)/file.size*100)}%`;}
   if(rev!==this.generation)return;const asset=await this.rpc('media.upload_finish',{uploadId:this.uploadId});this.uploadId=null;if(rev!==this.generation){await this.rpc('media.asset_delete',{assetId:asset.id,confirmed:true}).catch(()=>{});return;}this.asset=asset;this.status.textContent=ui('Saved locally; no model request / 已保存到本机，尚未调用模型');
  }finally{if(this.uploadId){await this.rpc('media.upload_cancel',{uploadId:this.uploadId}).catch(()=>{});this.uploadId=null;}}
 }
 async prepare(){
  if(!this.asset||!this.models.value)throw Error(ui('Import the file and choose a capable model first / 请先导入文件并选择支持的模型'));this.invalidate();const rev=this.generation;
  const p=await this.rpc('media.preview',{assetId:this.asset.id,...JSON.parse(this.models.value),task:this.mime.startsWith('audio/')?'speech_recognition':'image_understanding',input:this.input.value});if(rev!==this.generation)return;
  this.plan={...p,generation:rev,requestId:crypto.randomUUID()};this.preview.textContent=`${p.provider} · ${p.model}\n${p.baseUrl}\n${p.asset.name} · ${p.asset.size} bytes\n${p.input}\n1 request · cost unknown · real media quality unverified / 1次调用，费用未知，真实效果未验证`;this.confirm.hidden=false;
 }
 async start(){
  const p=this.plan;if(!p||p.generation!==this.generation)return;if(!confirm(ui('Send only the selected file and instruction to this model? Cost is unknown; the Provider may bill. / 仅发送所选附件和要求给该模型？费用未知，可能产生费用。')))return;
  const rev=this.generation,expected=this.output.value;this.dirty=false;this.running=true;this.confirm.hidden=true;
  try{const data=await this.rpc('media.start',{previewId:p.previewId,requestId:p.requestId,confirmed:true,confirmBudget:true});if(rev!==this.generation){await this.rpc('media.cancel',{jobId:data.jobId}).catch(()=>{});return;}this.job=data.jobId;for(let i=0;i<240&&rev===this.generation;i++){const j=await this.rpc('media.job',{jobId:this.job});if(rev!==this.generation)return;this.status.textContent=j.status+' · '+(j.cost??ui('unknown cost / 费用未知'));if(!['queued','running'].includes(j.status)){this.display(j,expected);return;}await new Promise(r=>setTimeout(r,1000));}if(rev===this.generation)this.status.textContent=ui('Check local history. No automatic retry / 请查看本机历史，不自动重试');}finally{if(rev===this.generation)this.running=false;}
 }
 display(j,expected=this.output.value){if(!j.valid||typeof j.text!=='string'){this.status.textContent=j.error??ui('Source or permission changed; result unavailable / 来源或权限已变化，结果不可用');return;}if(!this.dirty&&this.output.value===expected)this.output.value=j.text;else this.status.textContent=ui('Your edit was kept. Copy a saved result from history after review / 已保留当前编辑，可核对后从历史采用结果');}
 async history(){const rev=this.generation,data=await this.rpc('media.history',{offset:0});if(rev!==this.generation)return;this.historyList.replaceChildren();for(const j of data.items){const row=n('div');row.className='qt-row';row.append(b(j.task+' · '+j.status,()=>this.safe(async()=>{const rev=this.generation,expected=this.output.value,result=await this.rpc('media.job',{jobId:j.id});if(rev===this.generation){this.job=j.id;this.display(result,expected);}})),b(ui('Delete result / 删除结果'),()=>this.safe(async()=>{if(confirm(ui('Delete this local media result and try to remove its unused attachment? Usage receipts remain. / 删除本机结果并清理未使用的附件，保留费用回执？'))){const r=await this.rpc('media.delete',{jobId:j.id,confirmed:true});if(r.assetId)await this.rpc('media.asset_delete',{assetId:r.assetId,confirmed:true}).catch(()=>{});await this.history();}})));this.historyList.append(row);}}
 async removeAsset(){if(!this.asset)return;if(confirm(ui('Remove this unused local AI attachment? The original file stays unchanged. / 删除这份未使用的本机 AI 附件？原文件保留。'))){await this.rpc('media.asset_delete',{assetId:this.asset.id,confirmed:true});this.asset=null;this.invalidate();this.status.textContent=ui('Local AI copy removed / 本机AI副本已移除');}}
 cancel(){this.invalidate();if(this.uploadId)this.rpc('media.upload_cancel',{uploadId:this.uploadId}).catch(()=>{});if(this.job&&this.running)this.rpc('media.cancel',{jobId:this.job}).catch(()=>{});this.running=false;}
 destroy(){this.cancel();this.localPreview.querySelector('audio')?.pause();if(this.url)URL.revokeObjectURL(this.url);this.root.replaceChildren();}
}
