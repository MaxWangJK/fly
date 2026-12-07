import {mountManagement} from './copilot-management.js';
import {mountTaskControls,renderIntelligence} from './copilot-task-ui.js';
import {CaptureSession,parseChatImport,messageBatches} from './chat-capture.js';

export function initializeCopilot({call,inspect,stillCurrent,getGeneration,crossPlatform=()=>false,ensureIdentity=async()=>true}) {
  const $=id=>document.getElementById(id);
  const zh=navigator.language.startsWith('zh');
  const t=(a,b)=>zh?a:b;
  let context,session,previewMessages=[],sourceType='manual',plan,jobId,jobGeneration=0,busy=false;
  let backgroundVersion=0;
  let stopped=false,replyDirty=false,latestReply='',memoryOffset=0;
  $('reply-draft').addEventListener('input',()=>{replyDirty=true;});
  const useLatest=document.createElement('button');useLatest.textContent=t('采用最新草稿','Use latest draft');useLatest.hidden=true;
  $('reply-draft').after(useLatest);useLatest.addEventListener('click',()=>{
    if(confirm(t('替换当前编辑中的草稿？','Replace the draft you are editing?'))){$('reply-draft').value=latestReply;replyDirty=false;useLatest.hidden=true;}
  });
  const state=(message)=>{$('business-status').textContent=message;};
  const customerExtras=document.createElement('div'),loadCustomer=document.createElement('button');
  loadCustomer.textContent=t('刷新跟进与订单摘要','Refresh follow-ups & order summary');$('customer-details').after(loadCustomer,customerExtras);
  loadCustomer.addEventListener('click',safely(async()=>{
    const data=await rpc('chat_customer');customerExtras.replaceChildren();
    for(const [key,label,restricted] of [['followups',t('最近跟进','Recent follow-ups'),data.followupsRestricted],['orders',t('订单摘要（不含金额）','Orders (no amounts)'),data.ordersRestricted]]) {
      const h=document.createElement('h3');h.textContent=label;customerExtras.append(h);
      if(restricted){const p=document.createElement('p');p.textContent=t('需在桌面授予对应权限','Grant the corresponding permission in Desktop');customerExtras.append(p);continue;}
      for(const row of data[key]??[]) {const p=document.createElement('p');p.textContent=key==='orders'?`${row.order_number} · ${row.status}`:row.content;customerExtras.append(p);}
    }
  }));
  $('use-memory').parentElement.lastChild.textContent=t('使用记忆并提取候选','Use memory & propose candidates');
  const rangeMode=document.createElement('select');rangeMode.setAttribute('aria-label',t('消息范围','Message range'));
  for(const [value,label] of [['all',t('本次已选择/导入范围','Selected/imported range')],['count',t('最近指定数量','Most recent count')],['date',t('指定时间之后（需可靠时间）','Since date (reliable timestamps required)')]]) {
    const option=document.createElement('option');option.value=value;option.textContent=label;rangeMode.append(option);
  }
  const rangeValue=document.createElement('input');rangeValue.placeholder=t('数量，或带时区 ISO 日期','Count, or ISO date with timezone');rangeValue.setAttribute('aria-label',rangeValue.placeholder);
  $('capture-range').after(rangeMode,rangeValue);
  const restoreDeleted=document.createElement('input');restoreDeleted.type='checkbox';
  const restoreLabel=document.createElement('label');restoreLabel.className='check';restoreLabel.append(restoreDeleted,document.createTextNode(t('明确允许重新导入曾删除的本地记录','Explicitly allow reimport of deleted local messages')));$('save-chat').before(restoreLabel);
  const identityKey=c=>c?[c.platform,c.tabId,c.documentId,c.token,c.account,c.conversation,c.customer.id,c.bindingVersion,c.contextGeneration].join('|'):'';
  const valid=async expected=>context && identityKey(context)===identityKey(expected) && await stillCurrent(expected.contextGeneration);
  async function rpc(view,payload={},expected=context) {
    if(!expected) throw Error(t('请先确认会话并绑定客户','Confirm identity and bind a customer first'));
    const result=await call('chat',{view,...(expected.platform&&expected.platform!=='whatsapp'?{platform:expected.platform}:{}),account:expected.account,conversation:expected.conversation,bindingVersion:expected.bindingVersion,payload});
    if(identityKey(context)!==identityKey(expected)) throw Error('CHAT_CONTEXT_CHANGED');
    if(result.state!=='ready') {
      if(['scope_required','browser_unpaired'].includes(result.state))clear();
      throw Error(result.error??result.state);
    }
    return result.data;
  }
  function safely(fn) {return async()=>{
    if(busy)return;busy=true;stopped=false;
    try {await fn();}catch(error){state(error.message);if(session&&!['cancelled','interrupted','completed','partial'].includes(session.state)){session.error=error.message;session.stop('failed');}}
    finally{busy=false;}
  };}
  function clear() {
    stopped=true;jobGeneration++;session?.stop('interrupted');context=null;plan=null;jobId=null;previewMessages=[];replyDirty=false;latestReply='';useLatest.hidden=true;memoryOffset=0;
    $('business').hidden=true;$('hero-name').textContent=t('当前会话','Current conversation');$('hero-counts').textContent='';
    $('customer-background').value='';backgroundVersion=0;$('background-status').textContent='';$('capture-statistics').textContent='';
    $('analysis-result').replaceChildren();$('memory-items').replaceChildren();customerExtras.replaceChildren();$('reply-draft').value='';$('analysis-confirm').hidden=true;
  }
  document.addEventListener('fly:chat-context',event=>{
    clear();context=event.detail;
    if(context) {
      $('business').hidden=false;$('hero-name').textContent=context.customer.name;
      $('hero-country').textContent=context.customer.country??'';
      $('hero-binding').textContent=context.customer.kind==='prospect'?t('未加入 CRM · 本机保存','Not in CRM · Saved locally'):t('已关联 CRM','Linked to CRM');
      const prospect=context.customer.kind==='prospect';
      $('use-memory').disabled=prospect;$('use-memory').checked=false;loadCustomer.hidden=prospect;
      $('customer-memory').hidden=prospect;$('quick-actions').closest('details').hidden=prospect;
      state(t('本地保存与模型分析需要分别授权','Local capture and AI analysis require separate permissions'));
      refreshCounts().catch(error=>state(error.message));
      rpc('background_get').then(data=>{backgroundVersion=data.version;$('customer-background').value=data.text;}).catch(error=>{$('background-status').textContent=error.message;});
    }
  });
  document.addEventListener('fly:bridge',e=>{if(e.detail?.state!=='connected'){clear();state(t('连接已断开，采集已停止','Disconnected; capture stopped'));}});
  async function refreshCounts() {
    const data=await rpc('history_status');
    $('hero-counts').textContent=t(`已保存 ${data.saved} · 待分析 ${data.pending}`,`${data.saved} saved · ${data.pending} pending`);
    $('range-state').textContent=data.captureCursor? t(`历史连续性：${data.captureCursor.continuity} · ${data.captureCursor.gap?'存在缺口':'尚未发现缺口，不能保证完整'}`,`Continuity: ${data.captureCursor.continuity} · ${data.captureCursor.gap?'Gap detected':'Completeness not guaranteed'}`):t('尚未保存聊天','No saved chat yet');
  }
  function sourceViewer(ids) {
    const box=document.createElement('details'),summary=document.createElement('summary'),body=document.createElement('div');
    summary.textContent=t('查看原始消息','View original messages');box.append(summary,body);
    box.addEventListener('toggle',async()=>{
      if(!box.open||body.childNodes.length)return;
      try {
        for(let offset=0;offset<ids.length;offset+=3) {
          const result=await rpc(crossPlatform()?'chat_sources':'history_messages',{ids:ids.slice(offset,offset+3)});
          for(const item of result.items){const p=document.createElement('p');p.textContent=`${item.platform??context?.platform??'WhatsApp'} · ${item.message.timestamp??t('时间未知','Time unknown')} · ${item.message.rawText}`;body.append(p);}
        }
      }catch(error){body.textContent=error.message;}
    });return box;
  }
  mountTaskControls({rpc,inspect,valid,ensureIdentity,getContext:()=>context,state,safely,refreshCounts,invalidatePlan:()=>{plan=null;$('analysis-confirm').hidden=true;}});
  mountManagement({rpc,state,safely,invalidate:()=>{plan=null;$('analysis-confirm').hidden=true;}});
  $('save-background').addEventListener('click',safely(async()=>{
    const data=await rpc('background_save',{text:$('customer-background').value,expectedVersion:backgroundVersion,commandId:crypto.randomUUID(),confirmed:true});backgroundVersion=data.version;plan=null;$('analysis-confirm').hidden=true;$('background-status').textContent=t('背景已保存本机','Background saved locally');
  }));
  document.querySelectorAll('[data-tab]').forEach(button=>button.addEventListener('click',()=>{
    document.querySelectorAll('[data-tab]').forEach(b=>{b.setAttribute('aria-selected',String(b===button));});
    if(['analysis','reply'].includes(button.dataset.tab)){document.getElementById(button.dataset.tab+'-slot').append($('business'));document.querySelector(`[data-task=${button.dataset.tab==='reply'?'quick_reply':'smart_analysis'}]`).click();}
    document.querySelectorAll('[data-tab-panel]').forEach(p=>{p.hidden=p.dataset.tabPanel!==button.dataset.tab;});
  }));
  const tabs=[...document.querySelectorAll('[data-tab]:not([hidden])')];document.querySelector('.tabs').setAttribute('role','tablist');
  for(const [index,button] of tabs.entries()) {
    button.setAttribute('role','tab');button.id=`tab-${button.dataset.tab}`;button.setAttribute('aria-controls',`panel-${button.dataset.tab}`);
    const panel=document.querySelector(`[data-tab-panel="${button.dataset.tab}"]`);panel.id=`panel-${button.dataset.tab}`;panel.setAttribute('role','tabpanel');panel.setAttribute('aria-labelledby',button.id);
    button.addEventListener('keydown',event=>{if(['ArrowLeft','ArrowRight','Home','End'].includes(event.key)) {
      event.preventDefault();const target=event.key==='Home'?0:event.key==='End'?tabs.length-1:(index+(event.key==='ArrowRight'?1:tabs.length-1))%tabs.length;tabs[target].click();tabs[target].focus();
    }});
  }
  function renderPreview(messages,type) {
    if(rangeMode.value==='count') {
      const count=Number(rangeValue.value);if(!Number.isSafeInteger(count)||count<1||count>10000)throw Error(t('请输入1–10000的数量','Enter a count from 1 to 10,000'));
      messages=messages.slice(-count);
    } else if(rangeMode.value==='date') {
      if(!/(?:Z|[+-]\d\d:\d\d)$/.test(rangeValue.value)||!Number.isFinite(Date.parse(rangeValue.value)))throw Error(t('时间需包含明确时区，例如2026-11-01T00:00:00+08:00','Use an ISO timestamp including timezone'));
      if(messages.some(m=>!m.timestamp||m.timestampPrecision==='unknown'))throw Error(t('部分消息时间未知，请手动选择范围','Some message times are unknown; select the range manually'));
      messages=messages.filter(m=>Date.parse(m.timestamp)>=Date.parse(rangeValue.value));
    }
    previewMessages=messages;sourceType=type;
    const list=$('preview-lines');list.replaceChildren();
    for(const [index,message] of messages.entries()) {
      const li=document.createElement('li'), label=document.createElement('label'),input=document.createElement('input');
      input.type='checkbox';input.checked=true;input.dataset.index=String(index);
      label.append(input,document.createTextNode(message.rawText));li.append(label);list.append(li);
    }
    $('preview-status').textContent=t(`${messages.length} 条待核对；未知时间/方向保持未知`,`${messages.length} to review; unknown times/directions remain unknown`);
    state(t('预览中；确认后才写入本机','Preview only; save requires confirmation'));
  }
  $('preview').addEventListener('click',safely(async()=>{
    const expected=context;if(!await valid(expected)) throw Error('CHAT_CONTEXT_CHANGED');
    renderPreview(await parseChatImport($('pasted').value), 'manual');
  }));
  $('selected').addEventListener('click',safely(async()=>{
    const expected=context;const snap=await inspect(true);
    if(!await valid(expected) || snap.token!==expected.token || snap.documentId!==expected.documentId) throw Error('CHAT_CONTEXT_CHANGED');
    renderPreview(await parseChatImport(snap.text,{sourceType:'selected'}),'selected');
  }));
  $('rendered').addEventListener('click',safely(async()=>{
    const expected=context;const snap=await inspect('rendered');
    if(!await valid(expected) || snap.token!==expected.token || snap.documentId!==expected.documentId) throw Error('CHAT_CONTEXT_CHANGED');
    if(!snap.messages?.length) throw Error(t('网页结构无法可靠识别消息，请选择文字或导入','No compatible rendered messages. Select text or import instead'));
    renderPreview(snap.messages,'rendered');
  }));
  $('import-chat').addEventListener('change',safely(async()=>{
    const file=$('import-chat').files[0];if(!file)return;
    if(file.size>5*1024*1024)throw Error('Import limited to 5 MiB');
    renderPreview(await parseChatImport(await file.text(),{sourceType:'import',self:$('sender-self').value.trim()}),'import');
    $('import-chat').value='';
  }));
  $('save-chat').addEventListener('click',safely(async()=>{
    const expected=context;if(!await valid(expected))throw Error('CHAT_CONTEXT_CHANGED');
    const selected=[...$('preview-lines').querySelectorAll('input:checked')].map(i=>previewMessages[Number(i.dataset.index)]);
    if(!selected.length)throw Error(t('请选择消息','Select messages first'));
    if(!confirm(t(`将 ${selected.length} 条聊天保存到客户 ${expected.customer.name}？请确认当前账号和联系人未切换；有疑问请取消并重新核对。`,`Save ${selected.length} messages for ${expected.customer.name}? Confirm the account and contact have not changed; cancel and reconfirm if uncertain.`)))return;
    session=new CaptureSession({platform:expected.platform,tabId:expected.tabId,documentId:expected.documentId,account:expected.account,conversation:expected.conversation,customer:expected.customer.id,binding:expected.bindingVersion,generation:expected.contextGeneration});
    session.transition('identifying');session.transition('previewing');session.transition('capturing');session.read=selected.length;
    for(const messages of messageBatches(selected)) {
      if(stopped || !await valid(expected)){session.stop('interrupted');break;}
      session.transition('saving_batch');
      const result=await rpc('history_save',{commandId:crypto.randomUUID(),confirmed:true,sourceType,adapterVersion:expected.adapterVersion??'manual-import-v1',
        range:`${$('capture-range').value} · ${rangeMode.value} ${rangeValue.value}`,messages,restoreDeleted:restoreDeleted.checked},expected);
      session.saved+=result.saved;session.transition('checking_boundary');
      state(t(`已读取 ${session.read} · 已保存 ${session.saved} · ${result.gap?'发现历史缺口':'范围不保证完整'}`,`Read ${session.read} · Saved ${session.saved} · ${result.gap?'History gap':'Partial history'}`));
      session.transition('capturing');
    }
    if(session.state==='capturing')session.transition('partial');
    await refreshCounts();
  }));
  $('stop-capture').addEventListener('click',()=>{stopped=true;session?.stop('cancelled');state(t('已停止；成功保存的消息保留，未保存部分可重新预览','Stopped. Saved batches remain; preview unsaved messages again'));});
  $('cancel').addEventListener('click',()=>{previewMessages=[];$('preview-lines').replaceChildren();});

  async function loadModels(){
    const config=await rpc('analysis_models');if(!config.copilotTasks?.includes('quick_reply'))throw Error(t('请升级配套 Fly Service 1.9.0 后重试','Upgrade the companion Fly Service to 1.9.0'));$('model').replaceChildren();
    for(const model of config.models) {
      const p=config.providers.find(p=>p.id===model.provider&&p.enabled&&p.hasKey);
      if(!p || !model.capabilities?.includes('textGeneration'))continue;
      const option=document.createElement('option');option.value=JSON.stringify({provider:p.id,model:model.id});option.textContent=`${p.id} / ${model.id}`;$('model').append(option);
    }
    try{const saved=(await chrome.storage.local.get('copilotPreferredModel')).copilotPreferredModel;if(typeof saved==='string'&&[...$('model').options].some(option=>option.value===saved))$('model').value=saved;}catch{/* Metadata preference is optional; never affects permissions. */}
    state(t('只显示已在桌面启用并配置密钥的文本模型；可用性由真实调用确认','Only desktop-configured text models are listed; real availability requires a call'));
  }
  $('model').addEventListener('change',()=>{const value=$('model').value;if(value.length<=1000)chrome.storage.local.set({copilotPreferredModel:value}).catch(()=>{});});
  $('load-models').addEventListener('click',safely(loadModels));
  $('analyze-preview').addEventListener('click',safely(async()=>{
    $('preview-panel').querySelector('details').open=false;
    if(!$('model').value)await loadModels();
    const model=JSON.parse($('model').value||'null');if(!model)throw Error(t('请先加载并选择模型','Load and select a model'));
    plan=await rpc('analysis_preview',{...model,task:$('analysis-mode').value,thinking:$('analysis-mode').value==='deep_analysis'&&$('deep-thinking').checked,question:$('analysis-question').value,
      language:$('reply-language').value,tone:$('reply-tone').value,useMemory:$('use-memory').checked,force:$('force-analysis').checked});
    if(plan.cached){await showJob(plan.jobId);state(t('已复用本机结果，模型请求 0 次','Reused local analysis; 0 model requests'));return;}
    $('send-preview').textContent=JSON.stringify(plan.context,null,2);
    $('analysis-confirm').hidden=false;
    state(t(`本批 ${plan.selected} / 待分析 ${plan.pending} 条 · 1 次请求 · ${plan.inputBytes} 字节 · 费用未知，受原预算限制`,
      `${plan.selected} of ${plan.pending} pending · 1 request · ${plan.inputBytes} bytes · Cost unknown; existing budget applies`));
  }));
  $('analysis-confirm').addEventListener('click',safely(async()=>{
    if(!plan?.previewId)return;
    const expected=context;if(!await valid(expected))throw Error('CHAT_CONTEXT_CHANGED');
    if(!confirm(t('确认将预览内容发往所选模型服务？可能产生费用。','Send the preview to the selected provider? API charges may apply.')))return;
    const result=await rpc('analysis_start',{previewId:plan.previewId,requestId:crypto.randomUUID(),confirmed:true,confirmBudget:true},expected);
    jobId=result.jobId;$('analysis-confirm').hidden=true;
    const generation=++jobGeneration;
    while(context && generation===jobGeneration) {
      const job=await showJob(jobId);
      if(!['queued','running'].includes(job.status)){await refreshCounts();break;}
      await new Promise(resolve=>setTimeout(resolve,1800));
    }
  }));
  async function showJob(id) {
    const job=await rpc('analysis_job',{jobId:id});jobId=id;
    const root=$('analysis-result');root.replaceChildren();
    state(`${job.status}${job.error?' · '+job.error:''} · ${job.cost==null?t('费用未知','Cost unknown'):job.cost+' '+job.currency}`);
    if(!job.valid&&!job.historical){const p=document.createElement('p');p.textContent=job.invalidReason??'';root.append(p);return job;}
    if(job.historical){const note=document.createElement('p');note.textContent=t('历史快照，当前背景可能已变化；不会自动复用','Historical snapshot; context may have changed. Not reused automatically.');root.append(note);}
    renderIntelligence(root,job,state);
    const title=document.createElement('h3');title.textContent=job.result.summary;root.append(title);
    for(const finding of job.result.findings) {
      const article=document.createElement('article'),label=document.createElement('small'),p=document.createElement('p'),source=document.createElement('small');
      label.textContent=`${finding.kind} · ${finding.topic}`;p.textContent=finding.content;
      source.textContent=t('来源：','Sources: ')+finding.sources.join(', ');article.append(label,p,source);root.append(article);
      article.append(sourceViewer(finding.sources));
    }
    latestReply=job.result.reply;
    if(!replyDirty)$('reply-draft').value=latestReply;else useLatest.hidden=false;
    return job;
  }
  $('cancel-job').addEventListener('click',async()=>{
    try{if(jobId){jobGeneration++;await rpc('analysis_cancel',{jobId});state(t('已请求取消，供应商可能已计费','Cancellation requested; provider may already have charged'));}}
    catch(error){state(error.message);}
  });
  $('existing-analysis').addEventListener('click',safely(async()=>{
    const history=await rpc('analysis_history');const list=$('history-jobs');list.replaceChildren();
    for(const job of history.items) {
      const button=document.createElement('button');button.textContent=`${job.created_at} · ${job.status}`;
      button.addEventListener('click',safely(()=>showJob(job.id)));list.append(button);
    }
    state(t('本机历史，不调用模型','Local history; no model call'));
  }));
  $('copy-reply').addEventListener('click',safely(async()=>{await navigator.clipboard.writeText($('reply-draft').value);state(t('已复制，请在正确会话核对并手动发送','Copied. Review in the correct conversation and send manually'));}));
  // Reliable DOM insertion is intentionally unavailable until the live editor and
  // all identity guards pass target-account acceptance. Copy is always explicit.
  $('reply-note').textContent=t('草稿由您核对并手动发送；输入框插入暂未开放。选择回复模式可按语气重新生成或中文转英文。',
    'Review and send manually. Direct editor insertion is not enabled. Use Reply mode to regenerate or translate Chinese into English.');
  $('load-memory').addEventListener('click',safely(async()=>{
    const result=await rpc('chat_memories',{offset:memoryOffset});const list=$('memory-items');list.replaceChildren();
    for(const memory of result.items) {
      const article=document.createElement('article'),title=document.createElement('h3'),text=document.createElement('p'),status=document.createElement('small');
      title.textContent=memory.title;text.textContent=memory.content;status.textContent=`${memory.confirmation} · ${memory.freshness}`;article.append(title,text,status);
      const source=document.createElement('details'),sum=document.createElement('summary'),pre=document.createElement('pre');sum.textContent=t('来源','Sources');pre.textContent=JSON.stringify(memory.sources,null,2);source.append(sum,pre);article.append(source);
      const chatIds=(memory.sources??[]).filter(s=>s.source?.module==='chat').map(s=>s.source.id);if(chatIds.length)article.append(sourceViewer(chatIds));
      for(const [action,label] of [['confirm',t('接受','Accept')],['reject',t('拒绝','Reject')],['stale',t('过时','Stale')],['edit',t('编辑','Edit')]]) {
        const button=document.createElement('button');button.textContent=label;
        button.addEventListener('click',safely(async()=>{
          const payload={id:memory.id,action,expectedVersion:memory.version,commandId:crypto.randomUUID(),confirmed:true};
          if(action==='edit') {
            const content=prompt(t('编辑记忆','Edit memory'),memory.content);if(content===null)return;
            payload.draft={type:memory.type,subjectType:'customer',subjectId:context.customer.id,semanticKey:memory.semantic_key,title:memory.title,
              content,knowledgeType:memory.knowledge_type,permissions:memory.permissions};
          }
          if(!confirm(t('确认修改这条客户记忆？冲突记录请在桌面比较解决。','Update this customer memory? Resolve conflicting records in Desktop.')))return;
          await rpc('chat_memory_update',payload);state(t('已保存，请刷新记忆','Saved. Refresh memory to review'));
        }));article.append(button);
      }
      list.append(article);
    }
    const actions=document.createElement('div');actions.className='actions';
    for(const [offset,label] of [[Math.max(0,memoryOffset-3),t('上一页','Previous')],[memoryOffset+3,t('下一页','Next')]]) {
      const button=document.createElement('button');button.textContent=label;
      button.disabled=offset===memoryOffset || offset>=result.total;
      button.addEventListener('click',()=>{memoryOffset=offset;$('load-memory').click();});actions.append(button);
    }
    list.append(actions);
  }));
  $('delete-history').addEventListener('click',safely(async()=>{
    if(!confirm(t('删除此会话在 Fly 的全部本地聊天及相关分析？旧备份可能仍保留。不会删除平台聊天。','Delete all Fly-local history and analysis for this conversation? Old backups may retain history. Platform messages are unaffected.')))return;
    await rpc('history_delete',{confirmed:true,all:true,deleteDerivedMemories:$('delete-memories').checked});
    await refreshCounts();state(t('本地记录已删除；重新导入需要明确授权','Local history deleted; reimport requires explicit consent'));
  }));
  const localButton=document.createElement('button'),localList=document.createElement('div'),deleteSelected=document.createElement('button'),nextLocal=document.createElement('button');
  localButton.textContent=t('查看已保存消息','View saved messages');deleteSelected.textContent=t('删除勾选的本地消息','Delete selected local messages');nextLocal.textContent=t('下一页消息','Next messages');
  let localOffset=0;
  const loadLocal=async()=>{
    const data=await rpc('history_messages',{offset:localOffset,limit:3});localList.replaceChildren();
    for(const item of data.items){const label=document.createElement('label'),input=document.createElement('input');label.className='check';input.type='checkbox';input.dataset.message=item.id;label.append(input,document.createTextNode(item.message.rawText));localList.append(label);}
    nextLocal.disabled=data.items.length<3;
  };
  localButton.addEventListener('click',safely(async()=>{localOffset=0;await loadLocal();}));
  nextLocal.addEventListener('click',safely(async()=>{localOffset+=3;await loadLocal();}));
  deleteSelected.addEventListener('click',safely(async()=>{
    const ids=[...localList.querySelectorAll('input:checked')].map(i=>i.dataset.message);
    if(ids.length&&confirm(t('删除这些本地消息并失效相关分析？','Delete selected local messages and invalidate their analysis?'))){await rpc('history_delete',{confirmed:true,messageIds:ids,deleteDerivedMemories:$('delete-memories').checked});await loadLocal();await refreshCounts();}
  }));
  $('delete-history').before(localButton,localList,nextLocal,deleteSelected);
  const deleteAnalysis=document.createElement('button');deleteAnalysis.textContent=t('删除当前本地分析','Delete current local analysis');
  deleteAnalysis.addEventListener('click',safely(async()=>{if(jobId&&confirm(t('删除此分析结果？用量账本保留。','Delete this result? Usage accounting is retained.'))){await rpc('analysis_delete',{jobId,confirmed:true});$('analysis-result').replaceChildren();jobId=null;}}));$('cancel-job').after(deleteAnalysis);
}
