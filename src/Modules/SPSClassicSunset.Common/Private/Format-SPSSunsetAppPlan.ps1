function Format-SPSSunsetAppPlan {
    <#
        .SYNOPSIS
        Says the plan of the registration of the app in words: the lines that the setup script shows before it asks for anything.

        .DESCRIPTION
        One line for each thing, with no wrapping, so that a person can read it and a test can find each permission, its reason and the roles. It
        says first that nothing has been changed yet.

        .PARAMETER Plan
        The plan (see Get-SPSSunsetAppPlan).

        .EXAMPLE
        Format-SPSSunsetAppPlan -Plan $plan | ForEach-Object { Write-Information -MessageData $_ }
    #>
    [CmdletBinding()]
    [OutputType([System.String[]])]
    param
    (
        [Parameter(Mandatory = $true)]
        [System.Management.Automation.PSObject]
        $Plan
    )

    $lines = [System.Collections.Generic.List[System.String]]::new()
    $lines.Add('App registration plan (nothing has been changed yet):')
    $lines.Add("  Tenant:       $($Plan.TenantName) ($($Plan.TenantDomain))")
    $lines.Add("  App name:     $($Plan.ApplicationName)")
    $lines.Add('  Kind:         Interactive: a person signs in to run the tool, and there is no certificate and no key to keep.')
    if ($Plan.SignIn -eq 'DeviceCode') {
        $lines.Add('  Sign-in:      a device code is shown, for a machine without a browser: it is entered on another device, once to sign in and once more for the consent.')
    }
    else {
        $lines.Add('  Sign-in:      a browser window opens, once to sign in and once more for the consent.')
    }

    $lines.Add('  Permissions:  Delegated, read-only permissions are requested, each with what the tool uses it for:')
    foreach ($permission in $Plan.Permissions) {
        $lines.Add("    - $($permission.Resource) $($permission.Name) ($($permission.Status): $($permission.UsedBy)): $($permission.Reason)")
    }

    $lines.Add("  Roles:        to create the app, $($Plan.CreatorRoles). To give the consent, $($Plan.ConsentRoles).")
    $lines.Add('                When the consent cannot be given, the app is created all the same: ask one of those administrators to grant it in the Microsoft Entra admin center (App registrations, the app, API permissions, Grant admin consent).')
    $lines.Add('  Not done:     no permission lets the tool change anything in the tenant, no secret is written to the settings file or to the repository, and the tool touches no site.')
    $lines.ToArray()
}
