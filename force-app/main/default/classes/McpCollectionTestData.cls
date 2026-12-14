/** Shared explicit collection fixtures; production code has no unscoped fallback. */
@IsTest
public class McpCollectionTestData {
    public static void useCollection(Set<String> keys) {
        McpCollectionContext.testCollections = new List<MCP_App_Bridge_Collection__mdt>{
            new MCP_App_Bridge_Collection__mdt(DeveloperName='test_collection', Enabled__c=true)
        };
        McpCollectionContext.testMembers = new Map<String,Set<String>>{'test_collection'=>keys};
        if (RestContext.request == null) RestContext.request = new RestRequest();
        RestContext.request.requestURI = '/services/apexrest/mcp/test_collection';
    }
}
