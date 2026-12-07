import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { webcrypto } from 'node:crypto';
const html=readFileSync(new URL('../force-app/main/default/staticresources/McpLightningOutHost.resource',import.meta.url),'utf8');
function mount(){
  const sent=[],listeners=[],elements=new Map(),testHooks={};
  const element=id=>{if(!elements.has(id))elements.set(id,{hidden:true,attributes:{},listeners:{},style:{values:{},setProperty(name,value){this.values[name]=value;}},setAttribute(k,v){this.attributes[k]=v;},addEventListener(k,v){this.listeners[k]=v;}});return elements.get(id);};
  const parent={postMessage:message=>sent.push(message)};
  const source=html.match(/<script>([\s\S]*?)<\/script>/)[1].replace('__MCPAPP_CONFIG_KEY__','"demo"').replace('requestAnimationFrame(()=>setWidgetHeight(widgetHeight));start();','testHooks.routeEvent=routeEvent;');
  runInNewContext(source,{testHooks,crypto:webcrypto,window:{origin:'null'},location:{origin:'https://widget.example'},document:{referrer:'',getElementById:element,documentElement:element('html')},parent,URL,setTimeout:()=>1,clearTimeout(){},addEventListener:(name,listener)=>{if(name==='message')listeners.push(listener);}});
  const receive=(data,source=parent)=>listeners.forEach(listener=>listener({source,origin:'https://host.example',data}));
  const context=params=>receive({method:'ui/notifications/host-context-changed',params});
  return {sent,element,receive,context,routeEvent:testHooks.routeEvent};
}
test('display toggle follows host modes, requests expand/collapse and restores inline height',async()=>{
  const {sent,element,receive,context}=mount(),button=element('display-toggle');
  context({displayMode:'inline',availableDisplayModes:['inline']});assert.equal(button.hidden,true);
  context({availableDisplayModes:['inline','fullscreen']});assert.equal(button.hidden,false);
  let click=button.listeners.click();assert.equal(sent.at(-1).method,'ui/request-display-mode');assert.equal(sent.at(-1).params.mode,'fullscreen');assert.equal(button.disabled,true);
  receive({id:sent.at(-1).id,result:{mode:'fullscreen'}});await click;
  assert.equal(button.attributes['aria-label'],'Collapse widget');assert.equal(element('html').attributes['data-display-mode'],'fullscreen');
  click=button.listeners.click();assert.equal(sent.at(-1).params.mode,'inline');receive({id:sent.at(-1).id,result:{mode:'inline'}});await click;
  assert.equal(button.attributes['aria-label'],'Expand widget');assert.equal(sent.at(-1).method,'ui/notifications/size-changed');
});
test('host can decline requests, change mode externally, and reject untrusted context',async()=>{
  const {sent,element,receive,context}=mount(),button=element('display-toggle');
  context({displayMode:'inline',availableDisplayModes:['inline','fullscreen']});
  const click=button.listeners.click();receive({id:sent.at(-1).id,result:{mode:'inline'}});await click;assert.equal(button.attributes['aria-pressed'],'false');
  context({displayMode:'fullscreen'});assert.equal(button.attributes['aria-pressed'],'true');
  receive({method:'ui/notifications/host-context-changed',params:{displayMode:'inline'}},{});assert.equal(button.attributes['aria-pressed'],'true');
  context({displayMode:'inline'});assert.equal(button.attributes['aria-pressed'],'false');
  const failed=button.listeners.click();receive({id:sent.at(-1).id,error:{message:'Unavailable'}});await failed;assert.equal(button.disabled,false);assert.match(button.attributes.title,/Try again/);
});

test('mapped component fullscreen event requests host mode without an Apex round trip',async()=>{
  const {sent,receive,context,routeEvent}=mount();
  context({displayMode:'inline',availableDisplayModes:['inline','fullscreen']});
  let stopped=false;
  const routed=routeEvent({hostAction:'REQUEST_DISPLAY_MODE'},{stopPropagation(){stopped=true;},detail:JSON.stringify({mode:'fullscreen'})});
  assert.equal(stopped,true);assert.equal(sent.at(-1).method,'ui/request-display-mode');
  receive({id:sent.at(-1).id,result:{mode:'fullscreen'}});await routed;
  assert.equal(sent.some(message=>message.method==='tools/call'),false);
});
test('unsupported fullscreen displays an explanation without calling the host',async()=>{
  const {sent,element,context,routeEvent}=mount();context({displayMode:'inline',availableDisplayModes:['inline']});
  await routeEvent({hostAction:'REQUEST_DISPLAY_MODE'},{stopPropagation(){},detail:'{"mode":"fullscreen"}'});
  assert.equal(sent.length,0);assert.match(element('status').textContent,/does not support/);
});

test('fullscreen fills host dimensions without sending a competing inline height',async()=>{
 const {sent,element,context}=mount();
 context({displayMode:'inline',containerDimensions:{height:560},availableDisplayModes:['inline','fullscreen']});
 context({displayMode:'fullscreen',containerDimensions:{height:1600}});
 assert.equal(element('html').style.values['--fullscreen-height'],'1600px');
 assert.equal(sent.length,0,'Host-controlled fullscreen should not be resized back to the inline height');
 context({containerDimensions:{height:1000}});assert.equal(element('html').style.values['--fullscreen-height'],'1000px');
 context({displayMode:'inline'});assert.equal(sent.at(-1).params.height,560);
});
test('mode change discards stale inline dimensions and falls back to widget viewport',()=>{
 const {element,context}=mount();context({displayMode:'inline',containerDimensions:{height:560}});
 context({displayMode:'fullscreen'});assert.equal(element('html').style.values['--fullscreen-height'],'100vh');
 context({containerDimensions:{height:-1}});assert.equal(element('html').style.values['--fullscreen-height'],'100vh');
});
