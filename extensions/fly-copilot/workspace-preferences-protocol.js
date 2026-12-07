export const widgetIds=['overview','followups','today','orders','files','shortcuts'];
export const preferenceViews=new Set(['workspace_preferences','workspace_preferences_save']);
export function validWorkspacePreferences(value){
 if(!value||typeof value!=='object'||Object.keys(value).length!==2||!Array.isArray(value.widgets)||value.widgets.length!==6||!Array.isArray(value.websites)||value.websites.length>24||new TextEncoder().encode(JSON.stringify(value)).length>30000)return false;
 const ids=new Set(),sites=new Set();
 if(!value.widgets.every(w=>w&&Object.keys(w).length===3&&widgetIds.includes(w.id)&&!ids.has(w.id)&&ids.add(w.id)&&['normal','wide'].includes(w.size)&&typeof w.visible==='boolean'))return false;
 return value.websites.every(site=>{try{const url=new URL(site.url);if(!['http:','https:'].includes(url.protocol)||!url.hostname||url.username||url.password||url.href.length>1000||/[\x00-\x20\x7f]/.test(site.url))return false;
  return Object.keys(site).length===3&&['id','title','url'].every(k=>typeof site[k]==='string')&&/^[a-zA-Z0-9_-]{1,64}$/.test(site.id)&&!sites.has(site.id)&&sites.add(site.id)&&site.title.trim().length>0&&site.title.length<=80&&site.url.length<=1000;
 }catch{return false;}});
}
export function validPreferenceRequest(page,value){
 if(page!=='workspace.html'||!preferenceViews.has(value?.view))return false;
 if(value.view==='workspace_preferences')return Object.keys(value).length===1?value:false;
 return Object.keys(value).length===3&&Number.isSafeInteger(value.expectedVersion)&&value.expectedVersion>=0&&validWorkspacePreferences(value.value)?value:false;
}
export function validPreferenceReply(value){return value&&Object.keys(value).length===2&&Number.isSafeInteger(value.version)&&value.version>=0&&validWorkspacePreferences(value.value);}
