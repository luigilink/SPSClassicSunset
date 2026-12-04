function Get-SPSSunsetAppRegistrationPage {
    <#
        .SYNOPSIS
        Builds the text of the App-Registration page of the wiki from the table of the permissions.

        .DESCRIPTION
        The page is generated, so that a permission cannot be requested without its documentation. tools/Update-Documentation.ps1 writes it, and a test
        fails when the committed page differs from this text. The text uses LF line endings.

        .EXAMPLE
        Get-SPSSunsetAppRegistrationPage
    #>
    [CmdletBinding()]
    [OutputType([System.String])]
    param ()

    $tick = [System.Char]96
    $lines = [System.Collections.Generic.List[System.String]]::new()

    $lines.Add('# App registration')
    $lines.Add('')
    $lines.Add('> This page is generated from the table of the permissions of the module. Do not edit it by hand: change the table, then run `tools/Update-Documentation.ps1`. A test fails when this page is out of date.')
    $lines.Add('')
    $lines.Add('The steps of the tool that go through your tenant sign in with a Microsoft Entra app registration that you create once: PnP.PowerShell no longer brings an app of its own. A script does it in one guided run. This page says what the script does, so that a security team can review it, and how to do the same by hand.')
    $lines.Add('')
    $lines.Add('**The tool calls Microsoft Graph only to verify the owners of the kept sites, and only when `Inventory.VerifyOwners` is `$true`.** Otherwise it reads the usage report that a person exports, and what the report says, and signs in nowhere. The app is registered with the permissions of the features that are planned too, so that it does not have to be registered again when they arrive.')
    $lines.Add('')
    $lines.Add('## The script')
    $lines.Add('')
    $lines.Add('```powershell')
    $lines.Add('# See the plan and stop: nothing is asked, nothing is created')
    $lines.Add('pwsh ./src/Register-SPSClassicSunsetApp.ps1 -TenantName contoso -WhatIf')
    $lines.Add('')
    $lines.Add('# Register the app')
    $lines.Add('pwsh ./src/Register-SPSClassicSunsetApp.ps1 -TenantName contoso')
    $lines.Add('')
    $lines.Add('# Give the app another name')
    $lines.Add('pwsh ./src/Register-SPSClassicSunsetApp.ps1 -TenantName contoso -ApplicationName MyName')
    $lines.Add('```')
    $lines.Add('')
    $lines.Add('In this order, and the tenant is changed only at the end:')
    $lines.Add('')
    $lines.Add('1. **It checks what you gave.** The tenant must be the name of a tenant (`contoso` for `contoso.sharepoint.com`), and never one of the Microsoft corporate tenants. The name of the app is 1 to 64 letters, digits, dots, dashes or underscores (`SPSClassicSunset` by default).')
    $lines.Add('2. **It shows the plan:** the tenant and the domain that the sign-in goes to, the name of the app, the permissions with what the tool uses each for, and the roles that create the app and give the consent. With `-WhatIf` it stops there: nothing is asked and nothing is created.')
    $lines.Add('3. **A person types the name of the tenant.** The script stops when the input is redirected, because a confirmation that a script gave is not a person''s. The question itself lists the app, the tenant and each permission.')
    $lines.Add('4. **PnP.PowerShell registers the app** (`Register-PnPEntraIDAppForInteractiveLogin`): it signs in (a browser window that goes to the domain of the tenant that you typed: sign in with an account of that tenant), stops if an app of that name already exists, creates the app with its permissions, and runs the consent. The script does not look for an existing app by itself, and never deletes one.')
    $lines.Add('5. **It shows what to put in the settings file** (`TenantName` and `ClientId`). No secret is written in the settings or in the repository, and there is none: the app has no certificate and no key to keep.')
    $lines.Add('')
    $lines.Add('**A browser window is needed.** The sign-in with a device code is not offered: it is not tied to the tenant that you typed, so the account that signs in would decide where the app is created. On a machine without a browser, run the script on another machine, or register the app by hand (see below).')
    $lines.Add('')
    $lines.Add('The script exits with `0` when the app was registered (or with `-WhatIf`), and with `1` on any error, after a message that says what was and was not created and what to do next. It needs PowerShell 7.4 or later and PnP.PowerShell 3 or later (`Install-Module -Name PnP.PowerShell -Scope CurrentUser`).')
    $lines.Add('')
    $lines.Add('## Permissions')
    $lines.Add('')
    $lines.Add('The script requests exactly these, and nothing else. They are **delegated and read-only**: the tool acts as the person who signs in, and what that person may read in the tenant is the limit. **No permission lets the tool change anything in the tenant.**')
    $lines.Add('')
    $lines.Add('| Resource | Permission | Type | Status | Used by | What the tool uses it for |')
    $lines.Add('|----------|------------|------|--------|---------|---------------------------|')
    foreach ($permission in Get-SPSSunsetAppPermission) {
        $lines.Add("| $($permission.Resource) | $tick$($permission.Name)$tick | $($permission.Type) | $($permission.Status) | $($permission.UsedBy) | $($permission.Reason) |")
    }

    $lines.Add('')
    $lines.Add('A permission whose status is **Planned** is requested for a feature that is not there yet. It is added to the table in the pull request of the feature that needs it, and the status becomes **Used** when the feature arrives.')
    $lines.Add('')
    $lines.Add('## Who can do it')
    $lines.Add('')
    $lines.Add('- **Create the app:** a user who is allowed to register applications. The tenant may allow every user to, or the account needs a role such as Application Developer, Application Administrator, Cloud Application Administrator or Global Administrator.')
    $lines.Add('- **Give the consent:** the delegated permissions above need an administrator''s consent. According to [Microsoft Learn](https://learn.microsoft.com/entra/identity/enterprise-apps/grant-admin-consent), an Application Administrator, a Cloud Application Administrator, a Privileged Role Administrator or a Global Administrator can give it for a delegated permission of Microsoft Graph.')
    $lines.Add('- **Run the tool:** the person who signs in needs a role that may read the reports (for example Reports Reader or Global Reader) for the reports, and may read the users for the owners. The tool does what that person may do, and no more.')
    $lines.Add('')
    $lines.Add('When the consent cannot be given, the app is created all the same. Ask an administrator who can to open the app in the Microsoft Entra admin center (App registrations, the app, API permissions) and select **Grant admin consent**, or to open `https://login.microsoftonline.com/<tenant>.onmicrosoft.com/adminconsent?client_id=<the Application (client) ID of the Overview page>`.')
    $lines.Add('')
    $lines.Add('## In the settings file')
    $lines.Add('')
    $lines.Add('```powershell')
    $lines.Add('@{')
    $lines.Add('    TenantName = ''contoso''')
    $lines.Add('    ClientId   = ''<the Application (client) ID of the app>''')
    $lines.Add('}')
    $lines.Add('```')
    $lines.Add('')
    $lines.Add('To verify the owners, add `VerifyOwners = $true` to the `Inventory` section (see the [Configuration](Configuration) page). The tool then opens a browser window: sign in with an account of the tenant of `TenantName`. It checks the token before it reads anything: the app must be the `ClientId`, the tenant must be the one of `TenantName`, and the token must hold `User.Read.All`.')
    $lines.Add('')
    $lines.Add('## Without the script')
    $lines.Add('')
    $lines.Add('The same, by hand, in the Microsoft Entra admin center ([register an application](https://learn.microsoft.com/entra/identity-platform/quickstart-register-app)):')
    $lines.Add('')
    $lines.Add('1. **App registrations, New registration.** Name it, and keep *Accounts in this organizational directory only*. Add the platform *Mobile and desktop applications* with the redirect URI `http://localhost`, and allow public client flows (Authentication, Allow public client flows: Yes).')
    $lines.Add('2. **API permissions, Add a permission, Microsoft Graph, Delegated permissions:** the permissions of the table above, then **Grant admin consent** (see the roles above).')
    $lines.Add('3. **Overview:** copy the *Application (client) ID* into `ClientId` of the settings file.')
    $lines.Add('')
    $lines.Add('## Removal')
    $lines.Add('')
    $lines.Add('Delete the app in the Microsoft Entra admin center (App registrations), which takes its consent with it, and remove `ClientId` from the settings file. There is no certificate and no key to delete.')
    $lines.Add('')
    $lines.Add('## Links')
    $lines.Add('')
    $lines.Add('- [Register-PnPEntraIDAppForInteractiveLogin](https://pnp.github.io/powershell/cmdlets/Register-PnPEntraIDAppForInteractiveLogin.html), which the script builds on.')
    $lines.Add('- [Grant tenant-wide admin consent to an application](https://learn.microsoft.com/entra/identity/enterprise-apps/grant-admin-consent), on Microsoft Learn.')
    $lines.Add('- [Microsoft Graph permissions reference](https://learn.microsoft.com/graph/permissions-reference), on Microsoft Learn.')
    $lines.Add('')

    $lines -join "`n"
}
