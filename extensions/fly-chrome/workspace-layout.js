import {widgetIds,validPreferenceReply,validWorkspacePreferences} from './workspace-preferences-protocol.js';
const zh=navigator.language.startsWith('zh');
const t=(cn,en)=>zh?cn:en;
const names={overview:t('工作概览','Overview'),followups:t('客户跟进','Follow-ups'),today:t('今日任务','Today'),orders:t('订单','Orders'),files:t('文件','Files'),shortcuts:t('常用网站','Websites')};
function node(tag,text){const el=document.createElement(tag);if(text!==undefined)el.textContent=text;return el;}
export class WorkspaceLayout {
 constructor(dashboard){
  this.dashboard=dashboard;this.cards=new Map([...dashboard.querySelectorAll('[data-widget]')].map(el=>[el.dataset.widget,el]));
  this.version=0;this.value={widgets:widgetIds.map(id=>({id,size:id==='overview'?'wide':'normal',visible:true})),websites:[]};this.loaded=false;
  this.dialog=node('dialog');this.dialog.id='layout-editor';this.dialog.setAttribute('aria-label',t('编辑工作台','Edit Workspace'));
  const title=node('h2',t('让工作台适合你','Make it your workspace'));this.body=node('div');this.status=node('p');this.status.setAttribute('role','status');
  const actions=node('div');actions.className='actions';this.save=node('button',t('保存到本机 Fly','Save to local Fly'));const cancel=node('button',t('取消','Cancel')),reset=node('button',t('恢复默认布局','Reset layout'));
  actions.append(reset,cancel,this.save);this.dialog.append(title,this.body,this.status,actions);document.body.append(this.dialog);
  cancel.addEventListener('click',()=>this.dialog.close());reset.addEventListener('click',()=>{this.collect();this.draft.widgets=widgetIds.map(id=>({id,size:id==='overview'?'wide':'normal',visible:true}));this.renderEditor();});
  this.save.addEventListener('click',()=>this.persist());
 }
 async rpc(data){const result=await chrome.runtime.sendMessage({op:'workspace',data});if(result?.state!=='ready'||!validPreferenceReply(result.data))throw Error(result?.state??'invalid_response');return result.data;}
 async load(){
  if(this.dialog.open)return this.loaded;
  try{const result=await this.rpc({view:'workspace_preferences'});this.version=result.version;this.value=result.value;this.loaded=true;this.apply();return true;}
  catch(error){this.error=error.message;return false;}
 }
 apply(){
  for(const widget of this.value.widgets){const card=this.cards.get(widget.id);card.hidden=!widget.visible;card.classList.toggle('widget-wide',widget.size==='wide');this.dashboard.append(card);}
  const list=this.cards.get('shortcuts').querySelector('.shortcuts-list');list.replaceChildren();
  if(!this.value.websites.length)list.append(node('p',t('点击“编辑布局”添加常用网站。','Add your websites in Edit layout.')));
  for(const site of this.value.websites){const link=node('a'),icon=node('span',site.title.slice(0,1).toUpperCase());icon.className='site-initial';link.append(icon,node('span',site.title));link.href=site.url;link.target='_blank';link.rel='noopener noreferrer';link.title=site.url;list.append(link);}
 }
 async open(){
  const ready=await this.load();this.draft=structuredClone(this.value);this.renderEditor();
  this.status.textContent=ready?'':t('无法读取本机设置，请连接新版 Fly 并授予工作台权限。','Cannot load local settings. Connect updated Fly and grant Workspace permissions.');
  this.save.disabled=!ready;this.dialog.showModal();
 }
 collect(){
  if(!this.draft)return;
  for(const row of this.body.querySelectorAll('[data-layout-widget]')){const value=this.draft.widgets.find(w=>w.id===row.dataset.layoutWidget);value.visible=row.querySelector('input').checked;value.size=row.querySelector('select').value;}
  for(const row of this.body.querySelectorAll('[data-layout-site]')){const value=this.draft.websites.find(s=>s.id===row.dataset.layoutSite);value.title=row.querySelector('[name=siteTitle]').value.trim();value.url=row.querySelector('[name=siteUrl]').value.trim();}
 }
 renderEditor(){
  this.body.replaceChildren();let dragging;
  this.draft.widgets.forEach((widget,index)=>{
   const row=node('div');row.className='layout-row';row.dataset.layoutWidget=widget.id;row.draggable=true;
   const label=node('label'),visible=node('input');visible.type='checkbox';visible.checked=widget.visible;label.append(visible,document.createTextNode(names[widget.id]));
   const size=node('select');size.setAttribute('aria-label',t('卡片宽度','Card width'));
   for(const [value,text]of [['normal',t('标准','Normal')],['wide',t('宽卡片','Wide')]]){const option=node('option',text);option.value=value;size.append(option);}size.value=widget.size;
   const move=direction=>{this.collect();const target=index+direction;if(target<0||target>=this.draft.widgets.length)return;[this.draft.widgets[index],this.draft.widgets[target]]=[this.draft.widgets[target],this.draft.widgets[index]];this.renderEditor();this.body.querySelectorAll('[data-layout-widget]')[target].querySelector(direction<0?'button':'button:last-child').focus();};
   const up=node('button','↑'),down=node('button','↓');up.setAttribute('aria-label',t('上移','Move up'));down.setAttribute('aria-label',t('下移','Move down'));up.disabled=index===0;down.disabled=index===this.draft.widgets.length-1;up.addEventListener('click',()=>move(-1));down.addEventListener('click',()=>move(1));
   row.addEventListener('dragstart',event=>{if(event.target.closest('input,select')){event.preventDefault();return;}this.collect();dragging=index;event.dataTransfer.effectAllowed='move';event.dataTransfer.setData('text/plain',widget.id);});
   row.addEventListener('dragover',event=>{if(Number.isInteger(dragging))event.preventDefault();});row.addEventListener('drop',event=>{event.preventDefault();if(!Number.isInteger(dragging))return;const [moved]=this.draft.widgets.splice(dragging,1);this.draft.widgets.splice(index,0,moved);dragging=undefined;this.renderEditor();});row.addEventListener('dragend',()=>{dragging=undefined;});
   row.append(label,size,up,down);this.body.append(row);
  });
  this.body.append(node('h3',t('常用网站 · 最多 24 个','Websites · up to 24')));
  for(const site of this.draft.websites){const row=node('div');row.className='website-editor';row.dataset.layoutSite=site.id;const title=node('input'),url=node('input'),remove=node('button',t('移除','Remove'));
   title.name='siteTitle';title.value=site.title;title.maxLength=80;title.setAttribute('aria-label',t('网站名称','Website name'));url.name='siteUrl';url.value=site.url;url.maxLength=1000;url.type='url';url.setAttribute('aria-label',t('网站地址','Website URL'));
   remove.addEventListener('click',()=>{this.collect();this.draft.websites=this.draft.websites.filter(s=>s.id!==site.id);this.renderEditor();});row.append(title,url,remove);this.body.append(row);}
  const add=node('button',t('添加网站','Add website'));add.disabled=this.draft.websites.length>=24;add.addEventListener('click',()=>{this.collect();this.draft.websites.push({id:crypto.randomUUID(),title:'',url:'https://'});this.renderEditor();this.body.querySelector('.website-editor:last-of-type input')?.focus();});this.body.append(add);
 }
 async persist(){
  this.collect();this.save.disabled=true;this.status.textContent=t('正在保存…','Saving…');
  if(!validWorkspacePreferences(this.draft)){this.status.textContent=t('请检查网站名称与地址；地址过长或总配置过大时请缩短后重试。','Check website names and URLs. Shorten long URLs or an oversized configuration, then retry.');this.save.disabled=false;return;}
  try{const result=await this.rpc({view:'workspace_preferences_save',expectedVersion:this.version,value:this.draft});this.version=result.version;this.value=result.value;this.apply();this.dialog.close();}
  catch(error){this.status.textContent=error.message==='binding_conflict'?t('其他页面已修改布局。请先复制未保存的网站信息，再取消并重新打开编辑。','Layout changed in another page. Keep your unsaved website details, cancel and reopen the editor.'):t('保存失败，请检查网站地址及本机权限后重试。','Save failed. Check website URLs and local permissions, then retry.');}
  finally{this.save.disabled=false;}
 }
}
