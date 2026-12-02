import {platforms} from './platform-registry.js';
const zh=navigator.language.startsWith('zh'),t=(en,cn)=>zh?cn:en;
export const siteMessages={
 unsupported_page:t('Open a supported chat website. Quick tools remain available.','请打开受支持的聊天网站，独立工具仍可使用。'),
 site_permission_required:t('Allow access to this website below.','请在下方授权访问这个网站。'),
 site_permission_denied:t('Access was declined. You can grant it again when ready.','你未同意访问，可稍后主动授权。'),
 site_permission_restricted:t('Chrome blocked access. Check extension site access or browser policy.','Chrome限制了访问，请检查扩展站点访问或浏览器策略。'),
 adapter_unavailable:t('The page adapter could not initialize. Reload the page, then check again.','页面适配器初始化失败，请刷新原网页后重试。'),
 platform_structure_changed:t('This page layout is not recognized. Use selected text or manual import.','当前页面结构尚未兼容，请使用选中文字或手动导入。'),
 no_active_conversation:t('Open a conversation first.','请先打开一个聊天。'),
 login_required:t('Sign in to the website yourself, then recheck.','请自行登录网站后重新检查。'),
 page_loading:t('The page is loading. Check again after it finishes.','网页尚在加载，请稍后重新检查。'),
 ambiguous_conversation:t('Several chats are open. Focus the intended chat before checking.','打开了多个聊天，请先点击目标聊天输入框，再重新检查。'),
 group_unsupported:t('Group chat binding is unavailable; use manual text tools.','群聊关联暂不支持，可使用独立文本工具。'),
 stale_chat:t('The target page changed. Confirm it again.','目标网页已变化，请重新检查。')
};
export function mountSiteConnections(parent,{refresh=async()=>{}}={}){
 const details=document.createElement('details');details.className='site-connections';details.open=false;
 const title=document.createElement('summary');title.textContent=t('Website connections','网站连接');details.append(title);
 const note=document.createElement('p');note.textContent=t('Website access, Fly business permissions and AI permissions are separate. Messages are read only on request.','网站访问、Fly业务权限、AI授权相互独立。只在你主动操作时读取消息。');details.append(note);
 const rows=[];let observed;
 const error=document.createElement('p');error.setAttribute('role','status');
 for(const [id,spec]of Object.entries(platforms)){
  const row=document.createElement('div');row.className='site-row';const label=document.createElement('strong');label.textContent=spec.name;
  const status=document.createElement('small');const grant=document.createElement('button'),revoke=document.createElement('button'),open=document.createElement('button');
  grant.textContent=t(`Allow ${spec.name}`,`授权访问${spec.name}`);grant.setAttribute('aria-label',t(`Allow ${spec.name}`,`授权访问${spec.name}`));revoke.textContent=t('Revoke','撤销');open.textContent=t('Open website','打开网站');
  // request() is invoked synchronously inside the real click, before any await.
  grant.addEventListener('click',()=>{const request=chrome.permissions.request({origins:[spec.origin]});request.then(async allowed=>{error.textContent=allowed?'':siteMessages.site_permission_denied;await update();await refresh();}).catch(()=>{error.textContent=siteMessages.site_permission_restricted;});});
  revoke.addEventListener('click',()=>{if(!confirm(t(`Revoke Fly access to ${spec.name}? Existing local records remain.`,`撤销Fly对${spec.name}的访问？已有本地记录保留。`)))return;chrome.permissions.remove({origins:[spec.origin]}).then(async()=>{await update();await refresh();}).catch(()=>{error.textContent=siteMessages.site_permission_restricted;});});
  open.addEventListener('click',()=>chrome.tabs.create({url:spec.url}).catch(()=>{error.textContent=t('Chrome could not open this website.','Chrome无法打开该网站。');}));row.append(label,status,grant,revoke,open);details.append(row);rows.push({id,spec,status,grant,revoke});
 }
 const diagnose=document.createElement('button'),copy=document.createElement('button'),report=document.createElement('pre');
 diagnose.textContent=t('Diagnose current page','诊断当前网页');copy.textContent=t('Copy redacted diagnosis','复制脱敏诊断');let last;
 diagnose.addEventListener('click',async()=>{const {id}=await chrome.windows.getCurrent();last=await chrome.runtime.sendMessage({op:'diagnosePage',data:{windowId:id}});report.textContent=JSON.stringify(last,null,2);});
 copy.addEventListener('click',()=>{if(last)navigator.clipboard.writeText(JSON.stringify(last,null,2));});
 details.append(error,diagnose,copy,report);parent.append(details);
 async function update(){for(const r of rows){const allowed=await chrome.permissions.contains({origins:[r.spec.origin]});r.status.textContent=allowed?t('Website access granted','网站已授权'):t('Website access not granted','网站未授权');if(observed?.platform===r.id)r.status.textContent+=' · '+(observed.state==='chat_ready'?t('Chat detected; identity needs your confirmation','聊天已识别，身份仍需人工核对'):siteMessages[observed.state]??observed.state);r.grant.hidden=allowed;r.revoke.hidden=!allowed;}}
 const changed=()=>{update().catch(()=>{});refresh();};chrome.permissions.onAdded.addListener(changed);chrome.permissions.onRemoved.addListener(changed);update().catch(()=>{});
 return {details,update,observe(snapshot){observed=snapshot;update().catch(()=>{});},destroy(){chrome.permissions.onAdded.removeListener(changed);chrome.permissions.onRemoved.removeListener(changed);details.remove();}};
}

// Only the current ungranted site occupies the main working surface.
export function mountCurrentSiteAccess(parent,{refresh=async()=>{}}={}){
 const card=document.createElement('section');card.className='current-site-card';card.hidden=true;
 const note=document.createElement('p'),button=document.createElement('button');card.append(note,button);parent.append(card);let current;
 button.addEventListener('click',()=>{
  if(!current)return;const selected=current;button.disabled=true;
  const request=chrome.permissions.request({origins:[platforms[selected].origin]});
  request.then(allowed=>{if(allowed){card.hidden=true;refresh();}else note.textContent=siteMessages.site_permission_denied;},()=>{note.textContent=siteMessages.site_permission_restricted;}).finally(()=>{button.disabled=false;});
 });
 return {observe(snapshot){current=platforms[snapshot.platform]?snapshot.platform:null;card.hidden=!current||snapshot.state!=='site_permission_required';if(!card.hidden){note.textContent=t(`Allow Fly to access ${platforms[current].name} when you request a preview.`,`允许 Fly 在你主动预览时访问 ${platforms[current].name}。`);button.textContent=t('Allow this website','授权访问当前网站');}},destroy(){card.remove();}};
}
