# MCP App Bridge demos

Choose the built-in record creator/viewer or the optional [FSC Process Demo](https://github.com/jfwberg/fsc-process-demo) extension. Both use the same bridge endpoint and authentication.

## Demo 1: Record creator and viewer

The package contains three example LWCs:

- `mcpapp/lwcRecordCreator`
- `mcpapp/lwcRecordViewer`
- `mcpapp/lwcUserInfo`

The Lightning Out configuration records are disabled by default because app IDs are org-specific. Their event mappings are enabled by default and become active when their parent configuration is enabled.

### Enable it

1. Create or reuse a Lightning Out 2.0 app containing both demo LWCs.
2. Set that app's 18-character ID on `demo_record_creator` and `demo_record_viewer` under **MCP App Bridge Lightning Out 2.0**.
3. Enable both records.
4. Confirm the pre-enabled `demo_records_created` and `demo_records_viewed` event mappings remain enabled.
5. Reconnect the MCP client.

### Primary prompt

> Open the record creator for three Technology prospect Accounts in London. Show Name, Industry, Type, and BillingCity, and let me edit them before saving.

Expected tool input:

```json
{
  "objectApiName": "Account",
  "recordCount": 3,
  "fieldValues": {
    "Industry": "Technology",
    "Type": "Prospect",
    "BillingCity": "London"
  },
  "fieldNames": ["Name", "Industry", "Type", "BillingCity"],
  "allowEditing": true
}
```

Enter names and create the records. The creator sends names and IDs to chat. The mapping asks the model to open `open_demo_record_viewer`; the viewer renders the records and its button returns the rows for a Markdown table.

### Supported demo metadata

- Account: `Name`, `Industry`, `Type`, `Phone`, `Website`, `BillingCity`
- Contact: `FirstName`, `LastName`, `Email`, `Phone`, `Title`
- Record count: 1–3

The Apex controller verifies that objects and fields exist, enforces the example allowlist, checks CRUD/FLS, and uses user-mode queries and DML. The activity panels expose inbound inputs, metadata checks, save/load results, and outbound events.

### Negative checks

With a direct MCP tester, try an unknown object, an unknown field, a disallowed field, or more than three records. The widget should show a readable error instead of silently ignoring invalid configuration.

## Demo 2: Optional FSC Process Demo

The separate [FSC Process Demo package](https://github.com/jfwberg/fsc-process-demo) (namespace `wt`) adds `wt-fsc-process-demo` with three tabs:

- **KYC & Onboarding:** client information, document verification, risk assessment, and compliance decision.
- **Loan Application:** loan terms, financials, collateral, and underwriting.
- **Flow:** the packaged `KYC_Onboarding_Flow` screen flow.

### Install and configure

1. Install the bridge release candidate being tested (the previously verified FSC baseline was [0.11.0-1](https://login.salesforce.com/packaging/installPackage.apexp?p0=04tP3000002Ke1lIAC)) and complete the [bridge setup](SETUP.md), including the integration user's permission set.
2. Install [FSC Process Demo 0.2.0-1](https://login.salesforce.com/packaging/installPackage.apexp?p0=04tak000000vJCPAA2).
3. Create or reuse a Lightning Out 2.0 app containing `wt/fscProcessDemo`. Set its real 18-character app ID on **MCP App Bridge Lightning Out 2.0 ? fsc_process_demo**. The extension ships enabled with placeholder `000000000000000000`; replace that value before use.
4. Confirm the configuration uses component `wt-fsc-process-demo` and resource URI `ui://wt/fsc-process-demo/v1/index.html`. Keep event mappings `fsc_kyc_completed` and `fsc_loan_decision` enabled and linked to `fsc_process_demo`.
5. Ensure the user can run the screen flow, then reconnect the MCP client. Confirm `tools/list` includes `open_fsc_process_demo`.
6. For Copilot in Teams, refresh MCP tool discovery in Copilot Studio and publish the agent with the demo tool available. No separate appPackage is required for the verified route. Only if maintaining the [legacy declarative-agent package](../appPackage/README.md), rebuild its pinned tool metadata separately; it does not install or configure the Salesforce extension.

### Sample prompts

> Open the FSC Process Demo on the KYC tab for Alex Morgan, client DEMO-001.

Expected tool input for `open_fsc_process_demo`:

```json
{
  "clientName": "Alex Morgan",
  "clientId": "DEMO-001",
  "initialTab": "kyc"
}
```

> Open a loan application for Alex Morgan for 250000 euros.

Use `initialTab: "loan"` and `loanAmount: 250000`. To show the screen flow, request `initialTab: "flow"`.

The package metadata exposes `clientName`, `clientId`, `startDate` (YYYY-MM-DD; defaults to today), `initialTab` (`kyc`, `loan`, or `flow`; defaults to `kyc`), and `loanAmount` (integer euros). Although the component also has date-of-birth and nationality properties, this version's bridge input schema does not expose them; enter those in the UI.

### Expected results

Complete a workflow with sample data. KYC and Flow completion emit `kyc_completed`; loan completion emits `loan_decision`. The configured bridge mappings send the results to chat for a summary and next steps. Verify the resource read, Lightning Out bootstrap, and returned event in Teams. These are demonstration compliance and underwriting outcomes.

The resource URI above is a local Teams override and must also be set in the installed Salesforce configuration; upstream metadata uses `ui://wt-fsc-process-demo/v1`.

The Teams metadata snapshot is pinned to upstream commit `0a9c0e5077aac0dcabcd4f8e10c2791c3067834a`; check the extension repository for later package releases and schema changes.

## Demo: User Info

`lwcUserInfo` displays the current user's name, email, username, user ID, profile name and ID, user type, language, locale, and time zone using standard Lightning base components. Its cacheable `McpUserInfoController.getCurrentUser` method accepts no user ID and uses `UserInfo` context APIs plus a system-mode query limited to the current profile ID and its name. It accepts no caller-selected record ID and exposes no broader profile listing, DML, tokens, or other users. The card uses the current user name as its title and shows the session badge and send and fullscreen icons in its action area. Email is plain text in the same field grid. The send icon dispatches `user_info_shared` through the `demo_user_info_shared` SEND_MESSAGE mapping to request a Detail/Value table in chat. Only displayed fields are included; no raw controller response is sent. Loading and error states remain visible.

Anonymous guests see a guest label and preferences; personal identity fields are omitted. Authenticated community users see their own identity. MCP App Bridge User and Admin grant controller access; for a separate anonymous site test, explicitly grant the controller on the site's guest profile. This does not enable anonymous MCP bootstrap. Guest display logic has unit coverage; actual guest-site execution must be tested separately.

Add `mcpapp-lwc-user-info` to your Lightning Out app. Set the app ID on `demo_user_info`, configure community context and site prefix if appropriate, and enable the record. The generated tool is `open_demo_user_info`; invoke it without arguments. There are no input properties. Keep the packaged `demo_user_info_shared` outbound mapping enabled to send the overview to chat. Package defaults remain disabled and contain no org-specific identifiers.

For community testing, republish the linked CLWR site after LWC changes. Open a fresh `open_demo_user_info` widget and verify the current name as title, plain-text email in the grid, profile name/ID, session badge, and send icon. Clicking send should request a Detail/Value table in chat without automatically sending on load.

The User Info fullscreen icon emits `user_info_fullscreen`. Keep `demo_user_info_fullscreen` enabled and related to the active configuration (clone it for a cloned community tool). Its `REQUEST_DISPLAY_MODE` host action requests fullscreen directly through MCP Apps without an Apex round trip. The host must advertise fullscreen support; otherwise the widget shows an explanatory message. Use the shared widget collapse button or host controls to return inline. Republish the community after deploying the updated component.
