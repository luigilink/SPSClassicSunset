function Get-SPSSunsetAppPlan {
    <#
        .SYNOPSIS
        Builds the plan of the registration of the Microsoft Entra app: what the setup script is going to do, before it does anything.

        .DESCRIPTION
        The plan is data, and Format-SPSSunsetAppPlan says it in words. It names the tenant (in lowercase) and the domain that the sign-in goes to
        (<tenant>.onmicrosoft.com), the application, how the person signs in, the permissions with their reasons (see Get-SPSSunsetAppPermission), and
        the roles that create the app and give the consent. The app is the kind that a person signs in with: there is no certificate and no key to keep.

        The function checks nothing about the names: see Assert-SPSSunsetAppTarget, which stops the script before the plan is shown.

        .PARAMETER TenantName
        The name of the tenant (contoso for contoso.sharepoint.com).

        .PARAMETER ApplicationName
        The name of the app in Microsoft Entra ID.

        .PARAMETER DeviceLogin
        Signs in with a device code instead of a browser window.

        .EXAMPLE
        Get-SPSSunsetAppPlan -TenantName contoso -ApplicationName SPSClassicSunset
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.PSObject])]
    param
    (
        [Parameter(Mandatory = $true)]
        [System.String]
        $TenantName,

        [Parameter(Mandatory = $true)]
        [System.String]
        $ApplicationName,

        [Parameter()]
        [System.Management.Automation.SwitchParameter]
        $DeviceLogin
    )

    $tenant = $TenantName.Trim().ToLowerInvariant()

    [PSCustomObject][ordered]@{
        TenantName      = $tenant
        TenantDomain    = "$tenant.onmicrosoft.com"
        ApplicationName = $ApplicationName
        Kind            = 'Interactive'
        SignIn          = if ($DeviceLogin) { 'DeviceCode' } else { 'Browser' }
        Permissions     = @(Get-SPSSunsetAppPermission | Where-Object { [System.String]::Equals($_.Kind, 'Interactive', [System.StringComparison]::Ordinal) })
        CreatorRoles    = 'a user who is allowed to register applications (the tenant may allow every user to, or the account needs a role such as Application Developer, Application Administrator, Cloud Application Administrator or Global Administrator)'
        ConsentRoles    = 'an Application Administrator, a Cloud Application Administrator, a Privileged Role Administrator or a Global Administrator (for delegated permissions)'
    }
}
