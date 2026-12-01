const t=(en,zh)=>navigator.language.startsWith('zh')?zh:en;
const el=(tag,text)=>{const n=document.createElement(tag);if(text!==undefined)n.textContent=text;return n;};
const hash=async bytes=>[...new Uint8Array(await crypto.subtle.digest('SHA-256',bytes))].map(b=>b.toString(16).padStart(2,'0')).join('');
export function cropRectangle(width,height,values){
 const [x,y,w,h]=values.map(Number);
 if(![x,y,w,h].every(Number.isSafeInteger)||x<0||y<0||w<1||h<1||x+w>width||y+h>height||w>8192||h>8192||w*h>24000000)throw Error(t('Invalid crop bounds.','裁剪范围无效。'));
 return [x,y,w,h];
}
export class ScreenshotEditor{
 constructor(root){this.root=root;this.epoch=0;this.path=[];}
 setContext(context){if(this.context!==context){this.context=context;if(this.customerChoice?.checked){this.customerChoice.checked=false;this.status.textContent=t('Customer changed. Review the destination again.','客户已变化，请重新核对保存位置。');}if(this.customerChoice){this.customerChoice.disabled=!context;this.customerLabel.textContent=context?t(`Attach to ${context.customer.name}`,`保存为 ${context.customer.name} 的附件`):t('Bind a customer to attach this screenshot.','绑定客户后可保存为客户附件。');}}}
 async rpc(view,payload){const reply=await chrome.runtime.sendMessage({op:'tools',data:{view:'screenshots.'+view,payload}});if(reply?.state!=='ready')throw Error(reply?.error??reply?.state??'service_unavailable');return reply.data;}
 async folders(){
  const reply=await chrome.runtime.sendMessage({op:'files',data:{view:'folders',payload:{parentId:this.path.at(-1)?.id??null,offset:0,limit:50}}});
  if(reply?.state!=='ready')throw Error(reply?.error??reply?.state??'service_unavailable');
  this.folderList.replaceChildren();this.breadcrumb.textContent=t('Save in: Home','保存到：主页')+this.path.map(p=>' / '+p.name).join('');
  for(const folder of reply.data.items){const b=el('button',folder.name);b.type='button';b.onclick=()=>{this.path.push(folder);this.folders().catch(e=>this.status.textContent=e.message);};this.folderList.append(b);}
  if(reply.data.nextOffset!==null){const more=el('button',t('More folders','更多文件夹'));more.type='button';more.onclick=async()=>{const r=await chrome.runtime.sendMessage({op:'files',data:{view:'folders',payload:{parentId:this.path.at(-1)?.id??null,offset:reply.data.nextOffset,limit:50}}});if(r?.state!=='ready'){this.status.textContent=r?.state;return;}reply.data=r.data;more.remove();for(const f of r.data.items){const b=el('button',f.name);b.type='button';b.onclick=()=>{this.path.push(f);this.folders().catch(e=>this.status.textContent=e.message);};this.folderList.append(b);}if(r.data.nextOffset!==null)this.status.textContent=t('More than 100 folders: choose the destination in Fly after saving at Home.','文件夹超过 100 个，可先保存到主页后在 Fly 中移动。');};this.folderList.append(more);}
 }
 async open(url){
  this.clear();const epoch=this.epoch;this.root.hidden=false;this.path=[];
  this.root.append(el('h2',t('Review screenshot','核对截图')),el('p',t('Visible page only. Preview, crop, then explicitly save locally. Nothing is sent to AI.','仅当前可见页面。预览、裁剪并确认后保存到本机，不发送给 AI。')));
  this.status=el('p');this.status.setAttribute('role','status');this.root.append(this.status);
  const image=new Image();image.src=url;this.image=image;
  try{await image.decode();if(epoch!==this.epoch)return;if(image.width>8192||image.height>8192||image.width*image.height>24000000)throw Error(t('Screenshot is too large.','截图过大。'));
   const canvas=el('canvas');canvas.width=image.width;canvas.height=image.height;canvas.style.width='100%';canvas.style.height='auto';canvas.getContext('2d').drawImage(image,0,0);this.canvas=canvas;this.root.append(canvas);
   this.inputs=[];const bounds=el('div');bounds.className='actions';for(const [label,value]of [['X',0],['Y',0],[t('Width','宽'),image.width],[t('Height','高'),image.height]]){const l=el('label',label),input=el('input');input.type='number';input.min='0';input.value=value;input.style.width='65px';l.append(input);bounds.append(l);this.inputs.push(input);}this.root.append(bounds);
   const crop=el('button',t('Preview crop','预览裁剪'));crop.type='button';crop.onclick=()=>{try{const [x,y,w,h]=this.bounds();canvas.width=w;canvas.height=h;canvas.getContext('2d').drawImage(image,x,y,w,h,0,0,w,h);}catch(e){this.status.textContent=e.message;}};this.root.append(crop);
   const label=el('label',t('File name (.png)','文件名（.png）'));this.name=el('input');this.name.value='Fly-'+new Date().toISOString().replace(/[:.]/g,'-')+'.png';this.name.maxLength=200;label.append(this.name);this.root.append(label);
   this.breadcrumb=el('p');this.folderList=el('div');this.folderList.className='actions';const up=el('button',t('Parent folder','上级目录'));up.type='button';up.onclick=()=>{this.path.pop();this.folders().catch(e=>this.status.textContent=e.message);};const load=el('button',t('Choose local folder','选择本机文件夹'));load.type='button';load.onclick=()=>this.folders().catch(e=>this.status.textContent=e.message);this.breadcrumb.textContent=t('Save in: Home','保存到：主页');this.root.append(this.breadcrumb,load,up,this.folderList);
   const c=el('label');this.customerChoice=el('input');this.customerChoice.type='checkbox';this.customerChoice.disabled=!this.context;this.customerLabel=el('span',this.context?t(`Attach to ${this.context.customer.name}`,`保存为 ${this.context.customer.name} 的附件`):t('Bind a customer to attach this screenshot.','绑定客户后可保存为客户附件。'));c.append(this.customerChoice,this.customerLabel);this.root.append(c);
   const save=el('button',t('Confirm & save locally','确认并保存到本机'));save.type='button';save.className='primary';save.onclick=()=>this.save(save);const cancel=el('button',t('Discard screenshot','放弃截图'));cancel.type='button';cancel.onclick=()=>this.clear();this.root.append(save,cancel);this.root.scrollIntoView({block:'start'});
  }catch(e){if(epoch===this.epoch)this.status.textContent=e.message;}
 }
 bounds(){return cropRectangle(this.image.width,this.image.height,this.inputs.map(i=>i.value));}
 async save(button){
  const epoch=this.epoch,context=this.context;let upload;
  try{
   const name=this.name.value.trim();if(!name.toLowerCase().endsWith('.png')||/[\/\\<>:"|?*\x00-\x1f]/.test(name))throw Error(t('Use a valid PNG file name.','请输入有效的 PNG 文件名。'));
   const [x,y,w,h]=this.bounds();this.canvas.width=w;this.canvas.height=h;this.canvas.getContext('2d').drawImage(this.image,x,y,w,h,0,0,w,h);
   const blob=await new Promise(resolve=>this.canvas.toBlob(resolve,'image/png'));if(!blob||blob.size>7*1048576)throw Error(t('PNG must be at most 7 MB.','PNG 最大为 7 MB。'));
   const bytes=new Uint8Array(await blob.arrayBuffer()),customer=this.customerChoice.checked;
   if(customer&&!context)throw Error('customer_unbound');
   const payload={requestId:crypto.randomUUID(),name,size:bytes.length,checksum:await hash(bytes),confirmed:true};
   if(customer){payload.customerId=context.customer.id;payload.target={...(context.platform&&context.platform!=='whatsapp'?{platform:context.platform}:{}),account:context.account,conversation:context.conversation,bindingVersion:context.bindingVersion};}else payload.folderId=this.path.at(-1)?.id??null;
   if(epoch!==this.epoch)return;if(!confirm(t('Save this reviewed screenshot to the selected local destination?','将核对后的截图保存到所选本机位置？')))return;
   button.disabled=true;const created=await this.rpc('begin',payload);upload=created.uploadId;
   for(let offset=created.offset;offset<bytes.length;){if(epoch!==this.epoch||(customer&&this.context!==context))throw Error('stale_context');const chunk=bytes.slice(offset,offset+16384),result=await this.rpc('chunk',{uploadId:upload,offset,data:btoa(String.fromCharCode(...chunk)),checksum:await hash(chunk)});offset=result.offset;this.status.textContent=t(`Saving ${Math.round(offset/bytes.length*100)}%`,`正在保存 ${Math.round(offset/bytes.length*100)}%`);}
   if(epoch!==this.epoch||(customer&&this.context!==context))throw Error('stale_context');await this.rpc('save',{uploadId:upload,confirmed:true});upload=null;this.status.textContent=t('Saved in Fly files. No AI request was made.','已保存到 Fly 文件，未调用 AI。');
  }catch(e){if(epoch===this.epoch)this.status.textContent=e.message;}finally{if(upload)this.rpc('cancel',{uploadId:upload}).catch(()=>{});if(epoch===this.epoch)button.disabled=false;}
 }
 clear(){this.epoch++;if(this.image)this.image.src='';if(this.canvas){this.canvas.width=0;this.canvas.height=0;}this.image=this.canvas=this.customerChoice=this.customerLabel=null;this.root.replaceChildren();this.root.hidden=true;}
}
