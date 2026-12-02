import {test} from 'node:test';
import assert from 'node:assert/strict';
import {BrowserBehavior,normalizeBehavior} from '../browser-behavior.js';
function fixture(){
 const local={},session={},created=[],updated=[],options=[],injected=[];let tabs=[],granted=true;
 const api={runtime:{getURL:p=>'chrome-extension://fixture/'+p,getContexts:async filter=>tabs.filter(tab=>filter.documentUrls.includes(tab.url)).map(tab=>({tabId:tab.id,documentUrl:tab.url}))},storage:{local:{get:async()=>local,set:async p=>Object.assign(local,p)},session:{get:async()=>session,set:async p=>Object.assign(session,p)}},tabs:{query:async()=>tabs,create:async p=>created.push(p),update:async(id,p)=>updated.push({id,...p})},permissions:{contains:async()=>granted},sidePanel:{setOptions:async p=>options.push(p)},scripting:{executeScript:async p=>injected.push(p)}};
 return {behavior:new BrowserBehavior(api),local,session,created,updated,options,injected,tabs:value=>{tabs=value;},grant:value=>{granted=value;}};
}
test('startup is opt-in, deduplicates concurrent startup and never steals focus by default',async()=>{
 const f=fixture();await f.behavior.startup();assert.equal(f.created.length,0);
 await f.behavior.update({startupWorkspace:true});await Promise.all([f.behavior.startup(),f.behavior.startup()]);await f.behavior.startup();
 assert.deepEqual(f.created,[{url:'chrome-extension://fixture/workspace.html',active:false}]);
 delete f.session.workspaceStartupHandled;f.tabs([{id:9,url:'chrome-extension://fixture/workspace.html'}]);await f.behavior.startup();assert.equal(f.created.length,1);assert.equal(f.updated.length,0);
 delete f.session.workspaceStartupHandled;await f.behavior.update({activateWorkspace:true});await f.behavior.startup();assert.deepEqual(f.updated,[{id:9,active:true}]);
});
test('chat panel requires exact chat path, permission and preference; no open call',async()=>{
 const f=fixture(),tab={id:3,url:'https://www.facebook.com/messages/t/1'};
 await f.behavior.apply(tab);assert.equal(f.options.at(-1).enabled,true);assert.deepEqual(f.injected.at(-1).args,[false]);
 await f.behavior.apply({...tab,url:'https://www.facebook.com/'});assert.equal(f.options.at(-1).enabled,false);
 f.grant(false);await f.behavior.apply(tab);assert.equal(f.options.at(-1).enabled,false);
 f.grant(true);await f.behavior.update({lightShortcut:true,dismissedSites:['facebook']});await f.behavior.apply(tab);assert.equal(f.options.at(-1).enabled,false);assert.deepEqual(f.injected.at(-1).args,[false]);
 await f.behavior.update({dismissedSites:[]});await f.behavior.apply(tab);assert.deepEqual(f.injected.at(-1).args,[true]);
 await f.behavior.update({chatAssistant:false});await f.behavior.apply(tab);assert.equal(f.options.at(-1).enabled,false);
});
test('preferences are bounded, independent from business scopes, reject unknown keys',async()=>{
 assert.deepEqual(normalizeBehavior({startupWorkspace:'yes',dismissedSites:['facebook','facebook','evil']}),{startupWorkspace:false,activateWorkspace:false,chatAssistant:true,lightShortcut:false,dismissedSites:['facebook']});
 const f=fixture();await assert.rejects(f.behavior.update({apiKey:'forbidden'}),/invalid_preferences/);
 await Promise.all([f.behavior.update({startupWorkspace:true}),f.behavior.update({lightShortcut:true})]);assert.equal((await f.behavior.read()).startupWorkspace,true);assert.equal((await f.behavior.read()).lightShortcut,true);
});
