export const toolScopes=['ai.quick.read','ai.quick.invoke','ai.terms.read','phrases.read','phrases.write'];
const fields={
 'ai.models':[],'ai.terms':['offset','query'],
 'ai.preview':['task','input','provider','model','sourceLanguage','targetLanguage','style','instruction','termIds','context','useMemory','force'],
 'ai.start':['requestId','previewId','confirmed','confirmBudget'],'ai.job':['jobId'],'ai.cancel':['jobId'],'ai.delete':['jobId','confirmed'],'ai.history':['offset'],
 'phrases.list':['query','category','favoritesOnly','offset'],'phrases.get':['id'],'phrases.render':['id','expectedVersion','variables'],
 'phrases.mutate':['commandId','action','id','expectedVersion','draft','confirmed'],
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
 case 'ai.models':return Array.isArray(data.models)&&Array.isArray(data.providers);
 case 'ai.terms':return Array.isArray(data.items)&&data.items.length<=20;
 case 'ai.preview':return data.cached===true?typeof data.jobId==='string'&&data.requests===0:typeof data.previewId==='string'&&data.requests===1&&object(data.outgoing);
 case 'ai.start':return typeof data.jobId==='string'&&typeof data.status==='string';
 case 'ai.job':case 'ai.cancel':return typeof data.id==='string'&&typeof data.status==='string'&&typeof data.valid==='boolean';
 case 'ai.delete':return data.deleted===true;
 case 'ai.history':return Array.isArray(data.items)&&data.items.length<=10;
 case 'phrases.list':return Array.isArray(data.items)&&data.items.length<=20&&Array.isArray(data.categories);
 case 'phrases.get':return typeof data.id==='string'&&typeof data.text==='string'&&Array.isArray(data.requiredVariables);
 case 'phrases.render':return Array.isArray(data.missing)&&(data.text===null||typeof data.text==='string');
 case 'phrases.mutate':return typeof data.id==='string'&&(data.deleted===true||Number.isSafeInteger(data.version));
 default:return false;
 }
}
