const zh=navigator.language.startsWith('zh'),t=(cn,en)=>zh?cn:en;
const labels={orderNumber:t('PI 发票号 / 订单号','PI / order number'),customerId:t('关联客户','Customer'),deliveryDate:t('交货日期','Delivery date'),name:t('客户姓名','Customer name'),companyName:t('公司','Company'),country:t('国家','Country'),website:t('网站','Website'),categoryId:t('客户级别','Customer level'),statusId:t('客户状态','Customer status'),nextAction:t('下一步行动','Next action'),nextFollowUpDate:t('下次跟进','Next follow-up'),source:t('来源','Source'),title:t('任务名称','Task title'),description:t('补充说明','Description'),listId:t('任务清单','Task list'),dueDate:t('日期','Due date'),importance:t('重要','Important'),urgency:t('紧急','Urgent'),completed:t('已完成','Completed')};
const errors={order_number_exists:t('订单号已存在，请使用其他 PI 发票号。','Order number already exists. Use another PI number.'),scope_required:t('请在 Fly 桌面端授予相应业务权限。','Grant the corresponding business permission in Fly Desktop.'),version_conflict:t('内容已在其他页面修改。你的输入保留，请关闭后重新打开最新详情。','Changed elsewhere. Your input is kept; close and reopen the latest details.'),preview_expired:t('确认已过期，请重新预览。','Confirmation expired. Preview again.'),customer_name_exists:t('客户姓名已存在，请先检查列表。','Customer name already exists. Check the list first.'),browser_unpaired:t('连接或授权已改变，请重新连接后再试。','Connection or permission changed. Reconnect before retrying.')};
const node=(tag,text)=>{const el=document.createElement(tag);if(text!==undefined)el.textContent=text;return el;};
export class WorkspaceBusiness {
 constructor({changed=()=>{}}={}){
  this.changed=changed;this.generation=0;this.scopes=[];this.supported=false;
  this.dialog=node('dialog');this.dialog.id='entity-drawer';this.dialog.setAttribute('aria-label',t('业务详情','Business details'));document.body.append(this.dialog);
  this.dialog.addEventListener('close',()=>{this.generation++;});
 }
 async rpc(view,payload){const reply=await chrome.runtime.sendMessage({op:'workspace',data:{view,payload}});if(reply?.state!=='ready')throw Error(reply?.state??'service_unavailable');return reply.data;}
 connection(state){this.scopes=state?.scopes??[];this.supported=state?.state==='connected'&&state.workspaceBusiness===1;}
 async open(kind,id=null){
  const generation=++this.generation;this.dialog.replaceChildren();
  const close=node('button',t('关闭','Close'));close.className='drawer-close';close.addEventListener('click',()=>this.dialog.close());
  const title=node('h2',kind==='orders'?id?t('订单详情','Order details'):t('新建订单','New order'):kind==='customers'?id?t('客户详情','Customer details'):t('新建客户','New customer'):id?t('任务详情','Task details'):t('新建任务','New task'));
  const status=node('p',t('正在读取本机数据…','Loading local data…'));status.setAttribute('role','status');this.dialog.append(close,title,status);if(!this.dialog.open)this.dialog.showModal();
  if(!this.supported){status.textContent=t('请连接配套新版 Fly Service，并启用工作台业务权限。','Connect the matching Fly Service and enable Workspace business permissions.');return;}
  try{
   const [detail,options]=await Promise.all([id?this.rpc('business_detail',{kind,id}):Promise.resolve({kind,id:null,version:0,fields:{},truncated:[]}),this.rpc('business_options',{kind})]);
   if(generation!==this.generation)return;
   const operation=id?'update':'create',canWrite=this.scopes.includes(`${kind}.${operation}`),dirty=new Set(),inputs=new Map(),form=node('form');form.className='entity-form';
   const fields=kind==='orders'?id?['statusId','deliveryDate']:['customerId','orderNumber','statusId']:kind==='customers'?id?['name','companyName','country','categoryId','statusId','website','nextAction','nextFollowUpDate']:['name','country','categoryId','statusId','source']:['title','description','dueDate','listId','importance','urgency',...(id?['completed']:[])];
   for(const field of fields){
    const label=node('label'),span=node('span',kind==='orders'&&field==='statusId'?t('订单状态','Order status'):labels[field]);let input;
    if(['categoryId','statusId','listId','customerId'].includes(field)){
     input=node('select');const empty=node('option',t('请选择','Choose'));empty.value='';input.append(empty);
     for(const row of options[field==='customerId'?'customers':field==='categoryId'?'categories':field==='statusId'?'statuses':'lists']??[]){const option=node('option',row.name);option.value=row.id;input.append(option);}
     input.value=detail.fields[field]??(field==='listId'?'inbox':kind==='orders'&&field==='statusId'?'order-awaiting-deposit':'');
    }else if(field==='description'){input=node('textarea');input.rows=4;input.maxLength=4000;input.value=detail.fields[field]??'';
    }else{input=node('input');
     if(['importance','urgency','completed'].includes(field)){input.type='checkbox';input.checked=detail.fields[field]===true;label.className='check';}
     else{input.type=['dueDate','nextFollowUpDate','deliveryDate'].includes(field)?'date':'text';input.maxLength=field==='orderNumber'?120:['name','title','country','source'].includes(field)?200:500;input.value=(detail.fields[field]??'').toString().slice(0,input.type==='date'?10:500);}
    }
    input.name=field;input.disabled=!canWrite;
    input.required=['name','title'].includes(field)||(!id&&kind==='orders'&&['customerId','orderNumber','statusId'].includes(field))||(!id&&kind==='customers'&&['country','categoryId','statusId'].includes(field));
    input.addEventListener('input',()=>dirty.add(field));input.addEventListener('change',()=>dirty.add(field));label.append(span,input);form.append(label);inputs.set(field,input);
   }
   if(kind==='orders'&&id){
    title.textContent=`${t('订单','Order')} · ${detail.orderNumber}`;
    const financial=node('section');financial.className='business-review';
    financial.append(node('h3',t('订单财务','Order finances')));
    const money=(n,c)=>n===null?t('缺少汇率，无法换算','Unavailable without exchange rate'):`${c} ${(n/100).toLocaleString(undefined,{minimumFractionDigits:2,maximumFractionDigits:2})}`;
    if(detail.financialRestricted)financial.append(node('p',t('在 Fly 设置中确认订单财务权限后查看。','Approve order finance access in Fly Settings to view amounts.')));
    else if(detail.financial?.unavailable)financial.append(node('p',t('明细较多，请在桌面查看完整财务。','Open Desktop to view this large financial record.')));
    else{const f=detail.financial;for(const [label,amount,currency]of [[t('销售金额','Sales'),f.salesMinor,f.salesCurrency],[t('已收款','Received'),f.receivedMinor,f.salesCurrency],[t('待收款','Outstanding'),f.outstandingMinor,f.salesCurrency],[t('预计利润','Estimated profit'),f.estimatedProfitMinor,f.profitCurrency]])financial.append(node('p',`${label}: ${money(amount,currency)}`));if(!f.hasCostRecords)financial.append(node('p',t('尚无成本明细，预计利润未反映未录入费用。','No cost records; the estimate excludes unrecorded expenses.')));}
    this.dialog.append(financial);
   }
   let customerSearch;
   if(kind==='orders'&&!id){
    const label=node('label');label.append(node('span',t('搜索客户','Search customers')));customerSearch=node('input');customerSearch.type='search';customerSearch.maxLength=120;customerSearch.placeholder=t('输入客户名称或公司','Customer or company name');label.append(customerSearch);form.prepend(label);
    let lookup=0,timer;customerSearch.addEventListener('input',()=>{clearTimeout(timer);const run=++lookup;timer=setTimeout(async()=>{if(generation!==this.generation||!review.hidden)return;try{const result=await this.rpc('business_options',{kind:'orders',query:customerSearch.value.trim()});if(run!==lookup||generation!==this.generation||!review.hidden)return;const select=inputs.get('customerId'),old=select.value;select.replaceChildren(node('option',t('请选择客户','Choose customer')));select.firstChild.value='';for(const customer of result.customers){const option=node('option',customer.name);option.value=customer.id;select.append(option);}select.value=old;status.textContent=t('最多展示100位匹配客户，请继续输入缩小范围。','Up to 100 matches. Refine the name to narrow the list.');}catch{if(generation===this.generation)status.textContent=t('客户搜索失败，请重试。','Customer search failed. Retry.');}},250);});
   }
   const save=node('button',t('预览并保存','Preview & save'));save.type='submit';save.disabled=!canWrite;
   const review=node('section');review.className='business-review';review.hidden=true;
   status.textContent=canWrite?'':errors.scope_required;
   if(detail.truncated?.length)status.textContent=t('部分长文本已缩短显示；未编辑的字段将完整保留。','Some long text is shortened. Untouched fields remain complete.');
   const help=node('p',t('聊天分析与渠道绑定请在已核对会话的 Copilot 中操作。','Use Copilot on a verified conversation for chat analysis and channel binding.'));help.className='muted';if(kind==='orders')help.textContent=t('收付款及成本明细请在桌面订单中管理。','Manage receipts and cost entries in Desktop orders.');
   form.append(save);this.dialog.append(form,review,help);
   form.addEventListener('submit',async event=>{
    event.preventDefault();save.disabled=true;review.hidden=true;
    const fields={};for(const [key,input]of inputs){if(id&&!dirty.has(key))continue;fields[key]=input.type==='checkbox'?input.checked:['dueDate','nextFollowUpDate','deliveryDate','categoryId','statusId','customerId'].includes(key)?input.value||null:input.value.trim();}
    if(!id&&kind==='tasks'&&!fields.listId)fields.listId='inbox';
    if(!Object.keys(fields).length){status.textContent=t('没有修改。','No changes.');save.disabled=false;return;}
    try{
     const plan=await this.rpc('business_preview',{kind,id,expectedVersion:detail.version,fields,requestId:crypto.randomUUID()});
     if(generation!==this.generation)return;
     review.replaceChildren(node('h3',t('确认本次修改','Confirm these changes')));
     const summary=node('dl');for(const [key,value]of Object.entries(plan.fields)){summary.append(node('dt',labels[key]??key),node('dd',typeof value==='boolean'?value?t('是','Yes'):t('否','No'):value===null?t('清空','Clear'):inputs.get(key)?.tagName==='SELECT'?inputs.get(key).selectedOptions[0]?.textContent??value:value));}review.append(summary);
     const confirm=node('button',t('确认保存到 Fly','Confirm save to Fly')),back=node('button',t('返回编辑','Back to edit'));review.append(back,confirm);review.hidden=false;
     for(const input of inputs.values())input.disabled=true;if(customerSearch)customerSearch.disabled=true;
     back.addEventListener('click',()=>{review.hidden=true;for(const input of inputs.values())input.disabled=false;if(customerSearch)customerSearch.disabled=false;save.disabled=false;});
     confirm.addEventListener('click',async()=>{
      confirm.disabled=back.disabled=true;
      try{const result=await this.rpc('business_commit',{previewId:plan.previewId,confirmed:true});this.changed(result);if(generation===this.generation)await this.open(kind,result.id);}
      catch(error){if(generation===this.generation){status.textContent=errors[error.message]??t('保存失败，输入已保留，请重试。','Save failed. Your input is kept; retry.');confirm.disabled=back.disabled=false;}}
     });
     status.textContent=t('请核对后确认；不会自动提交。','Review before confirming. Nothing is submitted automatically.');review.scrollIntoView({block:'nearest'});
    }catch(error){if(generation===this.generation){status.textContent=errors[error.message]??t('无法预览，请检查输入或连接。','Could not preview. Check the fields and connection.');save.disabled=false;}}
   });
  }catch(error){if(generation===this.generation)status.textContent=errors[error.message]??t('无法读取详情，请重试。','Could not load details. Retry.');}
 }
}
