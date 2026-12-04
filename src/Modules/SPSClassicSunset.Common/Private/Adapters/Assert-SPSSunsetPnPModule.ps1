function Assert-SPSSunsetPnPModule {
    <#
        .SYNOPSIS
        Loads PnP.PowerShell, or stops and says how to install it.

        .DESCRIPTION
        The module of the tool loads without PnP.PowerShell (the tests, the settings and the inventory do not need it), and only the adapters call
        it. They load it here, when a step needs the tenant. Version 3.0 or later is needed: it is the one that runs on PowerShell 7.4. A version that
        is already loaded is used as it is, and refused when it is too old.

        Import-Module -PassThru can give more than one module: PnP.PowerShell brings a helper module (RegisterPnPAssemblyResolver, version 0.0) that
        comes back with it. The version is therefore never read from what Import-Module gives: the modules that are loaded under the name of
        PnP.PowerShell are read after the import, and the highest version is the one that counts.

        .EXAMPLE
        Assert-SPSSunsetPnPModule
    #>
    [CmdletBinding()]
    [OutputType([System.Void])]
    param ()

    $minimum = [System.Version]'3.0.0'
    $loaded = @(Get-Module -Name 'PnP.PowerShell')
    if ($loaded.Count -eq 0) {
        $available = @(Get-Module -Name 'PnP.PowerShell' -ListAvailable | Sort-Object -Property Version -Descending)
        if ($available.Count -eq 0) {
            throw 'PnP.PowerShell is not installed. Install version 3 or later with: Install-Module -Name PnP.PowerShell -Scope CurrentUser (it needs PowerShell 7.4 or later).'
        }

        if ($available[0].Version -lt $minimum) {
            throw "PnP.PowerShell $($available[0].Version) is too old: the tool needs version $minimum or later. Update it with: Update-Module -Name PnP.PowerShell"
        }

        $null = Import-Module -Name 'PnP.PowerShell' -MinimumVersion $minimum -ErrorAction Stop
        $loaded = @(Get-Module -Name 'PnP.PowerShell')
    }

    $highest = @($loaded | Sort-Object -Property Version -Descending | Select-Object -First 1)
    if ($highest.Count -eq 0) {
        throw 'PnP.PowerShell could not be loaded.'
    }

    if ($highest[0].Version -lt $minimum) {
        throw "PnP.PowerShell $($highest[0].Version) is loaded, and the tool needs version $minimum or later. Start a new PowerShell session after updating it with: Update-Module -Name PnP.PowerShell"
    }
}
