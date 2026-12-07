import {messageBatches} from './chat-capture.js';

export function captureStats(messages) {
 const incoming=messages.filter(m=>m.direction==='incoming').length;
 const outgoing=messages.filter(m=>m.direction==='outgoing').length;
 const times=messages.map(m=>m.timestamp).filter(t=>typeof t==='string'&&/(Z|[+-]\d\d:\d\d)$/.test(t)&&Number.isFinite(Date.parse(t))).sort((a,b)=>Date.parse(a)-Date.parse(b));
 return {total:messages.length,incoming,outgoing,unknownDirection:messages.length-incoming-outgoing,unknownTime:messages.length-times.length,earliest:times[0]??null,latest:times.at(-1)??null};
}

export function mountTaskControls({rpc,inspect,valid,getContext,state,safely,refreshCounts,invalidatePlan,ensureIdentity}) {
 const $=id=>document.getElementById(id),zh=navigator.language.startsWith('zh'),t=(a,b)=>zh?a:b;
 for(const id of ['analysis-question','reply-language','reply-tone','model','use-memory','force-analysis'])$(id).addEventListener('input',invalidatePlan);
 for(const button of document.querySelectorAll('[data-task]'))button.addEventListener('click',()=>{
  $('analysis-mode').value=button.dataset.task;invalidatePlan();
  document.querySelectorAll('[data-task]').forEach(b=>b.setAttribute('aria-pressed',String(b===button)));
  $('analyze-preview').textContent=button.textContent;
 });
 $('incremental-mode').addEventListener('click',()=>{invalidatePlan();$('analysis-mode').value='incremental_analysis';document.querySelectorAll('[data-task]').forEach(b=>b.setAttribute('aria-pressed','false'));$('analyze-preview').textContent=t('预览认知更新','Preview intelligence update');});
 $('capture-latest').addEventListener('click',safely(async()=>{
  if(!await ensureIdentity())throw Error(t('无法识别手机号，请打开联系人资料或手动确认','Open contact info to identify the phone, or confirm manually'));
  const expected=getContext();if(!await valid(expected))throw Error(t('请先确认当前账号和客户身份','Confirm current account and customer identity first'));
  const snap=await inspect('rendered');
  if(!await valid(expected)||snap.token!==expected.token||snap.documentId!==expected.documentId)throw Error('CHAT_CONTEXT_CHANGED');
  const messages=(snap.messages??[]).filter(m=>!m.messageType||m.messageType==='text');
  if(!messages.length)throw Error(t('未找到可靠文本，请使用手动导入','No reliable text; use manual import'));
  if(!confirm(t(`将当前加载的${messages.length}条文本保存到 ${expected.customer.name}？`,`Save ${messages.length} currently loaded texts for ${expected.customer.name}?`)))return;
  let saved=0;
  for(const batch of messageBatches(messages)) {
   if(!await valid(expected))throw Error('CHAT_CONTEXT_CHANGED');
   const result=await rpc('history_save',{commandId:crypto.randomUUID(),confirmed:true,sourceType:'rendered',adapterVersion:expected.adapterVersion??'copilot-v2',range:'User-clicked currently rendered text; partial history',messages:batch,restoreDeleted:false},expected);saved+=result.saved;
  }
  const stats=captureStats(messages);
  $('capture-statistics').textContent=t(`本次${stats.total}条 · 客户${stats.incoming} · 本人${stats.outgoing} · 方向未知${stats.unknownDirection} · 时间未知${stats.unknownTime}条`,`${stats.total} texts · Customer ${stats.incoming} · You ${stats.outgoing} · Unknown direction ${stats.unknownDirection} · Unknown time ${stats.unknownTime}`)+(stats.earliest?` · ${stats.earliest} → ${stats.latest}`:'');
  state(t(`已保存${saved}条观察记录；重复消息去重，历史可能不完整`,`Saved ${saved} observations; deduplicated, partial history`));
  invalidatePlan();const box=$('capture-latest').closest('section');box.dataset.saved='true';setTimeout(()=>delete box.dataset.saved,350);await refreshCounts();
 }));
}

export function renderIntelligence(root,job,state) {
 const zh=navigator.language.startsWith('zh'),t=(a,b)=>zh?a:b;
 const note=document.createElement('p');note.className='ai-label';note.textContent=t('AI生成，仅供参考 · 请核对后使用','AI generated · Verify before use');root.append(note);
 const response=job.intelligence?.reply;
 if(response?.should_send_now) {
  const draft=document.createElement('p');draft.className='ai-draft';draft.textContent=response.content;
  const copy=document.createElement('button');copy.textContent=t('复制回复','Copy reply');copy.addEventListener('click',()=>navigator.clipboard.writeText(response.content).then(()=>state(t('已复制，请核对后手动发送','Copied; review and send manually'))).catch(()=>state(t('复制失败','Copy failed'))));
  const translation=document.createElement('details'),heading=document.createElement('summary'),text=document.createElement('p');heading.textContent=t('中文译文','Chinese translation');text.textContent=response.translation;text.className='ai-translation';translation.append(heading,text);root.append(draft,copy,translation);
 }
 if(job.intelligence?.intelligence) {
  const box=document.createElement('details'),heading=document.createElement('summary');heading.textContent=t('当前认知 · AI推断','Current intelligence · AI hypothesis');box.append(heading);
  const labels={sales_stage:t('阶段','Stage'),purchase_intent:t('采购意向','Intent'),main_obstacle:t('主要障碍','Obstacle'),current_strategy:t('当前策略','Strategy'),next_action:t('下一步','Next action'),risk:t('风险','Risk'),confidence:t('置信度','Confidence')};
  for(const [key,value]of Object.entries(job.intelligence.intelligence)){if(value==null)continue;const row=document.createElement('p');row.textContent=`${labels[key]??key}: ${value}`;box.append(row);}root.append(box);
 }
 if(job.intelligence?.coaching){const row=document.createElement('p');row.textContent=job.intelligence.coaching;root.append(row);}
 if(job.usage_json){let usage;try{usage=JSON.parse(job.usage_json);}catch{/* No invented usage. */}if(usage){const row=document.createElement('p');row.className='ai-usage';row.textContent=t('API实际用量：','Actual API usage: ')+JSON.stringify(usage);root.append(row);}}
}
