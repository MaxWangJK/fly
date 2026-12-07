// Only executed after an activeTab gesture. No forms, DOM sweep or contacts API.
export function capturePublicSelection(){
 if(!['https:','http:'].includes(location.protocol))return {state:'unsupported_page'};
 const selection=getSelection();let text='';
 const element=node=>node?.nodeType===1?node:node?.parentElement;
 const privateElement=node=>element(node)?.closest('input,textarea,[contenteditable],form');
 if(selection?.rangeCount===1&&selection.anchorNode&&selection.focusNode&&!privateElement(selection.anchorNode)&&!privateElement(selection.focusNode))text=selection.toString().trim().slice(0,2000);
 const url=new URL(location.href);url.username='';url.password='';url.search='';url.hash='';
 return {state:'capture_ready',pageTitle:document.title.slice(0,250),pageUrl:url.href,selection:text};
}
