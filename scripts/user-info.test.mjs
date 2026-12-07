import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import { test } from 'node:test';
import assert from 'node:assert/strict';
const source = readFileSync(new URL('../force-app/main/default/lwc/lwcUserInfo/lwcUserInfo.js', import.meta.url), 'utf8')
  .replace(/^import .*;\r?\n/gm, '').replace('export default class', 'class') + '\nLwcUserInfo;';
function create() {
  const events = [];
  const Component = runInNewContext(source, {
    LightningElement: class { dispatchEvent(event) { events.push(event); } },
    CustomEvent: class { constructor(type, options) { this.type = type; Object.assign(this, options); } },
    getCurrentUser: async () => ({ displayName: 'Test User', email: 'user@example.invalid' })
  });
  return { component: new Component(), events };
}
test('shares displayed user details as cloneable JSON without hidden controller fields', () => {
  const { component, events } = create();
  component.user = { displayName: 'Test User', email: 'user@example.invalid', username: 'user', profileId: 'profile', profileName: 'Community', isGuest: false, hiddenCredential: 'do-not-send' };
  component.sendToChat();
  assert.equal(events.length, 1);
  assert.equal(events[0].type, 'user_info_shared');
  assert.equal(events[0].bubbles, true);
  assert.equal(events[0].composed, true);
  const details = JSON.parse(events[0].detail).userDetails;
  assert.deepEqual(details.find(row => row.label === 'Email'), { label: 'Email', value: 'user@example.invalid' });
  assert.equal(details.find(row => row.label === 'Session').value, 'Authenticated session');
  assert.doesNotMatch(events[0].detail, /do-not-send|hiddenCredential/);
});
test('send is disabled while loading or without user details', () => {
  const { component, events } = create();
  component.sendToChat();
  component.user = { displayName: 'Test' }; component.isLoading = true; component.sendToChat();
  assert.equal(events.length, 0);
});
test('guest payload does not contain personal account fields', () => {
  const { component, events } = create();
  component.user = { displayName: 'Guest visitor', isGuest: true, email: 'not-for-sharing', userId: 'hidden-id' };
  component.sendToChat();
  assert.doesNotMatch(events[0].detail, /not-for-sharing|hidden-id/);
  assert.equal(JSON.parse(events[0].detail).userDetails.find(row => row.label === 'Session').value, 'Guest session');
});

test('fullscreen icon dispatches a cloneable display-mode event',()=>{
 const {component,events}=create();component.requestFullscreen();
 assert.equal(events[0].type,'user_info_fullscreen');assert.deepEqual(JSON.parse(events[0].detail),{mode:'fullscreen'});
 assert.equal(events[0].bubbles,true);assert.equal(events[0].composed,true);
});
