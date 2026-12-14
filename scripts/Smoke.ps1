param(
    [string]$TargetOrg = 'mcpappbridge',
    [ValidatePattern('^[a-zA-Z][a-zA-Z0-9_]*$')][string]$Collection = 'demos'
)
$ErrorActionPreference = 'Stop'
$endpoint = "/services/apexrest/mcpapp/mcp/$Collection"
$legacySessionId = $null
$legacyProtocolVersion = '2025-11-25'
$requestUserAgent = $null

# Let the CLI manage authentication and refresh. org display may redact its
# accessToken field; no credentials should be printed or written by this helper.
function Send-ApiRequest {
    param([string]$Method, [string]$Url, [hashtable]$Headers = @{}, $Body = $null)
    $request = @{ url = $Url; method = $Method; header = @($Headers.GetEnumerator() | ForEach-Object { @{ key = $_.Key; value = [string]$_.Value } }) }
    if ($null -ne $Body) { $request.body = @{ mode = 'raw'; raw = $Body } }
    $file = Join-Path ([System.IO.Path]::GetTempPath()) ("mcp-bridge-smoke-" + [guid]::NewGuid().ToString('N') + '.json')
    try {
        [System.IO.File]::WriteAllText($file, ($request | ConvertTo-Json -Depth 30 -Compress))
        $savedPreference = $ErrorActionPreference
        try {
            $ErrorActionPreference = 'Continue'
            $replyJson = & sf api request rest --target-org $TargetOrg --file $file --json 2>$null
        } finally { $ErrorActionPreference = $savedPreference }
        $reply = $replyJson | ConvertFrom-Json
        if ($null -eq $reply.result.statusCode) { throw "Salesforce CLI request failed: $($reply.message)" }
        return $reply.result
    } finally { if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file } }
}

function Send-Rpc {
    param(
        [string]$Method,
        [hashtable]$Values = @{},
        [ValidateSet('Legacy', 'Modern')][string]$Protocol = 'Legacy',
        [switch]$Notification
    )
    $params = @{} + $Values
    $headers = @{ 'Accept' = 'application/json, text/event-stream'; 'Content-Type' = 'application/json' }
    if ($requestUserAgent) { $headers['User-Agent'] = $requestUserAgent }
    if ($Protocol -eq 'Modern') {
        $params['_meta'] = @{
            'io.modelcontextprotocol/protocolVersion' = '2026-07-28'
            'io.modelcontextprotocol/clientInfo' = @{ name = 'MCP-App-Bridge-Smoke'; version = '1.0.0' }
            'io.modelcontextprotocol/clientCapabilities' = @{}
        }
        $headers['MCP-Protocol-Version'] = '2026-07-28'
        $headers['Mcp-Method'] = $Method
        if ($Method -eq 'tools/call') { $headers['Mcp-Name'] = [string]$Values.name }
        if ($Method -eq 'resources/read') { $headers['Mcp-Name'] = [string]$Values.uri }
    } elseif ($Method -ne 'initialize') {
        $headers['MCP-Protocol-Version'] = $legacyProtocolVersion
        if ($legacySessionId) { $headers['MCP-Session-Id'] = $legacySessionId }
    }
    $rpc = @{ jsonrpc = '2.0'; method = $Method; params = $params }
    if (-not $Notification) { $rpc.id = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() }
    $response = Send-ApiRequest 'POST' $endpoint $headers $rpc
    if ($response.headers.'mcp-session-id') { $script:legacySessionId = $response.headers.'mcp-session-id' }
    $text = $response.body
    if ($text -is [string] -and $response.headers.'content-type' -like 'text/event-stream*') {
        $dataLine = ($text -split "`r?`n" | Where-Object { $_ -like 'data: *' } | Select-Object -First 1)
        $text = if ($dataLine) { $dataLine.Substring(6) } else { $null }
    }
    return @{
        Status = [int]$response.statusCode
        Body = if ($text -is [string] -and $text) { $text | ConvertFrom-Json } elseif ($text) { $text } else { $null }
    }
}

function Assert-RpcSuccess($Reply, [string]$Label) {
    if ($Reply.Status -ne 200 -or $null -eq $Reply.Body.result -or $null -ne $Reply.Body.error) {
        throw "$Label failed (HTTP $($Reply.Status))."
    }
    Write-Host "PASS $Label"
}

function Test-LegacyVersion([string]$ProtocolVersion) {
    $script:requestUserAgent = $null
    $script:legacyProtocolVersion = $ProtocolVersion
    $script:legacySessionId = $null
    $initialize = Send-Rpc 'initialize' @{
        protocolVersion = $ProtocolVersion
        capabilities = @{}
        clientInfo = @{ name = 'MCP-App-Bridge-Smoke'; version = '1.0.0' }
    }
    Assert-RpcSuccess $initialize "$ProtocolVersion initialize"
    if ($initialize.Body.result.protocolVersion -ne $ProtocolVersion -or $legacySessionId) {
        throw "$ProtocolVersion initialization did not negotiate the expected stateless handshake."
    }
    $ready = Send-Rpc 'notifications/initialized' @{} Legacy -Notification
    if ($ready.Status -ne 202 -or $null -ne $ready.Body) {
        throw "$ProtocolVersion initialized notification must return empty HTTP 202."
    }
    Write-Host "PASS $ProtocolVersion notifications/initialized"
    Assert-RpcSuccess (Send-Rpc 'tools/list') "$ProtocolVersion tools/list"
}

function Test-OpenAiLegacyVersion {
    $script:legacyProtocolVersion = '2025-11-25'
    $script:legacySessionId = $null
    $script:requestUserAgent = 'openai-mcp/1.0.0'
    $initialize = Send-Rpc 'initialize' @{
        protocolVersion = $legacyProtocolVersion
        capabilities = @{}
        clientInfo = @{ name = 'openai-mcp'; version = '1.0.0' }
    }
    Assert-RpcSuccess $initialize 'OpenAI stateful SSE initialize'
    if (-not $legacySessionId) { throw 'OpenAI-shaped initialize did not return MCP-Session-Id.' }
    $ready = Send-Rpc 'notifications/initialized' @{} Legacy -Notification
    if ($ready.Status -ne 202 -or $null -ne $ready.Body) { throw 'OpenAI initialized notification must return empty HTTP 202.' }
    Assert-RpcSuccess (Send-Rpc 'tools/list') 'OpenAI stateful SSE tools/list'
    $script:requestUserAgent = $null
}

try {
    Test-LegacyVersion '2024-11-05'
    Test-LegacyVersion '2025-06-18'
    Test-LegacyVersion '2025-11-25'
    Test-OpenAiLegacyVersion

    $modernDiscover = Send-Rpc 'server/discover' @{} Modern
    Assert-RpcSuccess $modernDiscover 'modern server/discover'
    if ($modernDiscover.Body.result.supportedVersions -notcontains '2026-07-28') {
        throw 'Modern discovery did not advertise 2026-07-28.'
    }
    $modernTools = Send-Rpc 'tools/list' @{} Modern
    Assert-RpcSuccess $modernTools 'modern tools/list'
    if ($modernTools.Body.result.resultType -ne 'complete') {
        throw 'Modern tools/list did not return the required result type.'
    }
    $script:requestUserAgent = 'openai-mcp/1.0.0'
    $openAiModernDiscover = Send-Rpc 'server/discover' @{} Modern
    Assert-RpcSuccess $openAiModernDiscover 'OpenAI modern SSE server/discover'
    $openAiModernTools = Send-Rpc 'tools/list' @{} Modern
    Assert-RpcSuccess $openAiModernTools 'OpenAI modern SSE tools/list'
    $script:requestUserAgent = $null

    $metadataResponse = Send-ApiRequest 'GET' "$endpoint/.well-known/oauth-protected-resource"
    if ([int]$metadataResponse.statusCode -ne 200) { throw 'Protected-resource metadata endpoint failed.' }
    $metadata = if ($metadataResponse.body -is [string]) { $metadataResponse.body | ConvertFrom-Json } else { $metadataResponse.body }
    if (-not $metadata.resource.EndsWith($endpoint)) { throw 'OAuth metadata resource must identify the selected collection.' }
    Write-Host 'PASS collection-specific protected-resource metadata'
} finally {
    $legacySessionId = $null
}
