// SHA-256 streaming implementation of the published algorithm. A bounded
// Uint8Array/64-word schedule avoids collecting large files for WebCrypto.
const K=new Uint32Array([0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2]);
const rotate=(x,n)=>(x>>>n)|(x<<(32-n));
export class StreamSha256 {
 constructor(){this.h=new Uint32Array([0x6a09e667,0xbb67ae85,0x3c6ef372,0xa54ff53a,0x510e527f,0x9b05688c,0x1f83d9ab,0x5be0cd19]);this.buffer=new Uint8Array(64);this.w=new Uint32Array(64);this.used=0;this.length=0;this.finished=false;}
 update(bytes){if(this.finished)throw Error('HASH_FINISHED');this.length+=bytes.length;let offset=0;
  while(offset<bytes.length){const take=Math.min(64-this.used,bytes.length-offset);this.buffer.set(bytes.subarray(offset,offset+take),this.used);this.used+=take;offset+=take;if(this.used===64){this.block();this.used=0;}}return this;}
 block(){const {w,h,buffer:b}=this;for(let i=0;i<16;i++)w[i]=(b[i*4]<<24)|(b[i*4+1]<<16)|(b[i*4+2]<<8)|b[i*4+3];
  for(let i=16;i<64;i++){const x=w[i-15],y=w[i-2];w[i]=(w[i-16]+(rotate(x,7)^rotate(x,18)^(x>>>3))+w[i-7]+(rotate(y,17)^rotate(y,19)^(y>>>10)))>>>0;}
  let [a,c,d,e,f,g,j,k]=h;
  for(let i=0;i<64;i++){const t1=(k+(rotate(f,6)^rotate(f,11)^rotate(f,25))+((f&g)^(~f&j))+K[i]+w[i])>>>0;const t2=((rotate(a,2)^rotate(a,13)^rotate(a,22))+((a&c)^(a&d)^(c&d)))>>>0;k=j;j=g;g=f;f=(e+t1)>>>0;e=d;d=c;c=a;a=(t1+t2)>>>0;}
  const v=[a,c,d,e,f,g,j,k];for(let i=0;i<8;i++)h[i]=(h[i]+v[i])>>>0;}
 digest(){const bits=this.length*8,pad=new Uint8Array(this.used<56?64-this.used:128-this.used);pad[0]=128;const view=new DataView(pad.buffer);view.setUint32(pad.length-8,Math.floor(bits/4294967296));view.setUint32(pad.length-4,bits>>>0);this.update(pad);this.finished=true;return [...this.h].map(n=>n.toString(16).padStart(8,'0')).join('');}
}
export const smallFileLimit=20*1024*1024;
export const maximumFileBytes=256*1024*1024;
const wait=ms=>new Promise(resolve=>setTimeout(resolve,ms));
export async function fileRpc(view,payload={}) {
 const answer=await chrome.runtime.sendMessage({op:'files',data:{view,payload}});
 if(answer?.state!=='ready')throw Error(answer?.error??answer?.state??'FILE_SERVICE_UNAVAILABLE');return answer.data;
}
export class FileReceiver {
 constructor(rpc=fileRpc){this.rpc=rpc;this.abort=new AbortController();this.transferId=null;}
 async cancel(){this.abort.abort();if(this.transferId)try{await this.rpc('transfer_cancel',{transferId:this.transferId});}catch{/* Expiry/disconnection is handled by the Service-owned TTL. */}}
 async receive(file,{target=null,crossCustomerConfirmed=false,writer=null,accept,valid=()=>true,progress=()=>{}}={}) {
  if(!Number.isSafeInteger(file.size)||file.size<0||file.size>maximumFileBytes)throw Error('FILE_SIZE_LIMIT');
  if(!writer && file.size>smallFileLimit)throw Error('FILE_REQUIRES_STREAMING_DESTINATION');
  const chunks=[],hash=new StreamSha256();let closed=false,offset=0;
  const guard=()=>{if(this.abort.signal.aborted||!valid())throw Error('FILE_CONTEXT_CHANGED_OR_CANCELLED');};
  const retry=async(view,body)=>{for(let i=0;;i++){guard();try{return await this.rpc(view,body);}catch(e){if(i>=2 || !['request_timeout','host_disconnected','service_unavailable','busy'].includes(e.message))throw e;await wait(150*(i+1));}}};
  try {
   guard();const requestId=crypto.randomUUID();let state=await retry('transfer_create',{fileId:file.id,version:file.version,requestId,confirmed:true,target,crossCustomerConfirmed});this.transferId=state.transferId;
   for(let attempt=0;state.state==='preparing';attempt++){guard();if(attempt>=600)throw Error('FILE_PREPARATION_TIMEOUT');progress({phase:'preparing',bytes:state.preparedBytes,total:file.size});await wait(100);state=await retry('transfer_status',{transferId:this.transferId});}
   if(state.state!=='authorized' || state.totalBytes!==file.size || state.chunkSize!==16384 || !/^[0-9a-f]{64}$/.test(state.checksum??''))throw Error(state.error??'FILE_TRANSFER_STATE');
   do {
    guard();const chunk=await retry('transfer_read',{transferId:this.transferId,offset});guard();
    if(chunk.offset!==offset || chunk.chunkIndex!==offset/16384 || typeof chunk.data!=='string' || chunk.data.length>21848)throw Error('FILE_CHUNK_ORDER');
    const decoded=atob(chunk.data),bytes=Uint8Array.from(decoded,c=>c.charCodeAt(0));
    if(bytes.length!==Math.min(16384,file.size-offset) || new StreamSha256().update(bytes).digest()!==chunk.checksum || chunk.endOfFile!==(offset+bytes.length===file.size))throw Error('FILE_CHUNK_INTEGRITY');
    hash.update(bytes);if(writer)await writer.write(bytes);else chunks.push(bytes);offset+=bytes.length;progress({phase:'transferring',bytes:offset,total:file.size});
   }while(offset<file.size);
   const digest=hash.digest();if(digest!==state.checksum)throw Error('FILE_INTEGRITY_FAILED');guard();
   progress({phase:'verifying',bytes:offset,total:file.size});
   if(writer){await writer.close();closed=true;}else if(accept){await accept(new Blob(chunks,{type:file.mime||'application/octet-stream'}));}
   guard();const complete=await retry('transfer_complete',{transferId:this.transferId,size:offset,checksum:digest,purpose:'download'});
   if(complete.state!=='completed')throw Error('FILE_COMPLETION_NOT_CONFIRMED');
   progress({phase:'completed',bytes:offset,total:file.size});return {bytes:offset,checksum:digest,sendState:'unknown'};
  }catch(error){if(writer&&!closed)try{await writer.abort();}catch{/* User-selected destination retains browser-managed recovery semantics. */}await this.cancel();throw error;}
  finally{chunks.length=0;}
 }
}
