# Getting Started

> The tool is under construction: this page lists the prerequisites that are already known. The usage will be added with the first features.

## Prerequisites

- **PowerShell 7.4 or later** and **PnP.PowerShell 3.x**.
- **A Microsoft Entra app registration** for the sign-in.
- **A role that can read the reports and the sites**, for instance Reports Reader and SharePoint Administrator.

## Run

```powershell
# Once: copy the example settings file and fill it in (see the Configuration page)
Copy-Item ./src/config/SPSClassicSunset.example.psd1 ./contoso.psd1

# Inventory (read-only): nothing is changed in the tenant and no mail is sent
pwsh ./src/SPSClassicSunset.ps1 -ConfigFile ./contoso.psd1 -Phase Inventory
```

The script has two parameters. Everything else is a setting in the `.psd1` file (see [Configuration](Configuration)). Its exit code is `0` when the phase ended as planned and `1` on an error, after a message that starts with `SPSClassicSunset stopped:`. It writes what it did as information; `-InformationAction SilentlyContinue` hides it.

## The Microsoft Entra app

The checks through your tenant will sign in with an app registration that you create once. The script `src/Register-SPSClassicSunsetApp.ps1` does it in one guided run (see the [App registration](App-Registration) page, which says what it requests and how to do it by hand):

```powershell
pwsh ./src/Register-SPSClassicSunsetApp.ps1 -TenantName contoso -WhatIf   # the plan, nothing is created
pwsh ./src/Register-SPSClassicSunsetApp.ps1 -TenantName contoso
```

- The permissions are **read-only and delegated** (`Reports.Read.All` and `User.Read.All` of Microsoft Graph). The app is needed only to **verify the owners** (the setting `VerifyOwners`, below): without it the Inventory phase reads the report that you export and signs in nowhere.
- Roles: a user who may register applications creates the app, and an Application Administrator, a Cloud Application Administrator, a Privileged Role Administrator or a Global Administrator gives the consent. The person who runs the tool needs a role that may read the reports (for example Reports Reader or Global Reader).
- It needs PnP.PowerShell 3 or later (`Install-Module -Name PnP.PowerShell -Scope CurrentUser`) and a browser: sign in with an account of the tenant. The sign-in with a device code is not offered, because it is not tied to the tenant that you typed; on a machine without a browser, run the script elsewhere or register the app by hand.

## Verify the owners through Microsoft Graph

The report gives the sign-in name of the owner of each site, but it cannot say that the account is disabled, is a guest or is gone. With `VerifyOwners = $true` in the `Inventory` section (and the `ClientId` of the app, see above) the tool asks Microsoft Graph about the owners of the **kept sites only**, each owner once, in batches, **read-only**:

```powershell
@{
    TenantName = 'contoso'
    ClientId   = '<the Application (client) ID of the app>'
    Inventory  = @{ UsageReport = 'SharePointSiteUsageDetail.csv'; VerifyOwners = $true }
}
```

- A browser window opens: **sign in with an account of the tenant of `TenantName`**. The tool checks the token before it reads anything (the app, the tenant and the `User.Read.All` permission) and stops otherwise, with nothing read.
- An owner that is **not found, a guest, disabled, without a mail address, or that cannot be read** cannot be written to, and a classic site with such an owner is `REVIEW-NO-OWNER`. The file says what Graph said (`OwnerVerification`, `OwnerMail`, `OwnerEnabled`, `OwnerUserType`, `OwnerLicensed`).
- Graph does not say that an account is a **shared mailbox** or a **service account**: a shared mailbox is usually disabled, so it is caught as `Disabled`, but a service account that is enabled with a mail address is not. `OwnerLicensed` is there for information.
- The person who signs in needs a role that may read users (a Global Reader is enough), and the tenant must have given the consent to the app.

## The inventory file

The Inventory phase writes `inventory-<time of the run>.csv` in the `OutputFolder` of the settings (`Reports` next to the settings file by default). It lists the classic sites and the sites to review, with the verdict, the family, what the report says about the owner and the last activity. The columns are on the [Inventory file](Inventory) page.

- The file holds the **names of the owners**: the output folder must be outside any repository and outside the folder of the tool. The tool checks it before it reads the report, and stops otherwise.
- The file opens in Excel as it is (UTF-8 with a byte order mark; a semicolon for French and German, a comma otherwise: the `CsvDelimiter` setting changes it). An existing file is never overwritten.

## The usage report

The inventory reads the export of the SharePoint site usage report: in the Microsoft 365 admin center, **Reports > Usage > SharePoint > Site usage**, then **Export** (`SharePointSiteUsageDetail*.csv`). Name the file in the `Inventory` section of the settings (`UsageReport`).

- A file that Excel opened and saved again is read too: UTF-8, UTF-16 or Windows-1252, with a comma, a semicolon or a tab. Name the date formats that Excel wrote in `CsvDateFormats` (for example `dd/MM/yyyy`); the tool never guesses a format.
- A line that is damaged (a quote that is never closed, a row that is cut short) stops the tool and names the line. Download the report again rather than repairing it by hand.
- A size that Excel rewrote as `1,07E+12` cannot be read back: do not save the export again in Excel, or format the columns as numbers first.
- Reading the report of a large tenant takes a while (about 35 seconds for 259,000 sites); the tool shows nothing until it has read it all.

## Show the names in the usage reports

The inventory starts from the SharePoint site usage report. When the tenant conceals the names in its reports, the report has no site address and no readable owner (the site name and the owner are hashed, and some exports have a zeroed site ID), so it cannot be used.

1. Open the Microsoft 365 admin center, **Settings > Org settings > Services > Reports**.
2. Turn **off** the option that conceals user, group and site names in all reports (*Conceal user, group, and site names in all reports*, or *Display concealed user, group, and site names in all reports*, depending on the admin center).
3. Save. You need a role that is allowed to change the setting.
4. Wait for the next refresh of the reports: an export taken right after the change still holds concealed names. The *Last updated* date shown on the report page tells you whether the new setting applies.

The tool checks the report it reads. It stops, with the way to turn the option off, when half of the sites or more have no address (`Site URL`), which is how a report that conceals the names looks. It warns, and reads the report, when a few sites have no address, when owners are hashes (they cannot be mailed), or when the report is older than `MaxReportAgeDays` days (7 by default): a change made after its refresh date is not in it.

## Other reports of the admin center

The tenant-wide reports *SharePoint activity* (users per day) and *SharePoint site usage, pages* (page views per day) are daily totals. They are useful as indicators, but they carry no site, so they cannot feed the inventory.

The **Active sites** page of the SharePoint admin center can be filtered on **Classic sites**, which gives a quick view of the classic estate and an export of it.
