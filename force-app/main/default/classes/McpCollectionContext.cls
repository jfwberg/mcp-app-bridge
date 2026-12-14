/** Resolves the URL collection and enforces its optional caller permission. */
public with sharing class McpCollectionContext {
    @TestVisible private static List<MCP_App_Bridge_Collection__mdt> testCollections;
    @TestVisible private static Map<String,Set<String>> testMembers;
    private static Map<String,MCP_App_Bridge_Collection__mdt> collections;
    private static Map<String,Set<String>> members = new Map<String,Set<String>>();

    public static String requireCollection() {
        String key = collectionKey();
        Map<String,MCP_App_Bridge_Collection__mdt> available = loadCollections();
        MCP_App_Bridge_Collection__mdt collection = available.get(key.toLowerCase());
        if (collection == null || collection.Enabled__c != true) {
            throw new McpProtocolException(-32602, 404, 'Collection not found.');
        }
        if (!hasPermission(collection.Required_Custom_Permission__c)) {
            throw new McpProtocolException(-32602, 403, 'Collection access denied.');
        }
        return collection.DeveloperName;
    }

    public static Set<String> configKeys() {
        String key = requireCollection().toLowerCase();
        return loadMembers(key);
    }

    public static Boolean hasPermission(String apiName) {
        if (String.isBlank(apiName)) return true;
        String permission = apiName.trim();
        // Malformed names can trigger an uncatchable Salesforce internal error.
        if (!Pattern.matches('^[a-zA-Z][a-zA-Z0-9_]*$', permission)) return false;
        try {
            return FeatureManagement.checkPermission(permission);
        } catch (Exception invalidPermission) {
            return false;
        }
    }

    private static String collectionKey() {
        String uri = RestContext.request == null ? null : RestContext.request.requestURI;
        // Only the final /mcp/<developer-name> segment is accepted, with an optional trailing slash.
        if (String.isBlank(uri)) throw collectionRequired();
        if (!uri.startsWith('/')) uri = '/' + uri;
        // Salesforce can supply a resource-relative URI after Apex REST routing.
        Matcher match = Pattern.compile('^(?:/services/apexrest)?/(?:[a-zA-Z][a-zA-Z0-9_]*/)?mcp/([a-zA-Z][a-zA-Z0-9_]*)(?:/)?$').matcher(uri);
        if (!match.matches()) throw collectionRequired();
        return match.group(1);
    }

    private static McpProtocolException collectionRequired() {
        return new McpProtocolException(-32602, 400, 'A collection is required. Use /services/apexrest/[namespace/]mcp/<collection>.');
    }

    private static Map<String,MCP_App_Bridge_Collection__mdt> loadCollections() {
        if (collections != null && !(Test.isRunningTest() && testCollections != null)) return collections;
        List<MCP_App_Bridge_Collection__mdt> records = Test.isRunningTest() && testCollections != null
            ? testCollections
            : [SELECT DeveloperName, Enabled__c, Required_Custom_Permission__c FROM MCP_App_Bridge_Collection__mdt WITH USER_MODE];
        Map<String,MCP_App_Bridge_Collection__mdt> result = new Map<String,MCP_App_Bridge_Collection__mdt>();
        for (MCP_App_Bridge_Collection__mdt record : records) result.put(record.DeveloperName.toLowerCase(), record);
        if (!(Test.isRunningTest() && testCollections != null)) collections = result;
        return result;
    }

    private static Set<String> loadMembers(String collection) {
        if (Test.isRunningTest() && testMembers != null) {
            return testMembers.containsKey(collection) ? testMembers.get(collection) : new Set<String>();
        }
        if (members.containsKey(collection)) return members.get(collection);
        Set<String> keys = new Set<String>();
        for (MCP_App_Bridge_Collection_Member__mdt record : [
            SELECT Lightning_Out_Config__r.DeveloperName
            FROM MCP_App_Bridge_Collection_Member__mdt
            WHERE Enabled__c = TRUE AND Collection__r.DeveloperName = :collection WITH USER_MODE
        ]) {
            keys.add(record.Lightning_Out_Config__r.DeveloperName.toLowerCase());
        }
        members.put(collection, keys);
        return keys;
    }
}
