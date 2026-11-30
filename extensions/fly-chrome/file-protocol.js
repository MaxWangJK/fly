export const fileScopes=['files.metadata.read','files.customer.read','files.preview','files.transfer','files.recent.read','files.favorites.write'];
const keys={list:['query','folderId','customerId','type','offset','limit','tagId'],recent:['query','folderId','customerId','type','offset','limit','tagId'],favorites:['query','folderId','customerId','type','offset','limit','tagId'],folders:['parentId','offset','limit'],metadata:['fileId'],thumbnail:['fileId'],favorite:['fileId','favorite'],transfer_create:['fileId','version','confirmed','target','crossCustomerConfirmed','requestId']};
for(const view of ['status','read','pause','resume','cancel','complete'])keys[`transfer_${view}`]=['transferId','offset','checksum','size','purpose'];
export function validFileRequest(page,value) {
 if(!['sidepanel.html','workspace.html'].includes(page)||!value||!keys[value.view]||Object.keys(value).some(k=>!['view','payload'].includes(k))||!value.payload||typeof value.payload!=='object'||Array.isArray(value.payload))return false;
 if(Object.keys(value.payload).some(k=>!keys[value.view].includes(k))||new TextEncoder().encode(JSON.stringify(value)).length>32000)return false;
 return value;
}
const id=value=>typeof value==='string'&&/^[a-zA-Z0-9_-]{1,128}$/.test(value);
const file=value=>value&&id(value.id)&&typeof value.name==='string'&&value.name.length<=180&&Number.isSafeInteger(value.size)&&value.size>=0&&typeof value.mime==='string'&&/^[0-9a-f]{64}$/.test(value.version??'');
export function validFileReply(view,data) {
 if(!data||typeof data!=='object'||Array.isArray(data)||new TextEncoder().encode(JSON.stringify(data)).length>40000)return false;
 if(['list','recent','favorites'].includes(view))return Array.isArray(data.items)&&data.items.length<=30&&data.items.every(file)&&Number.isSafeInteger(data.total)&&data.total>=0&&(data.nextOffset===null||Number.isSafeInteger(data.nextOffset)&&data.nextOffset>=0);
 if(view==='folders')return Array.isArray(data.items)&&data.items.length<=50&&data.items.every(f=>id(f.id)&&typeof f.name==='string');
 if(view==='metadata')return file(data);
 if(view==='favorite')return id(data.id)&&typeof data.favorite==='boolean';
 if(view==='thumbnail')return data.unavailable===true || data.mime==='image/png'&&typeof data.data==='string'&&data.data.length<=21848&&/^[a-zA-Z0-9+/]*={0,2}$/.test(data.data);
 if(view==='transfer_read')return id(data.transferId)&&Number.isSafeInteger(data.offset)&&data.offset>=0&&Number.isSafeInteger(data.chunkIndex)&&typeof data.data==='string'&&data.data.length<=21848&&/^[0-9a-f]{64}$/.test(data.checksum??'')&&typeof data.endOfFile==='boolean';
 return id(data.transferId)&&['preparing','authorized','transferring','paused','verifying','completed','cancelled','expired','failed'].includes(data.state)&&Number.isSafeInteger(data.totalBytes)&&data.totalBytes>=0&&data.totalBytes<=256*1024*1024;
}
