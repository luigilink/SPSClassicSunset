#Requires -Version 7.4

<#
    .SYNOPSIS
    Registers the Microsoft Entra app that SPSClassicSunset signs in with, in one guided run: the plan first, then a typed confirmation, then the app, its permissions and its consent.

    .DESCRIPTION
    PnP.PowerShell no longer brings an app of its own, so the steps of the tool that go through the tenant need an app registration in your tenant. This script
    makes it (with Register-PnPEntraIDAppForInteractiveLogin) and tells you what to put in the settings file. See the App-Registration page of the wiki,
    which also says how to do it by hand.

    1. It shows the plan: the tenant, the name of the app, each permission with what the tool uses it for, and the roles that create the app and give the
       consent. With -WhatIf it stops there, and nothing is asked or created.
    2. A person types the name of the tenant. A tenant of Microsoft is refused.
    3. PnP.PowerShell signs in (a browser window, to the domain of the tenant that was typed), stops when an app of that name exists, creates the app and runs the consent.
    4. It shows the lines for the settings file.

    The app is the kind that a person signs in with: delegated, read-only permissions, no certificate and no key to keep. No permission lets the tool change
    anything in the tenant.

    Its exit code is 0 when the app was registered (or with -WhatIf), and 1 on any error, after a message that says what was and was not created and what to do.
    The script writes what it did as information (shown by default; -InformationAction SilentlyContinue hides it).

    A browser window is needed: the sign-in with a device code is not offered, because it is not tied to the tenant that was typed (the account that signs in
    decides where the app is created). On a machine without a browser, register the app by hand (see the App-Registration page of the wiki).

    .PARAMETER TenantName
    The name of your tenant: contoso for contoso.sharepoint.com.

    .PARAMETER ApplicationName
    The name of the app in Microsoft Entra ID. Default: SPSClassicSunset.

    .EXAMPLE
    pwsh ./src/Register-SPSClassicSunsetApp.ps1 -TenantName contoso -WhatIf

    .EXAMPLE
    pwsh ./src/Register-SPSClassicSunsetApp.ps1 -TenantName contoso
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param
(
    [Parameter(Mandatory = $true)]
    [System.String]
    $TenantName,

    [Parameter()]
    [System.String]
    $ApplicationName
)

$ErrorActionPreference = 'Stop'

# What the registration did is information, shown unless the person who runs it asks otherwise.
$informationAction = if ($PSBoundParameters.ContainsKey('InformationAction')) { $InformationPreference } else { 'Continue' }

try {
    # A copy of the module that is already loaded from this very folder is used as it is.
    $manifest = (Resolve-Path -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath 'Modules/SPSClassicSunset.Common/SPSClassicSunset.Common.psd1')).ProviderPath
    $moduleFolder = [System.IO.Path]::GetDirectoryName($manifest)
    $loaded = @(Get-Module -Name 'SPSClassicSunset.Common') | Where-Object { [System.String]::Equals($_.ModuleBase, $moduleFolder, [System.StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
    if ($null -eq $loaded) {
        $loaded = Import-Module -Name $manifest -Force -PassThru
    }

    # Only what the person gave is passed on, so that the defaults are the module's.
    $arguments = @{ InformationAction = $informationAction }
    foreach ($name in 'TenantName', 'ApplicationName') {
        if ($PSBoundParameters.ContainsKey($name)) {
            $arguments[$name] = $PSBoundParameters[$name]
        }
    }

    if ($WhatIfPreference) {
        $arguments['WhatIf'] = $true
    }

    $null = & $loaded.ExportedCommands['Register-SPSSunsetApp'] @arguments
    exit 0
}
catch {
    Write-Verbose -Message "$($_.ScriptStackTrace)"
    Write-Error -Message "SPSClassicSunset app registration stopped: $($_.Exception.Message)" -ErrorAction Continue
    exit 1
}
