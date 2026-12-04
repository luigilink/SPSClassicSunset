function Measure-SPSSunsetUsageReport {
    <#
        .SYNOPSIS
        Reads the whole usage report once, as a stream, and counts what says whether the names are shown.

        .DESCRIPTION
        The report is read with Read-SPSSunsetUsageReport, one site at a time, and nothing is kept but counters: a report of 260,000 sites
        is not held in memory. A site that is deleted is counted apart, because it is not a site to take care of, and what is missing
        on its row does not say that the names are concealed.

        The counters are those of the sites that are not deleted (Live): the sites without an address (EmptyUrl) or without a usable site ID
        (EmptySiteId: the cell is empty, is not a GUID or is all zeros), and the sites whose owner is a hash (HashedOwner: 32 hexadecimal
        characters, the way a report that conceals the names writes a name). FirstEmptyUrlLine is the line of the first site without an address.

        Returns RowCount, DeletedRowCount, LiveRowCount, EmptyUrlCount, EmptySiteIdCount, HashedOwnerCount, FirstEmptyUrlLine, ReportRefreshDate
        and ReportPeriod (those of the first row, which the report repeats on every row).

        .PARAMETER Path
        Path of the usage report (CSV).

        .PARAMETER DateFormat
        Extra date formats from the CsvDateFormats setting.

        .EXAMPLE
        Measure-SPSSunsetUsageReport -Path .\SharePointSiteUsageDetail.csv
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.PSObject])]
    param
    (
        [Parameter(Mandatory = $true)]
        [System.String]
        $Path,

        [Parameter()]
        [AllowNull()]
        [AllowEmptyCollection()]
        [System.String[]]
        $DateFormat = @()
    )

    $hash = [System.Text.RegularExpressions.Regex]::new('\A[0-9A-Fa-f]{32}\z', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)
    $total = @{ Rows = [System.Int64]0; Deleted = [System.Int64]0; EmptyUrl = [System.Int64]0; EmptySiteId = [System.Int64]0; HashedOwner = [System.Int64]0; FirstEmptyUrlLine = $null; Refresh = $null; Period = $null }

    Read-SPSSunsetUsageReport -Path $Path -DateFormat $DateFormat | ForEach-Object {
        if ($total.Rows -eq 0) {
            $total.Refresh = $_.ReportRefreshDate
            $total.Period = $_.ReportPeriod
        }

        $total.Rows++
        if ($_.IsDeleted) {
            $total.Deleted++
            return
        }

        if (-not $_.SiteUrl) {
            if ($total.EmptyUrl -eq 0) {
                $total.FirstEmptyUrlLine = $_.Line
            }

            $total.EmptyUrl++
        }

        if (-not $_.SiteId) {
            $total.EmptySiteId++
        }

        if ($hash.IsMatch("$($_.OwnerDisplayName)") -or $hash.IsMatch("$($_.OwnerPrincipalName)")) {
            $total.HashedOwner++
        }
    }

    [PSCustomObject]@{
        RowCount          = $total.Rows
        DeletedRowCount   = $total.Deleted
        LiveRowCount      = $total.Rows - $total.Deleted
        EmptyUrlCount     = $total.EmptyUrl
        EmptySiteIdCount  = $total.EmptySiteId
        HashedOwnerCount  = $total.HashedOwner
        FirstEmptyUrlLine = $total.FirstEmptyUrlLine
        ReportRefreshDate = $total.Refresh
        ReportPeriod      = $total.Period
    }
}
