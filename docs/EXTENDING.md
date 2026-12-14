# Add your own Lightning Web Component

Codex users can use the project-local skills in `.codex/skills/create-mcpapp-bridge-lwc` and `.codex/skills/generate-mcpapp-metadata` to scaffold this contract and its records.

## Managed-package namespace

The bridge is installed with namespace `mcpapp`. In a subscriber org or a separate extension-package project, use the fully qualified API names for the installed bridge metadata:

- `mcpapp__MCP_App_Bridge_LO2_Config__mdt`
- `mcpapp__MCP_App_Bridge_Event_Mapping__mdt`
- fields such as `mcpapp__Enabled__c`, `mcpapp__Component_Name__c`, and `mcpapp__LWC_Event_Name__c`
- installed host field `mcpapp__Static_Resource_Name__c`, whose stored value remains `McpLightningOutHost` because it is queried as a resource `Name`, not used as a metadata API reference

The metadata record filename must also identify the installed type, for example `mcpapp__MCP_App_Bridge_LO2_Config.my_component.md-meta.xml`. Inside this bridge's own package source, keep the existing unprefixed names: Salesforce adds `mcpapp__` during managed packaging and installation.

## Component contract

Expose each initial value with `@api`. Lightning Out transports public values as HTML attributes, so `recordIds` becomes `record-ids`. Complex values arrive as JSON strings and should be parsed defensively.

Do not assume those inputs are available during the first `connectedCallback`. An MCP Apps host can deliver approved tool arguments after the component connects. Each public setter must therefore refresh dependent UI or data after connection. If several setters rebuild the same state, coalesce them into one microtask and guard asynchronous Apex responses so an older default-value request cannot overwrite the real inputs.

```js
import { api, LightningElement } from 'lwc';

export default class MyComponent extends LightningElement {
    _recordIds = [];
    _connected = false;

    @api
    get recordIds() {
        return this._recordIds;
    }
    set recordIds(value) {
        if (Array.isArray(value)) {
            this._recordIds = value;
        } else {
            try {
                this._recordIds = JSON.parse(value || '[]');
            } catch {
                this._recordIds = [];
            }
        }
        if (this._connected) this.scheduleRefresh();
    }

    connectedCallback() {
        this._connected = true;
        this.scheduleRefresh();
    }
}
```

For an outbound event, detach the payload and send JSON text across the Lightning Out boundary:

```js
const payload = JSON.parse(JSON.stringify({ recordIds: this._recordIds }));
this.dispatchEvent(new CustomEvent('records_selected', {
    detail: JSON.stringify(payload),
    bubbles: true,
    composed: true
}));
```

The shared host automatically listens for outbound events declared in enabled `LWC_TO_HOST` mappings. The dispatched event name must exactly match **LWC Event Name**; the LWC does not need to listen for its own event.

For a host-to-LWC action, register and remove a bound DOM event handler in the component lifecycle. Its DOM event name must exactly match the enabled `HOST_TO_LWC` mapping's **LWC Event Name**. The bridge dispatches that event on the currently mounted component when the configured MCP action tool runs.

## Lightning Out configuration

Create an **MCP App Bridge Lightning Out 2.0** record:

- Developer Name: stable component key.
- Enabled: publish or remove the generated tool.
- Lightning Out App ID: org-specific 18-character ID.
- Component Name: generated custom element, such as `acme-record-panel`.
- Resource URI: unique and versioned, such as `ui://acme/record-panel/v1/index.html`.
- Static Resource Name: `McpLightningOutHost`.
- Display Name and Description: model-facing tool information.
- Input Schema JSON: JSON Schema object describing public LWC inputs.
- Community ID: optional Network ID for authenticated Experience Cloud execution.
- Community Site Prefix: runtime `site-prefix` path for the linked community, such as `/partners`.
- Community Auth Base URL Override: leave blank to derive the base from the Community ID's Salesforce login URL (`/login` or `/s/login`). Set only for a custom login route or a verified alternative authentication base. The API name remains `Community_Auth_Url__c`.
- ECA Consumer Key and ECA Certificate Name: optional pair overriding the core JWT settings for this tool.

For installed metadata, these fields are `mcpapp__Community_Id__c`, `mcpapp__Community_Site_Prefix__c`, `mcpapp__Community_Auth_Url__c`, `mcpapp__ECA_Consumer_Key__c`, and `mcpapp__ECA_Certificate_Name__c`. See [community setup](SETUP.md#authenticated-experience-cloud-components).

Only schema-declared input names cross into the component. Increment the resource URI version whenever the shared host behavior or component contract changes and clients could have cached the previous resource.

## Event mappings

Create an **MCP App Bridge Event Mapping** related to the component configuration.

### LWC to host

- Direction: `LWC_TO_HOST`
- LWC Event Name: exact custom event name.
- Host Action: `SEND_MESSAGE`
- LLM Instructions: what the model should do with the untrusted Salesforce payload.
- Maximum Payload Characters: explicit payload limit.

At runtime the host registers a listener for the configured event name after `lo.component.ready`. The LWC must emit a bubbling, composed event with detached JSON text in `detail`.

### Host to LWC

- Direction: `HOST_TO_LWC`
- Host Action: `DISPATCH_EVENT`
- LWC Event Name: DOM event handled by the component.
- MCP Tool Name, Title, Description, and Input Schema JSON: generated model-visible action tool.

At runtime the host maps the action result back to the configured DOM event and dispatches it on that widget's mounted LWC. The component is responsible for parsing and validating `event.detail`.

Model-invoked UI actions normally create a new widget. Do not design around mutating an arbitrary older widget instance.

## Extension-package guidance

Package your LWC, Apex controller, Lightning Out configuration record, and event mappings together. The bridge custom metadata types are public specifically so extension packages can contribute records. The target org must still create the Lightning Out app and populate its org-specific app ID after installation.

## Multi-Framework applications

The generic `lwcMultiFrameworkUiEmbedding` bundle exposes `appUrl` as a reactive public input and passes the validated HTTPS URL to `lightning-ui-embedding`. Missing or invalid URLs display a configuration message and do not mount an app. There is no hardcoded org or fallback application. App Builder and Experience Builder also expose the Target App URL property.

The disabled `demo_multi_framework_app` metadata sample generates `open_demo_multi_framework_app` and uses the standard `McpLightningOutHost` resource. Replace its example URL in Input Schema JSON before enabling it:

```json
{
  "type": "object",
  "properties": {
    "appUrl": {
      "type": "string",
      "format": "uri",
      "default": "https://example.my.salesforce.app/app/c__sample"
    }
  },
  "additionalProperties": false
}
```

The bridge explicitly applies property defaults when an argument is omitted; JSON Schema defaults do not apply themselves. Explicit arguments override defaults, including explicit null values. Required checks operate on the effective merged inputs, so a non-null default can satisfy a required property. Existing schemas without defaults keep their previous behavior. URL validation runs in the component; the bridge does not implement the full JSON Schema `format` vocabulary.

For multiple apps, clone the LO2 configuration with a unique developer name, resource URI and display name, then set a different `appUrl.default` in each record. All records use `mcpapp-lwc-lwc-multi-framework-ui-embedding`; each can select its own Lightning Out app ID and community/ECA settings. Leave the input omitted when invoking the tool to use its configured target. The example domain is a placeholder, not a working app. Add the wrapper to the appropriate Lightning Out app and configure target-app access and the required Salesforce embedding/trusted-domain policies. Changing the URL does not provision access to another org. Republish a linked community after component changes.

The optional `demo_multi_framework_user_shared` mapping forwards the existing `user_details_shared` event to chat. Its payload remains allowlisted and detached JSON. If another target app emits different events, supply its own wrapper event contract and metadata mappings. When cloning a tool that uses this event, clone the mapping and point Lightning Out Config to that tool record.

The current `.forceignore` excludes `**/customMetadata/**`: ordinary source deploy/retrieve commands skip these records. Keep that intentional setting if your installation scripts manage configuration, or deploy the chosen records via a separate Metadata API bundle. Package inclusion must be checked against the package-build inputs rather than assumed from a successful component deployment.

A LWC-to-host mapping with Host Action `REQUEST_DISPLAY_MODE` handles a detached JSON payload `{ "mode": "fullscreen" }` or `{ "mode": "inline" }` inside the shared widget. It uses the same host-capability checks as the widget display toggle, without a server call. The client mapping includes `hostAction`; hosts may decline or not advertise a requested mode. This requests MCP widget display mode, not browser fullscreen.
