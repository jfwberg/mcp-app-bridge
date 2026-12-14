/** Community routing, credential isolation, and safe configuration failures. */
@IsTest
private class McpCommunityContextTest {
    private static final String SITE_BASE = 'https://example.my.site.com/lo2vforcesite';
    private static McpLightningOutConfig config() {
        McpLightningOutConfig config = new McpLightningOutConfig();
        config.key = 'community_component';
        config.appId = '1Us000000000001AAA';
        config.componentName = 'c-example';
        config.communityId = '0DB000000000001';
        config.communitySitePrefix = '/portal';
        McpCommunityContext.testIsMember = true;
        McpCommunityContext.testLoginUrl = SITE_BASE + '/login';
        McpEventMappingConfig.testMappings = new List<McpEventMappingConfig>();
        return config;
    }
    private static void jwtSettings() {
        McpBridgeCoreConfig.testRecord = new MCP_App_Bridge_Core_Config__mdt(
            ECA_Consumer_Key__c='core-key', ECA_Certificate_Name__c='CoreCertificate');
        McpLightningOutService.testJwtAssertion = 'signed-community-assertion';
        McpLightningOutService.testOrgOrigin = 'https://example.my.salesforce.com';
    }
    private class CommunityMock implements HttpCalloutMock {
        private Boolean wrongFrontdoor;
        private String expectedBase = SITE_BASE;
        private Integer calls = 0;
        CommunityMock(Boolean wrongFrontdoor) { this.wrongFrontdoor = wrongFrontdoor; }
        CommunityMock(Boolean wrongFrontdoor, String expectedBase) { this.wrongFrontdoor = wrongFrontdoor; this.expectedBase = expectedBase; }
        public HttpResponse respond(HttpRequest request) {
            calls++;
            Assert.areEqual('POST', request.getMethod());
            HttpResponse response = new HttpResponse();
            response.setStatusCode(200);
            if (calls == 1) {
                Assert.areEqual(expectedBase + '/services/oauth2/token', request.getEndpoint());
                Assert.isTrue(request.getBody().contains('signed-community-assertion'));
                // instance_url intentionally lacks the community path: it must not control routing.
                response.setBody('{"access_token":"community-token","instance_url":"https://example.my.salesforce.com"}');
            } else {
                Assert.areEqual(2, calls);
                Assert.areEqual(expectedBase + '/services/oauth2/lightningoutsingleaccess', request.getEndpoint());
                Assert.areEqual('Bearer community-token', request.getHeader('Authorization'));
                Assert.areEqual('', request.getBody());
                String frontdoorBase = wrongFrontdoor ? 'https://example.my.site.com/other' : expectedBase;
                response.setBody(JSON.serialize(new Map<String,Object>{'frontdoor_uri'=>frontdoorBase+'/secur/frontdoor.jsp?otp=fresh'}));
            }
            return response;
        }
    }
    @IsTest static void shouldExchangeCurrentUserInCommunityContext() {
        McpLightningOutConfig config = config();
        jwtSettings();
        Test.setMock(HttpCalloutMock.class, new CommunityMock(false));
        Test.startTest();
        McpLightningOutService.BootstrapConfig result = McpLightningOutService.createBootstrapConfig(config);
        Test.stopTest();
        Assert.areEqual('/portal', result.sitePrefix, 'Runtime prefix must be preserved separately from the authentication base');
        Assert.areEqual(SITE_BASE, McpLightningOutService.testJwtAudience);
        Assert.areEqual(UserInfo.getUserName(), McpLightningOutService.testJwtSubject);
        Assert.areEqual(SITE_BASE+'/secur/frontdoor.jsp?otp=fresh', result.frontdoorUrl);
        Assert.areEqual('https://example.my.salesforce.com', result.orgOrigin, 'Loader origin remains independent of site authentication');
    }
    @IsTest static void shouldTraceCommunityExchangeWithoutPersistingCredentials() {
        McpLightningOutConfig config = config(); jwtSettings();
        McpDiagnostics.testEnabled = true;
        Test.setMock(HttpCalloutMock.class, new CommunityMock(false));
        McpLightningOutService.createBootstrapConfig(config);
        MCP_Bridge_Log__c trace = [SELECT Details_JSON__c FROM MCP_Bridge_Log__c WHERE Stage__c='BOOTSTRAP_TRACE' WITH SYSTEM_MODE LIMIT 1];
        Assert.isTrue(trace.Details_JSON__c.contains('JWT_TOKEN_REQUEST'));
        Assert.isFalse(trace.Details_JSON__c.contains('ORG_TYPE_LOOKUP'), 'Community exchange must not query Organization; external users cannot depend on access to it');
        Assert.isTrue(trace.Details_JSON__c.contains('[REDACTED]'));
        Assert.isTrue(trace.Details_JSON__c.contains('frontdoorReturned'));
        Assert.isTrue(trace.Details_JSON__c.contains(UserInfo.getUserName()));
        Assert.isFalse(trace.Details_JSON__c.contains('signed-community-assertion'));
        Assert.isFalse(trace.Details_JSON__c.contains('community-token'));
        Assert.isFalse(trace.Details_JSON__c.contains('otp=fresh'));
    }
    @IsTest static void shouldRejectFrontdoorForAnotherSiteOnSameHost() {
        McpLightningOutConfig config = config(); jwtSettings();
        Test.setMock(HttpCalloutMock.class, new CommunityMock(true));
        try {
            McpLightningOutService.createBootstrapConfig(config);
            Assert.fail('Wrong site must fail');
        } catch (McpProtocolException failure) {
            Assert.areEqual('UI_SESSION_INVALID_FRONTDOOR', failure.errorType);
        }
    }
    @IsTest static void shouldRequireCommunityJwtSettings() {
        McpLightningOutConfig config = config();
        McpBridgeCoreConfig.testRecord = new MCP_App_Bridge_Core_Config__mdt();
        try {
            McpLightningOutService.createBootstrapConfig(config);
            Assert.fail('Community must not fall back to an org session');
        } catch (McpProtocolException failure) {
            Assert.areEqual('JWT_CONFIGURATION_ERROR', failure.errorType);
            Assert.areEqual(0, Limits.getCallouts());
        }
    }
    @IsTest static void shouldRejectNonMemberBeforeCallout() {
        McpLightningOutConfig config = config();
        McpCommunityContext.testIsMember = false;
        try {
            McpLightningOutService.createBootstrapConfig(config);
            Assert.fail('Non-member must fail');
        } catch (McpProtocolException failure) {
            Assert.areEqual('COMMUNITY_ACCESS_DENIED', failure.errorType);
            Assert.areEqual(403, failure.httpStatus);
            Assert.areEqual(0, Limits.getCallouts());
        }
    }
    @IsTest static void shouldDeriveBuilderLoginAndHonorExplicitOverride() {
        McpLightningOutConfig config = config();
        McpCommunityContext.testLoginUrl = 'https://example.my.site.com/portal/s/login';
        Assert.areEqual('https://example.my.site.com/portal', McpCommunityContext.authenticationBase(config));
        Assert.areEqual('https://example.my.site.com/portal', McpCommunityContext.resourceAuthenticationBase(config));
        config.communityAuthUrl = SITE_BASE + '/';
        Assert.areEqual(SITE_BASE, McpCommunityContext.authenticationBase(config), 'Explicit administrator override takes precedence.');
    }
    @IsTest static void shouldExchangeAgainstDerivedBuilderBase() {
        McpLightningOutConfig config = config(); jwtSettings();
        String base='https://example.my.site.com/portal';
        McpCommunityContext.testLoginUrl=base+'/s/login';
        Test.setMock(HttpCalloutMock.class,new CommunityMock(false,base));
        McpLightningOutService.BootstrapConfig result=McpLightningOutService.createBootstrapConfig(config);
        Assert.areEqual(base,McpLightningOutService.testJwtAudience);
        Assert.areEqual(base+'/secur/frontdoor.jsp?otp=fresh',result.frontdoorUrl);
        Assert.isNull(config.communityAuthUrl,'No URL override is needed for a standard Builder route.');
    }
    @IsTest static void shouldDeriveRootAndPrefixedStandardLoginUrls() {
        McpLightningOutConfig config = config();
        Map<String,String> routes = new Map<String,String>{
            'https://example.my.site.com/login'=>'https://example.my.site.com',
            'https://example.my.site.com/s/login'=>'https://example.my.site.com',
            'https://example.my.site.com/portal/login/'=>'https://example.my.site.com/portal',
            'https://example.my.site.com/portal/s/login/'=>'https://example.my.site.com/portal',
            'https://customers.example.com/support/s/login'=>'https://customers.example.com/support'
        };
        for (String login : routes.keySet()) {
            McpCommunityContext.testLoginUrl = login;
            Assert.areEqual(routes.get(login), McpCommunityContext.authenticationBase(config));
        }
    }
    @IsTest static void shouldRequireOverrideForCustomLoginRoutes() {
        McpLightningOutConfig config = config();
        McpCommunityContext.testLoginUrl = 'https://example.my.site.com/portal/custom-sign-in';
        try {
            McpCommunityContext.authenticationBase(config);
            Assert.fail('Do not guess a base from a custom login route');
        } catch (McpProtocolException failure) {
            Assert.areEqual('COMMUNITY_CONFIGURATION_ERROR', failure.errorType);
        }
        config.communityAuthUrl = SITE_BASE + '/';
        Assert.areEqual(SITE_BASE, McpCommunityContext.authenticationBase(config));
    }
    @IsTest static void shouldRejectUnsafeDerivedUrlsAndInvalidOverrideWithoutFallback() {
        McpLightningOutConfig config = config();
        for (String login : new List<String>{
            'http://example.my.site.com/portal/login',
            'https://user:pass@example.my.site.com/portal/login',
            'https://example.my.site.com:8443/portal/s/login',
            'https://example.my.site.com/../portal/login',
            'https://example.my.site.com/portal%2fother/s/login'}) {
            McpCommunityContext.testLoginUrl=login;
            try {
                McpCommunityContext.authenticationBase(config); Assert.fail('Unsafe derived base accepted');
            } catch (McpProtocolException failure) {
                Assert.areEqual('COMMUNITY_CONFIGURATION_ERROR', failure.errorType);
            }
        }
        McpCommunityContext.testLoginUrl=SITE_BASE+'/login';
        config.communityAuthUrl='http://example.my.site.com/portal';
        try {
            McpCommunityContext.authenticationBase(config); Assert.fail('Invalid override must not fall back to derivation');
        } catch (McpProtocolException failure) {
            Assert.areEqual('COMMUNITY_CONFIGURATION_ERROR', failure.errorType);
        }
        Assert.areEqual(0, Limits.getCallouts(), 'Invalid routing must fail before any credential exchange.');
    }
    @IsTest static void shouldRejectInvalidIdsAndUnsafeBases() {
        McpLightningOutConfig config = config();
        config.communityId = '005000000000001';
        try {
            McpCommunityContext.authenticationBase(config); Assert.fail('Wrong object ID');
        } catch (McpProtocolException failure) { Assert.areEqual('COMMUNITY_CONFIGURATION_ERROR', failure.errorType); }
        for (String base : new List<String>{'http://example.my.site.com/site','https://user:pass@example.my.site.com/site',
            SITE_BASE+'?token=secret',SITE_BASE+'#fragment','https://example.my.site.com:8443/site',SITE_BASE+'/../other',SITE_BASE+'/%2e%2e'}) {
            try {
                McpCommunityContext.validateBase(base); Assert.fail('Unsafe base accepted');
            } catch (McpProtocolException failure) { Assert.areEqual('COMMUNITY_CONFIGURATION_ERROR', failure.errorType); }
        }
    }
    @IsTest static void shouldRejectOverrideWithoutCommunityId() {
        McpLightningOutConfig config = new McpLightningOutConfig();
        Assert.isNull(McpCommunityContext.authenticationBase(config));
        config.communityAuthUrl = SITE_BASE;
        try {
            McpCommunityContext.authenticationBase(config); Assert.fail('Missing Network ID');
        } catch (McpProtocolException failure) { Assert.areEqual('COMMUNITY_CONFIGURATION_ERROR', failure.errorType); }
    }
    @IsTest static void shouldIncludeOnlySiteOriginInCsp() {
        McpLightningOutConfig config = config();
        McpCommunityContext.testIsMember = false; // Discovery must not require membership or mint tokens.
        Map<String,Object> metadata = McpResourceRegistry.resourceMetadata('https://example.my.salesforce.com','https://example.lightning.force.com',config);
        Map<String,Object> csp = (Map<String,Object>)((Map<String,Object>)metadata.get('ui')).get('csp');
        for (String directive : new List<String>{'connectDomains','resourceDomains','frameDomains'}) {
            List<String> domains = (List<String>)csp.get(directive);
            Assert.isTrue(domains.contains('https://example.my.site.com'));
            Assert.isFalse(domains.contains(SITE_BASE));
        }
        Assert.areEqual(0, Limits.getCallouts());
    }
    @IsTest static void shouldResolvePerToolFieldsFromMetadata() {
        McpCollectionTestData.useCollection(new Set<String>{'community_tool'});
        McpLightningOutConfig.testRecords = new List<MCP_App_Bridge_LO2_Config__mdt>{new MCP_App_Bridge_LO2_Config__mdt(
            DeveloperName='community_tool', Community_Site_Prefix__c='/portal', Community_Id__c='0DB000000000001', Community_Auth_Url__c=SITE_BASE,
            ECA_Consumer_Key__c='site-key', ECA_Certificate_Name__c='SiteCertificate')};
        McpLightningOutConfig config = McpLightningOutConfig.listEnabled()[0];
        Assert.areEqual('0DB000000000001', config.communityId);
        Assert.areEqual(SITE_BASE, config.communityAuthUrl);
        Assert.areEqual('/portal', config.communitySitePrefix);
        Assert.areEqual('site-key', config.ecaConsumerKey);
        Assert.areEqual('SiteCertificate', config.ecaCertificateName);
    }
    @IsTest static void shouldUseCompleteToolCredentialOverride() {
        McpLightningOutConfig config = config();
        config.ecaConsumerKey = 'site-key';
        config.ecaCertificateName = 'SiteCertificate';
        jwtSettings();
        Test.setMock(HttpCalloutMock.class, new CommunityMock(false));
        McpLightningOutService.createBootstrapConfig(config);
        Assert.areEqual('site-key', McpLightningOutService.testJwtIssuer);
        Assert.areEqual('core-key', McpBridgeCoreConfig.get().ecaConsumerKey, 'Override must not mutate core settings');
    }
    @IsTest static void shouldAcceptOnlyExpectedCommunityVisualforcePath() {
        String base = 'https://example.my.site.com/portal';
        String frontdoor = base+'vforcesite/secur/frontdoor.jsp?otp=fresh';
        McpLightningOutService.validateFrontdoorUrl(frontdoor, base, true);
        McpLightningOutService.validateFrontdoorUrl('https://example.my.site.com/vforcesite/secur/frontdoor.jsp?otp=fresh', 'https://example.my.site.com', true);
        McpLightningOutService.validateFrontdoorUrl(SITE_BASE+'/secur/frontdoor.jsp?otp=fresh', SITE_BASE, true);
        for (String invalid : new List<String>{
            'https://example.my.site.com/othervforcesite/secur/frontdoor.jsp?otp=fresh',
            'https://attacker.example/portalvforcesite/secur/frontdoor.jsp?otp=fresh',
            base+'vforcesite/secur/frontdoor.jsp?otp=',
            base+'vforcesite/nested/secur/frontdoor.jsp?otp=fresh'}) {
            try {
                McpLightningOutService.validateFrontdoorUrl(invalid, base, true);
                Assert.fail('Unexpected community frontdoor accepted');
            } catch (McpProtocolException failure) {
                Assert.areEqual('UI_SESSION_INVALID_FRONTDOOR', failure.errorType);
            }
        }
        try {
            McpLightningOutService.validateFrontdoorUrl(frontdoor, base, false);
            Assert.fail('Org context must not allow a community path variant');
        } catch (McpProtocolException failure) {
            Assert.areEqual('UI_SESSION_INVALID_FRONTDOOR', failure.errorType);
        }
    }
    @IsTest static void shouldValidateRuntimePrefixIndependentlyOfAuthentication() {
        McpLightningOutConfig config = config();
        for (String invalid : new List<String>{'portal','//example.com','/../portal','/portal?x=y','/portal#fragment','/portal%2fother'}) {
            config.communitySitePrefix = invalid;
            try {
                McpLightningOutService.configuredSitePrefix(config);
                Assert.fail('Invalid prefix accepted');
            } catch (McpProtocolException failure) {
                Assert.areEqual('COMMUNITY_CONFIGURATION_ERROR', failure.errorType);
            }
        }
        config.communitySitePrefix = '/';
        Assert.areEqual('/', McpLightningOutService.configuredSitePrefix(config));
        config.communitySitePrefix = ' /portal ';
        Assert.areEqual('/portal', McpLightningOutService.configuredSitePrefix(config));
        config.communitySitePrefix = null;
        Assert.isNull(McpLightningOutService.configuredSitePrefix(config));
        config.communityId = null;
        config.communitySitePrefix = '/portal';
        try {
            McpLightningOutService.configuredSitePrefix(config); Assert.fail('Prefix without community');
        } catch (McpProtocolException failure) {
            Assert.areEqual('COMMUNITY_CONFIGURATION_ERROR', failure.errorType);
        }
    }
    @IsTest static void shouldRejectMalformedFrontdoorTokensAndOrigins() {
        for (String url : new List<String>{
            SITE_BASE+'/secur/frontdoor.jsp?nototp=value',
            SITE_BASE+'/secur/frontdoor.jsp?otp=',
            SITE_BASE+'/secur/frontdoor.jsp?otp=token#fragment',
            'https://attacker.example/lo2vforcesite/secur/frontdoor.jsp?otp=token',
            SITE_BASE+'/nested/secur/frontdoor.jsp?otp=token'}) {
            try {
                McpLightningOutService.validateFrontdoorUrl(url, SITE_BASE);
                Assert.fail('Invalid frontdoor accepted');
            } catch (McpProtocolException failure) {
                Assert.areEqual('UI_SESSION_INVALID_FRONTDOOR', failure.errorType);
            }
        }
        McpLightningOutService.validateFrontdoorUrl(SITE_BASE+'/secur/frontdoor.jsp?other=value&otp=token', SITE_BASE);
    }
    @IsTest static void shouldRejectPartialToolOverrideWithoutMixingCoreCredentials() {
        McpLightningOutConfig config = config(); jwtSettings();
        config.ecaConsumerKey = 'site-key';
        try {
            McpLightningOutService.createBootstrapConfig(config); Assert.fail('Partial override');
        } catch (McpProtocolException failure) {
            Assert.areEqual('JWT_CONFIGURATION_ERROR', failure.errorType);
            Assert.areEqual(0, Limits.getCallouts());
        }
    }
}
