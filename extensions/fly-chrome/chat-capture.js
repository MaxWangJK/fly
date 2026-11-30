export const captureStates = new Set(['idle','identifying','awaiting_authorization','previewing','capturing',
  'loading_history','saving_batch','checking_boundary','completed','partial','cancelled','interrupted','failed']);

export class CaptureSession {
  state = 'idle'; read = 0; saved = 0; error = null;
  constructor(context) { this.context = Object.freeze({...context}); }
  transition(state) {
    if (!captureStates.has(state)) throw Error('Invalid capture state');
    if (['cancelled','interrupted','failed','completed','partial'].includes(this.state)) throw Error('Capture has stopped');
    const allowed={idle:['identifying'],identifying:['awaiting_authorization','previewing'],
      awaiting_authorization:['previewing'],previewing:['capturing'],capturing:['loading_history','saving_batch','partial','completed'],
      loading_history:['previewing','checking_boundary'],saving_batch:['checking_boundary'],checking_boundary:['capturing','partial','completed']};
    if(!allowed[this.state]?.includes(state)) throw Error('Invalid capture transition');
    this.state = state;
  }
  matches(context) { return Object.keys(this.context).every(k => this.context[k] === context?.[k]); }
  stop(reason = 'cancelled') { this.state = reason; }
}

async function digest(value) {
  return [...new Uint8Array(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(value)))].map(x=>x.toString(16).padStart(2,'0')).join('');
}

// User-controlled text/export parsing. Dates are retained literally unless the
// export carries an explicit ISO offset. We do not guess ambiguous local dates.
export async function parseChatImport(text, {sourceType = 'manual', self = ''} = {}) {
  if (typeof text !== 'string' || new TextEncoder().encode(text).length > 5*1024*1024) throw Error('Import limited to 5 MiB');
  const fileHash = await digest(text);
  let rows;
  if (text.trim().startsWith('[') && /"rawText"/.test(text)) {
    const json=JSON.parse(text);
    if(!Array.isArray(json)) throw Error('Expected a JSON message array');
    rows=json.map((m,i)=>({...m,observedOrder:i}));
  } else {
    const chunks=[];
    for(const line of text.replaceAll('\r','').split('\n')) {
      // Common official text export: timestamp and sender stay evidence, with
      // unknown timestamp precision until a reliable timezone is supplied.
      const match=line.match(/^(?:\[([^\]]{6,45})\]|(.{6,40}?) -)\s*([^:]{1,100}):\s*(.*)$/);
      if(match) chunks.push({rawText:line,senderIdentity:match[3].trim(),direction:self && match[3].trim()===self?'outgoing':'unknown'});
      else if(line.trim()) {
        if(sourceType==='import' && chunks.length) chunks.at(-1).rawText+='\n'+line;
        else chunks.push({rawText:line});
      }
    }
    rows=chunks.map((m,i)=>({...m,observedOrder:i}));
  }
  if(rows.length>10000) throw Error('Import limited to 10,000 messages');
  return rows.map((row,i)=>{
    if(typeof row.rawText!=='string' || row.rawText.length>8000) throw Error('Each message is limited to 8,000 characters');
    return {direction:'unknown',timestamp:null,timestampPrecision:'unknown',messageType:'text',...row,
      sourceId:row.sourceId??`${fileHash}:${i}`};
  });
}

export function messageBatches(messages) {
  const batches=[];let batch=[],bytes=2;
  for(const message of messages) {
    const size=new TextEncoder().encode(JSON.stringify(message)).length+1;
    if(size>23000) throw Error('A message exceeds the batch limit');
    if(batch.length>=100 || bytes+size>23000) {batches.push(batch);batch=[];bytes=2;}
    batch.push(message);bytes+=size;
  }
  if(batch.length) batches.push(batch);
  return batches;
}
