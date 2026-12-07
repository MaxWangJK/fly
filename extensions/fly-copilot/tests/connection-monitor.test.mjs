import {test} from 'node:test';
import assert from 'node:assert/strict';
import {ConnectionMonitor} from '../connection-monitor.js';

test('failed discovery has finite backoff and explicit recovery, never retries writes',async()=>{
 let state='service_stopped',calls=0;const queue=[];
 const monitor=new ConnectionMonitor(async()=>{calls++;return {state};},{schedule:(fn,ms)=>{queue.push({fn,ms});return queue.length;},cancel:()=>{}});
 await monitor.refresh();for(let i=0;i<5;i++)await queue[i].fn();
 assert.deepEqual(queue.map(x=>x.ms),[2000,5000,15000,30000,60000]);assert.equal(calls,6);assert.equal(monitor.stopped,true);
 await monitor.refresh();assert.equal(calls,6);
 state='connected';await monitor.refresh(true);assert.equal(calls,7);assert.equal(queue.at(-1).ms,30000);
 state='disabled_by_user';await queue.at(-1).fn();assert.equal(monitor.stopped,true);
});
test('hidden views never wake the Host and a pending check cannot run twice',async()=>{
 let calls=0,done;const monitor=new ConnectionMonitor(()=>{calls++;return new Promise(r=>done=r);},{visible:()=>false,schedule:()=>0,cancel:()=>{}});
 await monitor.refresh();assert.equal(calls,0);monitor.visible=()=>true;
 const pending=monitor.refresh();await monitor.refresh();assert.equal(calls,1);done({state:'authentication_failed'});await pending;assert.equal(monitor.stopped,true);monitor.dispose();
});
