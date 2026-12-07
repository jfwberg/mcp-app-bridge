import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import { test } from 'node:test';
import assert from 'node:assert/strict';
const html = readFileSync(new URL('../force-app/main/default/staticresources/McpLightningOutHost.resource', import.meta.url), 'utf8');
const applicationSetup = html.match(/const application=document\.createElement\('lightning-out-application'\);([\s\S]*?)mount\.append\(application\);/)[0];
function mountApplication(sitePrefix) {
  const attributes = {};
  let mounted;
  const element = { setAttribute: (name, value) => { assert.equal(mounted, undefined); attributes[name] = value; }, addEventListener() {} };
  runInNewContext(applicationSetup, {
    bootstrap: { appId: 'app', componentName: 'mcpapp-lwc-user-info', frontdoorUrl: 'fresh-frontdoor', sitePrefix },
    document: { createElement: () => element }, mount: { append: item => { mounted = item; } }, diagnostic() {}, setStatus() {}
  });
  assert.equal(mounted, element);
  return attributes;
}
test('community site-prefix is set before mounting, independently of frontdoor URL', () => {
  const attributes = mountApplication('/partners');
  assert.equal(attributes['site-prefix'], '/partners');
  assert.equal(attributes['frontdoor-url'], 'fresh-frontdoor');
});
test('org or unconfigured widgets omit site-prefix', () => {
  for (const value of [undefined, null, '']) assert.equal(Object.hasOwn(mountApplication(value), 'site-prefix'), false);
});
