
// - Execute Metadata upserts
// - Deploy Unpackaged Metadata

/* 
- CPS
- Correct ID for the community with correctly assigned components
*/

Integer execute = 5;

// 0. Enable communities and allow for self registration what is required for setting up our user
if(execute == 0){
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
        System.debug(e.getMessage());
    }
    
    try{
        soap.Wsdl callout = new soap.MdtWsdl('upsertMetadata')
            .addCredMetadata(
                'RemoteSiteSetting',
                new Map<String,Object>{
                    'fullName'          => 'MCP_App_Bridge_LWR_Community_Site_URL',
                    'description' => 'MCP App Bridge LWR Community Site URL',
                    'disableProtocolSecurity' => false,
                    'isActive' => true,
                    'url' => Url.getOrgDomainUrl().toExternalForm().replace('.salesforce.com','.site.com')
                }
            )
            .call()
        ;
        System.debug(callout.getResponse().getBody());

    }catch(soap.Wsdl.SoapApiException e){
        System.debug(e.getMessage());
    }
}

// 1. Create/reuse an internal McpAppBridge role and assign it. Execute this block separately.
if(execute == 1){
    List<UserRole> roles = [
        SELECT Id FROM UserRole
        WHERE DeveloperName = 'McpAppBridge' AND PortalType = 'None'
        ORDER BY Id LIMIT 1
    ];
    UserRole bridgeRole;
    if (roles.isEmpty()) {
        bridgeRole = new UserRole(Name = 'McpAppBridge', DeveloperName = 'McpAppBridge');
        insert bridgeRole;
    } else {
        bridgeRole = roles[0];
    }
    update new User(Id = UserInfo.getUserId(), UserRoleId = bridgeRole.Id);
    System.debug('Current user assigned the McpAppBridge role: ' + bridgeRole.Id);
}

// 2. Create the account and contact. Execute this block in a new transaction.
if(execute == 2){
    String accountName = 'MCP App Bridge Limited';
    String contactEmail = 'hank.the.frost@example.com'; // Replace with a deliverable email if needed.
    List<Account> accounts = [
        SELECT Id FROM Account WHERE Name = :accountName
        AND OwnerId = :UserInfo.getUserId() LIMIT 1
    ];
    Account company;
    if (accounts.isEmpty()) {
        company = new Account(Name = accountName, OwnerId = UserInfo.getUserId());
        insert company;
    } else {
        company = accounts[0];
    }

    List<Contact> contacts = [
        SELECT Id FROM Contact WHERE AccountId = :company.Id
        AND FirstName = 'Hank' AND LastName = 'the Frost' LIMIT 1
    ];
    Contact hank;
    if (contacts.isEmpty()) {
        hank = new Contact(
            AccountId = company.Id,
            Salutation = 'Mr.',
            FirstName = 'Hank',
            LastName = 'the Frost',
            Email = contactEmail
        );
        insert hank;
    } else {
        hank = contacts[0];
    }
    System.debug('AccountId: ' + company.Id + '; ContactId: ' + hank.Id);
}

// 3. Create the active community user. Execute this block in a new transaction.
if(execute == 3){
    Contact hank = [
        SELECT Id, FirstName, LastName, Email, Account.Owner.UserRoleId
        FROM Contact WHERE Account.Name = 'MCP App Bridge Limited'
        AND Account.OwnerId = :UserInfo.getUserId()
        AND FirstName = 'Hank' AND LastName = 'the Frost' LIMIT 1
    ];
    System.assert(hank.Account.Owner.UserRoleId != null,
        'The account owner must have a role before creating a community user.');

    List<Profile> profiles = [
        SELECT Id, Name FROM Profile
        WHERE Name = 'Customer Community Plus User'
        AND UserLicense.Name = 'Customer Community Plus'
        LIMIT 1
    ];
    System.assert(!profiles.isEmpty(),
        'Profile Customer Community Plus User with license Customer Community Plus was not found.');
    // Assigning this profile also selects its associated user license.

    List<User> existingUsers = [SELECT Id, IsActive FROM User WHERE ContactId = :hank.Id LIMIT 1];
    User portalUser;
    if (existingUsers.isEmpty()) {
        String orgKey = String.valueOf(UserInfo.getOrganizationId()).toLowerCase();
        String uniqueKey = EncodingUtil.convertToHex(Crypto.generateAesKey(128)).substring(0, 8);
        portalUser = new User(
            FirstName = hank.FirstName,
            LastName = hank.LastName,
            Email = UserInfo.getUserEmail(),
            Username = 'scratch_01@jsts.dev',
            Alias = 'hfrost',
            CommunityNickname = 'scratch_01',
            ProfileId = profiles[0].Id,
            ContactId = hank.Id,
            TimeZoneSidKey = UserInfo.getTimeZone().getID(),
            LocaleSidKey = UserInfo.getLocale(),
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = UserInfo.getLanguage(),
            IsActive = true
        );
        insert portalUser;
        System.debug('Created user: ' + portalUser.Id + '; Username: ' + portalUser.Username+ '; Profile: ' + profiles[0].Name);
    } else {
        portalUser = new User();
        portalUser.Id = existingUsers[0].Id;
        portalUser.ProfileId = profiles[0].Id;
        portalUser.IsActive = true;
        update portalUser;
        System.debug('Existing community user: ' + existingUsers[0].Id);
    }
    System.setPassword(portalUser.Id,'!SuperHank1');
}

// 4. Assign community access. Set execute = 4 and run in a new transaction.
if(execute == 4){
    String permissionSetName = 'MCP_App_Bridge_LWR_Experience_Cloud_Access';
    User portalUser = [
        SELECT Id, Username FROM User
        WHERE Contact.Account.Name = 'MCP App Bridge Limited'
        AND Contact.Account.OwnerId = :UserInfo.getUserId()
        AND Contact.FirstName = 'Hank' AND Contact.LastName = 'the Frost'
        AND IsActive = true LIMIT 1
    ];
    List<PermissionSet> permissionSets = [
        SELECT Id FROM PermissionSet
        WHERE Name = :permissionSetName AND IsOwnedByProfile = false
        AND NamespacePrefix = null LIMIT 1
    ];
    System.assert(!permissionSets.isEmpty(),
        'Permission set ' + permissionSetName + ' was not found. Deploy it first.');
    Id permissionSetId = permissionSets[0].Id;
    List<PermissionSetAssignment> assignments = [
        SELECT Id FROM PermissionSetAssignment
        WHERE AssigneeId = :portalUser.Id AND PermissionSetId = :permissionSetId
        LIMIT 1
    ];
    if (assignments.isEmpty()) {
        insert new PermissionSetAssignment(
            AssigneeId = portalUser.Id,
            PermissionSetId = permissionSetId
        );
        System.debug('Assigned ' + permissionSetName + ' to ' + portalUser.Username);
    } else {
        System.debug('Permission set already assigned to ' + portalUser.Username);
    }
}

// Create Lightning Out App for the community
if(execute == 5){
    try{
        XmlStreamReader xsr = new soap.MdtWsdl('upsertMetadata')
            .addCredMetadata(
                'LightningOutApp',
                new Map<String,Object>{
                    'fullName'          => 'MCP_App_Bridge_For_Lightning_Out_Experience',
                    'applicationName'   => 'MCP App Bridge For Lightning Out Experience',
                    'runtime'   => 'CLWR',
                    'isEnabled'         => true,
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
            System.debug(result); 
        }

    }catch(soap.Wsdl.SoapApiException e){
        System.debug(e.getMessage());
    }
}