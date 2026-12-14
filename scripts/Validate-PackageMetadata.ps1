$ErrorActionPreference = 'Stop'

$projectRoot = Split-Path -Parent $PSScriptRoot
$metadataRoot = Join-Path $projectRoot 'force-app\main\default'

# Sample records must remain visible and editable after managed-package install.
$records = Get-ChildItem -LiteralPath (Join-Path $metadataRoot 'customMetadata') -Filter '*.md-meta.xml'
foreach ($record in $records) {
    [xml]$xml = Get-Content -Raw -LiteralPath $record.FullName
    $protected = $xml.SelectSingleNode('/*[local-name()="CustomMetadata"]/*[local-name()="protected"]')
    if ($null -eq $protected -or $protected.InnerText -ne 'false') {
        throw "Package sample metadata must be public: $($record.Name) must contain <protected>false</protected>."
    }
}

# Public types and subscriber-controlled fields let extension packages and
# subscriber administrators inspect and configure the bridge records.
$typeNames = @(
    'MCP_App_Bridge_Core_Config__mdt',
    'MCP_App_Bridge_LO2_Config__mdt',
    'MCP_App_Bridge_Event_Mapping__mdt',
    'MCP_App_Bridge_Collection__mdt',
    'MCP_App_Bridge_Collection_Member__mdt'
)
foreach ($typeName in $typeNames) {
    $typeFile = Join-Path $metadataRoot "objects\$typeName\$typeName.object-meta.xml"
    [xml]$xml = Get-Content -Raw -LiteralPath $typeFile
    $visibility = $xml.SelectSingleNode('/*[local-name()="CustomObject"]/*[local-name()="visibility"]')
    if ($null -eq $visibility -or $visibility.InnerText -ne 'Public') {
        throw "Bridge metadata type must remain Public: $typeName."
    }
}

$appIdField = Join-Path $metadataRoot 'objects\MCP_App_Bridge_LO2_Config__mdt\fields\App_Id__c.field-meta.xml'
[xml]$appIdXml = Get-Content -Raw -LiteralPath $appIdField
$manageability = $appIdXml.SelectSingleNode('/*[local-name()="CustomField"]/*[local-name()="fieldManageability"]')
if ($null -eq $manageability -or $manageability.InnerText -ne 'SubscriberControlled') {
    throw 'Lightning Out App ID must remain SubscriberControlled so each subscriber can configure its org-specific app ID.'
}

function Get-CustomMetadataValue([xml]$Xml, [string]$FieldName) {
    $node = $Xml.SelectSingleNode("/*[local-name()='CustomMetadata']/*[local-name()='values'][*[local-name()='field' and text()='$FieldName']]/*[local-name()='value']")
    if ($null -eq $node) { return $null }
    return $node.InnerText
}

$coreRecord = Join-Path $metadataRoot 'customMetadata\MCP_App_Bridge_Core_Config.Default.md-meta.xml'
[xml]$coreXml = Get-Content -Raw -LiteralPath $coreRecord
if ((Get-CustomMetadataValue $coreXml 'Enabled__c') -ne 'false') {
    throw 'The packaged Default core configuration must remain disabled.'
}
if ((Get-CustomMetadataValue $coreXml 'Logging_Enabled__c') -ne 'false') {
    throw 'The packaged logging switch must remain disabled.'
}
foreach ($fieldName in @('ECA_Consumer_Key__c', 'ECA_Certificate_Name__c', 'Frontdoor_ECA_Consumer_Key__c', 'Frontdoor_ECA_Certificate_Name__c', 'Allowed_Origins__c')) {
    if (-not [string]::IsNullOrWhiteSpace((Get-CustomMetadataValue $coreXml $fieldName))) {
        throw "The packaged Default core configuration must not contain $fieldName."
    }
}

$demoRecords = Get-ChildItem -LiteralPath (Join-Path $metadataRoot 'customMetadata') -Filter 'MCP_App_Bridge_LO2_Config.*.md-meta.xml'
foreach ($record in $demoRecords) {
    [xml]$xml = Get-Content -Raw -LiteralPath $record.FullName
    if ((Get-CustomMetadataValue $xml 'Enabled__c') -ne 'false') {
        throw "Packaged Lightning Out sample must remain disabled: $($record.Name)."
    }
    if (-not [string]::IsNullOrWhiteSpace((Get-CustomMetadataValue $xml 'App_Id__c'))) {
        throw "Packaged Lightning Out sample must not contain an org-specific app ID: $($record.Name)."
    }
    foreach ($fieldName in @('Community_Id__c', 'Community_Site_Prefix__c', 'Community_Auth_Url__c', 'ECA_Consumer_Key__c', 'ECA_Certificate_Name__c')) {
        if (-not [string]::IsNullOrWhiteSpace((Get-CustomMetadataValue $xml $fieldName))) {
            throw "Packaged Lightning Out sample must not contain org-specific $fieldName : $($record.Name)."
        }
    }
}

foreach ($fieldName in @('Community_Id__c', 'Community_Site_Prefix__c', 'Community_Auth_Url__c', 'ECA_Consumer_Key__c', 'ECA_Certificate_Name__c')) {
    $fieldPath = Join-Path $metadataRoot "objects\MCP_App_Bridge_LO2_Config__mdt\fields\$fieldName.field-meta.xml"
    [xml]$fieldXml = Get-Content -Raw -LiteralPath $fieldPath
    $manageability = $fieldXml.SelectSingleNode('/*[local-name()="CustomField"]/*[local-name()="fieldManageability"]')
    if ($null -eq $manageability -or $manageability.InnerText -ne 'SubscriberControlled') {
        throw "Community configuration field must remain subscriber-controlled: $fieldName."
    }
}

# Every bundled app has an explicit enabled collection membership. Relationship
# values must remain record Developer Names so they deploy across orgs.
$collectionNames = @{}
foreach ($record in (Get-ChildItem (Join-Path $metadataRoot 'customMetadata') -Filter 'MCP_App_Bridge_Collection.*.md-meta.xml')) {
    [xml]$xml = Get-Content -Raw -LiteralPath $record.FullName
    $key = $record.Name -replace '^MCP_App_Bridge_Collection\.', '' -replace '\.md-meta\.xml$', ''
    $collectionNames[$key] = (Get-CustomMetadataValue $xml 'Enabled__c') -eq 'true'
}
$appNames = @($demoRecords | ForEach-Object { $_.Name -replace '^MCP_App_Bridge_LO2_Config\.', '' -replace '\.md-meta\.xml$', '' })
$memberApps = @{}
foreach ($record in (Get-ChildItem (Join-Path $metadataRoot 'customMetadata') -Filter 'MCP_App_Bridge_Collection_Member.*.md-meta.xml')) {
    [xml]$xml = Get-Content -Raw -LiteralPath $record.FullName
    $collection = Get-CustomMetadataValue $xml 'Collection__c'
    $app = Get-CustomMetadataValue $xml 'Lightning_Out_Config__c'
    if (-not $collectionNames.ContainsKey($collection) -or $appNames -notcontains $app) {
        throw "Invalid collection membership target: $($record.Name)."
    }
    if ((Get-CustomMetadataValue $xml 'Enabled__c') -eq 'true' -and $collectionNames[$collection]) { $memberApps[$app] = $true }
}
foreach ($app in $appNames) {
    if (-not $memberApps.ContainsKey($app)) { throw "Bundled app needs an enabled collection membership: $app." }
}
foreach ($typeName in @('MCP_App_Bridge_Collection__mdt', 'MCP_App_Bridge_LO2_Config__mdt', 'MCP_App_Bridge_Event_Mapping__mdt')) {
    [xml]$permissionFieldXml = Get-Content -Raw (Join-Path $metadataRoot "objects\$typeName\fields\Required_Custom_Permission__c.field-meta.xml")
    if ($permissionFieldXml.CustomField.fieldManageability -ne 'SubscriberControlled' -or $permissionFieldXml.CustomField.type -ne 'Text') {
        throw "Optional permission API names must remain subscriber-configurable Text fields: $typeName."
    }
}

$eventRecords = Get-ChildItem -LiteralPath (Join-Path $metadataRoot 'customMetadata') -Filter 'MCP_App_Bridge_Event_Mapping.*.md-meta.xml'
foreach ($record in $eventRecords) {
    [xml]$xml = Get-Content -Raw -LiteralPath $record.FullName
    if ((Get-CustomMetadataValue $xml 'Enabled__c') -ne 'true') {
        throw "Packaged event-mapping sample must remain enabled: $($record.Name)."
    }
}

[xml]$userSet = Get-Content -Raw (Join-Path $metadataRoot 'permissionsets\McpAppBridge.permissionset-meta.xml')
[xml]$adminSet = Get-Content -Raw (Join-Path $metadataRoot 'permissionsets\McpAppBridgeAdmin.permissionset-meta.xml')
[xml]$apiSet = Get-Content -Raw (Join-Path $metadataRoot 'permissionsets\McpAppBridgeApiUser.permissionset-meta.xml')
if ($userSet.PermissionSet.label -ne 'MCP App Bridge User') { throw 'Keep the existing User permission-set API name and reviewed label.' }
foreach ($grant in @('objectPermissions', 'fieldPermissions', 'tabSettings', 'applicationVisibilities', 'userPermissions')) {
    if ($null -ne $userSet.SelectSingleNode("/*[local-name()='PermissionSet']/*[local-name()='$grant']")) {
        throw "Runtime User must not grant direct records, setup, or logs UI access: $grant."
    }
}
$runtimeClasses = @(Get-ChildItem -LiteralPath (Join-Path $metadataRoot 'classes') -Filter '*.cls' | Where-Object { (Get-Content -Raw -LiteralPath $_.FullName) -notmatch '(?i)@IsTest\b' } | ForEach-Object { $_.BaseName })
foreach ($set in @($userSet, $adminSet)) {
    $actualClasses = @($set.PermissionSet.classAccesses | ForEach-Object { $_.apexClass })
    if (@(Compare-Object $runtimeClasses $actualClasses).Count -ne 0) { throw 'User and Admin must grant every non-test bridge Apex class, with no test-class grants.' }
    foreach ($typeName in $typeNames) {
        if (@($set.PermissionSet.customMetadataTypeAccesses | Where-Object { $_.name -eq $typeName -and $_.enabled -eq 'true' }).Count -ne 1) {
            throw "Runtime discovery requires read access to $typeName."
        }
    }
}
if (@($apiSet.PermissionSet.userPermissions).Count -ne 1 -or $apiSet.PermissionSet.userPermissions.name -ne 'ApiEnabled' -or $apiSet.PermissionSet.userPermissions.enabled -ne 'true') {
    throw 'API User must grant API Enabled only, without the API Only User restriction.'
}
foreach ($grant in @('classAccesses', 'objectPermissions', 'fieldPermissions', 'customMetadataTypeAccesses', 'applicationVisibilities', 'tabSettings')) {
    if ($null -ne $apiSet.SelectSingleNode("/*[local-name()='PermissionSet']/*[local-name()='$grant']")) { throw "API User must not include $grant." }
}
$logAccess = $adminSet.PermissionSet.objectPermissions
if (@($logAccess).Count -ne 1 -or $logAccess.object -ne 'MCP_Bridge_Log__c' -or $logAccess.allowRead -ne 'true' -or $logAccess.viewAllRecords -ne 'true' -or $logAccess.allowEdit -ne 'false' -or $logAccess.allowDelete -ne 'false') {
    throw 'Admin direct object access must be read-only diagnostics across users.'
}
foreach ($field in @('Frontdoor_ECA_Consumer_Key__c', 'Frontdoor_ECA_Certificate_Name__c')) {
    [xml]$fieldXml = Get-Content -Raw (Join-Path $metadataRoot "objects\MCP_App_Bridge_Core_Config__mdt\fields\$field.field-meta.xml")
    if ($fieldXml.CustomField.fieldManageability -ne 'SubscriberControlled') { throw "Frontdoor ECA field must be subscriber-configurable: $field." }
}
Write-Host "PASS package metadata and permission boundaries ($($records.Count) public sample records)."
