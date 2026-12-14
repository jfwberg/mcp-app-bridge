# Install MCP App Bridge for authenticated internal users

## Installation checklist

Work through the numbered sections below. Tick a section only when its completion check passes.

- [ ] [1. Gather the org, user, and MCP client details](#1-gather-your-details).
- [ ] [2. Install a bridge build with collection support](#2-install-the-bridge).
- [ ] [3. Create two ECA access permission sets](#3-create-the-two-eca-access-permission-sets).
- [ ] [4. Create the frontdoor signing certificate](#4-create-the-frontdoor-certificate).
- [ ] [5. Create and authorize the API ECA](#5-create-the-api-eca).
- [ ] [6. Create and authorize the frontdoor ECA](#6-create-the-frontdoor-eca).
- [ ] [7. Assign the test user's access](#7-assign-the-test-users-access).
- [ ] [8. Create the Lightning Out 2.0 app and host trust](#8-create-the-lightning-out-20-app-and-host-trust).
- [ ] [9. Allow the bridge's server-side callouts](#9-allow-server-side-callouts).
- [ ] [10. Configure the bridge's Default record](#10-configure-the-default-core-record).
- [ ] [11. Enable a demo and its collection membership](#11-enable-the-first-demo-and-collection).
- [ ] [12. Connect the MCP client](#12-connect-the-mcp-client).
- [ ] [13. Verify the complete user journey and hand over](#13-verify-and-hand-over).

## What you are installing

This walkthrough uses an internal Salesforce user signing in to an MCP client. Both OAuth connections represent that same person. Leave all community fields blank throughout.

| Connection | External Client App (ECA) | Dedicated permission set | OAuth scopes | Where its credentials go |
| --- | --- | --- | --- | --- |
| MCP client → Salesforce Apex REST | **MCP App Bridge API**, API name `MCP_App_Bridge_Api` | **MCP App Bridge API ECA Access**, API name `MCP_App_Bridge_Api` | `api refresh_token` | Client ID/consumer key and, for a confidential client, secret in the MCP client's OAuth configuration |
| Bridge Apex → Salesforce → embedded Salesforce UI | **MCP App Bridge Frontdoor**, API name `MCP_App_Bridge_Frontdoor` | **MCP App Bridge Frontdoor ECA Access**, API name `MCP_App_Bridge_Frontdoor` | `web refresh_token` | Consumer key and signing certificate name in the core **Frontdoor ECA** fields |

The API ECA uses the OAuth authorization-code/web-server flow with PKCE. The frontdoor ECA uses a certificate-signed JWT bearer assertion created by the bridge. These ECA access permission sets are separate from the packaged bridge runtime permission sets.

For Lightning Out's JWT bearer flow, Salesforce requires a web-scoped token and the `refresh_token` scope. Selecting that scope does not mean the JWT exchange returns or stores a refresh token. [Salesforce Lightning Out authentication guidance](https://help.salesforce.com/s/articleView?id=platform.lightning_out_auth.htm&language=en_US&type=5)

### 1. Gather your details

Open the target org as an administrator and collect these values before creating either ECA.

| Item | Your value |
| --- | --- |
| Org type: production, sandbox, or scratch | ____________________ |
| Salesforce My Domain origin, including `https://` | ____________________ |
| Internal test user's exact Salesforce username | ____________________ |
| MCP client/product | ____________________ |
| Exact OAuth callback URL supplied by that client | ____________________ |
| External host/widget origins, including `https://` | ____________________ |
| Collection Developer Name for the first connection | `demos` |

In URL templates below, `{MY_DOMAIN}` means the hostname only, such as `example.my.salesforce.com`. The origin recorded above includes `https://`; do not add that scheme twice when filling a template.

- [ ] In **Setup → My Domain**, copy the org's current login origin. Include sandbox/scratch domain segments exactly as shown.
- [ ] Confirm the test user can sign in to Salesforce normally and has a license that supports both the API and Lightning UI.
- [ ] Confirm **API Only User** is not enabled through the user's profile or any permission set.
- [ ] Obtain the callback URL and OAuth requirements from the MCP client. Confirm whether it is a confidential client that can store a client secret, or a public PKCE client.
- [ ] Identify the actual domains hosting its widget and ancestor frames. A callback URL and a widget origin serve different purposes.
- [ ] Confirm the client supports MCP Apps and nested Salesforce frames; check [client compatibility](COMPATIBILITY.md).

**Completion check:** you have a real callback URL, a named test user, and the exact target org domain.

### 2. Install the bridge

Current release: **0.18.0.1**, package `04tP3000002OkyDIAS`. Use the [release installation links](RELEASE-0.18.md#released-package), or install through the CLI:

```powershell
sf package install --package 04tP3000002OkyDIAS --target-org <ORG_ALIAS> --wait 30
```

- [ ] Install the intended managed-package build using its release installation link, or deploy the current source to the development org.
- [ ] In **Setup → Installed Packages**, confirm installation completed if using a managed package.
- [ ] In **Setup → Custom Metadata Types**, verify these five types exist: Core Configuration, Lightning Out Configuration, Event Mapping, Collection, and Collection Member. Their API names begin `MCP_App_Bridge_`; installed managed types carry `mcpapp__`.
- [ ] Verify the `Default` core record and the `demos` collection exist.
- [ ] Verify the packaged permission sets **MCP App Bridge User**, **MCP App Bridge Admin**, and **MCP App Bridge API User** exist.

For a source deployment from this repository into an authenticated development org, run:

```powershell
sf project deploy start --source-dir force-app --target-org <ORG_ALIAS> --test-level RunLocalTests --wait 30
```

Wait for success and resolve any deployment/test errors before continuing. For a managed installation, use your selected release's install link rather than the source command.

Use a build containing collection support. If Collection or Collection Member is missing, upgrade/deploy that build before continuing; an older installation link alone does not supply these changes.

**Completion check:** all five metadata types are present. Packaged demo app records being disabled at this stage is expected.

### 3. Create the two ECA access permission sets

Go to **Setup → Permission Sets → New** twice. Use the names in the connection table above. Choose a compatible license, or leave the license unset where appropriate for your users.

- [ ] Create `MCP_App_Bridge_Api` for access to the API ECA.
- [ ] Create `MCP_App_Bridge_Frontdoor` for access to the frontdoor ECA.
- [ ] Keep them as separate assignments. Do not use one shared permission set as the only access gate for both ECAs.

You will associate each permission set with its ECA in steps 5 and 6. Creating a permission set alone does not preauthorize an app.

**Completion check:** both permission sets exist, with distinct API names.

### 4. Create the frontdoor certificate

Go to **Setup → Certificate and Key Management**.

- [ ] Create a signing certificate, for example a self-signed certificate named `MCP_App_Bridge_Frontdoor`.
- [ ] Record its **Unique Name/developer name** exactly: ____________________.
- [ ] Download the public certificate for upload to the frontdoor ECA.
- [ ] Record the expiration date and the person responsible for replacing it.

The private key remains in Salesforce; Apex signs through the stored certificate name. This API ECA design uses authorization code + PKCE, so it does not need its own JWT certificate.

**Completion check:** the certificate exists in Salesforce and you have its matching public certificate file.

### 5. Create the API ECA

Go to **Setup → External Client App Manager → New External Client App**. Enter the API ECA name from the connection table, a contact email, and enable OAuth. Salesforce labels can vary slightly by release.

| API ECA setting | Value |
| --- | --- |
| Callback URL | Exact callback supplied by your MCP client |
| Selected OAuth scopes | **Manage user data via APIs (`api`)** and **Perform requests at any time (`refresh_token`, sometimes displayed with `offline_access`)** |
| OAuth flow used by the client | Authorization code/web server flow |
| PKCE requirement | Enabled; the client must send PKCE |
| Client credentials flow | Disabled for this setup |
| JWT bearer flow/certificate | Not needed for this ECA |

- [ ] Save the app with only the two scopes above; do not add `web` or `full` for the API connection.
- [ ] For a confidential client, retain **Require Secret for Web Server Flow** and **Require Secret for Refresh Token Flow**, and configure its secret in the client.
- [ ] For a public PKCE client, match the client's documented secret requirements when configuring those two options. Do not give a client a secret it cannot protect. [Salesforce OAuth settings](https://help.salesforce.com/s/articleView?id=sf.configure_external_client_app_oauth_settings.htm&language=en_US&type=5)
- [ ] Under the app's **Edit Policies → OAuth Policies**, select **Admin approved users are pre-authorized**.
- [ ] Associate **MCP App Bridge API ECA Access** (`MCP_App_Bridge_Api`) through the app's permission-set management/policies. Verify the association after saving.
- [ ] Set refresh-token/session/IP policies to your organization's requirements and confirm the MCP client can satisfy them, including rotation if enabled.
- [ ] Record the **consumer key/client ID** for the MCP client: ____________________.
- [ ] Store the consumer secret, if required, in the client's credential store.

Preauthorization requires both the policy and an associated permission set assigned to the user. Salesforce's **Use Any API Client** permission can bypass this ECA access restriction; account for that when selecting a test user. [Salesforce preauthorization guidance](https://help.salesforce.com/s/articleView?id=sf.preauth_user_app_access_through_eca.htm&language=en_US&type=5)

**Completion check:** the API ECA has `api refresh_token`, the correct callback, and its dedicated access permission set associated.

### 6. Create the frontdoor ECA

Create the second ECA in **External Client App Manager**, using `MCP_App_Bridge_Frontdoor`. Enable its OAuth plugin/settings.

| Frontdoor ECA setting | Value |
| --- | --- |
| Selected OAuth scopes | **Manage user data via Web browsers (`web`)** and **Perform requests at any time (`refresh_token`)** |
| Flow | JWT bearer flow |
| Signing verification certificate | Public certificate downloaded in step 4 |
| Permitted users | **Admin approved users are pre-authorized** |
| Associated permission set | `MCP_App_Bridge_Frontdoor` |

- [ ] Enable/configure JWT bearer flow and upload the certificate. If your Salesforce UI does not expose that setting, use its documented ECA JWT metadata configuration; the OAuth global settings must contain the public certificate. [Salesforce ECA JWT setup](https://help.salesforce.com/s/articleView?id=xcloud.meta_configure_oauth_jwt_flow_external_client_apps.htm&language=en_US&type=5)
- [ ] Select `web refresh_token`; do not add `api` or `full` for this frontdoor configuration.
- [ ] If Salesforce requires a callback while creating this app, use an administrator-controlled HTTPS callback, for example your org's `/services/oauth2/callback`. The bridge's JWT flow does not redirect to it.
- [ ] Save the app, set the preauthorization policy, and associate **MCP App Bridge Frontdoor ECA Access** (`MCP_App_Bridge_Frontdoor`).
- [ ] Record this app's **consumer key/client ID**: ____________________.
- [ ] Confirm the uploaded public certificate matches the Salesforce certificate from step 4.

**JWT bearer flow** and **Issue JWT-based access tokens for named users** are different settings. A JWT-formatted access token is not required for the bridge's signed-assertion flow. The bridge does not use the frontdoor app's client secret.

**Completion check:** you have the frontdoor consumer key, certificate developer name, and a completed ECA-to-permission-set association.

### 7. Assign the test user's access

Go to **Setup → Users → your internal test user → Permission Set Assignments**.

- [ ] Assign **MCP App Bridge User** (`McpAppBridge`), or **MCP App Bridge Admin** (`McpAppBridgeAdmin`) if this person must inspect logs.
- [ ] Assign the API ECA access set: `MCP_App_Bridge_Api`.
- [ ] Assign the frontdoor ECA access set: `MCP_App_Bridge_Frontdoor`.
- [ ] Assign **MCP App Bridge - Demos** (`McpAppBridgeDemos`) to access the packaged `demos` collection. It grants **MCP App Bridge Demos Collection**; it does not replace runtime or ECA access.
- [ ] Verify **API Enabled** is effective. Assign **MCP App Bridge API User** (`McpAppBridgeApiUser`) if needed, and verify the grant after managed installation. See the [API Enabled companion fallback](SETUP.md#1-assign-access) if the installed set does not supply it.
- [ ] Assign any custom permissions required by the chosen collection, app, or event mappings.
- [ ] For record demos, separately grant the required Account/Contact object and field permissions and access to the intended records.
- [ ] Recheck that **API Only User** is absent from all effective grants.

**Completion check:** the same user has runtime access and both ECA access sets. Assigning the ECAs only to the installing administrator is insufficient.

### 8. Create the Lightning Out 2.0 app and host trust

Go to **Setup → Lightning Out 2.0 App Manager** and create an app such as **MCP App Bridge Demos**. Use the internal/org runtime (**Core** if the runtime selector is shown).

- [ ] Add `mcpapp-lwc-user-info` for the first test. Add `mcpapp-lwc-record-creator` and `mcpapp-lwc-record-viewer` if you intend to test those demos.
- [ ] In **Host Page Domain Names**, add the actual external widget host domains collected in step 1.
- [ ] Set the app status to **Enabled** and save.
- [ ] Copy its **18-character app ID**: ____________________.

These are the managed-package custom-element names. For unnamespaced source deployments, use the corresponding `c-lwc-...` names shown by that org's app manager. [Salesforce app creation instructions](https://help.salesforce.com/s/articleView?id=platform.lightning_out_build.htm&language=en_US&type=5)

Then configure iframe and browser-session trust:

- [ ] Under **Setup → Session Settings → Trusted Domains for Inline Frames**, add the host and all actual ancestor domains with iframe type **Lightning Out**.
- [ ] Under **Setup → My Domain → Routing and Policies**, ensure **Require first-party use of Salesforce cookies** is deselected for this embedding setup.
- [ ] Ensure the test browser permits the required Salesforce cookies in the chosen host. Recheck Incognito/private-browser restrictions.
- [ ] Where the MCP host exposes its own CSP settings, allow the Salesforce org, Lightning, content/file, and other exact frame domains used by the app. The bridge supplies its configured resource CSP, but the host must also permit the nested frames.

Salesforce documents the iframe and cookie prerequisites in [Prepare to Build a Lightning Out 2.0 App](https://help.salesforce.com/s/articleView?id=platform.lightning_out_prepare.htm&language=en_US&type=5). This bridge obtains frontdoor URLs server-side; the separate browser-side UI Bridge CORS setup is not required for that exchange.

**Completion check:** the app is enabled, contains the selected components, and has an app ID and host trust configured.

### 9. Allow server-side callouts

Go to **Setup → Remote Site Settings → New Remote Site**.

- [ ] Create an active setting, for example `MCP_App_Bridge_Org`, for the exact Salesforce My Domain origin from step 1. Do not append `/services/oauth2/token`.
- [ ] If the JWT token response uses a different Salesforce `instance_url`, authorize that exact origin too; the bridge calls its `/services/oauth2/singleaccess` endpoint.

For this internal-user flow, Apex posts the JWT assertion to My Domain's `/services/oauth2/token`, then uses the returned credential to obtain a single-use frontdoor URL. No bridge-specific Named Credential or External Credential is required by this runtime path.

The code chooses JWT audience `https://login.salesforce.com` for production and `https://test.salesforce.com` for sandbox/scratch orgs. These audience values are not the configured My Domain callout URL and do not need separate remote-site entries merely because they appear in the assertion.

**Completion check:** the actual outbound Salesforce endpoint origins are authorized.

### 10. Configure the Default core record

Go to **Setup → Custom Metadata Types → MCP App Bridge Core Configuration → Manage Records → Default → Edit**.

| Field | Set to |
| --- | --- |
| Enabled | Checked |
| ECA Consumer Key | **Blank** for this two-ECA recipe; the API consumer key belongs in the MCP client |
| ECA Certificate Name | **Blank**; this is the legacy/fallback JWT pair |
| Frontdoor ECA Consumer Key | Consumer key from **MCP App Bridge Frontdoor**, step 6 |
| Frontdoor ECA Certificate Name | Salesforce certificate **developer name**, step 4 |
| Advertised OAuth Scopes | `api refresh_token` |
| MCP Session Timeout Minutes | `30` as an initial value |
| Allowed Origins | Exact external MCP/widget origins required for requests that send an Origin header; comma-separated, with scheme and no path |
| Logging Enabled | Checked temporarily for installation verification |
| LO2 JS From Static Resource | Initially unchecked for the Salesforce-hosted loader; use the [documented Teams/srcdoc workaround](LO2-LOCAL-MODIFIED.md) when that host requires it |

- [ ] Fill both Frontdoor fields as a pair and save. A partial pair fails bootstrap.
- [ ] Confirm **Advertised OAuth Scopes** describes the API connection, not the frontdoor ECA's scopes. This is discovery information only; ECA scope settings must be configured separately.
- [ ] Confirm no consumer secret, access token, refresh token, or downloaded certificate text was pasted into these fields.

The bridge selects the Frontdoor pair for UI-session JWT exchange. Per-app ECA overrides take precedence, so keep those blank in step 11 to use this shared setup.

**Completion check:** only the Frontdoor fields contain the JWT consumer key/certificate pair; the MCP client will use the separate API ECA.

### 11. Enable the first demo and collection

Start with User Info so the first test does not depend on Account/Contact CRUD configuration.

- [ ] Under **Custom Metadata Types → MCP App Bridge Lightning Out 2.0 → Manage Records**, edit `demo_user_info`.
- [ ] Set **Lightning Out App ID** to the ID from step 8.
- [ ] Verify **Component Name** is `mcpapp-lwc-user-info` for the managed installation.
- [ ] Preserve the packaged **Host Static Resource Name**, versioned **MCP Resource URI**, and **Input Schema JSON**. User Info takes no arguments.
- [ ] Leave **Community ID**, **Community Site Prefix**, and **Community Auth Base URL Override** blank.
- [ ] Leave the app's **ECA Consumer Key** and **ECA Certificate Name** blank so it uses the core Frontdoor pair.
- [ ] Leave **Required Custom Permission** blank for an unrestricted first test, or enter an existing permission assigned to the user.
- [ ] Check **Enabled** and save.
- [ ] Under **Collection → Manage Records**, confirm `demos` is enabled and requires `MCP_App_Bridge_Demos_Collection`. Confirm the test user has **MCP App Bridge - Demos** assigned.
- [ ] Under **Collection Member → Manage Records**, confirm the enabled `demo_user_info` membership points to collection `demos` and app `demo_user_info`.
- [ ] Under **Event Mapping → Manage Records**, confirm `demo_user_info_shared` is enabled and references the same app configuration. Keep its optional permission blank or grant it to the test user.

Repeat for creator/viewer when ready, using the same app ID if their components were added in step 8. Enable `demo_multi_framework_app` only after adding its wrapper to the Lightning Out app and setting a real HTTPS application URL as its schema's `appUrl.default`.

Collection membership is mandatory. One app can have several membership records; its optional permission still applies in every collection. See [collections and permissions](COLLECTIONS.md).

**Completion check:** `demo_user_info` and its membership are enabled, with no community values or app-level ECA override.

### 12. Connect the MCP client

Use your own My Domain in these URLs:

| Client setting | Value |
| --- | --- |
| MCP server URL | `https://{MY_DOMAIN}/services/apexrest/mcpapp/mcp/demos` |
| Authorization URL | `https://{MY_DOMAIN}/services/oauth2/authorize` |
| Token URL | `https://{MY_DOMAIN}/services/oauth2/token` |
| Refresh URL, if separately requested | Same token URL |
| Client ID | **API ECA** consumer key from step 5 |
| Client secret, if required | **API ECA** secret |
| Scopes | `api refresh_token` |
| PKCE | Enabled |
| Protected-resource metadata | `https://{MY_DOMAIN}/services/apexrest/mcpapp/mcp/demos/.well-known/oauth-protected-resource` |

- [ ] Enter the collection URL, including `demos`. The bare `/mcp` URL is not an all-tools endpoint.
- [ ] Confirm the client's callback exactly matches the API ECA's callback.
- [ ] Sign in as the internal test user from step 1.
- [ ] Confirm tool discovery contains `open_demo_user_info`. The three app-only bridge helpers may also be listed.

For an unnamespaced source deployment, omit the `mcpapp/` URL segment. If the client requires OAuth discovery endpoints Salesforce does not expose, follow the client's supported proxy/manual configuration; keep the API ECA credentials and authorization/token/refresh endpoints consistent. See [OAuth discovery limitations](../README.md#public-routes).

**Completion check:** OAuth completes and the intended collection's enabled tool appears.

### 13. Verify and hand over

- [ ] Ask the client to call `open_demo_user_info` without arguments.
- [ ] Confirm the embedded Salesforce UI loads, not only a successful text response.
- [ ] Check the displayed user is the internal user who signed in through the MCP client.
- [ ] Use the demo's Send action and confirm its user details return to the conversation.
- [ ] Open another fresh widget to confirm another single-use frontdoor session can be created.
- [ ] If you configured custom permissions, repeat with an appropriate user who lacks one; verify the restricted tool is hidden and a direct call is rejected. Account for **Use Any API Client** when testing ECA access separately.
- [ ] Test reconnect/token renewal according to the MCP client's controls, including any configured refresh-token rotation.
- [ ] If your client uses persisted legacy sessions, have a system administrator schedule `mcpapp.McpSessionCleanupSchedulable.scheduleHourly()` once through Execute Anonymous and verify it under **Scheduled Jobs**. The scheduling user must have session-object read/delete permissions; the packaged runtime/Admin sets do not grant those. Omit the class namespace for unnamespaced source deployments.
- [ ] Review **MCP Bridge Logs** with a bridge Admin user, then turn temporary logging off when verification is complete.
- [ ] Record the collection URL, ECA owners, assigned permission sets, certificate expiry/renewal owner, and operational support contact. Keep secrets in the approved credential store.

**Installation complete:** the intended internal user can authenticate, discover the collection, open its Salesforce UI, and send a supported event back to chat.

## If a completion check fails

| Symptom | Check first |
| --- | --- |
| OAuth callback mismatch | Exact API ECA callback and client/proxy registration |
| User is not preauthorized | Correct ECA policy, its associated permission set, and assignment to this user |
| Collection required / collection not found | Full collection URL, Developer Name, enabled collection |
| Collection access denied | Collection custom permission assigned to the signed-in user |
| Tool is absent | Enabled app, enabled membership, correct collection, app/action custom permissions; then refresh the client catalog |
| `JWT_CONFIGURATION_ERROR` or JWT signing failure | Both core Frontdoor fields, exact certificate developer name, and no partial app override |
| `JWT_TOKEN_UNREACHABLE` | Active Remote Site Setting for the actual token endpoint origin |
| `JWT_TOKEN_REJECTED` | Frontdoor consumer key, uploaded certificate, JWT bearer setup, and frontdoor preauthorization for this user |
| Bootstrap fails after JWT exchange | Frontdoor scopes `web refresh_token`, actual singleaccess origin, user UI license, and API Only User restriction |
| Tool responds but widget is blank | Enabled Lightning Out app, exact app ID/component, iframe ancestor trust, host CSP, cookies, and loader setting |
| User Info opens but Send fails | Enabled outbound mapping, its parent configuration, and its custom permission |

Use [Troubleshooting](TROUBLESHOOTING.md) and [Logging](LOGGING.md) for diagnosis. Tool discovery alone does not verify the separate frontdoor ECA or browser session.
