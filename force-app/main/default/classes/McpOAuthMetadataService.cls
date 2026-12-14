/** Produces RFC 9728 protected-resource metadata. */
public with sharing class McpOAuthMetadataService {
    public static Map<String,Object> getMetadata(){
        McpBridgeCoreConfig config=McpBridgeCoreConfig.get();
        String resource=config.endpointUrl;
        String uri=RestContext.request==null?null:RestContext.request.requestURI;
        String suffix='/.well-known/oauth-protected-resource';
        if(uri!=null && uri.endsWith(suffix)) {
            String path=uri.substring(0,uri.length()-suffix.length());
            if(!path.startsWith('/')) path='/'+path;
            Matcher route=Pattern.compile('^(?:/services/apexrest)?/(?:[a-zA-Z][a-zA-Z0-9_]*/)?mcp/([a-zA-Z][a-zA-Z0-9_]*)$').matcher(path);
            if(route.matches()) {
                resource=config.endpointUrl+'/'+route.group(1);
            }
        }
        return new Map<String,Object>{'resource'=>resource,'authorization_servers'=>new List<String>{config.authorizationIssuer},'scopes_supported'=>config.requiredScopes.split('[, ]+')};
    }
}
