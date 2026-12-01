import {ui} from './ui-language.js';
import {toolsRpc} from './quick-tools.js';
const n=(tag,text)=>{const e=document.createElement(tag);if(text!=null)e.textContent=text;return e;};
const b=(text,run)=>{const e=n('button',text);e.type='button';e.addEventListener('click',run);return e;};
const label=(text,control)=>{const e=n('label',text);control.setAttribute('aria-label',text);e.append(control);return e;};
const input=(type='text',max=500)=>{const e=n('input');e.type=type;e.maxLength=max;return e;};
const area=(max=4000)=>{const e=n('textarea');e.rows=3;e.maxLength=max;return e;};
const select=entries=>{const e=n('select');for(const [id,name]of entries){const o=n('option',name);o.value=id;e.append(o);}return e;};
const dateOnly=d=>`${d.getFullYear()}-${String(d.getMonth()+1).padStart(2,'0')}-${String(d.getDate()).padStart(2,'0')}`;
const requirementLabels={product:ui('Product / 产品'),specifications:ui('Specifications / 规格'),material:ui('Material / 材质'),color:ui('Color / 颜色'),weight:ui('Weight / 重量'),quantity:ui('Quantity / 数量'),targetPrice:ui('Target price / 目标价'),quality:ui('Quality / 质量'),payment:ui('Payment / 付款'),delivery:ui('Delivery / 交期'),sample:ui('Sample / 样品'),notes:ui('Notes / 备注')};

export class BusinessActions{
 constructor(root,{rpc=toolsRpc,verifyContext=async()=>true,capture=false}={}){
  this.root=root;this.rpc=rpc;this.verifyContext=verifyContext;this.capture=capture;this.generation=0;this.context=null;this.busy=false;root.classList.add('qt');
  this.status=n('p');this.status.setAttribute('role','status');this.body=n('div');this.body.className='qt-body';root.replaceChildren(n('h2',capture?ui('Collect a business lead / 收集客户'):ui('Next steps / 客户行动')),this.status,this.body);capture?this.renderCapture():this.renderCustomer();
  this.bridge=e=>{if(e.detail?.state!=='connected')this.invalidate(ui('Fly connection changed / 连接已变化'));};document.addEventListener('fly:bridge',this.bridge);
 }
 async safe(run){if(this.busy)return;this.busy=true;try{await run();}catch(e){this.status.textContent=e.message;}finally{this.busy=false;}}
 invalidate(message=''){this.generation++;this.plan=null;this.confirm&&(this.confirm.hidden=true);this.preview&&(this.preview.textContent='');this.status.textContent=message;}
 setContext(value){const key=c=>JSON.stringify([c?.platform,c?.account,c?.conversation,c?.bindingVersion,c?.contextGeneration,c?.customer?.id]);if(key(value)!==key(this.context)){this.invalidate(ui('Customer changed. Review before saving / 客户已变化，请重新核对'));this.context=value;if(!this.capture)this.renderCustomer();}}
 reviewControls(){
  this.preview=n('pre');this.preview.className='qt-preview';this.confirm=b(ui('Confirm these changes / 确认以上改动'),()=>this.safe(()=>this.commit()));this.confirm.className='qt-primary';this.confirm.hidden=true;
  this.body.append(this.preview,this.confirm,b(ui('Reject / 取消'),()=>this.invalidate(ui('Discarded; no business data changed / 已取消，未修改业务数据'))));
 }
 renderCustomer(){
  this.body.replaceChildren();this.body.append(n('p',this.context?.customer?.name??ui('Verify a chat identity and bind a customer first / 请先核对会话并绑定客户')));
  this.communication=area();this.note=area();this.follow=input('checkbox');this.task=input('checkbox');this.date=input('date');this.nextAction=input('text',500);this.title=input('text',200);this.priority=select([['normal',ui('Normal / 普通')],['high',ui('Important / 重要')],['urgent',ui('Important + urgent / 重要紧急')]]);
  const dates=n('div');dates.className='qt-row';for(const [days,text]of [[0,ui('Today / 今天')],[1,ui('Tomorrow / 明天')],[3,ui('In 3 days / 三天后')],[7,ui('Next week / 下周')]])dates.append(b(text,()=>{const d=new Date();d.setDate(d.getDate()+days);this.date.value=dateOnly(d);this.invalidate();}));
  const optional=n('details');optional.append(n('summary',ui('Confirmed requirements · 已确认采购需求')),n('small',ui('Select original saved messages below. No model output is executed automatically. / 请选择原始消息，不自动执行模型建议。')));this.requirements={};for(const [key,text]of Object.entries(requirementLabels)){const i=input();this.requirements[key]=i;optional.append(label(text,i));}
  this.sources=n('div');this.sources.className='qt-terms';this.tasks=n('div');
  this.body.append(label(ui('Completed communication only / 已完成沟通（选填）'),this.communication),label(ui('Customer note / 客户备注（选填）'),this.note),label(ui('Set next follow-up date / 安排下次跟进'),this.follow),dates,label(ui('Date / 日期'),this.date),label(ui('Next action / 下次内容'),this.nextAction),label(ui('Also create an independent task / 创建独立任务'),this.task),label(ui('Task title / 任务名称'),this.title),label(ui('Priority / 优先级'),this.priority),optional,b(ui('Load saved sources & linked tasks / 查看原始消息与关联任务'),()=>this.safe(()=>this.loadContext())),this.sources,this.tasks,b(ui('Preview changes / 预览业务改动'),()=>this.safe(()=>this.prepare())));
  this.reviewControls();this.body.append(n('small',ui('Setting a future date does not record a completed follow-up. Memory proposals remain in Customer memory for separate confirmation. / 安排日期不会标记沟通完成，记忆候选在客户记忆中另行确认。')));
  this.watchEdits();
 }
 watchEdits(){for(const e of this.body.querySelectorAll('input,textarea,select'))e.addEventListener('input',()=>this.invalidate());}
 async checkedContext(){const c=this.context;if(!c?.customer||!await this.verifyContext(c))throw Error('ACTION_VERIFY_CURRENT_CUSTOMER');return {context:{...(c.platform&&c.platform!=='whatsapp'?{platform:c.platform}:{}),account:c.account,conversation:c.conversation,bindingVersion:c.bindingVersion},customerId:c.customer.id};}
 async loadContext(){
  const run=this.generation,ctx=await this.checkedContext(),data=await this.rpc('actions.context',ctx);if(run!==this.generation)return;
  this.sources.replaceChildren(n('h3',ui('Original chat evidence / 原始聊天来源')));for(const s of data.sources){const box=input('checkbox');box.value=s.id;box.addEventListener('change',()=>this.invalidate());this.sources.append(label(s.excerpt,box));}
  if(data.sourcesRestricted)this.sources.append(n('small',ui('Saved-chat permission is required / 请在桌面授予聊天读取权限')));
  this.tasks.replaceChildren(n('h3',ui('Explicitly linked open tasks / 已明确关联的未完成任务')));for(const t of data.tasks)this.tasks.append(n('p',t.title));if(!data.tasks.length)this.tasks.append(n('small',data.tasksRestricted?ui('Task read permission required / 需要任务读取权限'):ui('No explicitly linked task. Unrelated tasks are not inferred. / 暂无明确关联任务，不猜测其他任务归属。')));
 }
 async prepare(){
  this.invalidate();const run=this.generation,ctx=await this.checkedContext(),spec={type:'customer',...ctx};
  if(this.note.value.trim())spec.note=this.note.value;
  if(this.communication.value.trim())spec.communication=this.communication.value;
  if(this.follow.checked)spec.schedule={date:this.date.value,nextAction:this.nextAction.value};
  if(this.task.checked)spec.task={title:this.title.value,date:this.date.value||null,description:this.nextAction.value,priority:this.priority.value};
  const requirements=Object.fromEntries(Object.entries(this.requirements).filter(([,i])=>i.value.trim()).map(([k,i])=>[k,i.value]));if(Object.keys(requirements).length){spec.requirement=requirements;spec.sourceIds=[...this.sources.querySelectorAll('input:checked')].map(e=>e.value);}
  const data=await this.rpc('actions.preview',spec);if(run!==this.generation)return;this.showPreview(data);
 }
 showPreview(data){
  this.plan={...data,generation:this.generation,commandId:crypto.randomUUID()};
  const lines=[data.customer?.name??ui('New customer / 新客户'),'',...data.writes.map(w=>'• '+w),''];
  const write=(value,indent='')=>{for(const [k,v]of Object.entries(value)){if(['type','context','sourceIds','customerId'].includes(k)||v==null||v==='')continue;if(k==='categoryId'){lines.push('Customer level: '+(this.category?.selectedOptions[0]?.textContent??v));continue;}if(k==='statusId'){lines.push('Customer status: '+(this.statusChoice?.selectedOptions[0]?.textContent??v));continue;}if(typeof v==='object'){lines.push(indent+k+':');write(v,indent+'  ');}else lines.push(indent+(requirementLabels[k]??k)+': '+v);}};
  write(data.data);if(data.sources?.length)lines.push('',`${data.sources.length} verified original chat references / 已核实原始消息来源`);
  this.preview.textContent=lines.join('\n');this.confirm.hidden=false;this.status.textContent=ui('Review each business write. Nothing has been saved yet. / 请逐项核对，目前尚未写入。');
 }
 async commit(){
  const p=this.plan;if(!p||p.generation!==this.generation)throw Error('ACTION_PREVIEW_EXPIRED');if(!this.capture)await this.checkedContext();if(p.generation!==this.generation)return;
  if(!confirm(ui('Save exactly the changes shown above? / 确认保存以上列出的业务改动？')))return;
  // Keep this same commandId after a timeout; never mint a second write retry.
  const data=await this.rpc('actions.commit',{previewId:p.previewId,commandId:p.commandId,confirmed:true});if(p.generation!==this.generation)return;
  this.status.textContent=ui('Saved locally / 已保存到 Fly')+(data.taskId?ui(' · Follow-up task created / 已创建跟进任务'):'');this.savedResult=data;this.confirm.hidden=true;this.plan=null;
 }
 renderCapture(){
  this.body.replaceChildren(n('p',ui('Only selected public information and your edits. No automatic contact scan or merge. / 仅收集主动选择的公开信息，不扫描联系人或自动合并。')));this.fields={};
  for(const [key,text,max]of [['name',ui('Contact or customer name / 客户姓名'),200],['companyName',ui('Company / 公司'),200],['country',ui('Country / 国家'),200],['website',ui('Public website / 网站'),500],['email',ui('Public business email / 商务邮箱'),250],['phone',ui('Public business phone / 商务电话'),100],['source',ui('Source / 来源'),250],['products',ui('Interested products / 意向产品'),250],['introduction',ui('Company introduction / 公司介绍'),1500],['notes',ui('Your note / 备注'),1500],['pageTitle',ui('Source page title / 来源页标题'),250],['pageUrl',ui('Source page URL (no query tokens) / 来源地址'),1000],['selection',ui('Explicitly selected text / 主动选择的文字'),2000]]){const i=max>500?area(max):input('text',max);this.fields[key]=i;this.body.append(label(text,i));}
  this.category=select([]);this.statusChoice=select([]);this.existing=select([['',ui('Create a new customer / 新建客户')]]);this.candidates=n('div');
  this.body.append(label(ui('Customer level / 客户级别'),this.category),label(ui('Customer status / 客户状态'),this.statusChoice),b(ui('Load existing levels & statuses / 加载级别与状态'),()=>this.safe(()=>this.loadOptions())),b(ui('Check possible duplicates / 检查可能重复客户'),()=>this.safe(()=>this.duplicates())),this.candidates,label(ui('Save destination / 保存目标'),this.existing),b(ui('Preview customer capture / 预览保存客户'),()=>this.safe(()=>this.prepareCapture())));
  this.reviewControls();this.watchEdits();
 }
 async loadOptions(){const rev=this.generation,data=await this.rpc('actions.options');if(rev!==this.generation)return;for(const [control,rows]of [[this.category,data.categories],[this.statusChoice,data.statuses]]){control.replaceChildren();for(const r of rows){const o=n('option',r.name);o.value=r.id;control.append(o);}}}
 async duplicates(){
  const rev=this.generation,data=await this.rpc('actions.duplicates',{name:this.fields.name.value,companyName:this.fields.companyName.value,website:this.fields.website.value});if(rev!==this.generation)return;
  this.existing.replaceChildren();const create=n('option',ui('Create a new customer / 新建客户'));create.value='';this.existing.append(create);this.candidates.replaceChildren(n('p',data.items.length?ui('Possible matches; choose manually. Existing fields will not be overwritten. / 可能重复，请手动选择；关联时仅添加来源备注。'):ui('No candidate in this bounded search. This does not guarantee uniqueness. / 本次有限查询未发现匹配，不代表绝无重复。')));
  for(const r of data.items){const o=n('option',[r.name,r.company_name,r.country].filter(Boolean).join(' · '));o.value=r.id;this.existing.append(o);}
  this.duplicateStamp=this.captureStamp();
 }
 captureStamp(){return JSON.stringify(Object.fromEntries(Object.entries(this.fields).map(([k,v])=>[k,v.value])));}
 async prepareCapture(){
  if(this.duplicateStamp!==this.captureStamp())throw Error(ui('Review possible duplicates first / 请先检查可能重复客户'));
  this.invalidate();const rev=this.generation,capture={...Object.fromEntries(Object.entries(this.fields).map(([k,v])=>[k,v.value])),categoryId:this.category.value,statusId:this.statusChoice.value};
  const data=await this.rpc('actions.preview',{type:'capture',capture,...(this.existing.value?{existingCustomerId:this.existing.value}:{})});if(rev===this.generation)this.showPreview(data);
 }
 intent(value){if(!this.capture||!value||Date.now()-value.at>60000)return;this.invalidate();for(const k of ['pageTitle','pageUrl','selection'])if(typeof value[k]==='string')this.fields[k].value=value[k];this.fields.source.value='Public web page';this.status.textContent=ui('Selected page information only. Review and complete the fields. / 仅接收主动选择的网页信息，请核对并填写。');}
 destroy(){this.invalidate();document.removeEventListener('fly:bridge',this.bridge);this.root.replaceChildren();}
}
