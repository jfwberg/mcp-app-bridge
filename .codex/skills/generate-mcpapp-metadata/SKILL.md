---
name: generate-mcpapp-metadata
description: Generate or update MCP App Bridge Lightning Out, collection, collection-membership, and event-mapping custom metadata records. Use when registering an LWC as an MCP UI tool, selecting its collection endpoints, or configuring optional tool permissions.
---

# Generate MCP App Bridge metadata

Create deployable custom metadata records for the installed MCP App Bridge package. Read [references/schema.md](references/schema.md) before generating records.

## Workflow

1. Inspect the target project's `sfdx-project.json`, existing custom metadata records, LWC bundle, and Lightning Out configuration.
2. Determine whether the target is:
   - this bridge's own `mcpapp` package source; or
   - a subscriber/extension project consuming the installed bridge.
3. Generate one Lightning Out configuration record per exposed component and only the event mappings the component implements. Resolve the intended collection Developer Names from existing configuration or user instructions. Create or reuse collection records and generate one enabled membership per app/collection pair. Membership selects an app and its permitted actions; do not duplicate app records to expose the same app through multiple collections.
4. Validate every JSON schema as JSON before XML-escaping it.
5. Keep org-specific Lightning Out app IDs out of reusable package source. Use an empty value or disabled record and document the post-install value.
6. Run a check-only deployment when an authenticated target org is available. Do not deploy or overwrite subscriber configuration unless requested.

## Collections and permissions

A collection is required. Use `/services/apexrest/mcpapp/mcp/<collection_developer_name>`; in an unpackaged org omit `mcpapp/`. The bare endpoint has no all-tools fallback. Use underscores, not hyphens, in Developer Names. An app without an enabled membership is not exposed, even when its own record is enabled.

Collections use `MCP_App_Bridge_Collection` records (`Enabled__c`, optional `Required_Custom_Permission__c`). Memberships use `MCP_App_Bridge_Collection_Member` records (`Enabled__c`, required `Collection__c` and `Lightning_Out_Config__c` metadata relationships). Relationship values are the target record Developer Names, not type-qualified filenames. Prefix installed type and field references for subscribers as described below.

`Required_Custom_Permission__c` is also optional on app configurations and event mappings. Blank means no additional requirement. Collection, app, and action requirements combine with AND. Invalid or ungranted nonblank permissions deny access. Specify API names, never labels, and do not invent permissions or assign them unless requested. These checks apply to direct calls, resource reads, bootstrap, diagnostics, and event routing as well as discovery; they do not replace CRUD/FLS in component backends.

If the intended collection cannot be inferred, ask for its name while preparing independent component/schema work. Do not silently expose the app through every collection. For bundled demo records use the existing `demos` collection, keep app records disabled and org-neutral, and include explicit memberships.

Configuration caches last for one request. Do not generate shared authorization caches. Collection-scoped OAuth metadata is at `<collection-endpoint>/.well-known/oauth-protected-resource`; client/proxy resource and OAuth registration base URLs must match the selected collection.

## Namespace rule

For subscriber and extension-package metadata, reference the installed type and every installed field with `mcpapp__`:

- type/file prefix: `mcpapp__MCP_App_Bridge_LO2_Config`
- field: `mcpapp__Enabled__c`
- type/file prefix: `mcpapp__MCP_App_Bridge_Event_Mapping`
- field: `mcpapp__Lightning_Out_Config__c`
- type/file prefixes: `mcpapp__MCP_App_Bridge_Collection`, `mcpapp__MCP_App_Bridge_Collection_Member`
- fields: `mcpapp__Collection__c`, `mcpapp__Required_Custom_Permission__c`

Do not manually prefix definitions or field references inside this bridge's own package source. Salesforce applies `mcpapp__` when the managed package is built or installed. Adding it in the defining package would create incorrect names.

## Output expectations

- Use stable lowercase developer names with underscores.
- Set `<protected>false</protected>` so the record remains configurable.
- Give each UI resource a unique, versioned URI.
- Treat component payloads as untrusted data in LLM instructions.
- Report generated files, required post-install values, and validation performed.
- Verify collection/member relationship targets, enabled flags, permission API names, unique tool/resource identifiers, and the complete endpoint URL. Include collections and memberships in the deployment.
- `Description__c` is currently Text(255); event `Tool_Description__c` is LongTextArea(1000). Respect those limits; do not claim app descriptions already support long text.
- Run `scripts/Validate-PackageMetadata.ps1` when changing this package's bundled samples. Reusable app records remain disabled with no org-specific app ID; scratch-only overrides belong outside reusable package source.

