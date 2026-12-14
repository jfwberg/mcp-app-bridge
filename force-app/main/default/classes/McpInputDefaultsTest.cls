@IsTest
private class McpInputDefaultsTest {
    @IsTest static void shouldSupplyBootstrapDefaultsWithoutRequiringHostArguments() {
        McpLightningOutConfig config = new McpLightningOutConfig();
        config.inputSchemaJson = '{"type":"object","properties":{"appUrl":{"type":"string","default":"https://example.com/app"},"recordId":{"type":"string"}},"required":["recordId"]}';
        Map<String,Object> defaults = McpToolRegistry.configuredInputs(config, new Map<String,Object>(), false);
        Assert.areEqual('https://example.com/app', defaults.get('appUrl'));
        Assert.isFalse(defaults.containsKey('recordId'));
        try {
            McpToolRegistry.configuredInputs(config, new Map<String,Object>(), true);
            Assert.fail('Render calls must still require recordId.');
        } catch (McpProtocolException expected) {
            Assert.areEqual(-32602, expected.code);
        }
    }
    private static void setup(String schema) {
        McpCollectionTestData.useCollection(new Set<String>{'app_one'});
        McpEventMappingConfig.testMappings = new List<McpEventMappingConfig>();
        McpLightningOutConfig.testRecords = new List<MCP_App_Bridge_LO2_Config__mdt>{
            new MCP_App_Bridge_LO2_Config__mdt(DeveloperName='app_one',Display_Name__c='App One',Input_Schema_JSON__c=schema)
        };
    }
    private static Map<String,Object> inputs(Map<String,Object> args) {
        Map<String,Object> result=McpToolRegistry.callTool(new Map<String,Object>{'name'=>'open_app_one','arguments'=>args});
        return (Map<String,Object>)((Map<String,Object>)result.get('structuredContent')).get('componentInputs');
    }
    @IsTest static void shouldApplyMetadataDefaultAndAllowExplicitOverride() {
        setup('{"type":"object","properties":{"appUrl":{"type":"string","default":"https://example.my.salesforce.app/app/c__one"}},"required":["appUrl"]}');
        Assert.areEqual('https://example.my.salesforce.app/app/c__one',inputs(new Map<String,Object>()).get('appUrl'));
        Assert.areEqual('https://example.my.salesforce.app/app/c__two',inputs(new Map<String,Object>{'appUrl'=>'https://example.my.salesforce.app/app/c__two'}).get('appUrl'));
        // An explicit null is supplied, not omitted: it must not silently select a default.
        try { inputs(new Map<String,Object>{'appUrl'=>null}); Assert.fail('Null required input'); }
        catch(McpProtocolException expected) { Assert.areEqual(-32602,expected.code); }
    }
    @IsTest static void shouldKeepDefaultsIsolatedBetweenToolRecords() {
        setup('{"type":"object","properties":{"appUrl":{"type":"string","default":"first"}}}');
        inputs(new Map<String,Object>{'appUrl'=>'override'});
        Assert.areEqual('first',inputs(new Map<String,Object>()).get('appUrl'));
        McpLightningOutConfig.testRecords[0].Input_Schema_JSON__c='{"type":"object","properties":{"appUrl":{"type":"string","default":"second"}}}';
        Assert.areEqual('second',inputs(new Map<String,Object>()).get('appUrl'));
    }
    @IsTest static void shouldKeepRequiredAndAllowlistChecks() {
        setup('{"type":"object","properties":{"appUrl":{"type":"string"}},"required":["appUrl"]}');
        try { inputs(new Map<String,Object>()); Assert.fail('Missing required input'); }
        catch(McpProtocolException expected) { Assert.areEqual(-32602,expected.code); }
        try { inputs(new Map<String,Object>{'unconfigured'=>'value'}); Assert.fail('Unknown input'); }
        catch(McpProtocolException expected) { Assert.areEqual(-32602,expected.code); }
    }
    @IsTest static void shouldValidateDefaultArraysAndPreserveFalsyDefaults() {
        setup('{"type":"object","properties":{"enabled":{"type":"boolean","default":false},"count":{"type":"integer","default":0}}}');
        Map<String,Object> result=inputs(new Map<String,Object>());
        Assert.areEqual(false,result.get('enabled'));
        Assert.areEqual(0,result.get('count'));
        setup('{"type":"object","properties":{"ids":{"type":"array","minItems":1,"default":[]}}}');
        try { inputs(new Map<String,Object>()); Assert.fail('Invalid default must be validated'); }
        catch(McpProtocolException expected) { Assert.areEqual(-32602,expected.code); }
    }
}
