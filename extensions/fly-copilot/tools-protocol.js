export const toolScopes=['files.screenshots.write','ai.quick.read','ai.quick.invoke','ai.terms.read','phrases.read','phrases.write','customers.create','customers.notes.write','customers.followup.write','tasks.create','ai.media.read','ai.media.invoke','ai.media.attachments'];
const fields={
 'screenshots.begin':['requestId','name','size','checksum','folderId','customerId','target','confirmed'],
 'screenshots.chunk':['uploadId','offset','data','checksum'],'screenshots.save':['uploadId','confirmed'],'screenshots.cancel':['uploadId'],
 'ai.models':[],'ai.terms':['offset','query'],
 'ai.preview':['task','input','provider','model','sourceLanguage','targetLanguage','style','instruction','termIds','context','useMemory','force'],
 'ai.start':['requestId','previewId','confirmed','confirmBudget'],'ai.job':['jobId'],'ai.cancel':['jobId'],'ai.delete':['jobId','confirmed'],'ai.history':['offset'],
 'phrases.folders_list':[],'phrases.folders_mutate':['action','id','name','parentId','expectedVersion','commandId','confirmed'],
 'phrases.list':['query','category','favoritesOnly','offset'],'phrases.get':['id'],'phrases.render':['id','expectedVersion','variables'],
 'phrases.mutate':['commandId','action','id','expectedVersion','draft','confirmed'],
 'actions.options':[],'actions.context':['context','customerId'],'actions.duplicates':['name','companyName','website'],
 'actions.preview':['type','context','customerId','note','communication','schedule','task','requirement','sourceIds','capture','existingCustomerId'],
 'actions.commit':['previewId','commandId','confirmed'],
 'media.models':[],'media.upload_create':['requestId','name','mime','size','checksum','confirmed'],
 'media.upload_chunk':['uploadId','offset','data','checksum'],'media.upload_finish':['uploadId'],'media.upload_cancel':['uploadId'],
 'media.preview':['assetId','provider','model','task','input'],'media.start':['previewId','requestId','confirmed','confirmBudget'],
 'media.job':['jobId'],'media.cancel':['jobId'],'media.delete':['jobId','confirmed'],
 'media.asset_delete':['assetId','confirmed'],
 'media.history':['offset'],
};
const object=v=>v&&typeof v==='object'&&!Array.isArray(v);
const size=v=>new TextEncoder().encode(JSON.stringify(v)).length;
export function validToolRequest(page,value){
 if(!['workspace.html','sidepanel.html'].includes(page)||!object(value)||!fields[value.view]||Object.keys(value).some(k=>!['view','payload'].includes(k))||!object(value.payload)||size(value)>32000)return false;
 if(Object.keys(value.payload).some(k=>!fields[value.view].includes(k)))return false;
 return value;
}
export function validToolReply(view,data){
 if(!object(data)||size(data)>40000)return false;
 switch(view){
 case 'screenshots.begin':case 'screenshots.chunk':return typeof data.uploadId==='string'&&Number.isSafeInteger(data.offset)&&Number.isSafeInteger(data.size);
 case 'screenshots.save':return typeof data.id==='string'&&data.saved===true;
 case 'screenshots.cancel':return data.cancelled===true;
 case 'ai.models':return Array.isArray(data.models)&&Array.isArray(data.providers);
 case 'ai.terms':return Array.isArray(data.items)&&data.items.length<=20;
 case 'ai.preview':return data.cached===true?typeof data.jobId==='string'&&data.requests===0:typeof data.previewId==='string'&&data.requests===1&&object(data.outgoing);
 case 'ai.start':return typeof data.jobId==='string'&&typeof data.status==='string';
 case 'ai.job':case 'ai.cancel':return typeof data.id==='string'&&typeof data.status==='string'&&typeof data.valid==='boolean';
 case 'ai.delete':return data.deleted===true;
 case 'ai.history':return Array.isArray(data.items)&&data.items.length<=10;
 case 'phrases.folders_list':case 'phrases.folders_mutate':return Array.isArray(data.items)&&data.items.length<=100;
 case 'phrases.list':return Array.isArray(data.items)&&data.items.length<=20&&Array.isArray(data.categories);
 case 'phrases.get':return typeof data.id==='string'&&typeof data.text==='string'&&Array.isArray(data.requiredVariables);
 case 'phrases.render':return Array.isArray(data.missing)&&(data.text===null||typeof data.text==='string');
 case 'phrases.mutate':return typeof data.id==='string'&&(data.deleted===true||Number.isSafeInteger(data.version));
 case 'actions.options':return Array.isArray(data.categories)&&Array.isArray(data.statuses);
 case 'actions.context':return object(data.customer)&&Array.isArray(data.sources)&&data.sources.length<=10&&Array.isArray(data.tasks)&&data.tasks.length<=20;
 case 'actions.duplicates':return Array.isArray(data.items)&&data.items.length<=10;
 case 'actions.preview':return typeof data.previewId==='string'&&Array.isArray(data.writes)&&object(data.data);
 case 'actions.commit':return typeof data.customerId==='string'&&data.confirmed===true;
 case 'media.models':return Array.isArray(data.models)&&data.liveVerified===false&&Number.isSafeInteger(data.maxBytes);
 case 'media.history':return Array.isArray(data.items)&&data.items.length<=10;
 case 'media.upload_create':case 'media.upload_chunk':return typeof data.uploadId==='string'&&Number.isSafeInteger(data.offset)&&Number.isSafeInteger(data.size);
 case 'media.upload_finish':return typeof data.id==='string'&&typeof data.mime==='string'&&typeof data.checksum==='string';
 case 'media.upload_cancel':return data.cancelled===true;
 case 'media.preview':return typeof data.previewId==='string'&&object(data.asset)&&data.requests===1;
 case 'media.start':return typeof data.jobId==='string'&&typeof data.status==='string';
 case 'media.job':case 'media.cancel':return typeof data.id==='string'&&typeof data.status==='string'&&typeof data.valid==='boolean';
 case 'media.delete':case 'media.asset_delete':return data.deleted===true;
 default:return false;
 }
}
