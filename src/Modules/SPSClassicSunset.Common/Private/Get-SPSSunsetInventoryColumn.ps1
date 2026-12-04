function Get-SPSSunsetInventoryColumn {
    <#
        .SYNOPSIS
        Returns the columns of the inventory file, in the order they are written.

        .DESCRIPTION
        This table is the single source of truth for the columns of the CSV file that the Inventory phase writes and that a person opens in a
        spreadsheet. The order and the kind of each column are decided here, tools/Update-Documentation.ps1 writes the Inventory page of the wiki
        from it, and a test fails when the page is out of date.

        Each row has: Name, Kind, Source and Description. Source is the property of the record of the site that the cell comes from (empty for
        GeneratedOn). The kind says how a value is written (see ConvertTo-SPSSunsetReportCell), whatever the culture of the machine:

        - Text: a text that comes from the tenant, neutralized against formula injection (CWE-1236).
        - Guid: a GUID, in lowercase, empty when the value is empty, is not a GUID or is all zeros.
        - Boolean: True or False.
        - WholeNumber: a whole number written with digits only. A value that is unknown stays empty: it is never written as 0.
        - Megabytes: a size in bytes written as whole megabytes (1 MB = 1,048,576 bytes), rounded half away from zero. Unknown stays empty.
        - Date: a date in ISO 8601, in UTC (2026-10-28).
        - Run: the time of the run, in the compact form that survives a spreadsheet (20261028T163000Z).

        The file holds the owners of the sites, which is personal data: it is written to the output folder, which is never inside a repository.

        .EXAMPLE
        Get-SPSSunsetInventoryColumn | Where-Object { $_.Kind -eq 'Date' }
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.PSObject[]])]
    param ()

    $rows = @(
        , @('Url', 'Text', 'SiteUrl', 'The address of the site.')
        , @('SiteId', 'Guid', 'SiteId', 'The ID of the site, in lowercase. Empty when the report has none.')
        , @('Verdict', 'Text', 'Verdict', 'What the tool concluded: CLASSIC, or a REVIEW- verdict (see the Verdicts page). The sites that are left out are not in the file.')
        , @('Family', 'Text', 'Family', 'The family of a classic site: Publishing, Collaboration or Content. Empty for a site that is not classic.')
        , @('Template', 'Text', 'Template', 'The template of the site, as the report writes it (for example Enterprise Wiki).')
        , @('OwnerDisplayName', 'Text', 'OwnerDisplayName', 'The name of the owner, as the report writes it.')
        , @('OwnerPrincipalName', 'Text', 'OwnerPrincipalName', 'The sign-in name of the owner, as the report writes it.')
        , @('OwnerStatus', 'Text', 'OwnerStatus', 'What the report says about the owner: Account, Guest, Concealed, NoAddress, NoOwner or Invalid (see the Verdicts page).')
        , @('OwnerMailable', 'Boolean', 'OwnerMailable', 'True when the owner has an address that can be written to: as far as the report says, or, when the owners were verified, as far as Microsoft Graph says.')
        , @('OwnerVerification', 'Text', 'OwnerVerification', 'What Microsoft Graph says about the owner: Verified, NotFound, Guest, Disabled, NoMail or Error. NotChecked when the owners were not verified (the setting `Inventory.VerifyOwners` is off) or when the report gives no address to ask about.')
        , @('OwnerMail', 'Text', 'OwnerMail', 'The mail address of the owner as Microsoft Graph gives it, in lowercase. It may differ from the sign-in name. Empty unless the owner is Verified.')
        , @('OwnerEnabled', 'Boolean', 'OwnerEnabled', 'True when the account of the owner is enabled, according to Microsoft Graph. Empty when it was not verified.')
        , @('OwnerUserType', 'Text', 'OwnerUserType', 'The kind of account of the owner according to Microsoft Graph (Member or Guest). Empty when it was not verified.')
        , @('OwnerLicensed', 'Boolean', 'OwnerLicensed', 'True when the account of the owner has a license, according to Microsoft Graph, for information: an account of a person is usually licensed, and a service account often is not. It decides nothing.')
        , @('LastActivity', 'Date', 'LastActivityDate', 'The last activity date of the report. Empty when the report gives none: that is not a proof of inactivity.')
        , @('DaysSinceLastActivity', 'WholeNumber', 'DaysSinceLastActivity', 'The days of the calendar between LastActivity and the day of the run. Empty when LastActivity is.')
        , @('StorageUsedMB', 'Megabytes', 'StorageUsedBytes', 'The storage in use, in whole megabytes.')
        , @('FileCount', 'WholeNumber', 'FileCount', 'The number of files.')
        , @('ActiveFileCount', 'WholeNumber', 'ActiveFileCount', 'The number of files that were active over the period of the report.')
        , @('PageViewCount', 'WholeNumber', 'PageViewCount', 'The number of page views over the period of the report.')
        , @('ExternalSharing', 'Boolean', 'ExternalSharing', 'True when the site can be shared with people outside the organization.')
        , @('GeoLocation', 'Text', 'GeoLocation', 'The geography of the site (for example EUR).')
        , @('SensitivityLabelId', 'Guid', 'SensitivityLabelId', 'The ID of the sensitivity label of the site, empty when it has none.')
        , @('Note', 'Text', 'Note', 'Why the site has its verdict, in a sentence.')
        , @('ReportLine', 'WholeNumber', 'Line', 'The line of the usage report where the site is, to find it again.')
        , @('GeneratedOn', 'Run', '', 'The time of the run, in UTC, the same on every line.')
    )

    foreach ($row in $rows) {
        [PSCustomObject]@{
            Name        = $row[0]
            Kind        = $row[1]
            Source      = $row[2]
            Description = $row[3]
        }
    }
}
