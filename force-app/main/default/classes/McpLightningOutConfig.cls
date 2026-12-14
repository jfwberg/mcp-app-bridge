/** Resolves enabled Lightning Out 2.0 bridge entries from custom metadata. */
public with sharing class McpLightningOutConfig {
    @TestVisible private static List<MCP_App_Bridge_LO2_Config__mdt> testRecords;

    public String requiredCustomPermission;
    private static Map<String,List<MCP_App_Bridge_LO2_Config__mdt>> cachedRecords = new Map<String,List<MCP_App_Bridge_LO2_Config__mdt>>();
    public String communitySitePrefix;
    public String communityId;
    public String communityAuthUrl;
    public String ecaConsumerKey;
    public String ecaCertificateName;
    public String key;
    public String appId;
    public String componentName;
    public String resourceUri;
    public String staticResourceName;
    public String displayName;
    public String description;
    public String toolName;
    public String inputSchemaJson;

    public static List<McpLightningOutConfig> listEnabled() {
        String collection = McpCollectionContext.requireCollection().toLowerCase();
        Set<String> memberKeys = McpCollectionContext.configKeys();
        List<MCP_App_Bridge_LO2_Config__mdt> records = Test.isRunningTest() && testRecords != null
            ? testRecords
            : cachedRecords.containsKey(collection) ? cachedRecords.get(collection) : [SELECT DeveloperName, Community_Site_Prefix__c, Community_Id__c, Community_Auth_Url__c,
                ECA_Consumer_Key__c, ECA_Certificate_Name__c, App_Id__c, Component_Name__c, Resource_Uri__c,
                Static_Resource_Name__c, Display_Name__c, Description__c, Input_Schema_JSON__c, Required_Custom_Permission__c
               FROM MCP_App_Bridge_LO2_Config__mdt
               WHERE Enabled__c = TRUE AND DeveloperName IN :memberKeys
               WITH USER_MODE
               ORDER BY DeveloperName];
        if (!(Test.isRunningTest() && testRecords != null)) cachedRecords.put(collection, records);
        List<McpLightningOutConfig> results = new List<McpLightningOutConfig>();
        for (MCP_App_Bridge_LO2_Config__mdt record : records) {
            if (memberKeys.contains(record.DeveloperName.toLowerCase()) && McpCollectionContext.hasPermission(record.Required_Custom_Permission__c)) {
                results.add(fromRecord(record));
            }
        }
        return results;
    }

    public static McpLightningOutConfig getByResourceUri(String resourceUri) {
        for (McpLightningOutConfig config : listEnabled()) {
            if (config.resourceUri == resourceUri) {
                return config;
            }
        }
        throw new McpProtocolException(-32602, 404, 'Resource not found.');
    }

    public static McpLightningOutConfig getByKey(String key) {
        for (McpLightningOutConfig config : listEnabled()) {
            if (config.key == key) {
                return config;
            }
        }
        throw new McpProtocolException(-32602, 404, 'Lightning Out configuration not found.');
    }

    public List<String> inputNames() {
        List<String> names = new List<String>();
        if (String.isBlank(inputSchemaJson)) return names;
        try {
            Map<String,Object> schema = (Map<String,Object>)JSON.deserializeUntyped(inputSchemaJson);
            Map<String,Object> properties = schema.get('properties') instanceof Map<String,Object>
                ? (Map<String,Object>)schema.get('properties')
                : new Map<String,Object>();
            names.addAll(properties.keySet());
            names.sort();
            return names;
        } catch (Exception invalidSchema) {
            throw new McpProtocolException(-32603, 503, 'Configured tool input schema is invalid.');
        }
    }

    private static McpLightningOutConfig fromRecord(MCP_App_Bridge_LO2_Config__mdt record) {
        McpLightningOutConfig value = new McpLightningOutConfig();
        value.requiredCustomPermission = record.Required_Custom_Permission__c;
        value.communitySitePrefix = record.Community_Site_Prefix__c;
        value.communityId = record.Community_Id__c;
        value.communityAuthUrl = record.Community_Auth_Url__c;
        value.ecaConsumerKey = record.ECA_Consumer_Key__c;
        value.ecaCertificateName = record.ECA_Certificate_Name__c;
        value.key = record.DeveloperName;
        value.appId = record.App_Id__c;
        value.componentName = record.Component_Name__c;
        value.resourceUri = record.Resource_Uri__c;
        value.staticResourceName = record.Static_Resource_Name__c;
        value.displayName = String.isBlank(record.Display_Name__c) ? record.DeveloperName : record.Display_Name__c;
        value.description = record.Description__c;
        value.toolName = 'open_' + record.DeveloperName.toLowerCase();
        value.inputSchemaJson = record.Input_Schema_JSON__c;
        return value;
    }
}
