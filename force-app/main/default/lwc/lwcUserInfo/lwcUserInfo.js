import { LightningElement } from 'lwc';
import getCurrentUser from '@salesforce/apex/McpUserInfoController.getCurrentUser';

export default class LwcUserInfo extends LightningElement {
    user;
    errorMessage;
    isLoading = false;

    connectedCallback() { this.loadUser(); }

    get cardTitle() { return this.user?.displayName || 'User Info'; }
    get sessionLabel() { return this.user?.isGuest ? 'Guest session' : 'Authenticated session'; }
    get sendDisabled() { return this.isLoading || !this.user; }
    get identityRows() {
        if (!this.user) return [];
        const rows = this.user.isGuest ? [] : [
            ['Email', this.user.email], ['Username', this.user.username], ['User ID', this.user.userId], ['Profile', this.user.profileName], ['Profile ID', this.user.profileId]
        ];
        rows.push(['User type', this.user.userType], ['Language', this.user.language],
            ['Locale', this.user.locale], ['Time zone', this.user.timeZone]);
        return rows.map(([label, value]) => ({ label, value: value || 'Not available' }));
    }

    requestFullscreen() {
        this.dispatchEvent(new CustomEvent('user_info_fullscreen', {
            detail: JSON.stringify({ mode: 'fullscreen' }), bubbles: true, composed: true
        }));
    }

    sendToChat() {
        if (this.sendDisabled) return;
        const payload = JSON.parse(JSON.stringify({
            userDetails: [
                { label: 'Name', value: this.user.displayName },
                { label: 'Session', value: this.sessionLabel },
                ...this.identityRows
            ]
        }));
        this.dispatchEvent(new CustomEvent('user_info_shared', {
            detail: JSON.stringify(payload), bubbles: true, composed: true
        }));
    }

    async loadUser() {
        if (this.isLoading) return;
        this.isLoading = true;
        this.errorMessage = undefined;
        try {
            this.user = await getCurrentUser();
        } catch (error) {
            this.user = undefined;
            this.errorMessage = error?.body?.message || error?.message || 'User information could not be loaded.';
        } finally {
            this.isLoading = false;
        }
    }
}
