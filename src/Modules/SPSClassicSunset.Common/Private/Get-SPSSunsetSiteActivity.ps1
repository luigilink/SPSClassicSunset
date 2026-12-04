function Get-SPSSunsetSiteActivity {
    <#
        .SYNOPSIS
        Says how long ago a site was last active, from the date that the usage report gives.

        .DESCRIPTION
        The date is the Last Activity Date of the report. A site for which the report gives no date is not a site that was never active: the
        report may not have the data (a site that is new, or one that the report does not cover), so Known is false and the number of days
        is $null. A caller never reads a missing date as a proof of inactivity.

        The number of days is the number of days of the calendar, in UTC, between the date of the last activity and the date of the run,
        never below zero: a date that is a little after the clock of the machine (the report is made elsewhere) is today.

        Returns Known, LastActivityDate (in UTC, or $null) and DaysSinceLastActivity (a whole number, or $null).

        .PARAMETER LastActivityDate
        The Last Activity Date of the report, or $null.

        .PARAMETER Now
        The date of the run, in UTC.

        .EXAMPLE
        Get-SPSSunsetSiteActivity -LastActivityDate ([datetime]'2026-09-30') -Now ([datetime]::UtcNow)
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.PSObject])]
    param
    (
        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [System.Nullable[System.DateTime]]
        $LastActivityDate,

        [Parameter(Mandatory = $true)]
        [System.DateTime]
        $Now
    )

    if ($null -eq $LastActivityDate) {
        return [PSCustomObject]@{ Known = $false; LastActivityDate = $null; DaysSinceLastActivity = $null }
    }

    # A nullable date that has a value reaches the function as the date itself.
    $last = ([System.DateTime]$LastActivityDate).ToUniversalTime()
    $days = [System.Int64][System.Math]::Floor(($Now.ToUniversalTime().Date - $last.Date).TotalDays)

    [PSCustomObject]@{
        Known                 = $true
        LastActivityDate      = $last
        DaysSinceLastActivity = [System.Math]::Max([System.Int64]0, $days)
    }
}
