// Serialized into Chrome's ISOLATED world. No imports, MAIN-world store access,
// private APIs or automatic message capture. Only explicit read modes read text.
export function inspectPlatform(mode=false,choice=null){
 const version='6d.3';
 const host=location.hostname;
 const platform=location.protocol!=='https:'?null:host==='web.whatsapp.com'?'whatsapp':host==='www.messenger.com'?'messenger':host==='www.facebook.com'?'facebook':host==='business.facebook.com'&&/^\/latest\/inbox(?:\/|$)/.test(location.pathname)?'facebook_business':null;
 if(!platform)return {state:'unsupported_page'};
 const visible=n=>!!n&&n.isConnected&&n.getClientRects().length>0&&getComputedStyle(n).visibility!=='hidden';
 const old=globalThis.__flyPlatformRuntime;
 let listenerAlive=false;try{listenerAlive=!!old?.receive&&chrome.runtime.onMessage.hasListener(old.receive);}catch{}
 if(old?.version!==version||!listenerAlive){try{old?.dispose?.();}catch{document.querySelectorAll('[data-fly-copilot-shortcut]').forEach(n=>n.remove());}const runtime={version,generation:crypto.randomUUID(),headings:new WeakMap()};
  const receive=(message,sender,respond)=>{if(sender.id!==chrome.runtime.id)return;
   if(message?.op==='flyDisposePlatform'){runtime.dispose();respond({disposed:true});}
   if(message?.op==='flyPlatformHandshake')respond({adapterVersion:version,platform,documentGeneration:runtime.generation,readyState:document.readyState});
  };
  runtime.dispose=()=>{chrome.runtime.onMessage.removeListener(receive);document.querySelectorAll('[data-fly-copilot-shortcut]').forEach(n=>n.remove());if(globalThis.__flyPlatformRuntime===runtime)delete globalThis.__flyPlatformRuntime;};
  runtime.receive=receive;chrome.runtime.onMessage.addListener(receive);globalThis.__flyPlatformRuntime=runtime;
 }
 const runtime=globalThis.__flyPlatformRuntime;
 const base={platform,adapterVersion:version,documentGeneration:runtime.generation,readyState:document.readyState,
  capabilities:{selectedText:true,renderedMessageRead:true,historicalLoading:false,manualImport:true,accountIdentification:false,draftInsertion:false,attachmentInsertion:false,liveVerified:false}};
 if(document.readyState==='loading')return {...base,state:'page_loading'};
 let roots=[];
 if(platform==='whatsapp')roots=[...document.querySelectorAll('#main')].filter(visible);
 else{
  roots=[...document.querySelectorAll('[role="dialog"]')].filter(n=>visible(n)&&n.querySelector('[contenteditable="true"][role="textbox"]'));
  if(!roots.length)roots=[...document.querySelectorAll('[role="main"]')].filter(n=>visible(n)&&n.querySelector('[role="log"], [role="grid"], [data-pagelet="MWMessageList"]')&&n.querySelector('[contenteditable="true"][role="textbox"]'));
 }
 if(!roots.length){const login=!!document.querySelector('form[action*="login"], input[type="password"], [data-testid="qrcode"], canvas[aria-label*="Scan"]');
  return {...base,state:login?'login_required':platform==='whatsapp'?'no_active_conversation':'platform_structure_changed',hasHeader:false,hasMessageRegion:false,hasEditor:false};}
 let root;
 if(roots.length===1)root=roots[0];
 else if(Number.isInteger(choice)&&choice>=0&&choice<roots.length)root=roots[choice];
 else{const focused=roots.filter(n=>n.contains(document.activeElement));if(focused.length===1)root=focused[0];else return {...base,state:'ambiguous_conversation',candidateCount:Math.min(roots.length,10)};}
 const header=platform==='whatsapp'?root.querySelector('header'):root.querySelector('header,[role="banner"],h1,h2,[role="heading"]');
 const heading=platform==='whatsapp'?header?.querySelector('span[title], [role="heading"]'):header?.querySelector('h1,h2,[role="heading"],a[role="link"]')??header;
 const label=(heading?.getAttribute('title')||heading?.textContent||'').trim().slice(0,200);
 const editor=[...root.querySelectorAll('[contenteditable="true"][role="textbox"]')].find(n=>visible(n)&&!n.closest('[role="search"]'));
 const region=platform==='whatsapp'?root:root.querySelector('[role="log"],[data-pagelet="MWMessageList"],[role="grid"]');
 const diagnostics={hasHeader:!!header,hasMessageRegion:!!region,hasEditor:!!editor,identityConfirmed:false};
 if(!label||!region)return {...base,...diagnostics,state:'platform_structure_changed'};
 if(root.querySelector('[data-id*="@g.us"]'))return {...base,...diagnostics,state:'group_unsupported'};
 // A reused display-name node is not a conversation identity. Compare only
 // public DOM metadata locally; never return phone/thread hints to the worker.
 const first=region.querySelector(platform==='whatsapp'?'[data-id]':'[data-message-id],[role="row"]');
 const messageKey=first?.getAttribute(platform==='whatsapp'?'data-id':'data-message-id')??first?.getAttribute('id');
 const contactKey=platform==='whatsapp'&&messageKey?.match(/^(?:true|false)_([^_]+@[^_]+)_/)?.[1];
 const route=platform==='messenger'&&/^\/t\/[^/]+/.test(location.pathname)?location.pathname:null;
 const scope=root.getAttribute('data-thread-id')||contactKey||route||messageKey;
 if(!scope||scope.length>2000)return {...base,...diagnostics,hasConversationAnchor:false,state:'platform_structure_changed'};
 const stamp=runtime.headings.get(heading);
 if(!stamp||stamp.label!==label||stamp.scope!==scope||stamp.editor!==editor||stamp.region!==region)runtime.headings.set(heading,{label,scope,editor,region,token:crypto.randomUUID()});
 const selection=window.getSelection();let text='';
 if(mode===true&&selection?.rangeCount===1&&root.contains(selection.anchorNode)&&root.contains(selection.focusNode)&&!selection.anchorNode?.parentElement?.closest('input,textarea,[contenteditable="true"]'))text=selection.toString().trim().slice(0,12000);
 const messages=[];
 if(mode==='rendered'){
  const nodes=platform==='whatsapp'?[...region.querySelectorAll('[data-id]')]:[...region.querySelectorAll('[data-message-id],[role="row"]')];let bytes=0;
  for(const node of nodes.slice(-100)){
   if(node.closest('header,footer,[role="search"]')||node.querySelector('[contenteditable="true"]'))continue;
   const content=node.querySelector(platform==='whatsapp'?'.copyable-text .selectable-text':'[data-message-text],[dir="auto"]');
   const rawText=content?.textContent?.trim().slice(0,8000);if(!rawText)continue;
   const platformMessageId=node.getAttribute(platform==='whatsapp'?'data-id':'data-message-id');
   if(platformMessageId?.length>250)continue;
   const size=new TextEncoder().encode(rawText).length+500;if(bytes+size>23000)break;bytes+=size;
   const direction=platform==='whatsapp'?(node.closest('.message-out')?'outgoing':node.closest('.message-in')?'incoming':'unknown'):'unknown';
   const datetime=node.querySelector('time[datetime]')?.getAttribute('datetime');const reliable=datetime&&/(Z|[+-]\d{2}:\d{2})$/.test(datetime)&&!Number.isNaN(Date.parse(datetime));
   messages.push({...(platformMessageId?{platformMessageId}:{}),rawText,observedOrder:messages.length,direction,timestamp:reliable?datetime:null,timestampPrecision:reliable?'second':'unknown'});
  }
 }
 return {...base,...diagnostics,state:'chat_ready',hasConversationAnchor:true,label,token:runtime.headings.get(heading).token,text,...(mode==='rendered'?{messages}:{}),
  visibleHistoryOnly:true,continuity:'unknown'};
}
