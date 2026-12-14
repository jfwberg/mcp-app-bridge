# Installation and org setup

> [!WARNING]
> **Upgrading to version 0.18 or later?** The collection is now required in the MCP URL. Existing bare `/mcp` connections must be updated, including any proxy/OAuth registration base URLs. Complete the [collection upgrade checklist](COLLECTIONS.md#upgrade-and-validation) when upgrading.

For a manual walkthrough with completion checks, use [Install for authenticated internal users: two ECAs](INSTALL-INTERNAL-USERS.md). This page remains the broader configuration reference, including community setup.

**Microsoft update (23 November 2026):** the published Copilot Studio agent was verified rendering MCP Admin Friend and returning selected Salesforce record data to chat, including in Copilot in Teams. Add the MCP server as a tool in Copilot Studio and publish the agent; a separate declarative-agent appPackage is not required for this verified route. Preview displayed the UI but returned `MCP integration is unavailable for this agent.` Test the published agent before treating that preview error as a bridge failure. Salesforce ancestor trust, loader configuration, and third-party-cookie requirements still apply. See [client compatibility](COMPATIBILITY.md) and [Local modified LO2 loader for Teams](#local-modified-lo2-loader-for-teams).

## 1. Assign access

Choose the permission sets appropriate for each person:

| Permission set | Access |
| --- | --- |
| **MCP App Bridge User** (API name `McpAppBridge`) | All non-test bridge Apex classes, bundled demo controllers, and read access to the five configuration metadata types required for tool discovery. No direct session/log record access, log tab, or setup permissions. |
| **MCP App Bridge Admin** (`McpAppBridgeAdmin`) | All User access plus the MCP App Bridge Logs app/tab, read access across diagnostic records and View Setup and Configuration (including its required View Roles dependency). No log editing/deletion or direct session access. |
| **MCP App Bridge API User** (`McpAppBridgeApiUser`) | Only `API Enabled`. Assign alongside User or Admin when the user's profile does not already permit API access and their license supports it. It does not grant `API Only User`. |
| **MCP App Bridge - Demos** (`McpAppBridgeDemos`) | Grants custom permission **MCP App Bridge Demos Collection** (`MCP_App_Bridge_Demos_Collection`), required by the packaged `demos` collection. Assign alongside runtime, ECA, and component data access. |

Admin is a superset: it does not require a separate User assignment. Metadata read access is included in User because discovery queries run in user mode; it does not grant metadata editing. Configuration edits and scheduling still require the appropriate existing Salesforce setup permissions; these sets do not grant Customize Application, Author Apex, or Modify All Data. Discovery and execution are restricted to the selected collection and the caller's optional collection, app, and event custom permissions. See [collections and permissions](COLLECTIONS.md).

Verify **API Enabled** after managed installation. In the tested 0.16.0.1 installation, the managed API User set had this unchecked even though the source and scratch-org set enabled it. Installed managed sets cannot be edited directly. If affected, deploy the subscriber-owned companion with `sf project deploy start --metadata-dir subscriber-setup --target-org <org>` and assign `McpAppBridgeApiEnabled` alongside the bridge set. The companion grants only API Enabled and stays outside the managed package.

Assign business-object permissions required by the actual components separately. The two demo controllers are entry points included for the bundled examples; they do not grant Account or Contact CRUD/FLS. Both User and Admin explicitly grant all non-test bridge Apex classes, including the REST transport and helpers. Session persistence and telemetry run through the bridge's controlled system-mode services, so ordinary users need no direct CRUD/FLS on those internal objects. Removing direct access does not disable diagnostics.

Upgrades keep the `McpAppBridge` API name but change its label and remove administrative record access. Assign Admin to operators who need logs; leave external/community users on User. Permission sets are additive: profile or other-set grants remain effective.

## 2. Configure the core record

Edit the `Default` record under **MCP App Bridge Core Configuration**.

| Field | Value |
| --- | --- |
| Enabled | `true` |
| ECA Consumer Key | Consumer key from the External Client App |
| ECA Certificate Name | Developer name from Certificate and Key Management |
| Frontdoor ECA Consumer Key | Optional separate ECA for UI-session JWT exchange; leave both Frontdoor fields blank for existing behavior |
| Frontdoor ECA Certificate Name | Salesforce certificate developer name for that ECA; configure both Frontdoor fields together |
| Advertised OAuth Scopes | Scopes published in OAuth discovery only: `api refresh_token` for the two-ECA setup, or `api web refresh_token` for a combined ECA. Does not enforce token scopes or configure ECAs. API name: `Required_Scopes__c`. |
| Logging Enabled | Disabled by default. Enable temporarily to create sanitized `MCP_Bridge_Log__c` diagnostic records. |
| MCP Session Timeout Minutes | `30` |
| Allowed Origins | Comma-separated MCP host origins |

The retained `Protocol_Version__c` field is labelled **Protocol Version (deprecated)** and removed from the layout. Its stored value has no effect: protocol negotiation uses the supported versions in code and the client request. Other core fields remain active, including session timeout for legacy stateful sessions.

## Diagnostic logging

Logging is disabled in the packaged default. Enable it temporarily from the `Default` core configuration, reproduce the issue, and inspect **MCP Bridge Logs** from the App Launcher. See the [diagnostic logging reference](LOGGING.md) for every field and lifecycle stage, trace interpretation, asynchronous error behavior, and retention guidance.

Packaged configuration contains no org-specific OAuth identifier, certificate name, Lightning Out app ID, token, or URL.

## 3. Configure OAuth

Create an External Client App suitable for the MCP client's authorization-code plus PKCE connection. Include `api`, `web`, and `refresh_token` scopes and configure the callback URL required by the MCP client.

To make Lightning Out bootstrap independent of the MCP client's access-token format and refresh behavior:

1. Create a Salesforce-managed certificate under **Certificate and Key Management**.
2. Enable JWT Bearer Flow on the External Client App and upload that certificate's public certificate.
3. Configure the ECA policy for **Admin approved users are pre-authorized** and associate the permission set used by MCP App Bridge users.
4. Ensure every MCP App Bridge user is assigned that permission set. The bridge uses the current Apex user as the JWT subject; Salesforce JWT bearer flow represents that subject by username.
5. Copy the ECA consumer key and Salesforce certificate developer name into the core metadata fields above.

When both JWT fields are configured, the bridge signs an assertion in Apex. For configurations without a Community ID, its audience is `https://test.salesforce.com` for a sandbox or scratch org and `https://login.salesforce.com` for a production org. Apex sends the token request to the current org's My Domain and immediately exchanges the returned access token at the returned instance URL's `/services/oauth2/singleaccess` endpoint. Tokens and assertions are never returned to the widget or persisted.

If JWT settings are absent, the bridge retains its legacy inbound bearer/Apex-session fallback. If JWT authentication fails, verify the consumer key, certificate developer name, certificate uploaded to the ECA, JWT-flow enablement, and current-user pre-authorization. The bridge exposes only a safe error category and recovery message, never the assertion, token, or upstream response body.

### Optional separate API and frontdoor ECAs

For a two-ECA deployment, configure the MCP client's OAuth connection with an **API ECA** whose scopes are `api refresh_token`. The bridge receives that caller's identity through Apex REST; it does not store or exchange the client's refresh token. Set Advertised OAuth Scopes to `api refresh_token` to advertise the API connection's scopes, rather than the UI ECA's scopes.

Configure a separate **frontdoor ECA** with JWT bearer enabled, its public certificate, and current-user pre-authorization. Put its consumer key and Salesforce certificate developer name in the optional core Frontdoor ECA fields. For this bridge's JWT flow, Salesforce's Lightning Out documentation requires `web` plus `refresh_token`; do not describe a `web`-only ECA as a validated deployment. No `api` scope is proposed for this frontdoor ECA, but verify the complete internal/community bootstrap in the subscriber org. See [Salesforce authentication guidance](https://help.salesforce.com/s/articleView?id=platform.lightning_out_auth.htm&language=en_US&type=5).

Credential precedence is a complete per-tool ECA pair, then the optional complete core Frontdoor pair, then the existing core ECA pair. Both optional fields empty preserve existing behavior. A selected partial pair fails with `JWT_CONFIGURATION_ERROR` rather than mixing certificates or falling back. This applies to both org and community bootstrap. OAuth login endpoints, ECA policies, scopes, certificate creation, and user pre-authorization remain subscriber configuration; new metadata does not provision or modify ECAs.

The separation limits the API connection token's intended scopes and keeps browser-session issuance in a different ECA for security review. It does not change the represented user or their Salesforce permissions, make an API-only license suitable for Lightning UI, or provide per-tool authorization. Review both ECA policies and scope behavior with your security team and validate token exchange and component rendering end to end.

## 4. Configure Lightning Out 2.0

Lightning Out applications are org-specific and cannot be packaged.

1. Create or reuse a Lightning Out 2.0 app.
2. Add every LWC referenced by a bridge configuration.
3. Add the MCP client's widget origins as Host Page Domain Names.
4. Add those origins under **Session Settings → Trusted Domains for Inline Frames**, with iframe type **Lightning Out**.
5. Add any Salesforce My Domain, Lightning, and file domains required by the MCP client's CSP configuration.
6. Ensure **Require first-party use of Salesforce cookies** is disabled under My Domain if the chosen host requires third-party cookies.
7. Copy the app's 18-character ID into each relevant Lightning Out configuration record.

## Authenticated Experience Cloud components

Configure community context on each **MCP App Bridge LO2 Configuration** record. Leave all community fields blank for the existing org flow.

| Field | Value |
| --- | --- |
| Community ID | Experience Cloud Network ID, starting with `0DB` (15 or 18 characters). This is not a Site ID. |
| Community Site Prefix | Runtime path passed as `site-prefix`, for example `/partners`. Set it for a community CLWR app using the site prefix from its working embed configuration. This is separate from the authentication base and `vforcesite` frontdoor path. |
| Community Auth Base URL Override | Leave blank to derive the authentication base from Community ID. Set only when that base is unsuitable, such as a custom login route or a verified Visualforce authentication path. HTTPS only; no endpoint suffix, query, or fragment. API name remains `Community_Auth_Url__c`. |
| ECA Consumer Key / ECA Certificate Name | Optional pair of per-tool JWT settings. Leave both blank to use the core ECA settings. Set both to use a separate community ECA; partial overrides fail. |

By default, the bridge derives the authentication base from Community ID using `Network.getLoginUrl`, removing a standard `/login` or Builder `/s/login` suffix while preserving the host, custom domain, and site path prefix. Set **Community Auth Base URL Override** only when derivation cannot identify the required base or an explicitly verified different authentication path is needed. A populated override takes precedence and must pass URL validation; an invalid override does not fall back silently. The bridge does not guess custom login paths, append `vforcesite` to the OAuth base, or follow login redirects. The runtime Site Prefix remains separate.

Before testing community bootstrap, add an active **Remote Site Setting**:

1. Open **Setup ? Remote Site Settings ? New Remote Site**.
2. Enter a unique name, such as `MCP_App_Bridge_Community`.
3. Set **Remote Site URL** to the derived community authentication base or the explicit override, for example `https://example.my.site.com/lo2vforcesite`. This must cover both OAuth endpoints below; do not append a specific endpoint.
4. Keep **Active** selected and **Disable Protocol Security** cleared, then save.

A Remote Site Setting for the org's `.my.salesforce.com` URL does not authorize the community's `.my.site.com` URL. This Apex callout allowlist is separate from browser CORS, CSP, and trusted iframe domains. A successful token request from an external testing tool does not verify the Apex allowlist. Maintain this org-specific setting in subscriber setup, not reusable package source. Without it, bootstrap can return `JWT_TOKEN_UNREACHABLE` before Salesforce processes the JWT. After adding it, launch a fresh widget.

At bootstrap the bridge checks the current Apex user's Network membership, signs an assertion with that user's username and the community base as audience, and calls `{communityBase}/services/oauth2/token`. It then exchanges the fresh token through `{communityBase}/services/oauth2/lightningoutsingleaccess`. An org-only `instance_url` in the token response does not replace the site context. The returned frontdoor must use the same HTTPS origin and either the configured site path or its specific `vforcesite` variant (for example, `/portal` to `/portalvforcesite`), ending in `/secur/frontdoor.jsp` with a nonempty one-time token. No inbound JWT or custom request header is required.

Community tools require JWT credentials. They never fall back to an org bearer/session after a community configuration or authentication failure. Configure ECA JWT-flow enablement, the certificate, and external-user pre-authorization in Salesforce. Grant the external user's Apex and business-data permissions separately. This implements authenticated community users, not anonymous guest access.

Enable and publish an LWR site, select the CLWR runtime in the Lightning Out application, and link that actual community. Use the resulting CLWR app ID in the tool configuration. Configure host-domain and iframe trust. Set Community Site Prefix to the public site path (for example `/partners`), not `/partnersvforcesite` or `/partners/lightning-out`. The widget sets this attribute before mounting the application. Resource metadata adds that exact origin to the widget's connect, resource, and frame CSP domains. The hosted JavaScript loader still comes from the org's My Domain; the community base controls authentication and frontdoor routing. The embedded loader option remains available.

Multiple configurations can reference the same Community ID. Use separate configurations/tool names for the same component in different communities. After changing site context, start a fresh widget and refresh the host's resource metadata/CSP (reconnect the MCP client if cached).

Authenticated community rendering, the Apex User Info controller, and current-user/profile details were verified in the development scratch org. This does not establish clean managed-package installation/upgrade or anonymous guest support. For the release candidate, test a member and non-member, verify `COMPONENT_READY`, confirm inputs/events, and repeat with a fresh browser session and frontdoor URL. Republish the linked community after LWC changes; this was required to make deployed updates visible in the verified CLWR setup.

## 5. Schedule cleanup

Run this once as a maintenance administrator with the existing Apex scheduling permissions plus Read/Delete on `MCP_Session__c` and read access to its expiry/lifecycle fields. The reviewed User/Admin sets do not grant direct session maintenance access; supply it through your existing administrator profile or a separate maintenance grant:

```apex
McpSessionCleanupSchedulable.scheduleHourly();
```

## 6. Connect the MCP client

Create an enabled collection and its app memberships first; see [collections and permissions](COLLECTIONS.md). Use its Developer Name in the namespaced endpoint:

```text
https://{MY_DOMAIN}/services/apexrest/mcpapp/mcp/{COLLECTION_DEVELOPER_NAME}
```

Reconnect the client whenever tool configuration or a versioned `ui://` resource URI changes.

The same endpoint supports both MCP protocol eras. Legacy clients negotiate `2024-11-05`, `2025-06-18`, or `2025-11-25` through `initialize`; the bridge does not assign the optional `MCP-Session-Id`, and subsequent requests identify their revision with `MCP-Protocol-Version` (optional for `2024-11-05`; headerless stateless requests use that revision). Modern clients call `server/discover`, select `2026-07-28`, and send sessionless requests containing matching protocol metadata and standard MCP routing headers. Do not send a legacy session ID on behalf of a modern client; the server deliberately keeps the two lifecycles separate.

If a widget cannot create its Salesforce UI session, see [Troubleshooting](TROUBLESHOOTING.md) for the bootstrap error categories and configuration checks.

## Local modified LO2 loader for Teams

In **Setup ? Custom Metadata Types ? MCP App Bridge Core Configuration ? Manage Records ? Default**, enable **LO2 JS From Static Resource** when the host uses srcdoc and the stock LO2 loader passes a null URL origin. The authenticated `resources/read` response then embeds the packaged **McpLo2Modified** JavaScript; the browser does not fetch its static-resource URL. Disabled (the default) keeps Salesforce's hosted latest loader. Start a fresh widget load after changing this setting.

The local modified version pins LO2 2.2.5 and changes the two loAppOrigin assignments to use the valid effective window.origin. It preserves origin checks and does not support an opaque effective origin. Teams and Slack loading was confirmed in clean Firefox sessions on 23 November 2026. Chrome Incognito required third-party cookies for the host site; validate events and session behavior in your environment. Salesforce updates must be incorporated separately. See [local modified loader details](LO2-LOCAL-MODIFIED.md).

The embedded-loader path needs no public Salesforce Site, anonymous static-resource URL, or additional Visualforce domain for loader delivery. Existing CSP allowances remain for compatibility; authentication and component frames still need the configured Salesforce and host domains.

The resource CSP also allows the org's exact files/content origin, resolved with `DomainCreator.getContentHostname()` (typically `https://ORG.file.force.com`), in resourceDomains and frameDomains. The loader checkbox is included in the Core Configuration page layout under Configuration Details. Existing subscriber layout customizations may require adding the field manually after upgrade.

## Browser cookies and normal Slack demos

Salesforce authentication inside the client frame is separate from MCP OAuth and refresh tokens. Chrome blocks third-party cookies in Incognito by default. In the tested setup, a site-specific third-party-cookie allowance restored loading immediately. Use the host page's cookie control, then start a fresh widget for a fresh single-use frontdoor URL. Managed browser policies may restrict this setting. See [Chrome cookie settings](https://support.google.com/chrome/answer/95647?hl=en).

For Slack demos, use Salesforce's normal hosted loader where it works: leave **LO2 JS From Static Resource** disabled. This org-wide setting affects new widgets across clients; enable it when the Teams srcdoc origin workaround is needed.
