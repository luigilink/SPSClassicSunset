function Get-SPSSunsetUsageReportCheck {
    <#
        .SYNOPSIS
        Says whether a usage report can be used, from the counters of Measure-SPSSunsetUsageReport.

        .DESCRIPTION
        A tenant can conceal the names of the users, the groups and the sites in all its reports. The report then has no site address (the Site URL
        is empty), the site IDs can be zeros and the owners are hashes: nothing can be found, listed or mailed from it. The option is turned off in
        the Microsoft 365 admin center, and the change reaches the reports only at their next refresh, so a report that is downloaded right after
        the change still conceals the names.

        The names are concealed when half of the sites that are not deleted or more have no address: the address is what every next step needs.
        The tool refuses such a report (Concealed, with the message to show), and never guesses an address. A smaller share of sites without an
        address is not the setting: it is told as a warning, and each of those sites is for a person to look at.

        Warnings, without refusing the report: sites without an address (below half), sites without a usable site ID, sites whose owner is a hash
        (the owners cannot be mailed), and a report that was refreshed more than MaxAgeDays days ago, because a change of the setting, or of the
        tenant, after the date of the refresh is not in it.

        Returns Concealed (a boolean), Message (the text to stop the tool with, empty when the report is not refused) and Warning (the texts to warn with).

        .PARAMETER Summary
        What Measure-SPSSunsetUsageReport gives.

        .PARAMETER ReportName
        The name of the file, for the messages.

        .PARAMETER Now
        The date of the run, in UTC.

        .PARAMETER MaxAgeDays
        Beyond this many days since the refresh, the report is said to be old.

        .EXAMPLE
        Get-SPSSunsetUsageReportCheck -Summary $summary -ReportName 'SharePointSiteUsageDetail.csv' -Now ([datetime]::UtcNow) -MaxAgeDays 7
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.PSObject])]
    param
    (
        [Parameter(Mandatory = $true)]
        [System.Management.Automation.PSObject]
        $Summary,

        [Parameter(Mandatory = $true)]
        [System.String]
        $ReportName,

        [Parameter(Mandatory = $true)]
        [System.DateTime]
        $Now,

        [Parameter(Mandatory = $true)]
        [System.Int32]
        $MaxAgeDays
    )

    $invariant = [System.Globalization.CultureInfo]::InvariantCulture
    $live = [System.Int64]$Summary.LiveRowCount
    $emptyUrl = [System.Int64]$Summary.EmptyUrlCount
    $warnings = [System.Collections.Generic.List[System.String]]::new()

    $refresh = $Summary.ReportRefreshDate
    $refreshText = if ($refresh) { $refresh.ToString('yyyy-MM-dd', $invariant) } else { 'an unknown date' }

    $concealed = ($live -gt 0 -and ($emptyUrl * 2) -ge $live)

    $message = ''
    if ($concealed) {
        $details = [System.Collections.Generic.List[System.String]]::new()
        $details.Add("$emptyUrl of its $live site(s) have no address (Site URL)")
        if ($Summary.EmptySiteIdCount -gt 0) {
            $details.Add("$($Summary.EmptySiteIdCount) have no usable site ID (empty or all zeros)")
        }

        if ($Summary.HashedOwnerCount -gt 0) {
            $details.Add("$($Summary.HashedOwnerCount) have an owner that is a hash")
        }

        $line = if ($Summary.FirstEmptyUrlLine) { " The first one is at line $($Summary.FirstEmptyUrlLine)." } else { '' }
        $message = "The usage report '$ReportName' conceals the names: $($details -join '; ').$line The tool needs the address and the owners of the sites, and never guesses them. " +
        "A Global Administrator can turn this off in the Microsoft 365 admin center (Settings > Org settings > Services > Reports: clear 'Display concealed user, group, and site names in all reports'). " +
        "The change reaches the reports at their next refresh: this one was refreshed on $refreshText, so check the 'Last updated' date on the report page, then download the report again."
    }
    elseif ($emptyUrl -gt 0) {
        $line = if ($Summary.FirstEmptyUrlLine) { " The first one is at line $($Summary.FirstEmptyUrlLine)." } else { '' }
        $warnings.Add("$emptyUrl of the $live site(s) of '$ReportName' have no address (Site URL), so they cannot be listed or mailed.$line Each of them is for a person to look at.")
    }

    if (-not $concealed -and $Summary.EmptySiteIdCount -gt 0) {
        $warnings.Add("$($Summary.EmptySiteIdCount) of the $live site(s) of '$ReportName' have no usable site ID (empty, not a GUID or all zeros): they can be found by their address only.")
    }

    if (-not $concealed -and $Summary.HashedOwnerCount -gt 0) {
        $warnings.Add("$($Summary.HashedOwnerCount) of the $live site(s) of '$ReportName' have an owner that is a hash: the names of the people are concealed, so these owners cannot be mailed. Turn off the option that conceals names in the reports (Microsoft 365 admin center, Settings > Org settings > Services > Reports), then download the report again after its next refresh.")
    }

    if ($refresh) {
        $age = [System.Math]::Floor(($Now.ToUniversalTime().Date - $refresh.ToUniversalTime().Date).TotalDays)
        if ($age -gt $MaxAgeDays) {
            $warnings.Add("The usage report '$ReportName' was refreshed on $refreshText, $age days before this run (the limit of MaxReportAgeDays is $MaxAgeDays). A change made after that date, in the tenant or in the setting that conceals the names, is not in it: download the report again once its 'Last updated' date is recent.")
        }
    }
    else {
        $warnings.Add("The usage report '$ReportName' does not say when it was refreshed, so its age cannot be checked.")
    }

    [PSCustomObject]@{
        Concealed = $concealed
        Message   = $message
        Warning   = $warnings.ToArray()
    }
}
