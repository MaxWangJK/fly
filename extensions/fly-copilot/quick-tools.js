import {ui} from './ui-language.js';
import {MediaTools} from './media-tools.js';
// Extension pages only. All model work remains on the authenticated Fly Service.
export const toolsRpc=async(view,payload={})=>{
 const reply=await chrome.runtime.sendMessage({op:'tools',data:{view,payload}});
 if(reply?.state!=='ready')throw Error(reply?.error??reply?.state??'host_disconnected');
 return reply.data;
};
const node=(tag,text,cls)=>{const n=document.createElement(tag);if(text!=null)n.textContent=text;if(cls)n.className=cls;return n;};
const button=(text,run,cls)=>{const b=node('button',text,cls);b.type='button';b.addEventListener('click',run);return b;};
const field=(label,input)=>{const l=node('label',label);l.append(input);return l;};
const input=(type='text',max=120)=>{const n=node('input');n.type=type;n.maxLength=max;return n;};
const select=values=>{const n=node('select');for(const [value,text]of values.map(v=>Array.isArray(v)?v:[v,v])){const o=node('option',text);o.value=value;n.append(o);}return n;};
const languages=['English','中文','Español','Português','العربية','Français','Deutsch','日本語','Other'];
const styles=['business','natural','shorter','professional','friendly','firm','polite refusal','quotation follow-up','payment reminder','specification confirmation'];

export class QuickTools{
 constructor(root,{rpc=toolsRpc,verifyContext=async()=>true,onAdopt}={}){
  this.root=root;this.rpc=rpc;this.verifyContext=verifyContext;this.onAdopt=onAdopt;this.revision=0;this.context=null;this.destroyed=false;this.job=null;this.running=false;this.mode='translation';
  root.classList.add('qt');this.build();
  this.bridge=e=>{if(e.detail?.state!=='connected')this.invalidate(ui('Fly connection changed / 连接已变化'));};
  document.addEventListener('fly:bridge',this.bridge);
 }
 build(){
  const modes=select([['translation',ui('Translate · 翻译')],['writing_polish',ui('Composer · 润色')],['business_reply',ui('Reply · 商务回复')],['phrases',ui('Phrases · 话术')],['media',ui('Image & voice · 图片与语音')]]);
  modes.setAttribute('aria-label','Quick tool');modes.addEventListener('change',()=>{this.invalidate();this.mode=modes.value;this.render();});this.modes=modes;
  this.body=node('div',null,'qt-body');this.status=node('p',null,'qt-status');this.status.setAttribute('role','status');
  this.root.replaceChildren(node('h2',ui('Words that move work forward · 商务工具')),modes,this.status,this.body);this.render();
 }
 async guard(run){if(this.busy)return;this.busy=true;try{return await run();}catch(e){if(!this.destroyed)this.status.textContent=e.message;}finally{this.busy=false;}}
 invalidate(message=''){
  this.mediaTool?.cancel();
  this.revision++;this.plan=null;this.planRevision=null;this.confirmButton&&(this.confirmButton.hidden=true);
  if(this.job&&this.running)this.rpc('ai.cancel',{jobId:this.job}).catch(()=>{});
  this.running=false;this.job=null;this.status.textContent=message;
 }
 setContext(value){
  const key=v=>JSON.stringify([v?.platform,v?.account,v?.conversation,v?.bindingVersion,v?.contextGeneration,v?.customer?.id]);
  if(key(value)!==key(this.context)){this.invalidate(ui('Conversation changed; review before continuing / 会话已变化'));this.context=value;this.output&&(this.output.value='');this.lastOutput=null;this.useContext&&(this.useContext.checked=false);this.useMemory&&(this.useMemory.checked=false);this.phraseDetail?.replaceChildren();}
 }
 render(){
  this.mediaTool?.destroy();this.mediaTool=null;
  this.body.replaceChildren();this.output=null;
  if(this.mode==='media'){this.mediaTool=new MediaTools(this.body,{rpc:this.rpc,onText:text=>{this.invalidate();this.mode=this.modes.value='translation';this.render();this.text.value=text;}});return;}
  if(this.mode==='phrases'){this.renderPhrases();return;}
  this.source=select(['auto',...languages]);this.target=select(languages);this.customLanguage=input('text',40);this.customLanguage.placeholder=ui('Other target language / 其他目标语言');
  this.customLanguage.hidden=true;this.target.addEventListener('change',()=>this.customLanguage.hidden=this.target.value!=='Other');
  const row=node('div',null,'qt-row');row.append(field(ui('From / 源语言'),this.source),field(ui('To / 目标语言'),this.target));
  this.style=select(styles);this.models=select([]);this.models.setAttribute('aria-label','Quick AI model');
  const modelRow=node('div',null,'qt-row');modelRow.append(field(ui('Style / 语气'),this.style),field(ui('Model / 模型'),this.models));
  this.text=node('textarea');this.text.rows=5;this.text.maxLength=8000;this.text.placeholder=ui('Type or paste only what you want to send / 输入或粘贴需要处理的内容');this.text.setAttribute('aria-label','Quick input');
  this.instruction=input('text',1200);this.instruction.placeholder=ui('Your instruction / 自定义要求');
  this.useContext=input('checkbox');this.useMemory=input('checkbox');
  const context=node('details');context.append(node('summary',ui('Optional customer background · 可选客户背景')),field('Use this verified customer + latest 3 saved messages',this.useContext),field('Also use up to 5 authorized customer memories',this.useMemory),node('small',ui('Off by default. No orders, price history or automatic Memory writes. / 默认关闭，不自动写入记忆。')));
  this.terms=node('div',null,'qt-terms');const terms=node('details');terms.append(node('summary',ui('Selected business terms · 选择术语')),button(ui('Load authorized terms / 加载术语'),()=>this.guard(()=>this.loadTerms())),this.terms);
  this.preview=node('pre',null,'qt-preview');const outbound=node('details');outbound.append(node('summary',ui('Outgoing preview / 本次发送内容')),this.preview);
  const actions=node('div',null,'qt-row');
  this.force=input('checkbox');this.confirmButton=button(ui('Confirm one request / 确认本次调用'),()=>this.guard(()=>this.start()),'qt-primary');this.confirmButton.hidden=true;
  actions.append(button(ui('Load models / 加载模型'),()=>this.guard(()=>this.loadModels())),button(ui('Preview / 预览'),()=>this.guard(()=>this.prepare()),'qt-primary'),button(ui('Cancel / 取消'),()=>this.invalidate(ui('Cancelled locally; the Provider may still bill / 已取消，服务商仍可能计费'))));
  this.output=node('textarea');this.output.rows=7;this.output.maxLength=12000;this.output.setAttribute('aria-label','Editable result');this.output.placeholder=ui('Editable result / 可编辑结果');this.lastOutput=null;
  this.output.addEventListener('input',()=>this.dirty=true);
  const resultButtons=node('div',null,'qt-row');resultButtons.append(button(ui('Copy / 复制'),()=>this.guard(()=>this.copy())),button(ui('Use draft / 使用草稿'),()=>this.adopt()),button(ui('History / 本机历史'),()=>this.guard(()=>this.history())));
  this.historyList=node('div',null,'qt-history');this.notes=node('p',null,'qt-note');
  this.body.append(row,this.customLanguage,modelRow,this.text,this.instruction,context,terms,field(ui('Regenerate explicitly / 明确重新生成'),this.force),actions,outbound,this.confirmButton,node('h3',ui('Review side by side / 对照核对')),this.output,this.notes,resultButtons,this.historyList,node('small',ui('Never sent automatically. Verify amounts, units, dates and commitments. / 不会自动发送，请核对金额、单位、日期与承诺。')));
  for(const control of [this.source,this.target,this.customLanguage,this.models,this.style,this.text,this.instruction,this.useContext,this.useMemory,this.force])control.addEventListener('input',()=>this.invalidate());
 }
 async loadModels(){
  const revision=this.revision,answer=await this.rpc('ai.models');if(revision!==this.revision)return;
  this.models.replaceChildren();this.catalog=answer;
  for(const m of answer.models){const o=node('option',`${m.provider} · ${m.id}`);o.value=JSON.stringify({provider:m.provider,model:m.id});this.models.append(o);}
  const route=answer.routes?.[this.mode];if(route){const found=[...this.models.options].find(o=>{const v=JSON.parse(o.value);return v.provider===route.provider&&v.model===route.model;});if(found)this.models.value=found.value;}
  this.status.textContent=answer.models.length?ui('Choose a configured model / 选择已配置模型'):ui('Configure a model and API credential in Fly Desktop / 请在桌面配置模型和凭据');
 }
 async loadTerms(){
  const rev=this.revision,data=await this.rpc('ai.terms',{offset:0,query:''});if(rev!==this.revision)return;
  this.terms.replaceChildren();for(const t of data.items){const c=input('checkbox');c.value=t.id;c.addEventListener('change',()=>this.invalidate());this.terms.append(field(`${t.term.zh??''} → ${t.term.en??t.title}`,c));}
  if(data.nextOffset!==null)this.terms.append(node('small','Showing the first authorized page; refine terms in Desktop.'));
 }
 async prepare(){
  if(this.running)throw Error(ui('Cancel the active request first / 请先取消当前调用'));
  this.invalidate();if(!this.models.value)throw Error(ui('Load and select a configured model / 请先选择模型'));
  const revision=this.revision,spec={...JSON.parse(this.models.value),task:this.mode,input:this.text.value,sourceLanguage:this.source.value,targetLanguage:this.target.value==='Other'?this.customLanguage.value:this.target.value,style:this.style.value,instruction:this.instruction.value,termIds:[...this.terms.querySelectorAll('input:checked')].map(i=>i.value),force:this.force.checked};
  if(this.useContext.checked){const c=this.context;if(!c?.customer||!await this.verifyContext(c))throw Error(ui('Verify the current customer first / 请先核对当前客户'));spec.context={...(c.platform&&c.platform!=='whatsapp'?{platform:c.platform}:{}),account:c.account,conversation:c.conversation,bindingVersion:c.bindingVersion};spec.useMemory=this.useMemory.checked;}
  if(revision!==this.revision)return;
  const data=await this.rpc('ai.preview',spec);if(revision!==this.revision)return;
  if(data.cached){this.status.textContent=ui('Reused a valid local result · 0 new requests / 已复用本机有效结果');await this.showJob(data.jobId,revision);return;}
  this.plan=data;this.planRevision=revision;this.preview.textContent=JSON.stringify({provider:data.provider,address:data.baseUrl,model:data.model,requests:data.requests,cost:'Unknown; Provider billing applies',...data.outgoing},null,2);this.preview.parentElement.open=true;this.confirmButton.hidden=false;this.status.textContent=ui('Review exactly what will leave this device / 核对本次出站内容');
 }
 async start(){
  if(!this.plan||this.planRevision!==this.revision||this.running)throw Error(ui('Preview expired / 请重新预览'));
  if(!confirm(`Send one request to ${this.plan.provider} / ${this.plan.model}? Cost is unknown; Provider billing applies.\n仅发送上方预览内容，确认本次费用？`))return;
  const revision=this.revision;this.running=true;this.confirmButton.hidden=true;this.dirty=false;const expected=this.output.value;
  try{
   const data=await this.rpc('ai.start',{requestId:crypto.randomUUID(),previewId:this.plan.previewId,confirmed:true,confirmBudget:true});
   if(revision!==this.revision){await this.rpc('ai.cancel',{jobId:data.jobId}).catch(()=>{});return;}
   this.job=data.jobId;
   for(let attempt=0;attempt<240&&revision===this.revision;attempt++){
    const result=await this.rpc('ai.job',{jobId:this.job});if(revision!==this.revision)return;
    this.status.textContent=`${result.status} · ${result.cost??'unknown cost'}`;
    if(['succeeded','failed','cancelled','interrupted','deleted'].includes(result.status)){this.displayResult(result,expected);return;}
    await new Promise(r=>setTimeout(r,1000));
   }
   if(revision===this.revision)this.status.textContent=ui('Still running; check local history. No automatic retry / 仍在处理，可查看历史，不会自动重试');
  }finally{if(revision===this.revision)this.running=false;}
 }
 displayResult(result,expected=this.output.value){
  if(!result.valid||!result.result){this.status.textContent=result.error??ui('Result is unavailable or its sources/permissions changed / 结果不可用或来源权限已变化');return;}
  this.lastOutput=result.result.text;
  this.preview.parentElement.open=false;
  if(!this.dirty&&this.output.value===expected)this.output.value=this.lastOutput;
  else this.status.textContent=ui('Your edit was preserved. Use the returned draft only after review / 已保留您的编辑，核对后可采用新草稿');
  const missing=result.result.checks?.missingNumbersOrCurrency??[];
  this.notes.textContent=[...(result.result.notes??[]),missing.length?`Check missing numbers/currency: ${missing.join(', ')}`:ui('Verify amounts, units and commitments before use / 使用前核对商务条件')].join(' · ');
 }
 async showJob(id,rev=this.revision){const expected=this.output.value,result=await this.rpc('ai.job',{jobId:id});if(rev===this.revision)this.displayResult(result,expected);}
 async history(){
  const rev=this.revision,data=await this.rpc('ai.history',{offset:0});if(rev!==this.revision)return;this.historyList.replaceChildren();
  for(const j of data.items){const row=node('div',null,'qt-row');row.append(button(`${j.task} · ${j.status}`,()=>this.guard(()=>this.showJob(j.id))),button(ui('Delete / 删除'),()=>this.guard(async()=>{if(confirm(ui('Delete this local result? Usage billing records remain. / 删除本机结果，保留费用记录？'))){await this.rpc('ai.delete',{jobId:j.id,confirmed:true});await this.history();}})));this.historyList.append(row);}
 }
 async copy(){if(!this.output?.value)throw Error(ui('No draft / 暂无草稿'));await navigator.clipboard.writeText(this.output.value);this.status.textContent=ui('Copied; review and send manually / 已复制，请自行核对发送');}
 adopt(){
  if(this.lastOutput&&this.output.value!==this.lastOutput&&confirm(ui('Replace your current edit with the returned result? / 用新结果替换当前编辑？'))){this.output.value=this.lastOutput;this.dirty=false;}
  if(this.onAdopt&&this.output.value)this.onAdopt(this.output.value);
 }
 renderPhrases(){
  this.phraseSearch=input('search',120);this.phraseSearch.placeholder=ui('Search local phrases / 搜索本机话术');this.category=select([['',ui('All categories / 全部分类')]]);this.favorites=input('checkbox');
  const bar=node('div',null,'qt-row');bar.append(this.phraseSearch,this.category,field(ui('Favorites / 收藏'),this.favorites),button(ui('Search / 搜索'),()=>this.guard(()=>this.listPhrases(0))),button(ui('New / 新建'),()=>this.editPhrase(null)));
  this.phraseList=node('div',null,'qt-phrases');this.phraseDetail=node('div');this.body.append(bar,this.phraseList,this.phraseDetail);this.guard(()=>this.listPhrases(0));
 }
 async listPhrases(offset=0){
  const rev=this.revision,data=await this.rpc('phrases.list',{query:this.phraseSearch.value,category:this.category.value||null,favoritesOnly:this.favorites.checked,offset});if(rev!==this.revision||this.mode!=='phrases')return;
  const category=this.category.value;this.category.replaceChildren(node('option',ui('All categories / 全部分类')));this.category.firstChild.value='';for(const c of data.categories){const o=node('option',c);o.value=c;this.category.append(o);}this.category.value=category;
  this.phraseList.replaceChildren();for(const p of data.items){const item=node('article');item.append(button(`${p.favorite?'★ ':''}${p.title}`,()=>this.guard(()=>this.openPhrase(p.id))),node('small',`${p.category} · ${p.language}`),node('p',p.excerpt));this.phraseList.append(item);}
  const pages=node('div',null,'qt-row');if(offset)pages.append(button(ui('Previous / 上一页'),()=>this.guard(()=>this.listPhrases(Math.max(0,offset-20)))));if(data.nextOffset!==null)pages.append(button(ui('Next / 下一页'),()=>this.guard(()=>this.listPhrases(data.nextOffset))));this.phraseList.append(pages);this.status.textContent=`${data.total} local phrases / 本机话术`;
 }
 async openPhrase(id){
  const rev=this.revision,p=await this.rpc('phrases.get',{id});if(rev!==this.revision||this.mode!=='phrases')return;
  this.phraseDetail.replaceChildren(node('h3',p.title));const values={};for(const v of p.requiredVariables){const i=input('text',300);i.value=v==='customerName'?this.context?.customer?.name??'':v==='companyName'?this.context?.customer?.company_name??'':'';values[v]=i;this.phraseDetail.append(field(v,i));}
  const preview=node('textarea');preview.rows=6;preview.readOnly=true;preview.setAttribute('aria-label','Phrase preview');const bar=node('div',null,'qt-row');
  bar.append(button(ui('Preview variables / 预览变量'),()=>this.guard(async()=>{const answer=await this.rpc('phrases.render',{id:p.id,expectedVersion:p.version,variables:Object.fromEntries(Object.entries(values).filter(([,i])=>i.value.trim()).map(([k,i])=>[k,i.value]))});if(rev!==this.revision)return;preview.value=answer.text??'';this.status.textContent=answer.missing.length?`Fill missing fields: ${answer.missing.join(', ')}`:ui('Review the final text before copying / 复制前核对最终文本');})),button(ui('Copy / 复制'),()=>this.guard(async()=>{if(!preview.value)throw Error(ui('Preview the completed variables first / 请先完整预览'));await navigator.clipboard.writeText(preview.value);})),button(ui('Refine with AI / AI 润色'),()=>{if(!preview.value)return;const text=preview.value;this.invalidate();this.mode=this.modes.value='writing_polish';this.render();this.text.value=text;}),button(ui('Edit / 编辑'),()=>this.editPhrase(p)),button(p.favorite?ui('Unfavorite / 取消收藏'):ui('Favorite / 收藏'),()=>this.guard(async()=>{await this.mutatePhrase('edit',p,{...p,favorite:!p.favorite});await this.listPhrases();})),button(ui('Delete / 删除'),()=>this.guard(async()=>{if(confirm(`Delete ${p.title}? / 删除这条话术？`)){await this.mutatePhrase('delete',p);this.phraseDetail.replaceChildren();await this.listPhrases();}})));
  for(const i of Object.values(values))i.addEventListener('input',()=>preview.value='');
  this.phraseDetail.append(preview,bar,node('small',ui('No automatic insertion or sending. / 不自动填入或发送。')));
 }
 editPhrase(p){
  const title=input(),category=input('text',80),language=input('text',40),sort=input('number'),text=node('textarea');text.rows=6;text.maxLength=3000;title.value=p?.title??'';category.value=p?.category??'introduction';language.value=p?.language??'English';sort.value=String(p?.sort??0);sort.min='0';sort.max='100000';text.value=p?.text??'';
  this.phraseDetail.replaceChildren(node('h3',p?ui('Edit local phrase / 编辑话术'):ui('New local phrase / 新建话术')),field(ui('Title / 名称'),title),field(ui('Category / 分类'),category),field(ui('Language / 语言'),language),field(ui('Sort order / 排序值'),sort),field(ui('Template / 模板'),text),node('small','Variables: {{customerName}}, {{companyName}}, {{productName}}, {{userName}}, {{userCompany}}, {{selectedBusinessInfo}}. No code or expressions.'),button(ui('Save after review / 确认保存'),()=>this.guard(async()=>{await this.mutatePhrase(p?'edit':'create',p,{title:title.value,category:category.value,language:language.value,sort:Number(sort.value),text:text.value,favorite:p?.favorite??false});this.phraseDetail.replaceChildren();await this.listPhrases();}),'qt-primary'));
 }
 mutatePhrase(action,p,draft){return this.rpc('phrases.mutate',{commandId:crypto.randomUUID(),action,...(p?{id:p.id,expectedVersion:p.version}:{}),...(draft?{draft:Object.fromEntries(['title','category','language','sort','text','favorite'].map(k=>[k,draft[k]]))}:{}),confirmed:true});}
 intent(value){if(!value||!['translation','writing_polish'].includes(value.task)||typeof value.text!=='string'||value.text.length>8000)return;this.invalidate();this.mode=this.modes.value=value.task;this.render();this.text.value=value.text;this.status.textContent=ui('Selected text only. Preview before sending / 仅选中文字，预览后才发送');}
 destroy(){this.invalidate();this.mediaTool?.destroy();this.destroyed=true;document.removeEventListener('fly:bridge',this.bridge);this.root.replaceChildren();}
}
