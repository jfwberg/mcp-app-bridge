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
 * @Steps       10 - Create Lightning Out App
 *              15 - Fetch Lightning Out App Id
 *              15 - Create Whitelist Iframe Url Session Settings
 *              16 - Assign the permission set to the running user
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
String appUrlNamespacePostfix   = '--' + ((String.isNotBlank(appNamespace)) ? appNamespace : 'c');
String appDomainUrl             = orgDomainUrl.replace('.my.salesforce.com','.my.salesforce.app').replace(myDomainPrefix, myDomainPrefix + appUrlNamespacePostfix);
String siteDomainUrl            = orgDomainUrl.replace('.my.salesforce.com','.my.site.com');
String lightningDomainUrl       = orgDomainUrl.replace('.my.salesforce.com','.lightning.force.com');

// ECA Settings
String apiCallbackUrl           = 'https://headless-tester.jsts.dev/oauth/callback';

// User Settings
String userId       = UserInfo.getUserId();
String userName     = UserInfo.getUserName();
String userEmail    = UserInfo.getUserEmail();

// Password for the Scratch Org User
String  password    = EncodingUtil.convertToHex(Crypto.generateDigest('SHA1',Blob.valueOf(orgDomainUrl))).substring(18);

// Output for the CRUD Results
String mdtCrudResultString = 'FULLNAME: {0} :: TYPE: {1} :: CREATED: {2} :: SUCCESS: {3} :: ERROR MESSAGE: {4}\\n';

// Temporary variables
String lightningOutAppId;
String lightningOutCommunityAppId;
String apiConsumerKey;
String frontdoorConsumerKey;

// Variable to hold different message types
String[] errorMessages   = new String[]{};
String[] resultMessages  = new String[]{};
String[] mdtCrudMessages = new String[]{};

// Create a headless tester configuration
Map<String,Object> headlessTesterConfig;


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
                        },
                        new Map<String,Object>{
                            'hostDomain' => 'https://headless-tester.jsts.dev'
                        }
                    }
                },
                'components' => new Map<String,Object>{
                    'component' => new Object[]{
                        new Map<String,Object>{
                            'componentName' => 'mcpapp-lwc-multi-framework-ui-embedding'
                        },
                        new Map<String,Object>{
                            'componentName' => 'mcpapp-lwc-record-creator'
                        },
                        new Map<String,Object>{
                            'componentName' => 'mcpapp-lwc-record-viewer'
                        },
                        new Map<String,Object>{
                            'componentName' => 'mcpapp-lwc-user-info'
                        }
                    }
                }
            }
        )
        .addCredMetadata(
            'LightningOutApp',
            new Map<String,Object>{
                'fullName'          => appName  + '_Experience_Cloud' ,
                'applicationName'   => appLabel + ' Experience Cloud',
                'isEnabled'         => true,
                'runtime'           => 'CLWR',
                'allowedDomains'    => new Map<String,Object>{
                    'domain' => new Object[]{
                        new Map<String,Object>{
                            'hostDomain' => 'https://slack.com'
                        },
                        new Map<String,Object>{
                            'hostDomain' => 'https://headless-tester.jsts.dev'
                        }
                    }
                },
                'components' => new Map<String,Object>{
                    'component' => new Object[]{
                        new Map<String,Object>{
                            'componentName' => 'mcpapp-lwc-user-info'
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
    req.setEndpoint(orgDomainUrl + '/services/data/latest/tooling/query?q=SELECT+Id+FROM+LightningOutApp+WHERE+DeveloperName+IN(\''+appName+'\',\''+appName+'_Experience_Cloud\')+ORDER+BY+DeveloperName+ASC+LIMIT+2');
    req.setHeader('Authorization', 'Bearer ' + UserInfo.getSessionId());
    req.setMethod('GET');

    // Parse the records result and fetch the records
    Object[] records = (Object[])((Map<String,Object>)JSON.deserializeUntyped(new Http().send(req).getBody())).get('records');

    // Check if there is a record and assign the correct Id
    if(records.size() == 2 ){
        lightningOutAppId          = ((Map<String,Object>)records[0]).get('Id')?.toString(); //.substring(0,15);
        lightningOutCommunityAppId = ((Map<String,Object>)records[1]).get('Id')?.toString(); //.substring(0,15);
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




try{
    String lo2ConfigObjectType = String.valueOf(Schema.mcpapp__MCP_App_Bridge_LO2_Config__mdt.getSObjectType());
    String appIdField          = String.valueOf(Schema.mcpapp__MCP_App_Bridge_LO2_Config__mdt.mcpapp__App_Id__c);
    String EnabledField        = String.valueOf(Schema.mcpapp__MCP_App_Bridge_LO2_Config__mdt.mcpapp__Enabled__c);
    String inputJsonField      = String.valueOf(Schema.mcpapp__MCP_App_Bridge_LO2_Config__mdt.mcpapp__Input_Schema_JSON__c);


    XmlStreamReader xsr = new soap.MdtWsdl('upsertMetadata')
        .addCredMetadata(
            'CustomMetadata',
            new Map<String,Object>{
                'fullName'  => String.valueOf(Schema.mcpapp__MCP_App_Bridge_Core_Config__mdt.getSObjectType()) + '.' + 'mcpapp__Default',
                'label'     => 'Default',
                'values'    => new Object[]{
                    new Map<String,Object>{
                        'field' => String.valueOf(Schema.mcpapp__MCP_App_Bridge_Core_Config__mdt.mcpapp__Enabled__c),
                        'value' => true
                    },
                    new Map<String,Object>{
                        'field' => String.valueOf(Schema.mcpapp__MCP_App_Bridge_Core_Config__mdt.mcpapp__ECA_Consumer_Key__c),
                        'value' => apiConsumerKey
                    },
                    new Map<String,Object>{
                        'field' => String.valueOf(Schema.mcpapp__MCP_App_Bridge_Core_Config__mdt.mcpapp__ECA_Certificate_Name__c),
                        'value' => apiAppName
                    },
                    new Map<String,Object>{
                        'field' => String.valueOf(Schema.mcpapp__MCP_App_Bridge_Core_Config__mdt.mcpapp__Frontdoor_ECA_Consumer_Key__c),
                        'value' => frontdoorConsumerKey
                    },
                    new Map<String,Object>{
                        'field' => String.valueOf(Schema.mcpapp__MCP_App_Bridge_Core_Config__mdt.mcpapp__Frontdoor_ECA_Certificate_Name__c),
                        'value' => frontdoorAppName
                    }
                }
            }
        )
        .addCredMetadata(
            'CustomMetadata',
            new Map<String,Object>{
                'fullName'  =>  lo2ConfigObjectType + '.' + 'mcpapp__demo_user_info',
                'label'     => 'Demo User Info',
                'values'    => new Object[]{
                    new Map<String,Object>{
                        'field' => appIdField,
                        'value' => lightningOutAppId
                    },
                    new Map<String,Object>{
                        'field' => EnabledField,
                        'value' => true
                    }
                }
            }
        )
        .addCredMetadata(
            'CustomMetadata',
            new Map<String,Object>{
                'fullName'  =>  lo2ConfigObjectType + '.' + 'mcpapp__demo_record_viewer',
                'label'     => 'Demo Record Viewer',
                'values'    => new Object[]{
                    new Map<String,Object>{
                        'field' => appIdField,
                        'value' => lightningOutAppId
                    },
                    new Map<String,Object>{
                        'field' => EnabledField,
                        'value' => true
                    }
                }
            }
        )
        .addCredMetadata(
            'CustomMetadata',
            new Map<String,Object>{
                'fullName'  =>  lo2ConfigObjectType + '.' + 'mcpapp__demo_record_creator',
                'label'     => 'Demo Record Creator',
                'values'    => new Object[]{
                    new Map<String,Object>{
                        'field' => appIdField,
                        'value' => lightningOutAppId
                    },
                    new Map<String,Object>{
                        'field' => EnabledField,
                        'value' => true
                    }
                }
            }
        )
        .addCredMetadata(
            'CustomMetadata',
            new Map<String,Object>{
                'fullName'  =>  lo2ConfigObjectType + '.' + 'mcpapp__demo_multi_framework_app',
                'label'     => 'Demo Multi-Framework App',
                'values'    => new Object[]{
                    new Map<String,Object>{
                        'field' => appIdField,
                        'value' => lightningOutAppId
                    },
                    new Map<String,Object>{
                        'field' => EnabledField,
                        'value' => true
                    },
                    new Map<String,Object>{
                        'field' => inputJsonField,
                        'value' => '{"type":"object","properties":{"appUrl":{"type":"string","format":"uri","description":"HTTPS URL of the Multi-Framework application. Omit to use the configured target.","default":"https://example.my.salesforce.app/app/c__internaluserapp"}},"additionalProperties":false}'
                    }
                }
            }
        )
        .getXsr()
    ;

    for(soap.Util.MdtCrudResult result : soap.Util.handleMdtCrudResponse(xsr, 'CustomMetadata')){
        mdtCrudMessages.add(logMdtCrudResult(result));
    }

}catch(soap.Wsdl.SoapApiException e){
    errorMessages.add(e.getMessage());
}


// Enable communities and allow for self registration what is required for setting up our user
try{
    soap.Wsdl callout = new soap.MdtWsdl('updateMetadata')
        .addCredMetadata(
            'CommunitiesSettings',
            new Map<String,Object>{
                'enableNetworksEnabled'          => true,
                'enableOotbProfExtUserOpsEnable' => true
            }
        )
        .call()
    ;

}catch(soap.Wsdl.SoapApiException e){
    errorMessages.add(e.getMessage());
}






/**
 * 15 - SET PASSWORD
 */
try{
    System.setPassword(userId, password);
}catch(Exception e){

}


/**
 * 17 - OUTPUT RESULTS
 */
try{
    // Start the output on a new line for the debug log readability
    String output = '\n';

    // Add nice outputs
    logResult('',                               '\n');
    logResult('ORG DOMAIN URL',                 orgDomainUrl);
    logResult('API DOMAIN URL',                 appDomainUrl);
    logResult('SITE DOMAIN URL',                siteDomainUrl);
    logResult('LIGHTNING DOMAIN URL',           lightningDomainUrl);
    logResult('USER ID' ,                       userId);
    logResult('USER NAME' ,                     userName);
    logResult('LIGHTNING OUT APP ID' ,          lightningOutAppId);
    logResult('LIGHTNING OUT COMMUNITY APP ID', lightningOutCommunityAppId);
    logResult('API CONSUMER KEY',               apiConsumerKey);
    logResult('FRONTDOOR CONSUMER KEY',         frontdoorConsumerKey);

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
    System.debug(e.getMessage() + e.getStackTraceString());
}


System.debug('\n' + JSON.serializePretty(new Map<String,Object>{
    'jb_algorithm'      => 'RS256',
    'pkce_authUrl'      => orgDomainUrl + '/services/oauth2/authorize',
    'pkce_tokenUrl'     => orgDomainUrl + '/services/oauth2/token',
    'pkce_clientId'     => apiConsumerKey,
    'pkce_clientSecret' => 'HIDDEN',
    'pkce_redirectUri'  => apiCallbackUrl,
    'pkce_scope'        => 'api refresh_token',
    'lo_appId'          => lightningOutAppId,
    'lo_componentTag'   => 'c-multi-framework-ui-embedding',
    'lo_componentParams'=> '{}',
    'lo_sendPayload'    => '{}',
    'mcp_serverUrl'     => orgDomainUrl + '/services/apexrest/mcpapp/mcp/demos',
    'username'          => userName,
    'password'          => password

}));




/**
 * HELPER TO GENERATE URL ALLOW LIST
 */
private static Object[] iframeWhiteListUrls(){

    Object[] output = new Object[]{};

    String[] urls = new String[]{
        appDomainUrl,
        siteDomainUrl,
        lightningDomainUrl,
        'https://*.slack.com',
        'https://*.slack-mcps.com',
        'https://chatgpt.com',
        'https://*.web-sandbox.oaiusercontent.com',
        'https://*.cloud.microsoft',
        'https://*.widget-renderer.usercontent.microsoft',
        'https://*.jsts.dev',
        'http://localhost:3333',
        'http://localhost:8080'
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

private static String logMdtCrudResult(soap.Util.MdtCrudResult result){
    return String.format(
        mdtCrudResultString,
        new Object[]{result.fullname.rightPad(34), result.type.rightpad(36), result.created, result.success, result.errorMessage}
    );
}

private static void logResult(String key, String value){
    resultMessages.add(key?.rightPad(44) + ' :: ' + value);
}