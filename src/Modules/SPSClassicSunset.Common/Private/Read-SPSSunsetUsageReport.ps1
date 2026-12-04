function Read-SPSSunsetUsageReport {
    <#
        .SYNOPSIS
        Reads the SharePoint site usage report (CSV) of the Microsoft 365 admin center as a stream of typed records, one per site.

        .DESCRIPTION
        The report is the export of Reports > Usage > SharePoint > Site usage (SharePointSiteUsageDetail*.csv), or the same report
        from Microsoft Graph. The file is read with Read-SPSSunsetCsvRecord (strict structure, tolerant encoding, one record at a
        time), and each cell is given the type of its column, whatever the culture of the machine:

        - dates are ISO 8601 (2026-10-26), or a format of CsvDateFormats for a file that a spreadsheet rewrote;
        - the flags are True and False, or the words of a spreadsheet in its own language;
        - the counts and the sizes are whole numbers written with digits only;
        - the site ID is a lowercase GUID, and is empty when the cell is empty, is not a GUID or is all zeros, which is what a report
          that conceals the names shows.

        A value that cannot be read stops the tool, with the name of the file, the line and the column: a value that is read the wrong
        way would hide a site, or give it the activity of another.

        This function does not judge the report: a report that conceals the names is read like any other, and refused by the checks that
        come after it.

        The records have: Line, ReportRefreshDate, SiteId, SiteUrl, OwnerDisplayName, IsDeleted, LastActivityDate, SensitivityLabelId,
        ExternalSharing, UnmanagedDevicePolicy, GeoLocation, FileCount, ActiveFileCount, PageViewCount, VisitedPageCount,
        AnonymousLinkCount, CompanyLinkCount, SecureLinkForGuestCount, SecureLinkForMemberCount, StorageUsedBytes,
        StorageAllocatedBytes, ReportPeriod, RootWebTemplate and OwnerPrincipalName. A date, a flag or a number that the cell leaves
        empty is $null, and so is IsDeleted: a cell that does not say whether the site is deleted is not a site that is not deleted. A column
        that the file does not have is $null.

        A text cell is trimmed of the spaces, tabs and line breaks of ASCII only. The other spaces (a non-breaking space, a thin space) are
        characters of the text: removing them would turn a label, an address or a name into another, and the text would be read as it was
        not written.

        The records are written as the file is read, one at a time: on a report of 260,000 sites, a consumer that works on each record
        (ForEach-Object) holds one in memory. Do not collect the records in a foreach statement over this function, which waits for all of
        them.

        .PARAMETER Path
        Path of the CSV file.

        .PARAMETER DateFormat
        Extra date formats from the CsvDateFormats setting.

        .EXAMPLE
        Read-SPSSunsetUsageReport -Path .\SharePointSiteUsageDetail.csv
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

    $name = Split-Path -Path $Path -Leaf

    # Property, column, kind of value. The order is the one of the records.
    $spec = @(
        @{ Property = 'ReportRefreshDate'; Column = 'Report Refresh Date'; Kind = 'Date' }
        @{ Property = 'SiteId'; Column = 'Site Id'; Kind = 'Id' }
        @{ Property = 'SiteUrl'; Column = 'Site URL'; Kind = 'Text' }
        @{ Property = 'OwnerDisplayName'; Column = 'Owner Display Name'; Kind = 'Text' }
        @{ Property = 'IsDeleted'; Column = 'Is Deleted'; Kind = 'Deleted' }
        @{ Property = 'LastActivityDate'; Column = 'Last Activity Date'; Kind = 'Date' }
        @{ Property = 'SensitivityLabelId'; Column = 'Site Sensitivity Label Id'; Kind = 'Text' }
        @{ Property = 'ExternalSharing'; Column = 'External Sharing'; Kind = 'Flag' }
        @{ Property = 'UnmanagedDevicePolicy'; Column = 'Unmanaged Device Policy'; Kind = 'Text' }
        @{ Property = 'GeoLocation'; Column = 'Geo Location'; Kind = 'Text' }
        @{ Property = 'FileCount'; Column = 'File Count'; Kind = 'Number' }
        @{ Property = 'ActiveFileCount'; Column = 'Active File Count'; Kind = 'Number' }
        @{ Property = 'PageViewCount'; Column = 'Page View Count'; Kind = 'Number' }
        @{ Property = 'VisitedPageCount'; Column = 'Visited Page Count'; Kind = 'Number' }
        @{ Property = 'AnonymousLinkCount'; Column = 'Anonymous Link Count'; Kind = 'Number' }
        @{ Property = 'CompanyLinkCount'; Column = 'Company Link Count'; Kind = 'Number' }
        @{ Property = 'SecureLinkForGuestCount'; Column = 'Secure Link For Guest Count'; Kind = 'Number' }
        @{ Property = 'SecureLinkForMemberCount'; Column = 'Secure Link For Member Count'; Kind = 'Number' }
        @{ Property = 'StorageUsedBytes'; Column = 'Storage Used (Byte)'; Kind = 'Number' }
        @{ Property = 'StorageAllocatedBytes'; Column = 'Storage Allocated (Byte)'; Kind = 'Number' }
        @{ Property = 'ReportPeriod'; Column = 'Report Period'; Kind = 'Number' }
        @{ Property = 'RootWebTemplate'; Column = 'Root Web Template'; Kind = 'Text' }
        @{ Property = 'OwnerPrincipalName'; Column = 'Owner Principal Name'; Kind = 'Text' }
    )
    $required = @('Site Id', 'Site URL', 'Last Activity Date', 'Is Deleted', 'Root Web Template')
    $optional = @($spec | ForEach-Object { $_.Column } | Where-Object { $_ -notin $required })

    # The same date, flag or size comes back on many rows: each text is read once. One table per kind of value.
    $cache = @{ Date = @{}; Flag = @{}; Number = @{}; Deleted = @{} }
    $asciiSpace = [System.Char[]](' ', "`t", "`r", "`n")
    $position = $null
    $state = @{}

    Read-SPSSunsetCsvRecord -Path $Path -RequiredColumn $required -OptionalColumn $optional -State $state | ForEach-Object {
        $row = $_
        if ($null -eq $position) {
            # Where each column is, found once, one character at a time: -1 for a column that the file does not have.
            $position = [System.Int32[]]::new($spec.Count)
            for ($column = 0; $column -lt $spec.Count; $column++) {
                $position[$column] = -1
                for ($candidate = 0; $candidate -lt $state.Names.Count; $candidate++) {
                    if ([System.String]::Equals($state.Names[$candidate], $spec[$column].Column, [System.StringComparison]::OrdinalIgnoreCase)) {
                        $position[$column] = $candidate
                        break
                    }
                }
            }
        }

        $record = [System.Collections.Specialized.OrderedDictionary]::new()
        $record['Line'] = $state.Line
        for ($column = 0; $column -lt $spec.Count; $column++) {
            $item = $spec[$column]
            if ($position[$column] -lt 0) {
                $record[$item.Property] = $null
                continue
            }

            $text = $row[$position[$column]]
            switch ($item.Kind) {
                'Text' { $record[$item.Property] = $text.Trim($asciiSpace) }
                'Id' { $record[$item.Property] = ConvertTo-SPSSunsetId -Value $text }
                default {
                    $table = $cache[$item.Kind]
                    if (-not $table.ContainsKey($text)) {
                        try {
                            $table[$text] = switch ($item.Kind) {
                                'Date' { ConvertTo-SPSSunsetDate -Text $text -DateFormat $DateFormat }
                                'Number' { ConvertTo-SPSSunsetWholeNumber -Text $text }
                                default { ConvertTo-SPSSunsetBoolean -Text $text }
                            }
                        }
                        catch {
                            throw "File '$name', line $($state.Line), column '$($item.Column)': $($_.Exception.Message)"
                        }
                    }

                    $record[$item.Property] = $table[$text]
                }
            }
        }

        [PSCustomObject]$record
    }
}
