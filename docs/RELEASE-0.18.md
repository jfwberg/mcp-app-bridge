# MCP App Bridge 0.18

## Released package

- Salesforce version: **0.18.0.1** (project alias `MCP App Bridge@0.18.0-1`).
- Package version ID: `04tP3000002OkyDIAS`.
- [Install in production or Developer Edition](https://login.salesforce.com/packaging/installPackage.apexp?p0=04tP3000002OkyDIAS).
- [Install in a sandbox](https://test.salesforce.com/packaging/installPackage.apexp?p0=04tP3000002OkyDIAS).
- Salesforce reports the version as released, with validation performed and **92% Apex coverage**.

```powershell
sf package install --package 04tP3000002OkyDIAS --target-org <ORG_ALIAS> --wait 30
```

## Breaking change: collection URLs

MCP connections must now select a collection:

```text
Old: https://{MY_DOMAIN}/services/apexrest/mcpapp/mcp
New: https://{MY_DOMAIN}/services/apexrest/mcpapp/mcp/demos
```

The bare endpoint no longer lists or executes tools. Configure collection memberships, grant required permissions, update client/proxy/OAuth registration URLs, and reconnect clients. Follow the [upgrade checklist](COLLECTIONS.md#upgrade-and-validation).

## Included changes

- Collection and membership metadata support multiple curated MCP connections without duplicating app definitions.
- Optional custom permissions protect collections, apps, and event mappings across discovery, execution, resources, bootstrap, and callbacks.
- **MCP App Bridge - Demos** grants the custom permission required by the bundled `demos` collection.
- Configuration is loaded in bulk and cached within each request; authorization decisions are not shared across callers.
- Community authentication bases derive from Community ID for standard `/login` and `/s/login` routes. **Community Auth Base URL Override** remains available for administrator-verified exceptions.
- **Advertised OAuth Scopes** clarifies that the core field supplies discovery information rather than enforcing ECA scopes.
- The [internal-user installation guide](INSTALL-INTERNAL-USERS.md) covers separate API and frontdoor ECAs, their permission sets, scopes, certificates, and verification.
- Internal-user test setup is split into `scripts/01_Metadata_Setup_01.apex` and `scripts/01_Metadata_Setup_02.apex`. These sandbox/scratch helpers require the SOAP utility package identified in their headers. Community setup remains a separate procedure.

Reusable package configurations remain disabled and contain no org-specific credentials or Lightning Out app IDs. Configure these after installation.
