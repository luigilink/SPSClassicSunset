# =====================================================================================
# SPSClassicSunset - settings file (example)
#
# Copy this file, fill it in, and give it to the script:
#   pwsh ./src/SPSClassicSunset.ps1 -ConfigFile ./contoso.psd1 -Phase Inventory
#
# A setting you do not write keeps the default shown in its comment. An unknown setting
# stops the tool. A relative path is relative to the folder of this file.
# Every setting is explained on the Configuration page of the wiki.
# =====================================================================================
@{
    # ---- Shared by every phase ------------------------------------------------------

    # Required. The first part of your SharePoint address: contoso for contoso.sharepoint.com.
    TenantName     = 'contoso'

    # Application (client) ID of the Microsoft Entra app that the tool signs in with. Required when Inventory.VerifyOwners is $true.
    # src/Register-SPSClassicSunsetApp.ps1 creates the app and shows this value (see the App-Registration page of the wiki).
    # ClientId       = '11111111-2222-3333-4444-555555555555'

    # Folder where the reports are written (created when missing). Keep it outside the repository.
    # OutputFolder   = 'Reports'

    # A usage report that was refreshed more than this many days before the run is reported as old (a warning).
    # MaxReportAgeDays = 7

    # Tenant names that the tool refuses, in addition to microsoft and microsoftonline.
    # RefusedTenants = @()

    # Separator of the CSV files that the tool writes: Culture (a semicolon for French and German, a comma otherwise), ',', ';' or 'Tab'.
    # CsvDelimiter = 'Culture'

    # Extra date formats for a CSV file that a spreadsheet saved again, for example dd/MM/yyyy.
    # The dates of the reports of Microsoft 365 (2026-10-26) are always accepted.
    # CsvDateFormats = @()

    # ---- Inventory phase ------------------------------------------------------------

    Inventory      = @{
        # Required. The export of the SharePoint site usage report of the Microsoft 365 admin
        # center. The names of the sites and of their owners must not be concealed.
        UsageReport = 'SharePointSiteUsageDetail.csv'

        # Verify the owners of the kept sites through Microsoft Graph (read-only, a browser window opens, ClientId is required). Off by default: the
        # tool then reads the report only and signs in nowhere.
        # VerifyOwners = $false
    }
}
