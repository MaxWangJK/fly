// No browser credentials here. Failed discovery gets a finite backoff budget;
// a deliberate click starts a fresh budget. Writes are never retried here.
export class ConnectionMonitor {
 constructor(check,{visible=()=>true,schedule=(fn,delay)=>globalThis.setTimeout(fn,delay),cancel=id=>globalThis.clearTimeout(id)}={}){
  this.check=check;this.visible=visible;this.schedule=schedule;this.cancel=cancel;this.attempt=0;this.stopped=false;this.running=false;
 }
 async refresh(manual=false){
  if(this.running||this.stopped&&!manual)return;
  if(manual){this.stopped=false;this.attempt=0;}
  this.cancel(this.timer);this.running=true;
  try{
   if(!this.visible())return;
   const result=await this.check();
   if(result?.state==='connected'){this.attempt=0;this.timer=this.schedule(()=>this.refresh(),30000);}
   else if(['disabled_by_user','authentication_failed','host_update_required','service_update_required','version_mismatch','unpaired','pending'].includes(result?.state)){this.stopped=true;}
   else{const delays=[2000,5000,15000,30000,60000];const delay=delays[this.attempt++];if(delay!==undefined)this.timer=this.schedule(()=>this.refresh(),delay);else this.stopped=true;}
  }finally{this.running=false;}
 }
 dispose(){this.stopped=true;this.cancel(this.timer);}
}
