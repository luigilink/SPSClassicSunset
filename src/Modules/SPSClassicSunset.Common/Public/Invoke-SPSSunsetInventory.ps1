function Invoke-SPSSunsetInventory {
    <#
        .SYNOPSIS
        The Inventory phase of SPSClassicSunset.

        .DESCRIPTION
        Reads and checks the settings file, then runs the phase. The phase only reads: nothing is changed in the tenant and no mail
        is sent. For now it stops after the check of the settings, and says so: the reading of the usage report, the detection of
        the classic sites and the report are added by the next features.

        Returns an object with the tenant name and the full path of the usage report that the settings name.

        .PARAMETER ConfigFile
        The settings file (.psd1).

        .EXAMPLE
        Invoke-SPSSunsetInventory -ConfigFile .\contoso.psd1
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.PSObject])]
    param
    (
        [Parameter(Mandatory = $true)]
        [System.String]
        $ConfigFile
    )

    $setting = Get-SPSSunsetSetting -Path $ConfigFile -Phase Inventory

    Write-Information -MessageData "SPSClassicSunset inventory: the settings of '$($setting.ConfigPath)' are valid (tenant '$($setting.TenantName)')."
    Write-Information -MessageData "The usage report is '$($setting.Inventory.UsageReport)'."
    Write-Information -MessageData 'The inventory itself is not built yet: nothing was read from the report and nothing was written.'

    [PSCustomObject]@{
        TenantName  = $setting.TenantName
        UsageReport = $setting.Inventory.UsageReport
    }
}
