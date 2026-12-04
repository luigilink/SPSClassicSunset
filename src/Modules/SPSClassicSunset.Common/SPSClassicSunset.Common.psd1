@{
    RootModule        = 'SPSClassicSunset.Common.psm1'
    ModuleVersion     = '0.1.0'
    GUID              = 'd182be4f-0612-430d-b51f-9c1c30d5ad04'
    Author            = 'Jean-Cyril DROUHIN'
    CompanyName       = 'luigilink'
    Copyright         = '(c) Jean-Cyril DROUHIN. All rights reserved.'
    Description       = 'Shared functions for the SPSClassicSunset tool: inventory of the classic sites of a SharePoint Online tenant from the usage reports, owners and last activity, prioritization, HTML dashboard and owner notifications.'

    PowerShellVersion = '7.4'

    FunctionsToExport = @(
        'Get-SPSSunsetSetting'
        'Invoke-SPSSunsetInventory'
        'Register-SPSSunsetApp'
    )

    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()

    PrivateData = @{
        PSData = @{
            Tags       = @('SharePoint', 'SharePointOnline', 'ClassicSites', 'Modernization', 'Inventory', 'PnP.PowerShell')
            LicenseUri = 'https://github.com/luigilink/SPSClassicSunset/blob/main/LICENSE'
            ProjectUri = 'https://github.com/luigilink/SPSClassicSunset'
        }
    }
}
