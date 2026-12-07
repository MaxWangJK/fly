// Serialized into the ISOLATED world only after an explicit user action.
// No stores/cookies/network. It may open the public contact drawer, never scroll
// history, close a user drawer, or send a message.
export async function inspectPublicContact() {
 if(location.origin!=='https://web.whatsapp.com')return {state:'unsupported_page'};
 const root=document.querySelector('#main'),header=root?.querySelector('header');
 const heading=header?.querySelector('[data-testid="conversation-info-header-chat-title"],span[title],[role="heading"]');
 const label=(heading?.getAttribute('title')||heading?.textContent||'').trim();
 if(!root||!header||!label)return {state:'no_active_conversation'};
 const normalize=v=>(v??'').normalize('NFKC').trim().toLowerCase();
 const peer=()=>root.querySelector('[data-id]')?.getAttribute('data-id')?.match(/^(?:true|false)_([^_]+@[^_]+)_/)?.[1];
 const initialPeer=peer();
 const same=()=>root.isConnected&&document.querySelector('#main')===root&&root.querySelector('header')===header&&
  (heading?.getAttribute('title')||heading?.textContent||'').trim()===label&&(!initialPeer||peer()===initialPeer);
 const read=()=>{
  if(!same())return null;
  const name=(document.querySelector('[data-testid~="contact-info-subtitle"]')?.textContent??'').trim();
  const raw=(document.querySelector('[data-testid="contact-info-secondary-title"]')?.textContent??'').trim();
  const phone=raw.replace(/[\s().\-\u200e\u200f]/g,'');
  return normalize(name)===normalize(label)&&/^\+[1-9]\d{6,14}$/.test(phone)?{kind:'phone',value:phone,name:label}:null;
 };
 let contact;
 const previous=document.querySelector('[data-testid="contact-info-secondary-title"]');
 const previousText=previous?.textContent;
 delete globalThis.__flyPublicContactProof;
 const button=header.querySelector('[data-testid="conversation-info-header-button"]')??heading?.closest('button,[role="button"]');
 if(!button||!header.contains(button))return {state:'contact_unavailable'};
 button.click();
 const start=Date.now();
 while(Date.now()-start<4500){
  if(!same())return {state:'stale_chat'};
  const phoneNode=document.querySelector('[data-testid="contact-info-secondary-title"]');
  const changed=!previous||!previous.isConnected||phoneNode!==previous||phoneNode?.textContent!==previousText;
  contact=changed?read():null;if(contact){globalThis.__flyPublicContactProof={root,header,peer:initialPeer,label,contact};return {state:'contact_ready',contact};}
  await new Promise(resolve=>setTimeout(resolve,150));
 }
 return {state:'contact_unavailable'};
}
