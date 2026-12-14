/**
 * @author      Justus van den Berg (jfwberg@gmail.com)
 * @date        November 2026
 * @description An example of using the metadata API WSDL methods to create a
 *              Salesforce example connection using the generic JWT Bearer provider.
 * @package     Lightweight SOAP Util 0.6 - /packaging/installPackage.apexp?p0=04tP3000002MGbFIAW
 *
 * @note        !! ONLY USE IN SANDBOXES AND NEVER USE THIS IN PRODUCTION OR FULL SANDBOX     !!
 *              !! SPEAK WITH YOUR SECURITY EXPERTS ON HOW TO SECURELY IMPLEMENT             !!
 *
 * @Steps       01 - Create Certificate metadata
 *              02 - Create PermissionSet metadata
 *              03 - Create RemoteSiteSetting metadata
 *              04 - Read Certificate metadata content for use in the External Client App
 *              05 - Create ExternalClientApplication metadata
 *              06 - Create ExtlClntAppConfigurablePolicies metadata
 *              07 - Create ExtlClntAppOauthSettings metadata
 *              08 - Create ExtlClntAppGlobalOauthSettings metadata
 *              09 - Create ExtlClntAppOauthConfigurablePolicies metadata
 *              16 - Assign the permission sets to the running user
 *              17 - Email org details to a recipient
 */
// App settings
String appName          = 'MCP_App_Bridge';
String appLabel         = 'MCP App Bridge';

// Postfix Settings
String apiPostfix       = 'Api';
String frontdoorPostfix = 'Frontdoor';

// Metadata name and label settings
String apiAppName        = appName  + '_' + apiPostfix;
String apiAppLabel       = appLabel + ' ' + apiPostfix;
String frontdoorAppName  = appName  + '_' + frontdoorPostfix;
String frontdoorAppLabel = appLabel + ' ' + frontdoorPostfix;

// Namespace Settings
String appNamespace     = ([SELECT NamespacePrefix FROM Organization LIMIT 1]?.NamespacePrefix);
String fullAppNamespace = (String.isNotBlank(appNamespace)) ? appNamespace + '__' : '';

// URL Generation
String orgDomainUrl             = Url.getOrgDomainUrl().toExternalForm();
String myDomainPrefix           = orgDomainUrl.substringBefore('.');
String siteDomainUrl            = orgDomainUrl.replace('.my.salesforce.com','.my.site.com');

// ECA Settings
String apiCallbackUrl           = 'https://headless-tester.jsts.dev/oauth/callback';
String frontdoorCallbackUrl     = orgDomainUrl + '/services/oauth2/callback';

// Org Tpe Settings
Boolean isSandbox   = [SELECT IsSandbox FROM Organization LIMIT 1]?.IsSandbox ?? false;

// OOTB Permission Sets
String mabUserPermSetName  = 'MCPAppBridge';
String mabDemosPermSetName = 'MCPAppBridgeDemos';

// User Settings
String orgId        = UserInfo.getOrganizationId();
String userId       = UserInfo.getUserId();
String userName     = UserInfo.getUserName();
String userEmail    = UserInfo.getUserEmail();

// Certificate Settings
String certExpDate  = Datetime.now().addYears(2).format('yyyy-MM-dd\'T\'HH:mm:ss.SSS\'Z\'').toString();

// Output for the CRUD Results
String mdtCrudResultString = 'FULLNAME: {0} :: TYPE: {1} :: CREATED: {2} :: SUCCESS: {3} :: ERROR MESSAGE: {4}\\n';

// Temporary variables
String apiCertificateContent;
String frontdoorCertificateContent;
String apiPermSetId;
String frontdoorPermSetId;
String apiConsumerKey;
String frontdoorConsumerKey;
String mabUserPermSetId;
String mabDemosPermSetId;

// Variable to hold different message types
String[] errorMessages   = new String[]{};
String[] resultMessages  = new String[]{};
String[] mdtCrudMessages = new String[]{};

/**
 * 01 - CREATE CERTIFICATE METADATA
 */
try {
    XmlStreamReader xsr = new soap.MdtWsdl('upsertMetadata')
        .addCredMetadata(
            'Certificate',
            new Map<String,Object>{
                'fullName'             => apiAppName,
                'caSigned'             => false,
                'expirationDate'       => certExpDate,
                'keySize'              => 4096,
                'privateKeyExportable' => true,
                'masterLabel'          => apiAppLabel
            }
        )
        .addCredMetadata(
            'Certificate',
            new Map<String,Object>{
                'fullName'             => frontdoorAppName,
                'caSigned'             => false,
                'expirationDate'       => certExpDate,
                'keySize'              => 4096,
                'privateKeyExportable' => true,
                'masterLabel'          => frontdoorAppLabel
            }
        )
        .getXsr()
    ;

    for(soap.Util.MdtCrudResult result : soap.Util.handleMdtCrudResponse(xsr, 'Certificate')){
        mdtCrudMessages.add(logMdtCrudResult(result));
    }

}catch(soap.Wsdl.SoapApiException e){
    errorMessages.add(e.getMessage());
}


/**
 * 02 - CREATE PERMISSION SET METADATA
 */
try{
    XmlStreamReader xsr = new soap.MdtWsdl('upsertMetadata')
        .addCredMetadata(
            'PermissionSet',
            new Map<String,Object>{
                'fullName'      => apiAppName,
                'label'         => apiAppLabel,
                'description'   => 'Provides access to the ' + apiAppLabel       + ' External Client App'
            }
        )
        .addCredMetadata(
            'PermissionSet',
            new Map<String,Object>{
                'fullName'      => frontdoorAppName,
                'label'         => frontdoorAppLabel,
                'description'   => 'Provides access to the ' + frontdoorAppLabel + ' External Client App'
            }
        )
        .getXsr()
    ;

    for(soap.Util.MdtCrudResult result : soap.Util.handleMdtCrudResponse(xsr, 'PermissionSet')){
        mdtCrudMessages.add(logMdtCrudResult(result));
    }

}catch(soap.Wsdl.SoapApiException e){
    errorMessages.add(e.getMessage());
}


/**
 * 03 - CREATE REMOTE SITE SETTING METADATA
 */
try{
    XmlStreamReader xsr = new soap.MdtWsdl('upsertMetadata')
        .addCredMetadata(
            'RemoteSiteSetting',
            new Map<String,Object>{
                'fullName'                  => appName  + '_My_Domain_Url',
                'description'               => appLabel + ' My Domain URL',
                'disableProtocolSecurity'   => false,
                'isActive'                  => true,
                'url'                       => orgDomainUrl
            }
        )
        .addCredMetadata(
            'RemoteSiteSetting',
            new Map<String,Object>{
                'fullName'                  => appName  + '_Site_Url',
                'description'               => appLabel + ' Site URL',
                'disableProtocolSecurity'   => false,
                'isActive'                  => true,
                'url'                       => siteDomainUrl
            }
        )
        .getXsr()
    ;

    for(soap.Util.MdtCrudResult result : soap.Util.handleMdtCrudResponse(xsr, 'RemoteSiteSetting')){
        mdtCrudMessages.add(logMdtCrudResult(result));
    }

}catch(soap.Wsdl.SoapApiException e){
    errorMessages.add(e.getMessage());
}


/**
 * 04 - READ THE CERTIFICATE METADATA TO GET THE CERTIFICATE DATA
 */
try{
    XmlStreamReader frontdoorXsr = new soap.MdtWsdl('readMetadata')
        .setItemMetadataType('Certificate')
        .addItemMetadataFullName(frontdoorAppName)
        .getXsr()
    ;

    frontdoorCertificateContent = soap.Util.readSingleValue(frontdoorXsr, 'content');

    logResult('FRONTDOOR CERTIFICATE CONTENT LENGHT', frontdoorCertificateContent?.length()?.toString());

}catch(soap.Wsdl.SoapApiException e){
    errorMessages.add(e.getMessage());
}


/**
 * 05 - CREATE EXTERNAL CLIENT APP METADATA
 */
try{
    XmlStreamReader xsr = new soap.MdtWsdl('upsertMetadata')
        .addCredMetadata(
            'ExternalClientApplication',
            new Map<String,Object>{
                'fullName'              => apiAppName,
                'label'                 => apiAppLabel,
                'description'           => apiAppLabel + ' API Connection',
                'contactEmail'          => userEmail,
                'distributionState'     => 'Local',
                'orgScopedExternalApp'  => orgId + ':' + apiAppName
            }
        )
        .addCredMetadata(
            'ExternalClientApplication',
            new Map<String,Object>{
                'fullName'              => frontdoorAppName,
                'label'                 => frontdoorAppLabel,
                'description'           => frontdoorAppLabel + ' Frontdoor Connection',
                'contactEmail'          => userEmail,
                'distributionState'     => 'Local',
                'orgScopedExternalApp'  => orgId + ':' + frontdoorAppName
            }
        )
        .getXsr()
    ;

    for(soap.Util.MdtCrudResult result : soap.Util.handleMdtCrudResponse(xsr, 'ExternalClientApplication')){
        mdtCrudMessages.add(logMdtCrudResult(result));
    }

}catch(soap.Wsdl.SoapApiException e){
    errorMessages.add(e.getMessage());
}


/**
 * 06 - CREATE EXTL_CLNT_APP_CONFIGURABLE_POLICIES
 */
try{
    XmlStreamReader xsr = new soap.MdtWsdl('upsertMetadata')
        .addCredMetadata(
            'ExtlClntAppConfigurablePolicies',
            new Map<String,Object>{
                'fullName'                  => apiAppName + '_plcy',
                'label'                     => apiAppName + '_plcy',
                'externalClientApplication' => apiAppName,
                'isEnabled'                 => true,
                'isOauthPluginEnabled'      => true
            }
        )
        .addCredMetadata(
            'ExtlClntAppConfigurablePolicies',
            new Map<String,Object>{
                'fullName'                  => frontdoorAppName + '_plcy',
                'label'                     => frontdoorAppName + '_plcy',
                'externalClientApplication' => frontdoorAppName,
                'isEnabled'                 => true,
                'isOauthPluginEnabled'      => true
            }
        )
        .getXsr()
    ;

    for(soap.Util.MdtCrudResult result : soap.Util.handleMdtCrudResponse(xsr, 'ExtlClntAppConfigurablePolicies')){
        mdtCrudMessages.add(logMdtCrudResult(result));
    }

}catch(soap.Wsdl.SoapApiException e){
    errorMessages.add(e.getMessage());
}


/**
 * 07 - CREATE EXTL_CLNT_APP_OAUTH_SETTINGS
 */
try{
    XmlStreamReader xsr = new soap.MdtWsdl('upsertMetadata')
        .addCredMetadata(
            'ExtlClntAppOauthSettings',
            new Map<String,Object>{
                'fullName'                  => apiAppName + '_oauth',
                'commaSeparatedOauthScopes' => 'Api,RefreshToken',
                'externalClientApplication' => apiAppName,
                'isFirstPartyAppEnabled'    => false,
                'label'                     => apiAppName + '_oauth'
            }
        )
        .addCredMetadata(
            'ExtlClntAppOauthSettings',
            new Map<String,Object>{
                'fullName'                  => frontdoorAppName + '_oauth',
                'commaSeparatedOauthScopes' => 'Web,RefreshToken',
                'externalClientApplication' => frontdoorAppName,
                'isFirstPartyAppEnabled'    => false,
                'label'                     => frontdoorAppName + '_oauth'
            }
        )
        .getXsr()
    ;

    for(soap.Util.MdtCrudResult result : soap.Util.handleMdtCrudResponse(xsr, 'ExtlClntAppOauthSettings')){
        mdtCrudMessages.add(logMdtCrudResult(result));
    }

}catch(soap.Wsdl.SoapApiException e){
    errorMessages.add(e.getMessage());
}


/**
 * 08 - CREATE EXTL_CLNT_APP_GLOBAL_OAUTH_SETTINGS
 */
try{
    XmlStreamReader xsr = new soap.MdtWsdl('upsertMetadata')
        .addCredMetadata(
            'ExtlClntAppGlobalOauthSettings',
            new Map<String,Object>{
                'fullName'                          => apiAppName + '_glbloauth',
                'label'                             => apiAppName + '_glbloauth',
                'callbackUrl'                       => apiCallbackUrl,
                'externalClientApplication'         => apiAppName,
                'isClientCredentialsFlowEnabled'    => false,
                'isCodeCredFlowEnabled'             => false,
                'isCodeCredPostOnly'                => false,
                'isConsumerSecretOptional'          => false,
                'isDeviceFlowEnabled'               => false,
                'isIntrospectAllTokens'             => false,
                'isNamedUserJwtEnabled'             => true,
                'isPkceRequired'                    => true,
                'isRefreshTokenRotationEnabled'     => true,
                'isSecretRequiredForRefreshToken'   => true,
                'isSecretRequiredForTokenExchange'  => true,
                'isTokenExchangeEnabled'            => false,
                'shouldRotateConsumerKey'           => false,
                'shouldRotateConsumerSecret'        => false,
                'isDPopEnabled'                     => false
            }
        )
        .addCredMetadata(
            'ExtlClntAppGlobalOauthSettings',
            new Map<String,Object>{
                'fullName'                          => frontdoorAppName + '_glbloauth',
                'label'                             => frontdoorAppName + '_glbloauth',
                'callbackUrl'                       => frontdoorCallbackUrl,
                'certificate'                       => frontdoorCertificateContent,
                'externalClientApplication'         => frontdoorAppName,
                'isClientCredentialsFlowEnabled'    => false,
                'isCodeCredFlowEnabled'             => false,
                'isCodeCredPostOnly'                => false,
                'isConsumerSecretOptional'          => false,
                'isDeviceFlowEnabled'               => false,
                'isIntrospectAllTokens'             => false,
                'isNamedUserJwtEnabled'             => true,
                'isPkceRequired'                    => true,
                'isRefreshTokenRotationEnabled'     => false,
                'isSecretRequiredForRefreshToken'   => true,
                'isSecretRequiredForTokenExchange'  => true,
                'isTokenExchangeEnabled'            => false,
                'shouldRotateConsumerKey'           => false,
                'shouldRotateConsumerSecret'        => false,
                'isDPopEnabled'                     => false
            }
        )
        .getXsr()
    ;

    for(soap.Util.MdtCrudResult result : soap.Util.handleMdtCrudResponse(xsr, 'ExtlClntAppGlobalOauthSettings')){
        mdtCrudMessages.add(logMdtCrudResult(result));
    }

}catch(soap.Wsdl.SoapApiException e){
    errorMessages.add(e.getMessage());
}


/**
 * 09 - CREATE EXTL_CLNT_APP_OAUTH_CONFIGURABLE_POLICIES
 */
try{
    XmlStreamReader xsr = new soap.MdtWsdl('upsertMetadata')
        .addCredMetadata(
            'ExtlClntAppOauthConfigurablePolicies',
            new Map<String,Object>{
                'fullName'                          => apiAppName + '_oauthPlcy',
                'label'                             => apiAppName + '_oauthPlcy',
                'externalClientApplication'         => apiAppName,
                'commaSeparatedPermissionSet'       => apiAppName,
                'ipRelaxationPolicyType'            => 'Enforce',
                'isClientCredentialsFlowEnabled'    => false,
                'isGuestCodeCredFlowEnabled'        => false,
                'isTokenExchangeFlowEnabled'        => false,
                'permittedUsersPolicyType'          => 'AdminApprovedPreAuthorized',
                'refreshTokenPolicyType'            => 'SpecificLifetime',
                'refreshTokenValidityPeriod'        => '365',
                'refreshTokenValidityUnit'          => 'Days',
                'requiredSessionLevel'              => 'STANDARD'
            }
        )
        .addCredMetadata(
            'ExtlClntAppOauthConfigurablePolicies',
            new Map<String,Object>{
                'fullName'                          => frontdoorAppName + '_oauthPlcy',
                'label'                             => frontdoorAppName + '_oauthPlcy',
                'externalClientApplication'         => frontdoorAppName,
                'commaSeparatedPermissionSet'       => frontdoorAppName,
                'ipRelaxationPolicyType'            => 'Enforce',
                'isClientCredentialsFlowEnabled'    => false,
                'isGuestCodeCredFlowEnabled'        => false,
                'isTokenExchangeFlowEnabled'        => false,
                'permittedUsersPolicyType'          => 'AdminApprovedPreAuthorized',
                'refreshTokenPolicyType'            => 'SpecificLifetime',
                'refreshTokenValidityPeriod'        => '365',
                'refreshTokenValidityUnit'          => 'Days',
                'requiredSessionLevel'              => 'STANDARD'
            }
        )
        .getXsr()
    ;

    for(soap.Util.MdtCrudResult result : soap.Util.handleMdtCrudResponse(xsr, 'ExtlClntAppOauthConfigurablePolicies')){
        mdtCrudMessages.add(logMdtCrudResult(result));
    }

}catch(soap.Wsdl.SoapApiException e){
    errorMessages.add(e.getMessage());
}


/**
 * 10 - READ THE CONSUMER KEY TO BE USED IN THE NAMED CREDENTIAL
 */
try{
    XmlStreamReader apiXsr = new soap.MdtWsdl('readMetadata')
        .setItemMetadataType('ExtlClntAppGlobalOauthSettings')
        .addItemMetadataFullName(apiAppName + '_glbloauth')
        .getXsr()
    ;

    XmlStreamReader frontdoorXsr = new soap.MdtWsdl('readMetadata')
        .setItemMetadataType('ExtlClntAppGlobalOauthSettings')
        .addItemMetadataFullName(frontdoorAppName + '_glbloauth')
        .getXsr()
    ;

    apiConsumerKey       = soap.Util.readSingleValue(apiXsr,       'consumerKey');
    frontdoorConsumerKey = soap.Util.readSingleValue(frontdoorXsr, 'consumerKey');

}catch(soap.Wsdl.SoapApiException e){
    errorMessages.add(e.getMessage());
}


/**
 * 11 - ASSIGN PERMISSION SET
 */
try{
    apiPermSetId       = [SELECT Id FROM PermissionSet WHERE Name = :apiAppName          LIMIT 1].Id;
    frontdoorPermSetId = [SELECT Id FROM PermissionSet WHERE Name = :frontdoorAppName    LIMIT 1].Id;
    mabUserPermSetId   = [SELECT Id FROM PermissionSet WHERE Name = :mabUserPermSetName  LIMIT 1].Id;
    mabDemosPermSetId  = [SELECT Id FROM PermissionSet WHERE Name = :mabDemosPermSetName LIMIT 1].Id;

    // Assign the permission set if it is not already assigned
    if([SELECT Id FROM PermissionSetAssignment WHERE PermissionSetId = :apiPermSetId AND AssigneeId = :userId LIMIT 1]?.Id == null){
        insert new PermissionSetAssignment(
            AssigneeId      = userId,
            PermissionSetId = apiPermSetId
        );
    }

    // Assign the permission set if it is not already assigned
    if([SELECT Id FROM PermissionSetAssignment WHERE PermissionSetId = :frontdoorPermSetId AND AssigneeId = :userId LIMIT 1]?.Id == null){
        insert new PermissionSetAssignment(
            AssigneeId      = userId,
            PermissionSetId = frontdoorPermSetId
        );

    }

    // Assign the permission set if it is not already assigned
    if([SELECT Id FROM PermissionSetAssignment WHERE PermissionSetId = :mabUserPermSetId AND AssigneeId = :userId LIMIT 1]?.Id == null){
        insert new PermissionSetAssignment(
            AssigneeId      = userId,
            PermissionSetId = mabUserPermSetId
        );

    }

    // Assign the permission set if it is not already assigned
    if([SELECT Id FROM PermissionSetAssignment WHERE PermissionSetId = :mabDemosPermSetId AND AssigneeId = :userId LIMIT 1]?.Id == null){
        insert new PermissionSetAssignment(
            AssigneeId      = userId,
            PermissionSetId = mabDemosPermSetId
        );

    }
}catch(Exception e){
    errorMessages.add(e.getMessage());
}


/**
 * 17 - SEND AND EMAIL TO THE ADMIN TO NOTIFY A NEW ORG IS READY FOR CONNECTION
 */
try{
    // Start the output on a new line for the debug log readability
    String output = '\n';

    // Add nice outputs
    logResult('',                               '\n');
    logResult('ORG DOMAIN URL',                 orgDomainUrl);
    logResult('USER ID' ,                       userId);
    logResult('USER NAME' ,                     userName);
    logResult('API        PERMISSION SET ID' ,  apiPermSetId);
    logResult('FRONTDOOR  PERMISSION SET ID' ,   frontdoorPermSetId);
    logResult('MAB USER   PERMISSION SET ID' ,  mabUserPermSetId);
    logResult('MAB DEMOES PERMISSION SET ID' ,   mabDemosPermSetId);

    // Create the email body
    output+= 'RESULT MESSAGES\n';
    output+= String.join(resultMessages,'\n').removeEnd('\n');
    output+= '\n\n';
    output+= 'METADATA CRUD MESSAGES\n';
    output+= String.join(mdtCrudMessages,'\n').removeEnd('\n');
    output+= '\n\n';
    output+= 'ERROR MESSAGES\n';
    output+= String.join(errorMessages,'\n').removeEnd('\n');

    // Output to the debug log so we can see what happens
    System.debug(output);

}catch(Exception e){
    System.debug('Email error: ' + e.getMessage());
}


private static String logMdtCrudResult(soap.Util.MdtCrudResult result){
    return String.format(
        mdtCrudResultString,
        new Object[]{result.fullname.rightPad(34), result.type.rightpad(36), result.created, result.success, result.errorMessage}
    );
}

private static void logResult(String key, String value){
    resultMessages.add(key?.rightPad(44) + ' :: ' + value);
}
