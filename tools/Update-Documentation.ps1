<#
    .SYNOPSIS
    Regenerates the generated pages of the wiki.

    .DESCRIPTION
    The pages are built from data of the module: the settings schema, the verdict catalog, the template catalog, the columns of the inventory file and the permissions of the app. A test fails when a committed
    page differs from what this script writes, so run it after any change to the schema or the catalogs, and commit
    the result.

    .PARAMETER WikiFolder
    The folder that holds the wiki pages. A relative folder is relative to the location of the PowerShell
    session. Default: the wiki folder of the repository.

    .EXAMPLE
    ./tools/Update-Documentation.ps1
#>
[CmdletBinding()]
param
(
    [Parameter()]
    [System.String]
    $WikiFolder = (Join-Path -Path $PSScriptRoot -ChildPath '../wiki')
)

$ErrorActionPreference = 'Stop'

$manifest = Join-Path -Path $PSScriptRoot -ChildPath '../src/Modules/SPSClassicSunset.Common/SPSClassicSunset.Common.psd1'
$module = Import-Module -Name $manifest -Force -PassThru

$pages = [ordered]@{
    'Configuration.md' = & $module { Get-SPSSunsetConfigurationPage }
    'Verdicts.md'      = & $module { Get-SPSSunsetVerdictPage }
    'Inventory.md'     = & $module { Get-SPSSunsetInventoryPage }
    'App-Registration.md' = & $module { Get-SPSSunsetAppRegistrationPage }
}

$encoding = [System.Text.UTF8Encoding]::new($false)
$folder = & $module { param($path) Resolve-SPSSunsetFileSystemPath -Path $path } $WikiFolder
foreach ($name in $pages.Keys) {
    $path = Join-Path -Path $folder -ChildPath $name
    [System.IO.File]::WriteAllText($path, $pages[$name], $encoding)
    Write-Output "Wrote $path"
}
