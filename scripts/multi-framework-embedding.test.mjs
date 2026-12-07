import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import { test } from 'node:test';
import assert from 'node:assert/strict';
const source=readFileSync(new URL('../force-app/main/default/lwc/lwcMultiFrameworkUiEmbedding/lwcMultiFrameworkUiEmbedding.js',import.meta.url),'utf8').replace(/^import .*;\r?\n/gm,'').replaceAll('@api ','').replace('export default class','class')+'\nLwcMultiFrameworkUiEmbedding;';
function create(){const events=[];const Component=runInNewContext(source,{LightningElement:class{dispatchEvent(event){events.push(event);}},URL,CustomEvent:class{constructor(type,options){this.type=type;Object.assign(this,options);}}});return {component:new Component(),events};}
test('URL input can arrive after construction and change between applications',()=>{
 const {component}=create();assert.equal(component.embeddedAppUrl,undefined);
 component.appUrl=' https://example.my.salesforce.app/app/c__first ';assert.equal(component.embeddedAppUrl,'https://example.my.salesforce.app/app/c__first');assert.equal(component.errorMessage,undefined);
 component.appUrl='https://another.my.salesforce.app/app/c__second';assert.equal(component.embeddedAppUrl,component.appUrl);
});
test('missing, invalid and credential-bearing URLs do not leave an old app mounted',()=>{
 const {component}=create();for(const invalid of ['',null,42,'http://example.com','javascript:alert(1)','/relative','https://user:password@example.com']){
 component.appUrl='https://example.com/app';component.appUrl=invalid;assert.equal(component.embeddedAppUrl,undefined);assert.ok(component.errorMessage);
 }
});
test('user event stays detached and allowlisted',()=>{
 const {component,events}=create();let stopped=false;component.handleUserDetailsShared({stopPropagation(){stopped=true;},detail:{user:{fullName:'Example',email:'user@example.invalid',accessToken:'secret'}}});
 assert.equal(stopped,true);assert.equal(events[0].type,'user_details_shared');assert.equal(events[0].bubbles,true);assert.equal(events[0].composed,true);assert.equal(JSON.parse(events[0].detail).user.fullName,'Example');assert.doesNotMatch(events[0].detail,/secret|accessToken/);
});
test('malformed user events are not forwarded',()=>{const {component,events}=create();for(const detail of ['invalid',{},null])component.handleUserDetailsShared({stopPropagation(){},detail});assert.equal(events.length,0);});

test('embedding wrapper stretches the nested application to its Lightning Out viewport',()=>{
 const css=readFileSync(new URL('../force-app/main/default/lwc/lwcMultiFrameworkUiEmbedding/lwcMultiFrameworkUiEmbedding.css',import.meta.url),'utf8');
 assert.match(css,/:host\s*\{[^}]*height:\s*100vh/);
 assert.match(css,/lightning-ui-embedding\s*\{[^}]*flex:\s*1 1 auto[^}]*height:\s*100%/);
});
