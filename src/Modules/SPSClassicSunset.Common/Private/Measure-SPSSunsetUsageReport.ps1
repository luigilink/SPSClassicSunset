function Measure-SPSSunsetUsageReport {
    <#
        .SYNOPSIS
        Reads the whole usage report once, as a stream, and counts what says whether the names are shown.

        .DESCRIPTION
        The report is read with Read-SPSSunsetUsageReport, one site at a time, and nothing is kept but counters: a report of 260,000 sites
        is not held in memory. A site that is deleted is counted apart, because it is not a site to take care of, and what is missing
        on its row does not say that the names are concealed.

        The counters are those of the sites that are not deleted (Live; a site for which the report does not say is counted as live, because it is
        not known to be deleted): the sites without an address (EmptyUrl) or without a usable site ID
        (EmptySiteId: the cell is empty, is not a GUID or is all zeros), and the sites whose owner is a hash (HashedOwner: 32 hexadecimal
        characters, the way a report that conceals the names writes a name). FirstEmptyUrlLine is the line of the first site without an address.

        Every site is also given its verdict (Get-SPSSunsetSiteVerdict) and the verdicts are counted: VerdictCount has one entry per verdict of the
        catalog, zero included, FamilyCount has one per family of the classic sites, and UnknownTemplate lists the labels of the templates that
        are not in the catalog, with the number of sites of each (the 20 that have the most sites).

        The sites that the inventory keeps (CLASSIC or a REVIEW-... verdict, see ConvertTo-SPSSunsetInventoryRecord) are given a record and kept, in Site:
        they are a small part of the report, so the memory follows the number of classic sites and not the size of the tenant. The verdict counts are
        those of the final verdicts, REVIEW-NO-OWNER included.

        Returns RowCount, DeletedRowCount, LiveRowCount, EmptyUrlCount, EmptySiteIdCount, HashedOwnerCount, FirstEmptyUrlLine, VerdictCount,
        FamilyCount, UnknownTemplate, Site, ReportRefreshDate and ReportPeriod (those of the first row, which the report repeats on every row).

        .PARAMETER Path
        Path of the usage report (CSV).

        .PARAMETER DateFormat
        Extra date formats from the CsvDateFormats setting.

        .PARAMETER Now
        The date of the run, in UTC, for the days since the last activity.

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
        $DateFormat = @(),

        [Parameter()]
        [System.DateTime]
        $Now = [System.DateTime]::UtcNow
    )

    $hash = [System.Text.RegularExpressions.Regex]::new('\A[0-9A-Fa-f]{32}\z', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)
    $total = @{ Rows = [System.Int64]0; Deleted = [System.Int64]0; EmptyUrl = [System.Int64]0; EmptySiteId = [System.Int64]0; HashedOwner = [System.Int64]0; FirstEmptyUrlLine = $null; Refresh = $null; Period = $null }

    # The verdict depends on the label of the template and on whether the site is deleted, and there are few labels: each one is looked up once.
    $catalog = @(Get-SPSSunsetTemplateCatalog)
    $verdictCount = [ordered]@{}
    foreach ($row in Get-SPSSunsetVerdictCatalog) {
        $verdictCount[$row.Verdict] = [System.Int64]0
    }

    $familyCount = [ordered]@{}
    foreach ($family in @($catalog | Where-Object { $_.Kind -eq 'Classic' } | ForEach-Object { $_.Family } | Select-Object -Unique)) {
        $familyCount[$family] = [System.Int64]0
    }

    $verdictOf = @{}
    $unknown = @{}
    $kept = [System.Collections.Generic.List[System.Object]]::new()

    Read-SPSSunsetUsageReport -Path $Path -DateFormat $DateFormat | ForEach-Object {
        $state = if ($_.IsDeleted -eq $true) { 'D' } elseif ($_.IsDeleted -eq $false) { 'L' } else { 'U' }
        $verdictKey = "$state|$($_.RootWebTemplate)"
        if (-not $verdictOf.ContainsKey($verdictKey)) {
            $verdictOf[$verdictKey] = Get-SPSSunsetSiteVerdict -Template $_.RootWebTemplate -IsDeleted $_.IsDeleted -Catalog $catalog
        }

        $verdict = $verdictOf[$verdictKey]
        $final = $verdict.Verdict
        if ($final -ceq 'CLASSIC' -or $final.StartsWith('REVIEW-', [System.StringComparison]::Ordinal)) {
            $record = ConvertTo-SPSSunsetInventoryRecord -Row $_ -Verdict $verdict -Now $Now
            $kept.Add($record)
            $final = $record.Verdict
        }

        $verdictCount[$final]++
        if ($verdict.Family) {
            $familyCount[$verdict.Family]++
        }

        if ($verdict.Verdict -eq 'REVIEW-UNKNOWN-TEMPLATE') {
            $unknown[$_.RootWebTemplate] = 1 + [System.Int64]$unknown[$_.RootWebTemplate]
        }

        if ($total.Rows -eq 0) {
            $total.Refresh = $_.ReportRefreshDate
            $total.Period = $_.ReportPeriod
        }

        $total.Rows++
        if ($_.IsDeleted -eq $true) {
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
        VerdictCount      = $verdictCount
        FamilyCount       = $familyCount
        UnknownTemplate   = @($unknown.GetEnumerator() | Sort-Object -Property @{ Expression = { $_.Value }; Descending = $true }, @{ Expression = { $_.Key } } | Select-Object -First 20 | ForEach-Object { [PSCustomObject]@{ Template = $_.Key; Count = $_.Value } })
        Site              = $kept.ToArray()
        ReportRefreshDate = $total.Refresh
        ReportPeriod      = $total.Period
    }
}
