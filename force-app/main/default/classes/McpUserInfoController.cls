/** Returns only the current execution user's basic identity and preferences. */
public with sharing class McpUserInfoController {
    public class UserOverview {
        @AuraEnabled public String userId;
        @AuraEnabled public String displayName;
        @AuraEnabled public String username;
        @AuraEnabled public String email;
        @AuraEnabled public String userType;
        @AuraEnabled public String profileId;
        @AuraEnabled public String profileName;
        @AuraEnabled public String language;
        @AuraEnabled public String locale;
        @AuraEnabled public String timeZone;
        @AuraEnabled public Boolean isGuest;
    }

    /** No user ID argument, DML, or access to other users' records. */
    @AuraEnabled(cacheable=true)
    public static UserOverview getCurrentUser() {
        return fromContext(UserInfo.getUserType() == 'Guest');
    }

    @TestVisible private static UserOverview fromContext(Boolean isGuest) {
        UserOverview result = new UserOverview();
        result.isGuest = isGuest;
        result.displayName = isGuest ? 'Guest visitor' : UserInfo.getName();
        result.userType = isGuest ? 'Guest' : UserInfo.getUserType();
        result.language = UserInfo.getLanguage();
        result.locale = UserInfo.getLocale();
        result.timeZone = UserInfo.getTimeZone().getID();
        if (!isGuest) {
            result.userId = UserInfo.getUserId();
            result.username = UserInfo.getUserName();
            result.email = UserInfo.getUserEmail();
            result.profileId = UserInfo.getProfileId();
            // Resolve only the caller's own profile name without requiring setup-object permissions.
            // code-analyzer-suppress-next-line ApexCRUDViolation -- Fixed current-profile ID and Name only; no caller-selected record or broader profile listing.
            result.profileName = [SELECT Name FROM Profile WHERE Id = :result.profileId WITH SYSTEM_MODE LIMIT 1].Name;
        }
        return result;
    }
}
