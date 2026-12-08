import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import { webcrypto } from 'node:crypto';
import { test } from 'node:test';
import assert from 'node:assert/strict';

const html = readFileSync(new URL('../force-app/main/default/staticresources/McpLightningOutHost.resource', import.meta.url), 'utf8');
const defaultUrl = 'https://example.my.salesforce.app/app/c__default';
const flush = async () => { for (let i = 0; i < 20; i++) await Promise.resolve(); };

async function mount(earlyInputs) {
  const listeners = [], timers = [], elements = new Map(), attached = [];
  const element = name => ({ name, attributes: {}, listeners: {}, style: { setProperty() {} },
    setAttribute(k, v) { this.attributes[k] = v; }, removeAttribute(k) { delete this.attributes[k]; },
    addEventListener(k, v) { this.listeners[k] = v; },
    append(child) { attached.push({ child, appUrl: child.appUrl }); }
  });
  const get = name => { if (!elements.has(name)) elements.set(name, element(name)); return elements.get(name); };
  const receive = data => listeners.forEach(fn => fn({ source: parent, origin: 'https://host.example', data }));
  const notifyInputs = args => receive({ method: 'ui/notifications/tool-input', params: { arguments: args } });
  const result = inputs => receive({ method: 'ui/notifications/tool-result', params: { structuredContent: { configKey: 'demo', componentInputs: inputs } } });
  const parent = { postMessage(message) {
    if (message.method === 'ui/initialize') queueMicrotask(() => {
      receive({ id: message.id, result: {} });
      if (earlyInputs !== undefined) notifyInputs(earlyInputs);
    });
    if (message.method === 'tools/call') queueMicrotask(() => receive({ id: message.id, result: {
      _meta: { 'mcpapp/bootstrap': {
        frontdoorUrl: 'https://org.example/secur/frontdoor.jsp?otp=test', orgOrigin: 'https://org.example',
        appId: 'app', componentName: 'mcpapp-test', loggingEnabled: false,
        inputNames: ['appUrl'], componentInputDefaults: { appUrl: defaultUrl }
      } }
    } }));
  } };
  runInNewContext(html.match(/<script>([\s\S]*?)<\/script>/)[1].replace('__MCPAPP_CONFIG_KEY__', '"demo"'), {
    crypto: webcrypto, window: { origin: 'https://widget.example' }, location: { origin: 'https://widget.example' },
    URL, parent, queueMicrotask, addEventListener: (name, fn) => { if (name === 'message') listeners.push(fn); },
    setTimeout: (fn, ms) => { timers.push({ fn, ms }); return timers.length; }, clearTimeout() {}, requestAnimationFrame() {},
    customElements: { whenDefined: async () => {} },
    document: { referrer: '', getElementById: get, documentElement: get('html'), createElement: element,
      head: { append(script) { script.listeners.load(); } } }
  });
  await flush();
  return { attached, notifyInputs, result, async expireInputWait() {
    timers.filter(t => t.ms === 1000).forEach(t => t.fn()); await flush();
  }, component() { return attached.find(item => item.child.name === 'mcpapp-test'); } };
}

test('delayed host inputs still mount with the metadata default', async () => {
  const widget = await mount();
  assert.equal(widget.component(), undefined);
  await widget.expireInputWait();
  assert.equal(widget.component().appUrl, defaultUrl);
  widget.component().child.listeners['lo.component.ready']();
  widget.result({ appUrl: 'https://example.com/override' });
  assert.equal(widget.component().child.appUrl, 'https://example.com/override');
});

test('an empty early notification cannot suppress bootstrap defaults', async () => {
  const widget = await mount({});
  assert.equal(widget.component().appUrl, defaultUrl);
  widget.component().child.listeners['lo.component.ready']();
  assert.equal(widget.component().child.appUrl, defaultUrl);
});

test('explicit overrides, including empty strings, retain their meaning', async () => {
  for (const appUrl of ['https://example.com/override', '']) {
    const widget = await mount({ appUrl });
    assert.equal(widget.component().appUrl, appUrl);
    widget.component().child.listeners['lo.component.ready']();
    assert.equal(widget.component().child.appUrl, appUrl);
  }
});
