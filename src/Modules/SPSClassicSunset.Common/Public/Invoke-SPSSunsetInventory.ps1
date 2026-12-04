function Invoke-SPSSunsetInventory {
    <#
        .SYNOPSIS
        The Inventory phase of SPSClassicSunset.

        .DESCRIPTION
        Reads and checks the settings file, then reads the SharePoint site usage report that the settings name. The phase only reads:
        nothing is changed in the tenant and no mail is sent. The report is read one site at a time, so that a report of 260,000 sites
        does not fill the memory, and it is read to its end: a value that cannot be read, or a line that is damaged, stops the tool
        before anything is written.

        For now the phase stops after the reading of the report, and says so: the check of the names, the detection of the classic
        sites, the owners and the inventory file are added by the next features.

        Returns an object with the tenant name, the full path of the usage report, the number of sites in it (RowCount), the number of
        them that are deleted (DeletedRowCount), and the refresh date (ReportRefreshDate) and the period in days (ReportPeriod) that the
        report states.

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
    $report = $setting.Inventory.UsageReport

    Write-Information -MessageData "SPSClassicSunset inventory: the settings of '$($setting.ConfigPath)' are valid (tenant '$($setting.TenantName)')."
    Write-Information -MessageData "Reading the usage report '$report'."

    $total = @{ Count = [System.Int64]0; Deleted = [System.Int64]0; Refresh = $null; Period = $null }
    Read-SPSSunsetUsageReport -Path $report -DateFormat $setting.CsvDateFormats | ForEach-Object {
        if ($total.Count -eq 0) {
            $total.Refresh = $_.ReportRefreshDate
            $total.Period = $_.ReportPeriod
        }

        $total.Count++
        if ($_.IsDeleted) {
            $total.Deleted++
        }
    }

    $count = $total.Count
    $deleted = $total.Deleted
    $refresh = $total.Refresh
    $period = $total.Period
    if ($count -eq 0) {
        throw "The usage report '$(Split-Path -Path $report -Leaf)' has no row. Download the report again from the Microsoft 365 admin center (Reports > Usage > SharePoint)."
    }

    $refreshText = if ($refresh) { $refresh.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture) } else { 'an unknown date' }
    $periodText = if ($period) { "$period days" } else { 'an unknown period' }
    Write-Information -MessageData "The usage report has $count site(s), $deleted of them deleted. It was refreshed on $refreshText, over $periodText."
    Write-Information -MessageData 'The classic sites are not selected yet: nothing was written.'

    [PSCustomObject]@{
        TenantName        = $setting.TenantName
        UsageReport       = $report
        RowCount          = $count
        DeletedRowCount   = $deleted
        ReportRefreshDate = $refresh
        ReportPeriod      = $period
    }
}
