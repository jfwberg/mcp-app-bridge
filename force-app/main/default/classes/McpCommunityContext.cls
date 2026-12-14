/** Derives site authentication from the configured Network, with an optional administrator override. */
public with sharing class McpCommunityContext {
    @TestVisible private static String testLoginUrl;
    @TestVisible private static Boolean testIsMember;

    /**
     * Resolves bootstrap context after checking current-user membership.
     * @param config Administrator-selected tool configuration
     * @return Exact site authentication base, or null for org tools
     */
    public static String authenticationBase(McpLightningOutConfig config) {
        String networkId = configuredNetworkId(config);
        if (networkId == null) {
            return null;
        }
        requireMembership(networkId);
        return resolveBase(config, networkId);
    }

    /**
     * Resolves public site context for resource CSP without minting a credential.
     * @param config Administrator-selected tool configuration
     * @return Exact site authentication base, or null for org tools
     */
    public static String resourceAuthenticationBase(McpLightningOutConfig config) {
        String networkId = configuredNetworkId(config);
        return networkId == null ? null : resolveBase(config, networkId);
    }

    private static String configuredNetworkId(McpLightningOutConfig config) {
        if (String.isBlank(config.communityId)) {
            if (String.isNotBlank(config.communityAuthUrl)) {
                failConfiguration();
            }
            return null;
        }
        String networkId = config.communityId.trim();
        if (!Pattern.matches('^0DB[A-Za-z0-9]{12}([A-Za-z0-9]{3})?$', networkId)) {
            failConfiguration();
        }
        return networkId;
    }

    private static void requireMembership(String networkId) {
        Boolean isMember;
        try {
            // Only the caller's own membership is inspected, never business records.
            // Dynamic SOQL keeps package installation independent of Digital Experiences.
            Id callerId = UserInfo.getUserId();
            isMember = Test.isRunningTest() && testIsMember != null
                ? testIsMember
                : !Database.query('SELECT Id FROM NetworkMember WHERE NetworkId = :networkId AND MemberId = :callerId LIMIT 1').isEmpty();
        } catch (Exception lookupFailure) {
            failConfiguration();
        }
        if (!isMember) {
            throw new McpProtocolException(-32603, 403,
                'The current user is not a member of the configured community.', 'COMMUNITY_ACCESS_DENIED');
        }
    }

    private static String resolveBase(McpLightningOutConfig config, String networkId) {
        if (String.isNotBlank(config.communityAuthUrl)) {
            return validateBase(config.communityAuthUrl);
        }
        try {
            String loginUrl = Test.isRunningTest() && testLoginUrl != null ? testLoginUrl : Network.getLoginUrl(networkId);
            if (String.isBlank(loginUrl)) {
                failConfiguration();
            }
            Url login = new Url(loginUrl);
            String path = login.getPath().removeEnd('/');
            // Preserve Salesforce's community host and prefix, removing only known login routes.
            // Custom login paths remain ambiguous and require the administrator override.
            String loginSuffix = path.endsWith('/s/login') ? '/s/login' : '/login';
            if (!path.endsWith(loginSuffix)) {
                failConfiguration();
            }
            return validateBase(login.getProtocol() + '://' + login.getAuthority() + path.removeEnd(loginSuffix));
        } catch (Exception invalidLogin) {
            failConfiguration();
        }
        return null;
    }

    @TestVisible private static String validateBase(String base) {
        try {
            Url parsed = new Url(base.trim().removeEnd('/'));
            // This is subscriber-controlled configuration, never a tool argument or header.
            if (!hasSafeAuthority(parsed) || !hasSafePath(parsed)) {
                failConfiguration();
            }
            return parsed.toExternalForm().removeEnd('/');
        } catch (Exception invalidUrl) {
            failConfiguration();
        }
        return null;
    }

    private static Boolean hasSafeAuthority(Url parsed) {
        return parsed.getProtocol() == 'https' && String.isNotBlank(parsed.getHost())
            && parsed.getUserInfo() == null && (parsed.getPort() == -1 || parsed.getPort() == 443);
    }

    private static Boolean hasSafePath(Url parsed) {
        return parsed.getQuery() == null && parsed.getRef() == null && !parsed.getPath().contains('..')
            && !parsed.getPath().contains('%') && !parsed.getPath().contains('//');
    }

    /**
     * Extracts an origin for CSP; the authentication path must not appear in CSP domains.
     * @param base Validated absolute URL
     * @return HTTPS origin
     */
    public static String origin(String base) {
        Url parsed = new Url(base);
        return parsed.getProtocol() + '://' + parsed.getAuthority();
    }

    private static void failConfiguration() {
        throw new McpProtocolException(-32603, 503,
            'Community authentication is not configured correctly. Verify the Community ID. If its authentication base cannot be derived, set Community Auth Base URL Override to the verified HTTPS site base.',
            'COMMUNITY_CONFIGURATION_ERROR');
    }
}
