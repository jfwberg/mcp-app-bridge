# Architecture

## Goal

MCP App Bridge turns installed Lightning Web Components into authenticated MCP Apps without adding component-specific code to the bridge. A component package supplies Lightning Out configuration, a JSON input schema, and optional event mappings. The bridge discovers those records and generates MCP tools and UI resources dynamically.

## Runtime flow

1. The MCP client authenticates to Salesforce and calls the namespaced Apex REST endpoint.
2. The endpoint selects the protocol era from the request. MCP `2024-11-05`, `2025-06-18`, and `2025-11-25` use the legacy `initialize` lifecycle without assigning a new protocol session; MCP `2026-07-28` uses `server/discover` and per-request metadata. Existing legacy requests that carry an `MCP-Session-Id` remain supported for backward compatibility.
3. `tools/list` derives component tools and host-to-LWC action tools from custom metadata. Modern list and resource responses include the required result type and conservative private, immediately-stale cache hints.
4. The component tool result points at the configured `ui://` MCP App resource but contains no frontdoor credential. Each time the outer widget mounts—including when a conversation is reopened—it calls the app-only `bootstrap_lightning_out` tool. When configured, Apex then signs a current-user JWT with a Salesforce-managed certificate, exchanges it through the External Client App for a short-lived access token, and immediately exchanges that token through `/services/oauth2/singleaccess` for org tools or the site-scoped `/services/oauth2/lightningoutsingleaccess` for community tools. Credential selection is per-tool pair, optional core Frontdoor ECA pair, then existing core ECA pair.
5. The shared HTML host initializes the MCP Apps protocol and reads bootstrap data from `ui/notifications/tool-result`.
6. If a host supplies neither result-metadata path, the widget calls the private bootstrap tool as a compatibility fallback.
7. Lightning Out 2.0 loads the configured component inside the MCP widget.
8. `ui/notifications/tool-input` values are allowlisted from the configured JSON schema and mapped from camel-case properties to kebab-case Lightning Out attributes. Inputs can arrive after the LWC connects, so conforming components react to later public-property setter calls rather than relying only on `connectedCallback`.
9. Configured LWC events call the private `bridge_event` tool. `SEND_MESSAGE` mappings produce a host message for the conversation.
10. Configured host actions return `mcpappCommand` results that the widget maps to DOM events.
11. When logging is enabled, sanitized success milestones are written directly and failures are published immediately as platform events before asynchronous persistence to `MCP_Bridge_Log__c`.

## Boundaries

- The bridge has no knowledge of a specific component, object, event, or input property.
- Frontdoor URLs and Salesforce sessions are never persisted or logged.
- Diagnostic records contain safe categories, timing, status, and a one-way frontdoor fingerprint; they deliberately omit credentials and complete URLs.
- Cached HTML contains no authentication material.
- Previously rendered widgets are isolated historical instances. A model-invoked UI tool normally opens a new widget; the protocol does not provide a portable global widget-instance address.
- The five configuration custom metadata types are public and subscriber-controlled so administrators and extension packages can contribute configuration.
- `MCP_Session__c` remains private runtime state.
- Modern requests never create, read, or return an `MCP_Session__c` or `MCP-Session-Id`. Legacy requests are stateless-compatible by default and return completed SSE `message` responses; existing valid session-bearing requests remain compatible, and the OpenAI legacy profile retains a stateful handshake.

## Supported MCP protocol versions

- **2024-11-05**: the same completed POST/SSE response flow, with `initialize` and `notifications/initialized`. Headerless stateless requests use this revision, which predates `MCP-Protocol-Version`; existing 2024 sessions may also omit that header. MCP Apps extensions are advertised under `extensions`, including for the 2024 core revision; later server titles/descriptions, tool/resource titles, tool annotations, and output schemas are omitted as appropriate. Structured tool output is preserved as an additional JSON text content item, and bridge extension metadata remains available. This is a custom transport for this revision: its original persistent GET SSE connection, `endpoint` event, and separate POST endpoint require an adapter. See the [2024 transport specification](https://modelcontextprotocol.io/specification/2024-11-05/basic/transports) and [tool specification](https://modelcontextprotocol.io/specification/2024-11-05/server/tools).
- **2025-06-18**: stateless-compatible Streamable HTTP using `initialize`, `notifications/initialized`, and `MCP-Protocol-Version`. JSON-RPC request results are returned as a completed SSE `message` event, matching the default official SDK transport behavior. This revision supports structured tool output and is intended for clients such as Slack that negotiate the June 2025 revision.
- **2025-11-25**: the newer handshake revision using the same stateless-compatible lifecycle.
- **2026-07-28**: sessionless Streamable HTTP using `server/discover`, per-request `_meta`, and the standard `MCP-Protocol-Version`, `Mcp-Method`, and conditional `Mcp-Name` headers.

All versions use the same configuration-driven tool and resource registries. New legacy handshakes deliberately omit the optional `MCP-Session-Id`, avoiding a dependency on clients or intermediaries preserving a custom response header. If an older connection supplies a valid session header, the original stateful validation path remains available.

For interoperability with the ChatGPT connector, a legacy request whose `User-Agent` begins with `openai-mcp/` receives the official SDK-style stateful SSE combination: initialize returns `MCP-Session-Id`, and request results use completed SSE `message` events. The header selects transport state only and is never trusted for authentication or authorization.

The same ChatGPT user agent receives completed SSE `message` events for modern `2026-07-28` request results, including `server/discover`. Modern requests remain sessionless and retain their required result metadata; only their legal Streamable HTTP response framing changes from a single JSON object to SSE.

## Configuration types

- **MCP App Bridge Core Configuration**: ECA credentials, optional frontdoor ECA override, scopes, origins, session timeout, and logging. Protocol Version is deprecated and does not affect negotiation. Endpoint and OAuth discovery URLs are derived from the org's My Domain. All three supported legacy revisions and modern `2026-07-28` are negotiated automatically.
- **MCP App Bridge Lightning Out 2.0**: one generated MCP UI tool and one Lightning Out component per enabled record.
- **MCP App Bridge Event Mapping**: an LWC-to-host message or host-to-LWC action related to a Lightning Out configuration.
- **MCP App Bridge Collection**: an enabled named endpoint with an optional caller custom permission.
- **MCP App Bridge Collection Member**: an enabled relationship between a collection and an app configuration, allowing an app to belong to several collections.

### Community authentication context

Each LO2 configuration can select a Network ID and optional exact authentication-base override. Community bootstrap requires current-user membership and JWT credentials (per-tool pair or core defaults). It uses the site base for the assertion audience, token endpoint, and Lightning Out single-access endpoint, preserving the site path even when the token response contains an org-only instance URL. Org configurations retain the standard single-access flow. Resource CSP adds the resolved site origin; the hosted loader retains the org origin. See [community setup](SETUP.md#authenticated-experience-cloud-components).

With **Community Auth Base URL Override** blank, the bridge uses `Network.getLoginUrl` for the configured Community ID and removes only a standard `/login` or `/s/login` route. Hosts, custom domains, and site prefixes come from Salesforce rather than a tool argument. Custom login routes require the administrator override. The same resolver supplies bootstrap routing and resource CSP. [Salesforce Network API](https://developer.salesforce.com/docs/platform/apex-ref/references/apex-ref/apex-classes-network.html)

Community Site Prefix is returned separately as `sitePrefix` in bootstrap and applied to `lightning-out-application` before attachment. It routes the CLWR runtime independently of the OAuth authentication base and Visualforce frontdoor path. Hosted JavaScript continues to load from the core org My Domain. Blank prefixes omit the attribute for compatibility.

## Permission boundaries

MCP App Bridge User grants all non-test bridge Apex classes, including the REST entry point, runtime helpers and bundled demo controllers, plus configuration reads required by user-mode discovery queries. The normal set grants no direct session/log CRUD, FLS, event subscription, or setup access. Controlled services persist sessions and telemetry in system mode, with session ownership validated before use. Admin is a runtime superset with a logging app, read-only cross-user diagnostics, and setup visibility; metadata editing is not granted. API User adds only API Enabled and imposes no API-only UI restriction. Other profile/permission-set grants remain additive.

## Security implementation: callout destinations and URL tampering

- **Server-derived org origin:** internal-user authentication starts with `URL.getOrgDomainUrl()`, rather than a hostname supplied by a tool argument, request header, or browser message.
- **Server-derived community base:** Community ID selects the Salesforce Network login URL. Standard login routes are removed without accepting a caller-selected destination. Membership is checked before community bootstrap callouts.
- **Fixed OAuth paths:** Apex appends `/services/oauth2/token`, `/services/oauth2/singleaccess`, or `/services/oauth2/lightningoutsingleaccess` in code. Tool arguments cannot replace these paths. Internal-user JWT audiences are selected from the fixed production/sandbox login origins using the org's sandbox flag.
- **Community routing stays pinned:** community callouts retain the resolved base and site path even if the token response supplies an org-only `instance_url`. Internal-user singleaccess uses the `instance_url` returned by Salesforce's token exchange; that destination remains subject to outbound authorization.
- **Explicit administrator override:** `Community_Auth_Url__c` is labelled **Community Auth Base URL Override**. It is configuration, not a tool input. Both derived and overridden bases require HTTPS, no embedded credentials, the default HTTPS port, and no queries, fragments, traversal, percent-encoded paths, or doubled path separators. Invalid overrides fail without silently reverting to another destination.
- **Remote Site Settings remain required:** derivation does not authorize outbound requests. Administrators must allow the actual destination through an active Remote Site Setting. The runtime uses direct callouts, without a Named Credential.
- **Returned frontdoor URL validation:** before passing the credential to the widget, the bridge checks HTTPS, expected authority, the exact allowed frontdoor path (including the specific community `vforcesite` variant), a nonempty `otp`, and absence of user info or fragments. Arbitrary same-host paths are rejected.

These constraints reduce URL-tampering and unintended outbound-routing risk. They do not make all URLs immutable: the authentication override is administrator-controlled, and changing metadata or outbound allowlists remains privileged configuration. A shared site hostname does not remove the need to preserve each community's path. This endpoint protection is separate from the Multi-Framework component's configurable `appUrl` input and host iframe/CSP policies.
