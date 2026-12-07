@IsTest
private class McpUserInfoControllerTest {
    @IsTest static void shouldReturnCurrentContextAndOwnProfile() {
        Integer queries = Limits.getQueries();
        McpUserInfoController.UserOverview result = McpUserInfoController.getCurrentUser();
        Assert.areEqual(queries + 1, Limits.getQueries());
        Assert.areEqual(UserInfo.getUserId(), result.userId);
        Assert.areEqual(UserInfo.getName(), result.displayName);
        Assert.areEqual(UserInfo.getUserName(), result.username);
        Assert.areEqual(UserInfo.getUserEmail(), result.email);
        Assert.areEqual(UserInfo.getProfileId(), result.profileId);
        Assert.areEqual([SELECT Name FROM Profile WHERE Id = :UserInfo.getProfileId() WITH SYSTEM_MODE].Name, result.profileName);
        Assert.areEqual(UserInfo.getTimeZone().getID(), result.timeZone);
        Assert.isFalse(result.isGuest);
    }
    @IsTest static void shouldFollowExecutionUserRatherThanAdministrator() {
        User sample = new User(Username='userinfo.'+UserInfo.getOrganizationId()+'.'+DateTime.now().getTime()+'@example.invalid',
            Email='userinfo@example.invalid', LastName='Overview Test', Alias='uinfo',
            TimeZoneSidKey='Europe/London', LocaleSidKey='en_GB', EmailEncodingKey='UTF-8',
            LanguageLocaleKey='en_US', ProfileId=UserInfo.getProfileId());
        insert sample;
        System.runAs(sample) {
            McpUserInfoController.UserOverview result = McpUserInfoController.getCurrentUser();
            Assert.areEqual(sample.Id, result.userId);
            Assert.isTrue(sample.Username.equalsIgnoreCase(result.username), 'Salesforce can normalize username casing');
            Assert.areEqual('Europe/London', result.timeZone);
            Assert.areEqual('en_GB', result.locale);
        }
    }
    @IsTest static void shouldNotExposeAccountIdentityForGuestPresentation() {
        // Exercises the guest presentation branch; actual site execution is verified separately.
        McpUserInfoController.UserOverview result = McpUserInfoController.fromContext(true);
        Assert.isTrue(result.isGuest);
        Assert.areEqual('Guest visitor', result.displayName);
        Assert.areEqual('Guest', result.userType);
        Assert.isNull(result.userId);
        Assert.isNull(result.username);
        Assert.isNull(result.email);
        Assert.isNull(result.profileId);
        Assert.isNull(result.profileName);
    }
}
