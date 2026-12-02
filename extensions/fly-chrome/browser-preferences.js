export function mountBrowserPreferences(parent){
 const zh=navigator.language.startsWith('zh'),details=document.createElement('details');details.className='site-connections';
 const summary=document.createElement('summary');summary.textContent=zh?'浏览器行为':'Browser behavior';details.append(summary);parent.append(details);
 const status=document.createElement('p'),fields=[];
 for(const [key,cn,en] of [['startupWorkspace','启动浏览器时打开工作台','Open Workspace on browser startup'],['activateWorkspace','启动时切换到工作台（否则不抢焦点）','Activate Workspace on startup (otherwise stay in background)'],['chatAssistant','在已授权聊天网页启用助手','Enable assistant on granted chat websites'],['lightShortcut','显示网页轻量 Fly 入口','Show the small Fly shortcut on chat websites']]){
  const label=document.createElement('label'),input=document.createElement('input');input.type='checkbox';label.className='check';label.append(input,document.createTextNode(zh?cn:en));details.append(label);fields.push({key,input});
  input.addEventListener('change',async()=>{input.disabled=true;try{const reply=await chrome.runtime.sendMessage({op:'browserPreferences',data:{[key]:input.checked}});if(reply?.state!=='ready')throw Error('save_failed');render(reply.data);}catch{status.textContent=zh?'保存失败，请重试':'Could not save. Retry.';}finally{input.disabled=false;}});
 }
 const restore=document.createElement('button');restore.textContent=zh?'恢复已隐藏的平台入口':'Restore dismissed platform shortcuts';restore.addEventListener('click',async()=>{const reply=await chrome.runtime.sendMessage({op:'browserPreferences',data:{dismissedSites:[]}});if(reply?.state==='ready')render(reply.data);});
 const note=document.createElement('p');note.textContent=zh?'不接管新标签页；助手仅在你点击后展开。网页读取、业务授权和 AI 费用许可相互独立。':'New Tab stays unchanged. The panel opens on your click. Website, business and paid AI permissions remain separate.';
 details.append(restore,note,status);
 function render(data){for(const {key,input}of fields)input.checked=data[key]===true;status.textContent='';}
 chrome.runtime.sendMessage({op:'browserPreferences'}).then(reply=>{if(reply?.state==='ready')render(reply.data);}).catch(()=>{status.textContent=zh?'无法读取偏好':'Preferences unavailable';});
 return details;
}
