#Requires -Version 7.4

<#
    .SYNOPSIS
    SPSClassicSunset: inventories the classic sites of a SharePoint Online tenant from the usage report, finds their owners and their last activity, and prepares their retirement.

    .DESCRIPTION
    One phase for now:

    - Inventory reads the SharePoint site usage report that the settings name, keeps the classic sites and writes the inventory
      in the output folder. It only reads: nothing is changed in the tenant and no mail is sent.

    Everything else is a setting, in the settings file (see the Configuration page of the wiki and
    src/config/SPSClassicSunset.example.psd1): the script has no other parameter, so that what a run can do is written
    in a file that can be reviewed.

    The script writes what it did as information (shown by default; -InformationAction SilentlyContinue hides it). Its exit code is:

    - 0 when the phase ended as planned;
    - 1 on any error, after a message that says what stopped it (the settings, a file, the report): nothing was changed in the tenant.

    .PARAMETER ConfigFile
    The settings file (.psd1). A relative path in it is relative to the folder of this file.

    .PARAMETER Phase
    Inventory.

    .EXAMPLE
    pwsh ./src/SPSClassicSunset.ps1 -ConfigFile ./contoso.psd1 -Phase Inventory
#>
[CmdletBinding()]
param
(
    [Parameter(Mandatory = $true)]
    [System.String]
    $ConfigFile,

    [Parameter(Mandatory = $true)]
    [ValidateSet('Inventory')]
    [System.String]
    $Phase
)

$ErrorActionPreference = 'Stop'

# What a run did is information, shown unless the person who runs it asks otherwise.
$informationAction = if ($PSBoundParameters.ContainsKey('InformationAction')) { $InformationPreference } else { 'Continue' }

try {
    # A copy of the module that is already loaded from this very folder is used as it is.
    $manifest = (Resolve-Path -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath 'Modules/SPSClassicSunset.Common/SPSClassicSunset.Common.psd1')).ProviderPath
    $moduleFolder = [System.IO.Path]::GetDirectoryName($manifest)
    $loaded = @(Get-Module -Name 'SPSClassicSunset.Common') | Where-Object { [System.String]::Equals($_.ModuleBase, $moduleFolder, [System.StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
    if ($null -eq $loaded) {
        $loaded = Import-Module -Name $manifest -Force -PassThru
    }

    $null = & $loaded.ExportedCommands['Invoke-SPSSunsetInventory'] -ConfigFile $ConfigFile -InformationAction $informationAction
    exit 0
}
catch {
    Write-Verbose -Message "$($_.ScriptStackTrace)"
    Write-Error -Message "SPSClassicSunset stopped: $($_.Exception.Message) Nothing was changed in the tenant: the inventory only reads. Fix the problem and run it again." -ErrorAction Continue
    exit 1
}
