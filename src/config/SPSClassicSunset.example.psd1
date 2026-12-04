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

    # Folder where the reports are written (created when missing). Keep it outside the repository.
    # OutputFolder   = 'Reports'

    # Tenant names that the tool refuses, in addition to microsoft and microsoftonline.
    # RefusedTenants = @()

    # ---- Inventory phase ------------------------------------------------------------

    Inventory      = @{
        # Required. The export of the SharePoint site usage report of the Microsoft 365 admin
        # center. The names of the sites and of their owners must not be concealed.
        UsageReport = 'SharePointSiteUsageDetail.csv'
    }
}
