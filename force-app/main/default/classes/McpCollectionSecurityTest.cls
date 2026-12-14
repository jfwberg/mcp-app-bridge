/** Exercises collection boundaries and authorization through the real HTTP entry point. */
@IsTest
private class McpCollectionSecurityTest {
    private static void setup() {
        McpBridgeCoreConfig.testRecord = new MCP_App_Bridge_Core_Config__mdt(Enabled__c=true);
        McpCollectionContext.testCollections = new List<MCP_App_Bridge_Collection__mdt>{
            new MCP_App_Bridge_Collection__mdt(DeveloperName='sales', Enabled__c=true),
            new MCP_App_Bridge_Collection__mdt(DeveloperName='service', Enabled__c=true),
            new MCP_App_Bridge_Collection__mdt(DeveloperName='disabled', Enabled__c=false),
            new MCP_App_Bridge_Collection__mdt(DeveloperName='empty_collection', Enabled__c=true)
        };
        McpCollectionContext.testMembers = new Map<String,Set<String>>{
            'sales'=>new Set<String>{'sales_app','shared_app'},
            'service'=>new Set<String>{'service_app','shared_app'}
        };
        McpLightningOutConfig.testRecords = new List<MCP_App_Bridge_LO2_Config__mdt>();
        for (String key : new List<String>{'sales_app','service_app','shared_app','unassigned_app'}) {
            McpLightningOutConfig.testRecords.add(new MCP_App_Bridge_LO2_Config__mdt(
                DeveloperName=key, Enabled__c=true, App_Id__c='1Us000000000001AAA',
                Component_Name__c='example-app', Static_Resource_Name__c='McpLightningOutHost',
                Resource_Uri__c='ui://example/'+key, Display_Name__c=key));
        }
        McpEventMappingConfig.testMappings = new List<McpEventMappingConfig>();
        McpLightningOutService.testBootstrapInvocationCount=0;
    }

    private static String request(String collection, String method, Map<String,Object> params, Boolean modern) {
        RestRequest req=new RestRequest();
        req.requestURI='/services/apexrest/mcpapp/mcp'+(collection==null?'':'/'+collection);
        req.httpMethod='POST';req.addHeader('Content-Type','application/json');
        req.addHeader('Accept','application/json, text/event-stream');
        req.addHeader('MCP-Protocol-Version',modern?'2026-07-28':'2025-11-25');
        if (params==null) params=new Map<String,Object>();
        if (modern) {
            req.addHeader('Mcp-Method',method);
            if (method=='tools/call') req.addHeader('Mcp-Name',(String)params.get('name'));
            if (method=='resources/read') req.addHeader('Mcp-Name',(String)params.get('uri'));
            params.put('_meta',new Map<String,Object>{
                'io.modelcontextprotocol/protocolVersion'=>'2026-07-28',
                'io.modelcontextprotocol/clientCapabilities'=>new Map<String,Object>()
            });
        }
        req.requestBody=Blob.valueOf(JSON.serialize(new Map<String,Object>{'jsonrpc'=>'2.0','id'=>1,'method'=>method,'params'=>params}));
        RestContext.request=req;RestContext.response=new RestResponse();
        McpRestEndpoint.doPost();
        return RestContext.response.responseBody.toString();
    }

    private static void assertDeniedTool(String collection, String tool, Map<String,Object> args) {
        String body=request(collection,'tools/call',new Map<String,Object>{'name'=>tool,'arguments'=>args},false);
        Assert.isTrue(RestContext.response.statusCode>=400,body);
        Assert.isFalse(body.contains('frontdoor_uri'),body);
    }

    @IsTest static void shouldRequireKnownEnabledCollectionForBothProtocols() {
        setup();
        for (Boolean modern : new List<Boolean>{false,true}) {
            for (String key : new List<String>{null,'','unknown','disabled','sales/extra','sales%2Fservice'}) {
                request(key,'tools/list',null,modern);
                Assert.isTrue(RestContext.response.statusCode>=400,'Must reject collection: '+key);
            }
        }
        request('sales/','tools/list',null,false);
        Assert.areEqual(200,RestContext.response.statusCode,'One trailing slash is supported.');
        for (String uri : new List<String>{'/mcp/sales','/mcpapp/mcp/sales','mcp/sales','/services/apexrest/mcp/sales'}) {
            RestContext.request.requestURI=uri;
            Assert.areEqual('sales',McpCollectionContext.requireCollection(),'Support resource-relative Salesforce routing: '+uri);
        }
    }

    @IsTest static void shouldScopeSharedMembershipAndExcludeUnassignedApps() {
        setup();
        for (Boolean modern : new List<Boolean>{false,true}) {
            String sales=request('sales','tools/list',null,modern);
            Assert.areEqual(200,RestContext.response.statusCode,sales);
            Assert.isTrue(sales.contains('open_sales_app'));
            Assert.isTrue(sales.contains('open_shared_app'));
            Assert.isFalse(sales.contains('open_service_app'));
            Assert.isFalse(sales.contains('open_unassigned_app'));
            String service=request('service','tools/list',null,modern);
            Assert.isTrue(service.contains('open_service_app'));
            Assert.isTrue(service.contains('open_shared_app'));
            Assert.isFalse(service.contains('open_sales_app'));
            String resources=request('sales','resources/list',null,modern);
            Assert.isTrue(resources.contains('ui://example/sales_app'));
            Assert.isFalse(resources.contains('ui://example/service_app'));
            request('sales','tools/call',new Map<String,Object>{'name'=>'open_shared_app'},modern);
            Assert.areEqual(200,RestContext.response.statusCode);
            request('sales','tools/call',new Map<String,Object>{'name'=>'open_service_app'},modern);
            Assert.areEqual(400,RestContext.response.statusCode);
        }
        String empty=request('empty_collection','tools/list',null,false);
        Assert.areEqual(200,RestContext.response.statusCode);
        Assert.isFalse(empty.contains('open_'),'Empty collections must never fall back to all apps.');
    }

    @IsTest static void shouldBlockGuessedToolsResourcesAndCallbacksAcrossCollections() {
        setup();
        assertDeniedTool('sales','open_service_app',null);
        assertDeniedTool('sales','bootstrap_lightning_out',new Map<String,Object>{'configKey'=>'service_app'});
        assertDeniedTool('sales','bridge_event',new Map<String,Object>{'configKey'=>'service_app','mappingKey'=>'send','payload'=>new Map<String,Object>()});
        assertDeniedTool('sales','log_bridge_diagnostic',new Map<String,Object>{'configKey'=>'service_app','stage'=>'COMPONENT_READY','outcome'=>'SUCCEEDED'});
        for (Boolean modern : new List<Boolean>{false,true}) {
            request('sales','resources/read',new Map<String,Object>{'uri'=>'ui://example/service_app'},modern);
            Assert.areEqual(404,RestContext.response.statusCode);
        }
        Assert.areEqual(0,McpLightningOutService.testBootstrapInvocationCount,'Unauthorized requests cannot start a credential exchange.');
        request('sales','resources/read',new Map<String,Object>{'uri'=>'ui://example/sales_app'},false);
        Assert.areEqual(200,RestContext.response.statusCode,'Authorized UI resource remains readable.');
    }

    @IsTest static void shouldEnforceCollectionPermissionBeforeDiscoveryOrExecution() {
        setup();
        McpCollectionContext.testCollections[0].Required_Custom_Permission__c='Mcp_Bridge_Permission_Does_Not_Exist';
        for (Boolean modern : new List<Boolean>{false,true}) {
            for (String method : new List<String>{'tools/list','resources/list',modern?'server/discover':'initialize'}) {
                request('sales',method,null,modern);
                Assert.areEqual(403,RestContext.response.statusCode,method);
            }
        }
        assertDeniedTool('sales','open_shared_app',null);
        request('service','tools/call',new Map<String,Object>{'name'=>'open_shared_app'},false);
        Assert.areEqual(200,RestContext.response.statusCode,'Another permitted collection can still expose a shared app.');
        RestContext.request.requestURI='/services/apexrest/mcpapp/mcp/sales';
        McpRestEndpoint.doDelete();
        Assert.areEqual(403,RestContext.response.statusCode,'DELETE must enforce the selected collection permission too.');
    }

    @IsTest static void shouldEnforceAppPermissionOnEveryRoute() {
        setup();
        McpLightningOutConfig.testRecords[0].Required_Custom_Permission__c='Mcp_Bridge_Permission_Does_Not_Exist';
        for (Boolean modern : new List<Boolean>{false,true}) {
            Assert.isFalse(request('sales','tools/list',null,modern).contains('open_sales_app'));
            Assert.isFalse(request('sales','resources/list',null,modern).contains('ui://example/sales_app'));
            request('sales','resources/read',new Map<String,Object>{'uri'=>'ui://example/sales_app'},modern);
            Assert.areEqual(404,RestContext.response.statusCode);
        }
        assertDeniedTool('sales','open_sales_app',null);
        assertDeniedTool('sales','bootstrap_lightning_out',new Map<String,Object>{'configKey'=>'sales_app'});
        assertDeniedTool('sales','bridge_event',new Map<String,Object>{'configKey'=>'sales_app','mappingKey'=>'send','payload'=>new Map<String,Object>()});
        assertDeniedTool('sales','log_bridge_diagnostic',new Map<String,Object>{'configKey'=>'sales_app','stage'=>'COMPONENT_READY','outcome'=>'SUCCEEDED'});
        Assert.areEqual(0,McpLightningOutService.testBootstrapInvocationCount);
        McpLightningOutConfig.testRecords[0].Required_Custom_Permission__c='';
        request('sales','tools/call',new Map<String,Object>{'name'=>'open_sales_app'},false);
        Assert.areEqual(200,RestContext.response.statusCode,'Empty permission restores normal access.');
    }

    @IsTest static void shouldEnforceActionPermissionsIncludingOutboundEvents() {
        setup();
        McpEventMappingConfig action=new McpEventMappingConfig();
        action.key='refresh';action.configKey='sales_app';action.toolName='refresh_sales';
        action.direction='HOST_TO_LWC';action.hostAction='DISPATCH_EVENT';action.eventName='refresh';action.maxPayloadCharacters=4096;
        McpEventMappingConfig outbound=new McpEventMappingConfig();
        outbound.key='send';outbound.configKey='sales_app';outbound.direction='LWC_TO_HOST';outbound.hostAction='SEND_MESSAGE';outbound.maxPayloadCharacters=4096;
        McpEventMappingConfig.testMappings.addAll(new List<McpEventMappingConfig>{action,outbound});
        request('sales','tools/call',new Map<String,Object>{'name'=>'refresh_sales'},false);
        Assert.areEqual(200,RestContext.response.statusCode);
        request('sales','tools/call',new Map<String,Object>{'name'=>'bridge_event','arguments'=>new Map<String,Object>{'configKey'=>'sales_app','mappingKey'=>'send','payload'=>new Map<String,Object>()}},false);
        Assert.areEqual(200,RestContext.response.statusCode);
        action.requiredCustomPermission='Mcp_Bridge_Permission_Does_Not_Exist';
        outbound.requiredCustomPermission='Mcp_Bridge_Permission_Does_Not_Exist';
        Assert.isFalse(request('sales','tools/list',null,false).contains('refresh_sales'));
        assertDeniedTool('sales','refresh_sales',null);
        assertDeniedTool('sales','bridge_event',new Map<String,Object>{'configKey'=>'sales_app','mappingKey'=>'send','payload'=>new Map<String,Object>()});
        Assert.areEqual(0,McpEventMappingConfig.clientMappings('sales_app').size(),'Denied event routes must not be handed to the widget.');
        Assert.isTrue(McpCollectionContext.hasPermission(null));
        Assert.isTrue(McpCollectionContext.hasPermission('   '));
        Assert.isFalse(McpCollectionContext.hasPermission('invalid permission name!'));
    }

    @IsTest static void shouldReadPackagedRelationshipsAndCacheOnlyConfiguration() {
        PermissionSet demoAccess=[SELECT Id FROM PermissionSet WHERE Name='McpAppBridgeDemos' LIMIT 1];
        if ([SELECT COUNT() FROM PermissionSetAssignment WHERE AssigneeId=:UserInfo.getUserId() AND PermissionSetId=:demoAccess.Id]==0) {
            insert new PermissionSetAssignment(AssigneeId=UserInfo.getUserId(),PermissionSetId=demoAccess.Id);
        }
        System.runAs(new User(Id=UserInfo.getUserId())) {
            Assert.isTrue(McpCollectionContext.hasPermission('MCP_App_Bridge_Demos_Collection'),'The demo permission set must grant its collection permission.');
            // Real metadata reads exercise both relationship fields and request-local caches.
            RestContext.request=new RestRequest();
            RestContext.request.requestURI='/services/apexrest/mcpapp/mcp/demos';
            Test.startTest();
            Assert.areEqual('demos',McpCollectionContext.requireCollection());
            Set<String> keys=McpCollectionContext.configKeys();
            Assert.isTrue(keys.contains('demo_record_creator'));
            McpLightningOutConfig.listEnabled();
            McpEventMappingConfig.listForConfig('demo_record_creator');
            Integer queries=Limits.getQueries();
            McpLightningOutConfig.listEnabled();
            McpEventMappingConfig.listForConfig('demo_user_info');
            Assert.areEqual(queries,Limits.getQueries(),'Repeated lookups in a request must not query metadata again.');
            Test.stopTest();
        }
    }

    @IsTest static void shouldPublishCollectionSpecificOAuthResource() {
        setup();
        RestContext.request=new RestRequest();RestContext.response=new RestResponse();
        for (String route : new List<String>{'/services/apexrest/mcpapp/mcp/sales','/mcp/sales','/mcpapp/mcp/sales'}) {
            RestContext.request.requestURI=route+'/.well-known/oauth-protected-resource';
            McpRestEndpoint.doGet();
            Assert.areEqual(200,RestContext.response.statusCode);
            Map<String,Object> metadata=(Map<String,Object>)JSON.deserializeUntyped(RestContext.response.responseBody.toString());
            Assert.areEqual(McpBridgeCoreConfig.get().endpointUrl+'/sales',metadata.get('resource'));
        }
    }
}
