# Troubleshooting

## Multi-Framework app sometimes reports an empty appUrl on initial load

The target starts in the tool configuration's `Input_Schema_JSON__c`, at `properties.appUrl.default`. The open-tool response applies defaults to omitted arguments and returns `structuredContent.componentInputs.appUrl`. The host forwards that result to the widget, which assigns the `appUrl` property and `app-url` attribute to the Lightning Out component.

Previously the widget waited at most one second for host inputs, and even an empty input notification ended that wait. A delayed tool result could therefore leave the component without a URL at first mount. The updated bootstrap also returns `_meta["mcpapp/bootstrap"].componentInputDefaults`; the widget merges these defaults underneath received inputs before mounting. This avoids depending on the host's notification timing for configured defaults.

Check the actual open-tool arguments as well: `{"appUrl":""}` explicitly overrides the default with an empty string. Send `{}` to use the configured target. If a nonempty URL is present in the open-tool response but missing in the bootstrap defaults, check the config key and installed bridge version. The fix requires both the updated Apex registry and widget static resource; it does not require changing the embedded application.

## API Enabled is unchecked after package installation

The tested managed 0.16.0.1 installation lacked API Enabled on `McpAppBridgeApiUser` despite the source granting it. Salesforce rejected a direct update with `CANNOT_MODIFY_MANAGED_OBJECT`. Deploy the subscriber-owned permission set from `subscriber-setup` using `sf project deploy start --metadata-dir subscriber-setup --target-org <org>`, then assign `McpAppBridgeApiEnabled` to users requiring API access. Verify API Enabled on the companion set; the original managed set remains unchanged. This grants no API Only User restriction or additional bridge access.

## Teams Lightning Out fails with invalid target origin 'null'

**Local modified loader option (26 October 2026):** enable **LO2 JS From Static Resource** (`LO2_JS_FROM_STATIC_RESOURCE__c`) on **Setup → Custom Metadata Types → MCP App Bridge Core Configuration → Manage Records → Default**. This embeds the packaged `McpLo2Modified` JavaScript in the authenticated MCP HTML response; it does not fetch the static-resource URL from the browser. The setting is subscriber-controlled and defaults to false; disabled uses Salesforce's hosted latest loader. Start a fresh widget load after saving. Turn it off and start another fresh load to return to the hosted version.

Teams was observed hosting the widget inside an HTTPS renderer and an inner `srcdoc` iframe, both with `allow-same-origin`. In the inner document, `location.origin` is the string `"null"` because its URL is `about:srcdoc`, while `window.origin` is the valid inherited HTTPS renderer origin. This does not establish that Microsoft removed sandbox permissions or when its renderer changed.

The inspected LO2 2.2.5 loader assigns `loAppOrigin` from `window.location.origin` in two places. Its generated auth page then attempts `postMessage` with target origin `"null"`, which the browser rejects. Authentication/bootstrap can therefore succeed without the component reaching ready. Adding a top-level frontdoor query parameter or a `lo-app-origin` attribute did not resolve the reported reproduction.

The local modified version changes those two assignments to use the effective `window.origin`, validates that it is HTTP(S), and rejects an override that differs from the real effective origin. It does not remove message checks, use wildcard target origins, or make opaque origins usable. It still loads Salesforce authentication and component assets; it is a pinned loader, not a fully offline runtime.

**Validation status (23 November 2026):** the user confirmed Teams and Slack loading in clean Firefox sessions without prior Salesforce sign-in. Chrome Incognito required a host-site third-party-cookie allowance. Verify `COMPONENT_READY`, inputs, events, and session behavior in your environment. Existing OAuth and ancestor-domain requirements still apply.

Use the origin checkpoints in [Logging](LOGGING.md#browser-origin-investigation) to compare clients and group entries by the widget load Correlation ID. See [Setup](SETUP.md#local-modified-lo2-loader-for-teams) and [local modified loader maintenance](LO2-LOCAL-MODIFIED.md). The pinned local version does not automatically receive Salesforce loader updates.

## Teams tool works but no UI resource is requested

**Microsoft update (23 November 2026):** the published Copilot Studio agent was verified rendering MCP Admin Friend and returning selected Salesforce record data to chat, including in Copilot in Teams. Add the MCP server as a tool in Copilot Studio and publish the agent; a separate declarative-agent appPackage is not required for this verified route. Preview displayed the UI but returned `MCP integration is unavailable for this agent.` Test the published agent before treating that preview error as a bridge failure. Salesforce ancestor trust, loader configuration, and third-party-cookie requirements still apply. If the published agent does not request a UI resource, check the opening tool metadata and MCP connection. Do not infer runtime UI support from a discovery-only trace.

## OAuth completes but Microsoft cannot finish the connection

Check proxy OAuth navigation responses for `Cross-Origin-Opener-Policy: same-origin`. In the confirmed setup, those routes needed `unsafe-none` to preserve communication with the opening window. Start a fresh flow after changing headers. A null `window.opener` is a clue, but may also mean the tab was opened without an opener initially. Keep authorization, token, and refresh endpoints consistent: proxy-wrapped authorization codes must be redeemed through the matching proxy token endpoint. The OAuth registration Base URL must match the packaged MCP endpoint. Successful upstream token exchange alone does not prove Microsoft stored the token or completed the browser connection.

## Salesforce blocks Teams with frame-ancestors

This is Salesforce's embedding policy, distinct from the host's `frame-src`. Add every actual ancestor origin to Salesforce Trusted Domains for Inline Frames. In the working Teams deployment, the origins required `https://*.widget-renderer.usercontent.microsoft` and cloud Microsoft ancestors including `https://m365copilotapp.svc.cloud.microsoft` and `https://teams.cloud.microsoft`. The renderer uses `.microsoft`, not `.microsoft.com`; retain older entries where other hosts need them. Inspect `Array.from(location.ancestorOrigins)` in the relevant frame context and compare it with the effective policy. Resource `frameDomains` cannot relax Salesforce's policy.

Start by enabling [diagnostic logging](LOGGING.md), reproduce the problem once, and then disable it. The absence of a follow-up milestone is often as useful as an explicit error.

## MCP negotiation stops before tools/list

For MCP `2026-07-28`, a client normally sends `server/discover` and then `tools/list`. For MCP `2024-11-05`, `2025-06-18`, or `2025-11-25`, it sends `initialize`, `notifications/initialized`, and then `tools/list`.

If the bridge logs a successful discovery or initialization but receives no subsequent request, the server cannot progress the connection: the client stopped locally. Capture the successful response, response headers, client error, and the absence of a later `MCP_REQUEST` for the client vendor. A `Correlation ID` such as `openai-mcp-discover` is the caller's JSON-RPC request ID and is expected.

Modern requests must carry matching `MCP-Protocol-Version` and per-request `_meta` values, an `Mcp-Method` header, and `Mcp-Name` for `tools/call` and `resources/read`. Header failures return HTTP 400 with JSON-RPC `-32020`; unsupported modern versions return `-32022`; unknown methods return HTTP 404 with `-32601`.

New legacy handshakes do not return the optional `MCP-Session-Id`; later requests must carry a supported `MCP-Protocol-Version`. The bridge still accepts an existing valid session ID for backward compatibility, in which case its protocol header must match the version stored on that session.

Legacy JSON-RPC request results use `Content-Type: text/event-stream` and contain one completed `event: message` frame. Notifications such as `notifications/initialized` still return an empty HTTP 202. This is Streamable HTTP response framing, not the deprecated standalone HTTP+SSE transport.

The ChatGPT connector identifies itself with `User-Agent: openai-mcp/1.0.0` and receives a stateful SSE handshake for compatibility. Its initialize response includes `MCP-Session-Id`, which it must return on `notifications/initialized` and `tools/list`. Other legacy clients use the stateless SSE handshake unless they already supply a valid bridge session. The user-agent distinction changes transport state only; OAuth remains the security boundary.

ChatGPT normally probes modern support first with `server/discover` at `2026-07-28`. Responses to modern requests from `openai-mcp/` also use a completed SSE `message` event. If discovery succeeds but no `tools/list` follows, capture the response `Content-Type` and body framing: it should be `text/event-stream` followed by `event: message` and a single `data:` JSON-RPC response.

The diagnostic log also records a `GET` against the MCP endpoint as `SSE_NOT_SUPPORTED` with HTTP 405. This is a standards-compliant indication that the optional standalone server-sent-event stream is unavailable, and lets you distinguish that probe from a client that stops immediately after `initialize`.

## A fresh Salesforce UI session was not returned

### Symptoms

The tool is discovered and its widget begins loading, but the widget displays:

```text
A fresh Salesforce UI session was not returned.
```

The MCP client may show only this response:

```json
{
  "error": "HTTP 503 Service Unavailable"
}
```

### Inspect the widget bootstrap result

Inspect the complete result from the app-only `bootstrap_lightning_out` call made when the widget mounts, including its widget-only `_meta`. If it contains the following value, the bridge could not resolve a valid Lightning Out application ID:

```json
{
  "mcpapp/bootstrapError": {
    "retryable": true,
    "message": "Lightning Out application is not configured.",
    "type": "UI_SESSION_ERROR"
  }
}
```

### Resolution

Lightning Out 2.0 applications are org-specific and cannot be included in the managed package. In the affected Salesforce org:

1. Create or reuse a Lightning Out 2.0 application.
2. Add the LWC used by the failing bridge configuration to that application.
3. Copy the application's 18-character ID.
4. Open the corresponding **MCP App Bridge Lightning Out 2.0** custom metadata record.
5. Set **Lightning Out App ID** to the copied ID and ensure the record is enabled.
6. Verify that **Component Name** contains the generated Lightning Out custom-element name.
7. Reconnect the MCP client if the configuration also changed a tool or versioned resource URI, then retry with a fresh widget.

This error specifically indicates a missing or invalid Lightning Out App ID in the selected bridge configuration. Errors exchanging an otherwise valid Salesforce session for a frontdoor URL use a different bootstrap error message.

## Salesforce frame is blocked by the MCP client

There are three materially different failures around the Lightning Out frame. Use the browser message together with the bridge diagnostic log to identify the owner before changing Salesforce configuration.

| Failure | Typical evidence | Owner |
| --- | --- | --- |
| Salesforce origin is absent from the host allowlist | The host CSP reports `frame-src 'self' blob: data:` or another list that does not contain the Salesforce My Domain/Lightning origins. This has been observed in Claude. | MCP client/host |
| Salesforce UI session or frontdoor URL is invalid | The widget reports that a fresh Salesforce UI session was not returned, or diagnostics record a JWT, single-access, frontdoor-validation, or Lightning Out configuration failure. | MCP App Bridge or Salesforce configuration |
| Host blocks every frame | The host CSP reports `frame-src 'none'`. This has been observed in Slack. | MCP client/host |

### Host allows some frames, but not Salesforce

The browser console reports an error similar to:

```text
Framing 'https://your-domain.my.salesforce.com/' violates the following Content Security Policy directive: "frame-src 'self' blob: data:". The request has been blocked.
```

The MCP App widget is already rendered inside an iframe. Lightning Out 2.0 then loads the Salesforce interface in another iframe. Some MCP clients, including the observed Claude client environment, do not permit this iframe-inside-an-iframe arrangement or do not include the Salesforce origin in their outer `frame-src` policy.

This message is enforced by the MCP client's Content Security Policy. It does not, by itself, indicate that Salesforce rejected the frontdoor URL. If diagnostic logging shows a successful single-access exchange and validated frontdoor generation, authentication and frontdoor creation succeeded; the client blocked the subsequent frame navigation. Later component milestones may be absent because the browser never allowed the Salesforce frame to load.

The outer MCP client must allow the Salesforce My Domain origin in its `frame-src` policy and support nested frames. Salesforce Trusted Domains for Inline Frames cannot relax a CSP imposed by the outer client. If the client cannot support nested frames, the practical alternatives are for that client to add support or for the Salesforce interface to be opened outside the embedded MCP App frame.

### Salesforce rejects or cannot create the UI session

This is not identified by a host CSP message. The widget or bridge returns a bootstrap error, and diagnostic logging shows the failure before a validated frontdoor milestone. Check the error category and stage: JWT exchange, single-access exchange, frontdoor validation, Lightning Out application ID, and component configuration are Salesforce-side or bridge-side concerns. Follow [A fresh Salesforce UI session was not returned](#a-fresh-salesforce-ui-session-was-not-returned) and [JWT interface authentication fails](#jwt-interface-authentication-fails).

Do not classify a frontdoor URL as invalid merely because the browser refused to frame it. When the log shows successful single-access exchange and frontdoor validation, the URL was generated and validated successfully; a later CSP error must be classified by directive: host `frame-src` policy or Salesforce `frame-ancestors` policy. A redirect to a login/error page can also make CSP a secondary symptom.

### Host blocks all frames

The browser console reports:

```text
Framing 'https://your-domain.my.salesforce.com/' violates the following Content Security Policy directive: "frame-src 'none'". The request has been blocked.
```

`frame-src 'none'` prohibits every iframe, regardless of its domain. No Salesforce trusted-domain, session, frontdoor, or Lightning Out setting can override it. The MCP host must change its widget CSP to permit nested frames and the required Salesforce origins, or the Salesforce interface must be opened outside the embedded MCP App. This has been observed in Slack even though MCP initialization, tool discovery, tool invocation, and frontdoor generation all completed successfully.

## JWT interface authentication fails

When the selected per-tool, optional core Frontdoor, or existing core ECA pair is configured, the bridge uses JWT bearer flow before creating the frontdoor URL. Bootstrap errors identify the failing stage:

- `JWT_CONFIGURATION_ERROR`: the selected key/certificate pair is incomplete (per-tool, optional core Frontdoor, or existing core ECA).
- `JWT_SIGNING_ERROR`: the certificate developer name is incorrect or Apex cannot use the certificate.
- `JWT_TOKEN_UNREACHABLE`: Apex could not complete the token callout. Check Remote Site Settings for the actual token endpoint; allowing My Domain alone does not authorize the community domain. Also check endpoint availability and the external user's Apex debug trace for the callout exception.
- `JWT_TOKEN_REJECTED`: verify the consumer key, uploaded certificate, JWT Bearer Flow setting, ECA policy, and current user's pre-authorization.
- `JWT_TOKEN_INVALID_RESPONSE`: the response could not be parsed or lacks required token values: `access_token` always, plus `instance_url` for org tools. Community tools retain the configured site base.

The bridge deliberately does not include the signed assertion, access token, or Salesforce token-response body in these errors.

For org JWT bearer flow, the bridge derives the assertion audience from `Organization.IsSandbox`: `https://test.salesforce.com` for sandbox and scratch orgs, otherwise `https://login.salesforce.com`. The org token request uses the current org's My Domain. Community tools instead use the configured site authentication base for both audience and token endpoint, and skip the Organization query. An `invalid_client` response normally means the configured consumer key does not identify the JWT-enabled ECA in that org.

## Historical external LO2 static resource blocked by script-src

These external-fetch checks apply to older bridge versions or separately hosted test pages. The current embedded-loader route does not request the loader from a Salesforce static-resource URL.

The local static-resource request can redirect from My Domain to the package-specific Visualforce host (for example, `https://ORG--mcpapp.vf.force.com`). When the local loader is enabled, MCP resource metadata includes that exact host in `ui.csp.resourceDomains`, resolved with Salesforce DomainCreator. Both resources/list and resources/read share this policy. Start a fresh widget/resource load after upgrading so the host receives the updated CSP; an already-mounted iframe retains its old policy. A script-src rejection for that host indicates missing or cached resource CSP metadata, not an OAuth failure.

Static-resource requests can also pass through the Lightning origin's `/visualforce/session` endpoint before reaching the Visualforce resource. When the local loader is enabled, resourceDomains includes the Lightning origin as well. Inclusion in connectDomains or frameDomains alone does not permit a script redirect there. This addresses CSP only; if the session endpoint subsequently returns HTML, authentication or resource delivery still needs investigation.

## Lightning Out library could not be loaded

This exact message comes from the script element's error event, not from a console warning. In the former external static-resource route, Salesforce returned an HTML 404/login response instead of JavaScript. Firefox reported a MIME mismatch with `X-Content-Type-Options: nosniff`. Both My Domain and Visualforce resource URLs worked while signed into Salesforce and failed in anonymous sessions.

Public cache control alone did not resolve this. Salesforce documents that View File resource URLs can depend on authentication when the server-side cache misses, even with Public caching. See [Salesforce's explanation](https://help.salesforce.com/s/articleView?id=000383810&language=en_US&type=1).

The current solution reads the packaged loader server-side and includes it in the authenticated MCP HTML response only when **LO2 JS From Static Resource** is enabled. It adds approximately 27 KB, skips the separate browser fetch, and requires no public Site or new trusted domain for loader delivery. Disabled uses Salesforce's hosted loader as before. Upgrade the bridge and start a fresh widget; old mounted widgets retain their old HTML. If Network still shows `/resource/mcpapp__McpLo2Modified`, verify the installed version and whether an old widget/resource response is being reused.

## Chrome redirects a Salesforce frame to www.salesforce.com

In the tested Chrome Incognito session, a frame navigation toward `https://www.salesforce.com/` was blocked by the widget's `frame-src` policy. Allowing third-party cookies for the host site immediately restored loading. Firefox clean sessions already worked. The CSP message was a secondary symptom of the failed frame/session flow; do not add the public Salesforce website to the allowlist to suppress it.

Chrome blocks third-party cookies in Incognito by default. Use its host-site cookie control to allow them where permitted, reload, and launch a fresh widget. See [Chrome's cookie instructions](https://support.google.com/chrome/answer/95647?hl=en). If it still fails, inspect DevTools Issues, blocked-cookie reasons, and document-request redirects. Capture status, Location, and final destination; redact credentials and frontdoor tokens.

MCP OAuth refresh tokens authenticate server calls; they do not log the browser into the nested Salesforce frame. Existing Salesforce logins can mask this distinction. For regression checks, use clean sessions with the intended cookie policy and a fresh widget/frontdoor URL every time. Compare enabled and disabled loader modes separately rather than assuming a cache clear fixes authentication.

## Community bootstrap failures

- `COMMUNITY_CONFIGURATION_ERROR`: verify a 0DB Network ID and enabled Digital Experiences. Standard `/login` and Builder `/s/login` URLs now provide the default authentication base automatically. For a custom login route or a verified different authentication path, set **Community Auth Base URL Override** to the exact HTTPS base. Do not guess a Visualforce path or silently substitute another site.
- `COMMUNITY_ACCESS_DENIED`: the current Apex user must be a member of the configured Network. This check runs before token exchange.
- `JWT_CONFIGURATION_ERROR`: community tools require a consumer key and certificate name. Supply both per-tool overrides or leave both blank to inherit the core pair.
- `JWT_TOKEN_UNREACHABLE`: first check for an active Remote Site Setting covering the community authentication base. A working external OAuth testing tool does not establish that Apex callouts are allowed. See [community setup](SETUP.md#authenticated-experience-cloud-components).
- `JWT_TOKEN_REJECTED`: verify the community audience/token base, ECA certificate, JWT flow, and current external-user pre-authorization.
- `UI_SESSION_UNREACHABLE`: check subscriber Remote Site Settings for the community origin as well as endpoint availability.
- `UI_SESSION_INVALID_FRONTDOOR`: the returned frontdoor must use the selected site path or its specific `vforcesite` variant, on the same HTTPS origin, with a nonempty `otp` parameter. Arbitrary paths on the same domain are rejected.

An org-only `instance_url` in a community token response is expected to be ignored for frontdoor routing. Never log assertions, access tokens, upstream response bodies, or complete frontdoor URLs. Anonymous guest access is not implemented by this flow.

For community components that authenticate but fail to render, verify the Lightning Out app uses CLWR runtime and is linked to the intended published community. Configure its app ID and Community Site Prefix (for example `/partners`) on the tool. A correct frontdoor alone does not supply this runtime setting in every configuration. Keep the hosted loader on the org My Domain; do not use the community `/lightning-out` page as the loader base.

## Community widget hangs after successful bootstrap

If the widget stays on **Loading authenticated Salesforce interface...** even though `bootstrap_lightning_out` returns `authenticated: true` and a frontdoor URL:

1. Check the exact **App ID** on the selected bridge configuration. It must identify a **CLWR Lightning Out app**, not a Core-runtime app.
2. Open that CLWR app and confirm it is **linked to the matching community** used by the configuration's Community ID, authentication base and site prefix. Another CLWR app linked to a different site is not sufficient.
3. Confirm the configured component is included in that app, and the Community Site Prefix matches the linked site's public runtime path.
4. After correcting the configuration, open a fresh widget with a fresh frontdoor URL. Republish the community if its published component configuration changed.

A successful JWT exchange and frontdoor response validate the authentication steps; they do not validate the app's runtime or community linkage. The wrong app ID/runtime or linked community can leave the widget waiting without a visible component error. Check this before treating the hang as an Apex-controller or business-data permission problem.

## Community component remains on the previous version

In the verified CLWR community setup, deploying an updated LWC was not sufficient: republishing the linked Experience Cloud site made the new component available. After component changes, republish the community, refresh cached MCP discovery/resource metadata if changed, and open a fresh widget with a fresh frontdoor. A versioned MCP resource URI refreshes the bridge HTML contract; it does not republish the community component bundle. Confirm the intended app ID, linked site and site-prefix before changing permissions to troubleshoot an old visual.

## External user opens an org-configured tool

A community user may invoke a tool with no Community ID. This intentionally selects the org authentication route; it does not infer a community from the caller. The org sandbox/production routing lookup reads only `Organization.IsSandbox` in explicit system mode, so setup-object permissions do not produce a generic 500. The JWT subject comes directly from `UserInfo.getUserName()` without a User query. If org context cannot be resolved, bootstrap returns `ORG_CONTEXT_UNAVAILABLE` with a controlled recovery message.

This does not grant an external user access to an internal runtime. Salesforce still enforces the selected ECA, license, authorization and runtime access. Use a correctly linked CLWR app and community configuration when community rendering is required. Older packages can report `System.QueryException` at `ORG_TYPE_LOOKUP`; upgrade to the version containing this fix.

## Resize drag stops over a Multi-Framework application

Multi-Framework embedding adds another iframe beneath Lightning Out. The shared widget isolates the embed area in its own stacking context and keeps the resize bar above it. During a drag, a temporary transparent shield covers the embedded content and prevents pointer interception. Protection is removed on pointer release/cancellation, lost capture, window blur, or fullscreen entry. Capture-phase window release listeners, a mouse-up fallback, and zero-button movement recovery also clear a missed release; Escape cancels an active drag. Screen coordinates keep the drag baseline stable if the outer host moves its iframe while resizing. The resize handle also disables touch scrolling/selection while dragging; keyboard resizing remains supported.

After upgrading, start a fresh widget to load the latest host HTML. Test dragging upward across the embedded app, downward, and with touch; confirm the embedded app becomes interactive again after release. If keyboard resizing works but pointer dragging still fails, inspect overlays and the pointer event target in the test host. If the widget sends `ui/notifications/size-changed` but its outer frame does not change size, investigate the MCP host response separately. This hardening has automated pointer-lifecycle coverage; actual nested MFWA/browser behavior still needs reproduction testing.

## Fullscreen leaves unused space below the component

Fullscreen hides the inline resize handle and should fill the host-assigned container. The tester must resize its actual widget iframe to fill its fullscreen area, not just expand a surrounding modal. Send updated `hostContext.containerDimensions.height` with a fixed height when appropriate; the widget uses that height, or its own viewport when no fixed height is supplied. Inline height must not be reapplied while fullscreen. The Multi-Framework wrapper fills its Lightning Out viewport and stretches `lightning-ui-embedding` along with it; target applications can still impose their own internal layout constraints. Republish the community after deploying wrapper CSS and open a fresh widget.
