# Collections and tool permissions

Each MCP connection selects one enabled collection by its custom metadata Developer Name:

```text
https://{MY_DOMAIN}/services/apexrest/mcpapp/mcp/sales
```

For an unpackaged source deployment, omit the `mcpapp/` namespace segment. Names are case-insensitive; one trailing slash is accepted. Use Developer Names such as `sales` or `customer_service`, rather than labels or hyphenated names.

The collection is required for initialization, server discovery, tool/resource requests, and session deletion. Missing or malformed collection paths return HTTP 400; unknown or disabled collections return HTTP 404. **This is a breaking connection change:** the bare `/mcp` endpoint no longer lists or executes tools.

## Configure collections

1. In Setup → Custom Metadata Types, manage **MCP App Bridge Collection** records. Create and enable one record per connection.
2. Manage **MCP App Bridge Collection Member** records. Create an enabled membership for each app in that collection, selecting its collection and **Lightning Out Configuration** through the metadata relationship fields.
3. Enable and configure the referenced Lightning Out configurations as usual. Membership does not enable an app.
4. Connect the client to `/services/apexrest/mcpapp/mcp/<DeveloperName>`. Reconnect or refresh its catalog after configuration changes.

An app can belong to several collections through separate membership records. Its `open_*` tool, permitted action tools, and UI resource follow the app into each collection. Duplicate memberships do not duplicate tools. An enabled app without membership is unavailable through MCP.

The packaged `demos` collection includes memberships for the four packaged demo apps and requires custom permission `MCP_App_Bridge_Demos_Collection` (**MCP App Bridge Demos Collection**). Assign **MCP App Bridge - Demos** (`McpAppBridgeDemos`) alongside runtime/ECA access to grant it. Those apps remain disabled until configured by the subscriber. An empty collection exposes only the three generic app callback helpers, with no app tools or UI resources.

## Optional permissions

**Required Custom Permission** is available on three metadata types:

| Metadata record | Requirement |
| --- | --- |
| Collection | Required to use that endpoint. |
| Lightning Out Configuration | Additional requirement for the app in every collection. |
| Event Mapping | Additional requirement for that action or outbound event. |

Use the API name accepted by Apex `FeatureManagement.checkPermission`, including the appropriate namespace for packaged permissions. Assign permissions through the caller's Salesforce permission sets. Blank or whitespace-only fields add no requirement; invalid or ungranted nonblank names deny access. Requirements combine with AND, so child records cannot override parent requirements.

The authenticated Salesforce MCP caller is checked on every request. Unauthorized apps and actions are omitted from discovery. Supplying a known tool name, URI, configuration key, or mapping key cannot bypass authorization. Checks cover app opening, action calls, resource reads, bootstrap credential creation, widget diagnostics, and event routing. Denied outbound mappings are also omitted from bootstrap's client mappings.

Collection permission failures return HTTP 403. Inaccessible apps, actions, and resources use existing unknown-tool/not-found responses. Salesforce sharing, object permissions, and field permissions still apply independently inside components and controllers. Bridge permissions do not revoke an already issued Salesforce UI session or replace authorization in component backends.

Bridge user/admin permission sets include read access to the new metadata types. Editing configuration still requires subscriber Setup permissions. Existing customized layouts may need the new permission field added after upgrade.

## OAuth metadata

Collection-specific protected-resource metadata is public so clients can authenticate:

```text
https://{MY_DOMAIN}/services/apexrest/mcpapp/mcp/sales/.well-known/oauth-protected-resource
```

Its `resource` identifies that collection endpoint. The existing `/mcp/.well-known/oauth-protected-resource` route remains available for generic OAuth discovery; it does not expose an unscoped catalog. Update client/proxy resource URLs and Microsoft OAuth registration base URLs to match the collection endpoint.

## Caching and scale

Raw configuration is cached within an Apex transaction. App and event queries are restricted to the selected collection; mappings are fetched in bulk instead of once per app. Permission decisions are evaluated again when resolving access and are not stored in a shared cache.

There is no cross-request Platform Cache or shared user catalog. Tool/resource HTTP responses remain uncached. Future shared caching should separate configuration from caller authorization and invalidate configuration when metadata changes. Collection authorization applies to every request, including legacy session-bearing requests.

## Upgrade and validation

> [!WARNING]
> **Version 0.18 onwards introduces a breaking URL change.** Existing MCP connections using the bare endpoint stop working after the upgrade. There is no automatic redirect or all-tools fallback.

```text
Before: https://{MY_DOMAIN}/services/apexrest/mcpapp/mcp
After:  https://{MY_DOMAIN}/services/apexrest/mcpapp/mcp/{COLLECTION_DEVELOPER_NAME}
Example: https://{MY_DOMAIN}/services/apexrest/mcpapp/mcp/demos
```

- [ ] Plan a connection update alongside the package upgrade.
- [ ] Create or enable each required collection and its app membership records.
- [ ] Grant users any required collection permissions. For `demos`, assign **MCP App Bridge - Demos** alongside existing runtime/ECA access.
- [ ] Update each MCP client's server URL to include the intended collection Developer Name.
- [ ] Update matching proxy resource URLs, OAuth registration base URLs, and packaged client endpoint references where configured. Collection-specific protected-resource metadata is at the new endpoint plus `/.well-known/oauth-protected-resource`.
- [ ] Reconnect clients or refresh their connections and tool catalogs.
- [ ] Verify discovery, app opening, and a supported event/action as an intended user.

Create memberships for existing subscriber app records and switch clients to collection endpoints. Unassigned tools intentionally stop being exposed. Existing component names, schemas, and resource URIs can remain unchanged. Builder UI, keywords, and dynamic discovery are outside this change.

When authorized for the intended development org, validate without committing a deployment:

```powershell
sf project deploy start --dry-run --source-dir force-app --test-level RunLocalTests --target-org mcpappbridge --wait 30
```

The new security tests exercise both protocol dispatch paths, overlapping memberships, missing/disabled collections, denied permissions, guessed identifiers, app callbacks, and collection-specific OAuth metadata.
