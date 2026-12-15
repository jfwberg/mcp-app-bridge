# Salesforce MCP App Bridge

> [!WARNING]
> **Breaking change from version 0.18 onwards:** MCP URLs must include a collection, for example `/services/apexrest/mcpapp/mcp/demos`. Existing connections to `/services/apexrest/mcpapp/mcp` stop working after upgrading. Configure collection memberships, grant the required collection permissions, and update/reconnect each MCP client. Update any proxy or OAuth registration base URLs too. See the [upgrade checklist](docs/COLLECTIONS.md#upgrade-and-validation).

Salesforce MCP App Bridge is a managed-package MCP server that turns configured Lightning Web Components into authenticated MCP Apps and generated tools without adding component-specific code to the bridge.

The current bridge supports four protocol revisions through one Apex REST handler, with one endpoint per collection:

- MCP `2024-11-05`, `2025-06-18`, and `2025-11-25`: stateless-compatible `initialize` flows, with backward-compatible handling of existing session-bearing requests.
- Microsoft clients have been observed using `2024-11-05`.
- MCP `2026-07-28`: sessionless `server/discover` flow with per-request metadata and standard routing headers.

## What it provides

- Configuration-driven MCP tools and `ui://` resources backed by Lightning Out 2.0.
- Required URL-selected collections with shared app membership and optional collection, app, and action permissions. See [collections and migration](docs/COLLECTIONS.md).
- JSON Schema inputs mapped to allowlisted LWC public properties.
- Configured LWC-to-host messages and host-to-LWC action tools.
- Authenticated access for internal Salesforce users and Experience Cloud community users, with per-app community configuration. See [internal-user installation](docs/INSTALL-INTERNAL-USERS.md) and [community setup](docs/SETUP.md#authenticated-experience-cloud-components).
- Fresh, single-use Salesforce frontdoor URLs generated through certificate-signed JWT bearer authentication, with separate API and frontdoor ECA support.
- Multi-Framework application embedding through the packaged LWC wrapper, with configurable application URLs, schema defaults, and supported events.
- Opt-in, secret-safe diagnostics with rollback-resistant error capture.
- Public custom metadata types that extension packages can populate.
- Four bundled demo apps: **Record Creator**, **Record Viewer**, **User Info**, and **Multi-Framework App**. Their configuration records ship disabled for org-specific setup. See [demo setup](docs/DEMO.md).

The bridge remains client-neutral and follows MCP Apps conventions. A host must support MCP App HTML resources and permit the nested Salesforce frame required by Lightning Out 2.0. MCP Apps now works directly in Copilot in Teams through a published Copilot Studio agent. See [client compatibility](docs/COMPATIBILITY.md) for verified hosts and preview limitations.

**Loader and browser-session update (23 November 2026):** with **LO2 JS From Static Resource** enabled, the bridge embeds the modified LO2 2.2.5 loader in the authenticated MCP HTML response. It no longer fetches that loader through an unauthenticated Salesforce static-resource URL. Disabled (the default) uses Salesforce's hosted loader. Teams and Slack were confirmed working in clean Firefox sessions without a prior Salesforce login. Chrome Incognito initially failed; allowing third-party cookies for the host site immediately restored loading. MCP OAuth/refresh tokens and the framed Salesforce browser session are separate. See [diagnosis and setup](docs/TROUBLESHOOTING.md#lightning-out-library-could-not-be-loaded).

For Slack demos, prefer the normal Salesforce-hosted loader where it works (checkbox off). The loader setting is org-wide and affects new widgets across clients. Keep the Teams workaround until the hosted loader has been verified in clean sessions after a Salesforce update.

## Public routes

```text
MCP endpoint
https://{MY_DOMAIN}/services/apexrest/mcpapp/mcp/{COLLECTION_DEVELOPER_NAME}

Protected-resource metadata
https://{MY_DOMAIN}/services/apexrest/mcpapp/mcp/{COLLECTION_DEVELOPER_NAME}/.well-known/oauth-protected-resource

Salesforce authorization
https://{MY_DOMAIN}/services/oauth2/authorize

Salesforce token
https://{MY_DOMAIN}/services/oauth2/token
```

Apex REST cannot own a domain-root `/.well-known/*` route. The Salesforce My Domain does not currently expose the `/.well-known/oauth-authorization-server` endpoint. Clients that solely rely on this resource will require an authentication proxy solution until Salesforce adds the `/.well-known` endpoint.
Salesforce does expose the `/.well-known/openid-configuration` endpoint which some MCP clients can use for discovery, but this does not always happen in practice (Claude for example).

## Package Info

**Managed Package v68.0 - 0.18** [Install MCP App Bridge 0.18.0-1](https://login.salesforce.com/packaging/installPackage.apexp?p0=04tP3000002OkyDIAS)

To install directly in your org, replace `<MY_DOMAIN>` with your Salesforce org's hostname:

```text
https://<MY_DOMAIN>/packaging/installPackage.apexp?p0=04tP3000002OkyDIAS
```

To install with Salesforce CLI, replace `<ORG_ALIAS>` with your authenticated target org's alias or username:

```powershell
sf package install --package 04tP3000002OkyDIAS --target-org <ORG_ALIAS> --wait 30
```

## Start here

1. Install the package and assign **MCP App Bridge User** (or **Admin** for operators). Add **MCP App Bridge API User** when API Enabled is not already granted by the profile or another set.
2. Follow the [internal-user installation walkthrough](docs/INSTALL-INTERNAL-USERS.md) for two ECAs and step-by-step checklists, or [Installation and org setup](docs/SETUP.md) for the broader configuration reference.
3. Connect the client to the namespaced MCP endpoint above. For Microsoft, add the MCP server as a tool in Copilot Studio and publish the agent. No separate appPackage is needed for the verified Copilot in Teams route; see [compatibility and preview limitations](docs/COMPATIBILITY.md).
4. Enable [diagnostic logging](docs/LOGGING.md) temporarily when validating a new client.
5. Optionally enable the [User Info demo](docs/DEMO.md#demo-user-info), the [record creator/viewer demo](docs/DEMO.md#demo-1-record-creator-and-viewer) or install the [FSC Process Demo](docs/DEMO.md#demo-2-optional-fsc-process-demo) for KYC, loan applications, and a screen flow.

Packaged configuration is safe by default: the core record, demo tools, and logging switch are disabled; event mappings are enabled but only operate through an enabled parent tool, and no org-specific OAuth identifier, certificate name, Lightning Out app ID, token, or URL is included.

## Optional second demo: FSC processes

The [FSC Process Demo](https://github.com/jfwberg/fsc-process-demo) extension adds KYC onboarding, loan application workflows, and the `KYC_Onboarding_Flow` screen flow. The previously verified FSC baseline used MCP App Bridge `0.11.0-1`. For a new release, install the candidate bridge package first, then [FSC Process Demo `0.2.0-1`](https://login.salesforce.com/packaging/installPackage.apexp?p0=04tak000000vJCPAA2). Configure its Lightning Out app ID before launching `open_fsc_process_demo`. See [setup and sample prompts](docs/DEMO.md#demo-2-optional-fsc-process-demo).

## Configuration model

- **MCP App Bridge Core Configuration** controls OAuth/JWT settings, optional separate frontdoor ECA credentials, scopes, allowed origins, session timeout, and diagnostic logging. Protocol Version is retained as deprecated metadata and has no runtime effect.
- **MCP App Bridge Lightning Out 2.0** defines generated UI tools, components, resource URIs, static resources, input schemas, and optional community identity, authentication base, runtime site prefix, and per-tool ECA settings.
- **MCP App Bridge Event Mapping** defines LWC-to-host messages and host-to-LWC action tools.

The generic [Multi-Framework embedding wrapper](docs/EXTENDING.md#multi-framework-applications) accepts an `appUrl` input. Configure a different schema default in each tool record to expose multiple target applications through the same component.

## Documentation

- [Release 0.18: install links and breaking changes](docs/RELEASE-0.18.md)
- [Step-by-step internal-user installation: two ECAs and checklists](docs/INSTALL-INTERNAL-USERS.md)
- [Installation and org setup](docs/SETUP.md)
- [Diagnostic logging reference](docs/LOGGING.md)
- [Architecture and security boundaries](docs/ARCHITECTURE.md)
- [Client compatibility matrix](docs/COMPATIBILITY.md)
- [Add and package your own LWC](docs/EXTENDING.md)
- [Demos: User Info, record creator/viewer, and optional FSC processes](docs/DEMO.md)
- [Troubleshooting](docs/TROUBLESHOOTING.md)
- [Managed-package release checklist](docs/PACKAGING.md)

## Development

Deploy and test:

```powershell
sf project deploy start --source-dir force-app --test-level RunLocalTests --wait 60
```

Run static analysis and package guardrails:

```powershell
sf code-analyzer run --workspace force-app --view detail
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/Validate-PackageMetadata.ps1
node --test scripts/widget-resize.test.mjs scripts/widget-origin.test.mjs scripts/widget-display-mode.test.mjs scripts/widget-site-prefix.test.mjs scripts/lo2-loader.test.mjs scripts/user-info.test.mjs scripts/multi-framework-embedding.test.mjs
```

User grants all non-test bridge Apex classes, demo controllers, and configuration reads. Admin adds the logs app and read-only diagnostic access; API User grants API Enabled only. Business-object CRUD/FLS and metadata-editing permissions remain separate. See the [permission matrix](docs/SETUP.md#1-assign-access).

## Namespace behavior

Source metadata is namespace-neutral. Salesforce exposes installed components with namespace `mcpapp`, for example `mcpapp.McpRestEndpoint`, `mcpapp__MCP_Bridge_Log__c`, and `mcpapp-lwc-record-creator`. Do not add namespace prefixes to API names inside this package's source.

## Known host limitation

A rendered widget is an isolated UI instance. Model-invoked UI tools normally create a new widget; MCP Apps does not define a portable mechanism for addressing an arbitrary older widget. Hosts whose Content Security Policy blocks iframe-inside-iframe rendering cannot display Lightning Out even when authentication and frontdoor generation succeed. See the [client compatibility matrix](docs/COMPATIBILITY.md) for verified host behavior and [Troubleshooting](docs/TROUBLESHOOTING.md#salesforce-frame-is-blocked-by-the-mcp-client) for the distinct iframe failure modes.

### Historical note: Microsoft appPackage

Before the tested Copilot Studio route supported MCP Apps in Copilot in Teams, a separately packaged declarative agent with a RemoteMCPServer plugin was required. That route first rendered a Salesforce LWC on 6 October 2026. It is retained as an optional historical reference, not a setup requirement for the published-agent route verified on 23 November 2026. See the [legacy appPackage](appPackage/README.md) and [package maintenance workflow](docs/MICROSOFT-APP-PACKAGE-WORKFLOW.md).
