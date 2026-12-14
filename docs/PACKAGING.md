# Managed-package release checklist

## Current release: 0.18.0.1

Released package `04tP3000002OkyDIAS` is recorded as `MCP App Bridge@0.18.0-1` in `sfdx-project.json`. Salesforce's package report confirms release status, validation performed, and 92% Apex coverage. See [release notes and install links](RELEASE-0.18.md). Collection URLs are a breaking change; include the [migration checklist](COLLECTIONS.md#upgrade-and-validation) with upgrade communications.

## Teams local modified loader

The package includes `McpLo2Modified` and the subscriber-controlled **LO2 JS From Static Resource** core metadata checkbox. Keep its packaged Default value false so Salesforce's hosted latest loader remains the default. Subscribers can enable the local modified LO2 2.2.5 loader for Teams srcdoc origin failures, then start a fresh widget load. Preserve upstream license notices and rebuild both loader copies together when updating the pinned version. Teams and Slack rendering was confirmed in clean Firefox sessions on 23 November 2026. Repeat those checks against the new candidate package; historical results do not validate a new installation. See [Teams diagnosis](TROUBLESHOOTING.md#teams-lightning-out-fails-with-invalid-target-origin-null) and [loader maintenance](LO2-LOCAL-MODIFIED.md).

## Before creating a version

- Confirm namespace `mcpapp` and API version 68.0 are intentional.
- Confirm the Record Creator, Record Viewer, and User Info examples ship, together with the generic Multi-Framework embedding wrapper and disabled placeholder configuration. Check `.forceignore` metadata exclusions against intended package contents.
- Keep all org URLs, OAuth clients, secrets, tokens, and Lightning Out app IDs out of package source.
- Keep the packaged core and demo configuration records disabled.
- Confirm logging is disabled and the package includes the log object, tab, platform event, trigger, layout, fields, and permission-set access.
- Confirm `2024-11-05`, `2025-06-18`, `2025-11-25`, and `2026-07-28` endpoint tests pass.
- Keep configuration custom metadata public and configurable fields subscriber-controlled.
- Keep `MCP_Session__c` private.
- Verify the User/Admin/API User sets with `scripts/Validate-PackageMetadata.ps1`: complete non-test runtime Apex grants in both User and Admin, read-only Admin diagnostics, API Enabled only.
- Verify API Enabled in an installed subscriber org as well as source: the tested 0.16.0.1 managed installation omitted this grant. The `subscriber-setup` Metadata API bundle provides a subscriber-owned companion permission set for affected installations; it is deliberately outside the managed package directory. See [setup](SETUP.md#1-assign-access).
- Run all local Apex tests and the code analyzer.
- Run `scripts/Validate-PackageMetadata.ps1`; it fails if packaged defaults are enabled or org-specific JWT identifiers are present.
- Install the beta into a fresh org and execute `docs/DEMO.md` from end to end.

## Create a 2GP package

Create the package only once in the Dev Hub, then add the returned `0Ho...` ID to `packageAliases` and the package directory configuration in `sfdx-project.json`.

```powershell
sf package create --name "MCP App Bridge" --package-type Managed --path force-app --target-dev-hub <DEV_HUB_ALIAS>
```

Choose the next version name/number in `sfdx-project.json` before building; do not reuse the initial `0.1.0.NEXT` example. Preserve the intended ancestor for upgrades. Then create a beta version:

```powershell
sf package version create --package "MCP App Bridge" --installation-key-bypass --code-coverage --wait 60 --target-dev-hub <DEV_HUB_ALIAS>
```

Do not promote a candidate version until installation, upgrade, OAuth, Lightning Out, CSP, creator, viewer, and both outbound event paths have been tested in a clean subscriber org.

Before publishing the repository, confirm `.testdata/`, `.sf/`, `.sfdx/`, `.env*`, logs, coverage, and temporary validation output are ignored. Search the complete source tree for consumer keys, client secrets, access tokens, scratch-org domains, usernames, frontdoor URLs, and certificate names. OAuth consumer keys are identifiers rather than bearer secrets, but package source must still remain org-neutral.

## Candidate test matrix

| Area | Required evidence before promotion |
| --- | --- |
| Installation and upgrade | Install into a clean subscriber org and upgrade an existing installation. Check new fields, layouts, app, permissions and unchanged subscriber configuration. |
| Permission migration | Existing `McpAppBridge` assignments retain the User label/API name. Operators receive Admin; users needing API Enabled receive API User. Confirm ordinary users cannot read logs directly, while Admin can review cross-user logs. Other grants remain additive. |
| Authentication | Exercise existing one-ECA configuration, optional separate frontdoor ECA, complete per-tool override, and partial-pair errors. Verify `api refresh_token` API connection and documented `web refresh_token` JWT frontdoor scope configuration in a real org. |
| Community | Published LWR site, CLWR app linked to it, new app ID, Network ID, auth base, active Remote Site Setting and site-prefix. Test external member, non-member, and internal user; republish after LWC changes. Anonymous MCP bootstrap remains unsupported. |
| User Info | Current user/profile details, plain email, action-area session pill/send icon, no reload/footer. Send requests a chat table using `demo_user_info_shared`. Test fresh widgets and latest v3 resource URI. |
| Creator/viewer | Business CRUD/FLS allowed and denied cases, schema inputs, both outbound mappings and inbound actions. Bridge permissions do not grant business-data access. |
| Browser/host | Fresh browser session and fresh frontdoor each run; stock and optional embedded loader; cookies, host CSP, Salesforce framing trust, redirect chain, ready events and chat delivery. |

Run active Node regression suites with:

```powershell
node --test scripts/widget-resize.test.mjs scripts/widget-origin.test.mjs scripts/widget-display-mode.test.mjs scripts/widget-site-prefix.test.mjs scripts/lo2-loader.test.mjs scripts/user-info.test.mjs scripts/multi-framework-embedding.test.mjs
```

The older `scripts/widget.test.mjs` targets the removed `Hello.resource` fixture and is not a current widget regression suite. Do not report a blanket `scripts/*.test.mjs` pass until that historical test is retired or rewritten. Record code-analyzer findings and package-build coverage results alongside release validation; neither a scratch-org deployment nor documentation review substitutes for the candidate tests above.

## Review checkpoint: 7 December 2026

Documentation was reconciled with the permission split, optional Frontdoor ECA selection, community CLWR/site-prefix routing, frontdoor path validation, republish behavior, and current User Info demo. All local Markdown file links resolved. Package metadata/permission-boundary checks and 18 active Node regression tests passed. The last validated Apex deployment on 6 December passed 97 tests; that is scratch-org evidence, not a clean installation/upgrade result.

The Recommended code-analyzer scan completed with 409 findings: 0 critical, 2 high, 248 moderate, 158 low, and 1 informational. Both high findings are `EagerlyLoadedDescribeSObjectResult` performance checks in `McpLightningOutServiceTest` and `McpResourceRegistry`. The scan is not clean. Review/triage the full output before promotion; no runtime code was changed by this documentation pass. Local reports live under ignored `.testdata/prepackage-analysis.json`.

The next package version number has not been selected or created by this review. Choose it explicitly before running version creation, and record the generated installation ID and build coverage. The installation, upgrade, separate-ECA scope, and client/community tests above remain candidate-package work.
