/*
- Add second ECA
- Add remote site setting for for the site URL
- Split in 2, a
- MCP_App_Bridge_Community_Site_URL
- MCP App Bridge For Communities LO2 App --> In second iteration
*/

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
 *              10 - Read the External Client App and extract the Consumer Key
 *              11 - Create External Credential
 *              12 - Create NamedCredential
 *              13 - Update the permission set with external credential principal access
 *              14 - Create Lightning Out App
 *              15 - Fetch Lightning Out App Id
 *              15 - Create Whitelist Iframe Url Session Settings
 *              16 - Assign the permission set to the running user
 *              17 - Email org details to a recipient 
 */
// App settings
String appName      = 'MCP_App_Bridge';
String appLabel     = 'MCP App Bridge';

// Required for namespaced Scratch Orgs
String appNamespace     = ([SELECT NamespacePrefix FROM Organization LIMIT 1]?.NamespacePrefix);
String fullAppNamespace = (String.isNotBlank(appNamespace)) ? appNamespace + '__' : '';

// URL Generation
String orgDomainUrl             = Url.getOrgDomainUrl().toExternalForm();
String myDomainPrefix           = orgDomainUrl.substringBefore('.');
String appUrlNamespacePostfix   = '--' + ((String.isNotBlank(appNamespace)) ? appNamespace : 'c');
String appDomainUrl             = orgDomainUrl.replace('.my.salesforce.com','.my.salesforce.app').replace(myDomainPrefix, myDomainPrefix + appUrlNamespacePostfix);


// Sandbox check for audience URL 
Boolean isSandbox   = [SELECT IsSandbox FROM Organization LIMIT 1]?.IsSandbox ?? false;

// User Details
String userId       = UserInfo.getUserId();
String userName     = UserInfo.getUserName();
String userEmail    = UserInfo.getUserEmail();
String permSetName  = appName + '_ECA';

// Password for the Scratch Org User
String  password    = EncodingUtil.convertToHex(Crypto.generateDigest('SHA1',Blob.valueOf(orgDomainUrl))).substring(18);
Boolean setPassword = true;

// Output for the CRUD Results
String mdtCrudResultString = 'FULLNAME: {0} :: TYPE: {1} :: CREATED: {2} :: SUCCESS: {3} :: ERROR MESSAGE: {4}\\n';

// Temporary variables
String permSetId;
String consumerKey;
String certificateContent;
String lightningOutAppId;

// Variable to hold different message types
String[] errorMessages   = new String[]{};
String[] resultMessages  = new String[]{};
String[] mdtCrudMessages = new String[]{};




/**
 * 01- CREATE THE CERTIFICATE TO BE USED BY THE CONNECTED APP
 */
try {
    XmlStreamReader xsr = new soap.MdtWsdl('upsertMetadata')
        .addCredMetadata(
            'Certificate',
            new Map<String,Object>{
                'fullName'             => appName,
                'caSigned'             => false,
                'expirationDate'       => Datetime.now().addYears(2).format('yyyy-MM-dd\'T\'HH:mm:ss.SSS\'Z\'').toString(),
                'keySize'              => 4096,
                'privateKeyExportable' => true,
                'masterLabel'          => appLabel
            }
        )
        .getXsr()
    ; 
    System.debug(xsr);

    for(soap.Util.MdtCrudResult result : soap.Util.handleMdtCrudResponse(xsr, 'Certificate')){
        mdtCrudMessages.add(logMdtCrudResult(result));
    }
    
}catch(soap.Wsdl.SoapApiException e){
    errorMessages.add(e.getMessage());
}


/**
 * 02 - CREATE THE PERMISSION SET
 */
try{
    XmlStreamReader xsr = new soap.MdtWsdl('upsertMetadata')
        .addCredMetadata(
            'PermissionSet',
            new Map<String,Object>{
                'fullName'      => appName  + '_ECA',
                'label'         => appLabel + ' ECA',
                'description'   => 'Provides access to the ' + appLabel + ' External Client App and Named Credential'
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
 * 03 - CREATE THE REMOTE SITE SETTING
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
    XmlStreamReader xsr = new soap.MdtWsdl('readMetadata')
        .setItemMetadataType('Certificate')
        .addItemMetadataFullName(appName)
        .getXsr()
    ;
    
    certificateContent = soap.Util.readSingleValue(xsr, 'content');
    
    logResult('CERTIFICATE CONTENT LENGHT', certificateContent?.length()?.toString());
    
}catch(soap.Wsdl.SoapApiException e){
    errorMessages.add(e.getMessage());
}


/**
 * 05 - CREATE EXTERNAL CLIENT APP
 */
try{
    XmlStreamReader xsr = new soap.MdtWsdl('upsertMetadata')
        .addCredMetadata(
            'ExternalClientApplication',
            new Map<String,Object>{
                'fullName'              => appName,
                'label'                 => appLabel,
                'description'           => 'External Client Application that connects to the "Home" Org.',
                'contactEmail'          => UserInfo.getUserEmail(),
                'distributionState'     => 'Local',
                'orgScopedExternalApp'  => UserInfo.getOrganizationId() + ':' + appName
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
                'fullName'                  => appName + '_plcy',
                'label'                     => appName + '_plcy',
                'externalClientApplication' => appName,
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
                'fullName'                  => appName + '_oauth',
                'commaSeparatedOauthScopes' => 'Api, Web, RefreshToken',
                'externalClientApplication' => appName,
                'isFirstPartyAppEnabled'    => false,
                'label'                     => appName + '_oauth'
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
                'fullName'                          => appName + '_glbloauth',
                'label'                             => appName + '_glbloauth',
                'callbackUrl'                       => orgDomainUrl + '/services/oauth2/callback\nhttps://headless-tester.jsts.dev/oauth/callback',
                'certificate'                       => certificateContent,
                'externalClientApplication'         => appName,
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
                'fullName'                          => appName + '_oauthPlcy',
                'label'                             => appName + '_oauthPlcy',
                'externalClientApplication'         => appName,
                'commaSeparatedPermissionSet'       => appName + '_ECA',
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
    XmlStreamReader xsr = new soap.MdtWsdl('readMetadata')
        .setItemMetadataType('ExtlClntAppGlobalOauthSettings')
        .addItemMetadataFullName(appName + '_glbloauth')
        .getXsr()
    ;

    consumerKey = soap.Util.readSingleValue(xsr, 'consumerKey');
   
}catch(soap.Wsdl.SoapApiException e){
    errorMessages.add(e.getMessage());
}


/**
 * 11 - CREATE EXTERNAL CREDENTIAL
 */
try{
    XmlStreamReader xsr = new soap.MdtWsdl('upsertMetadata')
        .addCredMetadata(
            'ExternalCredential',
            new Map<String,Object>{
                'fullName'               => appName,
                'label'                  => appLabel,
                'authenticationProtocol' => 'Oauth',
                'externalCredentialParameters' => new Object[]{
                    new Map<String,Object>{
                        'parameterGroup'  => 'DefaultGroup',
                        'parameterName'   => 'Oauth',
                        'parameterType'   => 'AuthProtocolVariant',
                        'parameterValue'  => 'JwtBearer'
                    },
                    new Map<String,Object>{
                        'parameterGroup'  => 'DefaultGroup',
                        'parameterName'   => 'AuthProviderUrl',
                        'parameterType'   => 'AuthProviderUrl',
                        'parameterValue'  => Url.getOrgDomainUrl().toExternalForm() + '/services/oauth2/token'
                    },
                    new Map<String,Object>{
                        'certificate'     => appName,
                        'parameterGroup'  => 'DefaultGroup',
                        'parameterName'   => 'SigningCertificate',
                        'parameterType'   => 'SigningCertificate'
                    },
                    new Map<String,Object>{
                        'description'     => 'Audience',
                        'parameterGroup'  => 'DefaultGroup',
                        'parameterName'   => 'aud',
                        'parameterType'   => 'JwtBodyClaim',
                        'parameterValue'  => isSandbox ? '"https://test.salesforce.com"' : '"https://login.salesforce.com"'
                    },
                    new Map<String,Object>{
                        'description'     => 'Subject',
                        'parameterGroup'  => 'DefaultGroup',
                        'parameterName'   => 'sub',
                        'parameterType'   => 'JwtBodyClaim',
                        'parameterValue'  => UserInfo.getUserName()
                    },
                    new Map<String,Object>{
                        'description'     => 'Issuer',
                        'parameterGroup'  => 'DefaultGroup',
                        'parameterName'   => 'iss',
                        'parameterType'   => 'JwtBodyClaim',
                        'parameterValue'  => consumerKey
                    },
                    new Map<String,Object>{
                        'description'     => 'Expiration Time',
                        'parameterGroup'  => 'DefaultGroup',
                        'parameterName'   => 'exp',
                        'parameterType'   => 'JwtBodyClaim',
                        'parameterValue'  => '{!Text(FLOOR((NOW() - DATETIMEVALUE("1970-01-01 00:00:00")) * 86400 + 300))}'
                    },
                    new Map<String,Object>{
                        'description'     => 'Algorithm',
                        'parameterGroup'  => 'DefaultGroup',
                        'parameterName'   => 'alg',
                        'parameterType'   => 'JwtHeaderClaim',
                        'parameterValue'  => 'RS256'
                    },
                    new Map<String,Object>{
                        'description'     => 'Type',
                        'parameterGroup'  => 'DefaultGroup',
                        'parameterName'   => 'typ',
                        'parameterType'   => 'JwtHeaderClaim',
                        'parameterValue'  => 'JWT'
                    },
                    new Map<String,Object>{
                        'description'     => 'Issued At',
                        'parameterGroup'  => 'DefaultGroup',
                        'parameterName'   => 'iat',
                        'parameterType'   => 'JwtBodyClaim',
                        'parameterValue'  => '{!Text(FLOOR((NOW() - DATETIMEVALUE("1970-01-01 00:00:00")) * 86400))}'
                    },
                    new Map<String,Object>{
                        'description'     => 'Not Before',
                        'parameterGroup'  => 'DefaultGroup',
                        'parameterName'   => 'nbf',
                        'parameterType'   => 'JwtBodyClaim',
                        'parameterValue'  => '{!Text(FLOOR((NOW() - DATETIMEVALUE("1970-01-01 00:00:00")) * 86400))}'
                    },
                    new Map<String,Object>{
                        'description'     => 'Key ID',
                        'parameterGroup'  => 'DefaultGroup',
                        'parameterName'   => 'kid',
                        'parameterType'   => 'JwtHeaderClaim',
                        'parameterValue'  => appName
                    },
                    new Map<String,Object>{
                        'parameterGroup'  => 'NAMED_PRINCIPAL',
                        'parameterName'   => 'NAMED_PRINCIPAL',
                        'parameterType'   => 'NamedPrincipal',
                        'sequenceNumber'  => 2
                    },
                    new Map<String,Object>{
                        'parameterGroup'  => 'PER_USER_PRINCIPAL',
                        'parameterName'   => 'PER_USER_PRINCIPAL',
                        'parameterType'   => 'PerUserPrincipal',
                        'sequenceNumber'  => 1
                    }
                }
            }
        )
        .getXsr()
    ;
    
    for(soap.Util.MdtCrudResult result : soap.Util.handleMdtCrudResponse(xsr, 'ExternalCredential')){
        mdtCrudMessages.add(logMdtCrudResult(result));
    }

}catch(soap.Wsdl.SoapApiException e){
    errorMessages.add(e.getMessage());
}
   

/**
 * 12 - CREATE NAMED CREDENTIAL
 */
try{
    XmlStreamReader xsr = new soap.MdtWsdl('upsertMetadata')
        .addCredMetadata(
            'NamedCredential',
            new Map<String,Object>{
                'fullName'                    => appName,
                'label'                       => appLabel,
                'allowMergeFieldsInBody'      => true,
                'allowMergeFieldsInHeader'    => true,
                'calloutStatus'               => 'Enabled',
                'generateAuthorizationHeader' => true,
                'namedCredentialType'         => 'SecuredEndpoint',
                'namedCredentialParameters'   => new Object[]{
                    new Map<String,Object>{
                        'parameterName'     => 'Url',
                        'parameterType'     => 'Url',
                        'parameterValue'    => Url.getOrgDomainUrl().toExternalForm()
                    },
                    new Map<String,Object>{
                        'externalCredential'=> appName,
                        'parameterName'     => 'ExternalCredential',
                        'parameterType'     => 'Authentication'
                    },
                    new Map<String,Object>{
                        'parameterName'   => 'AllowedNamespace_' +  EncodingUtil.convertToHex(Crypto.generateDigest('sha256',Blob.valueOf('utl' ))).substring(0,14),
                        'parameterType'   => 'AllowedManagedPackageNamespaces',
                        'parameterValue'  => 'utl'
                    },
                    new Map<String,Object>{
                        'parameterName'   => 'AllowedNamespace_' +  EncodingUtil.convertToHex(Crypto.generateDigest('sha256',Blob.valueOf('lwt' ))).substring(0,14),
                        'parameterType'   => 'AllowedManagedPackageNamespaces',
                        'parameterValue'  => 'lwt'
                    },
                    new Map<String,Object>{
                        'parameterName'   => 'AllowedNamespace_' +  EncodingUtil.convertToHex(Crypto.generateDigest('sha256',Blob.valueOf('idp' ))).substring(0,14),
                        'parameterType'   => 'AllowedManagedPackageNamespaces',
                        'parameterValue'  => 'idp'
                    },
                    new Map<String,Object>{
                        'parameterName'   => 'AllowedNamespace_' +  EncodingUtil.convertToHex(Crypto.generateDigest('sha256',Blob.valueOf('soap'))).substring(0,14),
                        'parameterType'   => 'AllowedManagedPackageNamespaces',
                        'parameterValue'  => 'soap'
                    },
                    new Map<String,Object>{
                        'parameterName'   => 'AllowedNamespace_' +  EncodingUtil.convertToHex(Crypto.generateDigest('sha256',Blob.valueOf('mcpapp'))).substring(0,14),
                        'parameterType'   => 'AllowedManagedPackageNamespaces',
                        'parameterValue'  => 'mcpapp'
                    },
                    new Map<String,Object>{
                        'sequenceNumber'  => 1,
                        'parameterName'   => 'x-lightweight-id',
                        'parameterType'   => 'HttpHeader',
                        'parameterValue'  => 'lwt-soap-0-6-0'
                    }
                }
            }
        )
        .getXsr()
    ;
    
    for(soap.Util.MdtCrudResult result : soap.Util.handleMdtCrudResponse(xsr, 'NamedCredential')){
        mdtCrudMessages.add(logMdtCrudResult(result));
    }
    
}catch(soap.Wsdl.SoapApiException e){
    errorMessages.add(e.getMessage());
}


/**
 * 13 - UPDATE THE PERMISSION SET WITH EXTERNAL CREDENTIAL ACCESS
 */
try{
    XmlStreamReader xsr = new soap.MdtWsdl('upsertMetadata')
        .addCredMetadata(
            'PermissionSet',
            new Map<String,Object>{
                'fullName'                              => appName + '_ECA',
                'label'                                 => appLabel +  + ' ECA',
                'description'                           => 'Provides access to the ' + appLabel + ' External Client App, Named Credential and External Credential',
                'externalCredentialPrincipalAccesses'   => new Object[]{
                    new Map<String,Object>{
                        'enabled'                       => true,
                        'externalCredentialPrincipal'   => fullAppNamespace + appName + '-NAMED_PRINCIPAL'
                    },
                    new Map<String,Object>{
                        'enabled'                       => true,
                        'externalCredentialPrincipal'   => fullAppNamespace + appName + '-PER_USER_PRINCIPAL'
                    }
                }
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
 * 14 - CREATE LIGHTNING OUT APP
 */
try{
    XmlStreamReader xsr = new soap.MdtWsdl('upsertMetadata')
        .addCredMetadata(
            'LightningOutApp',
            new Map<String,Object>{
                'fullName'          => appName,
                'applicationName'   => appLabel,
                'isEnabled'         => true,
                'allowedDomains'    => new Map<String,Object>{
                    'domain' => new Object[]{
                        new Map<String,Object>{
                            'hostDomain' => 'https://slack.com'
                        }
                    }
                },
                'components' => new Map<String,Object>{
                    'component' => new Object[]{
                        new Map<String,Object>{
                            'componentName' => 'mcpapp-lwc-record-creator'
                        },
                        new Map<String,Object>{
                            'componentName' => 'mcpapp-lwc-record-viewer'
                        }
                    }
                }
            }
        )
        .getXsr()
    ;
    
    for(soap.Util.MdtCrudResult result : soap.Util.handleMdtCrudResponse(xsr, 'LightningOutApp')){
        mdtCrudMessages.add(logMdtCrudResult(result));  
    }

}catch(soap.Wsdl.SoapApiException e){
    errorMessages.add(e.getMessage());
}


/**
 * 14 - FETCH LIGHTNING OUT APP ID
 */
try{
    HttpRequest req = new HttpRequest();
        
    // Query the 
    req.setEndpoint('callout:'+fullAppNamespace+appName+'/services/data/latest/tooling/query?q=SELECT+Id+FROM+LightningOutApp+WHERE+DeveloperName=\''+appName+'\'+LIMIT+1');
    req.setMethod('GET');

    // Parse the records result and fetch the records
    Object[] records = (Object[])((Map<String,Object>)JSON.deserializeUntyped(new Http().send(req).getBody())).get('records');

    // Check if there is a record and assign the correct Id
    if(records.size() ==1){
        lightningOutAppId = ((Map<String,Object>)records[0]).get('Id')?.toString().substring(0,15);
    }
}catch(Exception e){
    errorMessages.add(e.getMessage());
}


/**
 * 15 - CREATE WHITELIST IFRAME URL SESSION SETTINGS
 */
try{
    XmlStreamReader xsr = new soap.MdtWsdl('upsertMetadata')
        .addCredMetadata(
            'IframeWhiteListUrlSettings',
            new Map<String,Object>{
                'fullName'            => 'IframeWhiteListUrlSettings',
                'iframeWhiteListUrls' => iframeWhiteListUrls()
            }
        )
        .getXsr()
    ;
    
    for(soap.Util.MdtCrudResult result : soap.Util.handleMdtCrudResponse(xsr, 'IframeWhiteListUrlSettings')){
        mdtCrudMessages.add(logMdtCrudResult(result));  
    }

}catch(soap.Wsdl.SoapApiException e){
    errorMessages.add(e.getMessage());
}










/**
 * 16 - ASSIGN PERMISSION SET
 */
try{
    permSetId   = [SELECT Id FROM PermissionSet WHERE Name = :permSetName LIMIT 1].Id;

    // Assign the permission set if it is not already assigned
    if([SELECT Id FROM PermissionSetAssignment WHERE PermissionSetId = :permSetId AND AssigneeId = :userId LIMIT 1]?.Id == null){
        insert new PermissionSetAssignment(
            AssigneeId      = userId,
            PermissionSetId = permSetId
        );
    }
}catch(Exception e){
    errorMessages.add(e.getMessage());
}

/**
 * 00- SET PASSWORD FOR SCRATCH ORG USER
 */
if(setPassword){
    System.setPassword(userId, password);
}



/**
 * 17 - SEND AND EMAIL TO THE ADMIN TO NOTIFY  A NEW ORG IS READY FOR CONNECTION
 */
try{
    // Add nice outputs
    logResult('',                       '\n');
    logResult('ORG DOMAIN URL',         orgDomainUrl);
    logResult('USER ID' ,               userId);
    logResult('USER NAME' ,             userName);
    logResult('USER PASSWORD' ,         password);
    logResult('PERMISSION SET ID' ,     permSetId);
    logResult('PERMISSION SET NAME' ,   permSetName);
    logResult('CONSUMER KEY',           consumerKey);
    logResult('LIGHTNING OUT APP ID',   lightningOutAppId);
    
    Messaging.SingleEmailMessage message = new Messaging.SingleEmailMessage();
    message.setSaveAsActivity(false);
    message.toAddresses   = new String[] { userEmail };
    message.subject       = 'Metadata Upsert Results for ' + appLabel;

    // Create the email body
    message.plainTextBody = 'RESULT MESSAGES\n';
    message.plainTextBody+= String.join(resultMessages,'\n').removeEnd('\n');
    message.plainTextBody+= '\n\n';
    message.plainTextBody+= 'METADATA CRUD MESSAGES\n';
    message.plainTextBody+= String.join(mdtCrudMessages,'\n').removeEnd('\n');
    message.plainTextBody+= '\n\n';
    message.plainTextBody+= 'ERROR MESSAGES\n';
    message.plainTextBody+= String.join(errorMessages,'\n').removeEnd('\n');

    // Output to the debug log so we can see what happens
    System.debug(message.plainTextBody);

    // Send the messages
    Messaging.SendEmailResult[] results = Messaging.sendEmail(new List<Messaging.SingleEmailMessage> {message});

}catch(System.EmailException e){
    System.debug('Email error: ' + e.getMessage());
}


private static String logMdtCrudResult(soap.Util.MdtCrudResult result){
    return String.format(
        mdtCrudResultString, 
        new Object[]{result.fullname.rightPad(30), result.type.rightpad(36), result.created, result.success, result.errorMessage}
    );
}

private static void logResult(String key, String value){
    resultMessages.add(key?.rightPad(40) + ' :: ' + value);
}


/**
 * HELPER TO GENERATE URL ALLOW LIST
 */
private static Object[] iframeWhiteListUrls(){
    
    Object[] output = new Object[]{};

    String[] urls = new String[]{
        'https://*.slack.com',
        'https://*.slack-mcps.com',
        'https://chatgpt.com',
        'https://*.web-sandbox.oaiusercontent.com',
        'https://*.cloud.microsoft',
        'https://*.widget-renderer.usercontent.microsoft',
        'https://*.jsts.dev',
        'http://localhost:3333',
        'http://localhost:8080',
        appDomainUrl,
        orgDomainUrl.replace('.my.salesforce.com','.lightning.force.com'),
        orgDomainUrl.replace('.my.salesforce.com','.my.site.com')
    };

    for(String url : urls){
        output.add(
            new Map<String,Object>{
                'url'       => url,
                'context'   => 'LightningOut'
            }
        );
        output.add(
            new Map<String,Object>{
                'url'       => url,
                'context'   => 'UIEmbedding'
            }
        );
    }

    return output;     
}