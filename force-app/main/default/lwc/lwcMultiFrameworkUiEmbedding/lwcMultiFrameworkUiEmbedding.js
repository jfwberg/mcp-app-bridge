import { LightningElement, api } from 'lwc';

export default class LwcMultiFrameworkUiEmbedding extends LightningElement {
    _appUrl = '';
    embeddedAppUrl;
    errorMessage = 'Configure an app URL to load the embedded application.';

    @api get appUrl() { return this._appUrl; }
    set appUrl(value) {
        this._appUrl = typeof value === 'string' ? value.trim() : '';
        this.embeddedAppUrl = undefined;
        this.errorMessage = undefined;
        if (!this._appUrl) {
            this.errorMessage = 'Configure an app URL to load the embedded application.';
            return;
        }
        try {
            const target = new URL(this._appUrl);
            if (target.protocol !== 'https:' || target.username || target.password) {
                throw new Error('Invalid app URL');
            }
            this.embeddedAppUrl = target.href;
        } catch {
            this.errorMessage = 'Enter a complete HTTPS app URL without embedded credentials.';
        }
    }

    handleUserDetailsShared(event) {
        // Replace the iframe event with detached JSON for Lightning Out/MCP.
        event.stopPropagation();
        let payload;
        try {
            payload = typeof event.detail === 'string' ? JSON.parse(event.detail) : event.detail;
            if (!payload?.user || typeof payload.user !== 'object') return;
            const user = {};
            for (const field of ['fullName', 'username', 'email', 'company', 'timeZone', 'lastLogin', 'userId']) {
                const value = payload.user[field];
                user[field] = typeof value === 'string' ? value : null;
            }
            payload = { request: 'Show these logged-in user details in a table.', user };
        } catch {
            return;
        }
        this.dispatchEvent(new CustomEvent('user_details_shared', {
            detail: JSON.stringify(payload),
            bubbles: true,
            composed: true
        }));
    }
}
