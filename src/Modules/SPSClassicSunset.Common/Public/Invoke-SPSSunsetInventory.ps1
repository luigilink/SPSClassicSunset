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

        Every site gets a verdict from its template (see the Verdicts page of the wiki): CLASSIC (kept, with its family), SKIP-... (deleted,
        modern, or a site of the service such as the app catalog) or REVIEW-... (a person looks at it). A template that the catalog does not
        know is never dropped: it is REVIEW-UNKNOWN-TEMPLATE, and the phase names it.

        Each site that is kept (CLASSIC or REVIEW-...) is given what the report says about its owner (an address that can be written to, a guest, no
        address...) and about its last activity. A classic site without an address is REVIEW-NO-ADDRESS, and one whose owner cannot be written to is REVIEW-NO-OWNER. The owners are not checked through
        the tenant yet: the report cannot tell a person from a shared account or a disabled account.

        The sites that are kept are written to the inventory file (inventory-<time of the run>.csv, see the Inventory page of the wiki) in the output
        folder. The file holds the names and the addresses of the owners, so the folder must be outside any repository and outside the folder of the
        tool: that is checked before the report is read. An existing file is never overwritten.

        For now the phase stops there, and says so: the checks through the tenant are added by the next features.

        With Inventory.VerifyOwners the owners of the kept sites are verified through Microsoft Graph (see Invoke-SPSSunsetOwnerCheck): a browser window opens,
        the token is checked for the app, the tenant and the permission, and each owner is read once, read-only. A classic site whose owner is not verified
        (not found, a guest, disabled, no mail address, or not readable) is REVIEW-NO-OWNER. Without it, the phase signs in nowhere.

        Returns an object with the tenant name, the full path of the usage report, the number of sites in it (RowCount), the number of
        them that are deleted (DeletedRowCount), the refresh date (ReportRefreshDate) and the period in days (ReportPeriod) that the
        report states, the number of sites of each verdict (VerdictCount), the number of classic sites of each family (FamilyCount), the
        templates that the catalog does not know (UnknownTemplate), the records of the sites that are kept (Site) and the full path of the
        inventory file (InventoryFile).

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

    # Before the report is read, which takes a while: a folder that is refused must not be found out afterwards.
    $toolRoot = Split-Path -Path (Split-Path -Path $script:ModuleRoot -Parent) -Parent
    Assert-SPSSunsetOutsideRepository -Path $setting.OutputFolder -ToolRoot $toolRoot

    Write-Information -MessageData "SPSClassicSunset inventory: the settings of '$($setting.ConfigPath)' are valid (tenant '$($setting.TenantName)')."
    Write-Information -MessageData "Reading the usage report '$report'."

    $summary = Measure-SPSSunsetUsageReport -Path $report -DateFormat $setting.CsvDateFormats -Now $Now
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

    # The owners are verified through the tenant only when the settings say so, and before the counts are told, so that they are the final ones. A sign-in
    # that cannot be made, or that is not the right one, stops the phase here, before any file is written.
    $ownerCounts = $null
    if ($setting.Inventory.VerifyOwners -eq $true) {
        $owners = @($summary.Site | Where-Object { $_.OwnerStatus -ceq 'Account' } | ForEach-Object { $_.OwnerPrincipalName })
        Write-Information -MessageData "Verifying the owners through Microsoft Graph: $($owners.Count) site(s) have an owner with an address. A browser window opens: sign in with an account of the tenant '$($setting.TenantName)'."
        $table = Invoke-SPSSunsetOwnerCheck -PrincipalName $owners -TenantName $setting.TenantName -ClientId $setting.ClientId
        $merged = Merge-SPSSunsetOwnerVerification -Site @($summary.Site) -Verification $table
        $summary.Site = $merged.Site
        $summary.VerdictCount['CLASSIC'] -= $merged.ClassicToReview
        $summary.VerdictCount['REVIEW-NO-OWNER'] += $merged.ClassicToReview
        $ownerCounts = @($merged.Site | Where-Object { $_.OwnerVerification -cne 'NotChecked' } | Group-Object -Property OwnerVerification | Sort-Object -Property Name | ForEach-Object { "$($_.Name) $($_.Count)" }) -join ', '
    }

    $count = $summary.RowCount
    $deleted = $summary.DeletedRowCount
    $refresh = $summary.ReportRefreshDate
    $period = $summary.ReportPeriod

    $refreshText = if ($refresh) { $refresh.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture) } else { 'an unknown date' }
    $periodText = if ($period) { "$period days" } else { 'an unknown period' }
    Write-Information -MessageData "The usage report has $count site(s), $deleted of them deleted. It was refreshed on $refreshText, over $periodText."

    $verdict = $summary.VerdictCount
    $families = @($summary.FamilyCount.Keys | ForEach-Object { "$_ $($summary.FamilyCount[$_])" }) -join ', '
    $classic = $verdict['CLASSIC'] + $verdict['REVIEW-NO-OWNER'] + $verdict['REVIEW-NO-ADDRESS']
    $classicText = if ($classic -gt 0) { " ($families), $($verdict['REVIEW-NO-ADDRESS']) of them without an address, $($verdict['REVIEW-NO-OWNER']) without an owner to write to" } else { '' }
    Write-Information -MessageData "Classic sites: $classic$classicText."
    Write-Information -MessageData "To review: $($verdict['REVIEW-TEAM-SITE']) team site(s) that may be classic or modern, $($verdict['REVIEW-SPECIAL-TEMPLATE']) of a special template, $($verdict['REVIEW-UNKNOWN-TEMPLATE']) of a template that the tool does not know, $($verdict['REVIEW-UNKNOWN-STATE']) that the report does not say are deleted or not."
    Write-Information -MessageData "Left out: $($verdict['SKIP-MODERN']) modern site(s), $($verdict['SKIP-SYSTEM']) site(s) of the service, $($verdict['SKIP-DELETED']) deleted site(s)."
    if ($summary.UnknownTemplate.Count -gt 0) {
        $names = @($summary.UnknownTemplate | ForEach-Object { "'$(ConvertTo-SPSSunsetVisibleText -Text $_.Template -AsciiOnly)' ($($_.Count))" }) -join ', '
        Write-Warning -Message "The report names templates that the tool does not know, so their sites are to review: $names. Tell the project, so that the catalog is completed."
    }


    $kept = @($summary.Site)
    $mailable = @($kept | Where-Object { $_.OwnerMailable }).Count
    $unknownActivity = @($kept | Where-Object { -not $_.LastActivityKnown }).Count
    Write-Information -MessageData "Kept sites: $($kept.Count). Owner with an address that can be written to: $mailable. Without: $($kept.Count - $mailable). Last activity not given by the report: $unknownActivity."

    $file = @($kept) | Export-SPSSunsetInventory -OutputFolder $setting.OutputFolder -Delimiter $setting.CsvDelimiterChar -GeneratedOn $Now
    Write-Information -MessageData "Inventory file: '$file' ($($kept.Count) site(s))."
    if ($null -ne $ownerCounts) {
        $whatWasChecked = if ($ownerCounts) { $ownerCounts } else { 'none' }
        Write-Information -MessageData "Owners verified through Microsoft Graph: $whatWasChecked. Nothing was changed in the tenant."
    }
    else {
        Write-Information -MessageData 'The owners were not verified through the tenant (Inventory.VerifyOwners is off): the report says what it says. Nothing was changed in the tenant.'
    }

    [PSCustomObject]@{
        TenantName        = $setting.TenantName
        UsageReport       = $report
        RowCount          = $count
        DeletedRowCount   = $deleted
        ReportRefreshDate = $refresh
        ReportPeriod      = $period
        VerdictCount      = $summary.VerdictCount
        FamilyCount       = $summary.FamilyCount
        UnknownTemplate   = $summary.UnknownTemplate
        Site              = $summary.Site
        InventoryFile     = $file
    }
}
