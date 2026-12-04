function Format-SPSSunsetAppFailure {
    <#
        .SYNOPSIS
        Says in a sentence or two why the registration stopped, what was and was not created, and what the person does next.

        .DESCRIPTION
        The message that the setup script stops with. It says what became of the app (see Get-SPSSunsetAppFailureKind) and the next step: another
        name, an administrator, the consent in the Microsoft Entra admin center, or a look at the list of apps. The message of the error is told as
        it is, without its end.

        .PARAMETER Kind
        AppExists, Forbidden, Consent or Unknown.

        .PARAMETER Message
        The message of the error.

        .PARAMETER Plan
        The plan (see Get-SPSSunsetAppPlan).

        .EXAMPLE
        Format-SPSSunsetAppFailure -Kind AppExists -Message $text -Plan $plan
    #>
    [CmdletBinding()]
    [OutputType([System.String])]
    param
    (
        [Parameter(Mandatory = $true)]
        [ValidateSet('AppExists', 'Forbidden', 'Consent', 'Unknown')]
        [System.String]
        $Kind,

        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [System.String]
        $Message,

        [Parameter(Mandatory = $true)]
        [System.Management.Automation.PSObject]
        $Plan
    )

    $name = $Plan.ApplicationName
    $reason = "$Message".Trim().TrimEnd('.')

    switch ($Kind) {
        'AppExists' {
            "An application named '$name' already exists in this tenant, so nothing was created. Choose another name with -ApplicationName, or delete the existing app in the Microsoft Entra admin center (App registrations) if it is yours and you do not need it any more."
        }

        'Forbidden' {
            "Microsoft Graph refused your account ($reason). It is most likely not allowed to create an app registration in this tenant, and the registration stopped before the app was created, but a refusal does not prove it: look for an app named '$name' in the Microsoft Entra admin center (App registrations). Ask an administrator who is allowed to create it (the tenant may allow every user to register applications, or the account needs a role such as Application Developer, Application Administrator, Cloud Application Administrator or Global Administrator), and run the script again."
        }

        'Consent' {
            "The registration stopped at the sign-in or at the consent: $reason. The app '$name' may have been created, with its permissions requested and the consent not given. Look for it in the Microsoft Entra admin center (App registrations), and ask $($Plan.ConsentRoles) to grant the admin consent (the app, API permissions, Grant admin consent), or open https://login.microsoftonline.com/$($Plan.TenantDomain)/adminconsent?client_id=<the Application (client) ID of the Overview page> as that administrator."
        }

        default {
            "The registration stopped: $reason. The app '$name' may or may not exist in the tenant. Look for it in the Microsoft Entra admin center (App registrations), and delete it before you run the script again if it is there."
        }
    }
}
