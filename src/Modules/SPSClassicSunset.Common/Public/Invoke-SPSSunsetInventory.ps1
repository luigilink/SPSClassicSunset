function Invoke-SPSSunsetInventory {
    <#
        .SYNOPSIS
        The Inventory phase of SPSClassicSunset.

        .DESCRIPTION
        Reads and checks the settings file, then reads the SharePoint site usage report that the settings name. The phase only reads:
        nothing is changed in the tenant and no mail is sent. The report is read one site at a time, so that a report of 260,000 sites
        does not fill the memory, and it is read to its end: a value that cannot be read, or a line that is damaged, stops the tool
        before anything is written.

        A report that conceals the names (half of the sites or more have no address) is refused, with the way to turn the option off; a
        report with fewer sites without an address, sites whose owner is a hash, or a report that is old is read, with a warning.

        For now the phase stops after these checks, and says so: the detection of the classic sites, the owners and the inventory file are
        added by the next features.

        Returns an object with the tenant name, the full path of the usage report, the number of sites in it (RowCount), the number of
        them that are deleted (DeletedRowCount), and the refresh date (ReportRefreshDate) and the period in days (ReportPeriod) that the
        report states.

        .PARAMETER ConfigFile
        The settings file (.psd1).

        .PARAMETER Now
        The date of the run, in UTC, for the age of the report. The tests give one; a run uses the clock.

        .EXAMPLE
        Invoke-SPSSunsetInventory -ConfigFile .\contoso.psd1
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.PSObject])]
    param
    (
        [Parameter(Mandatory = $true)]
        [System.String]
        $ConfigFile,

        [Parameter()]
        [System.DateTime]
        $Now = [System.DateTime]::UtcNow
    )

    $setting = Get-SPSSunsetSetting -Path $ConfigFile -Phase Inventory
    $report = $setting.Inventory.UsageReport

    Write-Information -MessageData "SPSClassicSunset inventory: the settings of '$($setting.ConfigPath)' are valid (tenant '$($setting.TenantName)')."
    Write-Information -MessageData "Reading the usage report '$report'."

    $summary = Measure-SPSSunsetUsageReport -Path $report -DateFormat $setting.CsvDateFormats
    $name = Split-Path -Path $report -Leaf
    if ($summary.RowCount -eq 0) {
        throw "The usage report '$name' has no row. Download the report again from the Microsoft 365 admin center (Reports > Usage > SharePoint)."
    }

    $check = Get-SPSSunsetUsageReportCheck -Summary $summary -ReportName $name -Now $Now -MaxAgeDays $setting.MaxReportAgeDays
    if ($check.Concealed) {
        throw $check.Message
    }

    foreach ($warning in $check.Warning) {
        Write-Warning -Message $warning
    }

    $count = $summary.RowCount
    $deleted = $summary.DeletedRowCount
    $refresh = $summary.ReportRefreshDate
    $period = $summary.ReportPeriod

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
