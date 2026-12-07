import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { webcrypto } from 'node:crypto';
const html=readFileSync(new URL('../force-app/main/default/staticresources/McpLightningOutHost.resource',import.meta.url),'utf8');
function mount(captureFails=false){
 const elements=new Map(),listeners=new Map(),sent=[];let captured=null;
 const element=id=>{if(!elements.has(id))elements.set(id,{hidden:true,attributes:{},listeners:{},style:{setProperty(){}},setAttribute(name,value){this.attributes[name]=value;},addEventListener(name,listener){this.listeners[name]=listener;},setPointerCapture(id){if(captureFails)throw new Error('Capture unavailable');captured=id;},hasPointerCapture(id){return captured===id;},releasePointerCapture(){captured=null;}});return elements.get(id);};
 const parent={postMessage:message=>sent.push(message)};
 const script=html.match(/<script>([\s\S]*?)<\/script>/)[1].replace('__MCPAPP_CONFIG_KEY__','"demo"').replace('requestAnimationFrame(()=>setWidgetHeight(widgetHeight));start();','');
 runInNewContext(script,{crypto:webcrypto,window:{origin:'https://widget.example'},location:{origin:'https://widget.example'},document:{referrer:'',getElementById:element,documentElement:element('html')},parent,URL,setTimeout(){},clearTimeout(){},addEventListener(name,listener){if(!listeners.has(name))listeners.set(name,[]);listeners.get(name).push(listener);}});
 function pointer(target,type,y,id=1,extras={}){target.listeners[type]({pointerId:id,clientY:y,button:0,isPrimary:true,preventDefault(){},...extras});}
 function context(params){for(const listener of listeners.get('message'))listener({source:parent,origin:'https://host.example',data:{method:'ui/notifications/host-context-changed',params}});}
 return {element,sent,pointer,context,globalEvent(type,event={}){for(const listener of listeners.get(type)||[])listener(event);},blur(){for(const listener of listeners.get('blur'))listener();}};
}
test('drag shields nested frames and releases protection on pointer up',()=>{
 const {element,sent,pointer}=mount(),handle=element('resize-handle'),shield=element('resize-shield');
 pointer(handle,'pointerdown',560);assert.equal(shield.hidden,false);assert.equal(element('html').attributes['data-resizing'],'true');
 pointer(shield,'pointermove',660);assert.equal(sent.at(-1).params.height,660);
 pointer(shield,'pointerup',660);assert.equal(shield.hidden,true);assert.equal(element('html').attributes['data-resizing'],'false');
 const count=sent.length;pointer(handle,'pointermove',700);assert.equal(sent.length,count);
});
test('capture fallback, unrelated pointers and height limits behave correctly',()=>{
 const {element,sent,pointer}=mount(true),handle=element('resize-handle'),shield=element('resize-shield');
 pointer(handle,'pointerdown',560);pointer(shield,'pointermove',900,2);assert.equal(sent.length,0);
 pointer(shield,'pointermove',5000);assert.equal(sent.at(-1).params.height,1200);
 pointer(shield,'pointermove',-5000);assert.equal(sent.at(-1).params.height,260);
 pointer(shield,'pointercancel',0);assert.equal(shield.hidden,true);
});
test('capture loss, blur and fullscreen remove the shield',()=>{
 const {element,pointer,blur,context}=mount(),handle=element('resize-handle'),shield=element('resize-shield');
 pointer(handle,'pointerdown',560);pointer(handle,'lostpointercapture',560);assert.equal(shield.hidden,true);
 pointer(handle,'pointerdown',560);blur();assert.equal(shield.hidden,true);
 pointer(handle,'pointerdown',560);context({displayMode:'fullscreen'});assert.equal(shield.hidden,true);
 pointer(handle,'pointerdown',560);assert.equal(shield.hidden,true);
});
test('keyboard resizing remains independent of iframe pointer handling',()=>{
 const {element,sent}=mount();element('resize-handle').listeners.keydown({key:'ArrowDown',preventDefault(){}});assert.equal(sent.at(-1).params.height,585);
});
test('frame content cannot cover the resize control in its parent stacking context',()=>{
 assert.match(html,/#mount\{[^}]*isolation:isolate/);
 assert.match(html,/#resize-handle\{[^}]*z-index:1101[^}]*touch-action:none/);
 assert.match(html,/#resize-shield\{[^}]*position:fixed[^}]*z-index:1100/);
});

test('missed pointerup clears on zero-button movement without another click',()=>{
 const {element,pointer,globalEvent,sent}=mount(),handle=element('resize-handle');
 pointer(handle,'pointerdown',560);pointer(handle,'pointermove',610);
 const count=sent.length;
 globalEvent('pointermove',{pointerId:1,pointerType:'mouse',buttons:0,clientY:700,preventDefault(){}});
 assert.equal(element('resize-shield').hidden,true);assert.equal(sent.length,count);
});
test('window release and escape end a drag outside the handle',()=>{
 const {element,pointer,globalEvent}=mount(),handle=element('resize-handle');
 pointer(handle,'pointerdown',560);globalEvent('pointerup',{pointerId:1});assert.equal(element('resize-shield').hidden,true);
 pointer(handle,'pointerdown',560);globalEvent('mouseup');assert.equal(element('resize-shield').hidden,true);
 pointer(handle,'pointerdown',560);globalEvent('keydown',{key:'Escape'});assert.equal(element('resize-shield').hidden,true);
});
test('screen coordinates avoid drift when the host moves the iframe during resizing',()=>{
 const {element,pointer,sent}=mount(),handle=element('resize-handle');
 pointer(handle,'pointerdown',560,1,{screenY:800});
 pointer(handle,'pointermove',100,1,{screenY:850,buttons:1,pointerType:'mouse'});
 assert.equal(sent.at(-1).params.height,610);
 pointer(handle,'pointermove',50,1,{screenY:850,buttons:1,pointerType:'mouse'});
 assert.equal(sent.length,1,'Frame movement alone must not produce another resize');
});
