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

## Show the names in the usage reports

The inventory starts from the SharePoint site usage report. When the tenant conceals the names in its reports, the report has no site address and no readable owner (the site name and the owner are hashed, and some exports have a zeroed site ID), so it cannot be used.

1. Open the Microsoft 365 admin center, **Settings > Org settings > Services > Reports**.
2. Turn **off** the option that conceals user, group and site names in all reports (*Conceal user, group, and site names in all reports*, or *Display concealed user, group, and site names in all reports*, depending on the admin center).
3. Save. You need a role that is allowed to change the setting.
4. Wait for the next refresh of the reports: an export taken right after the change still holds concealed names. The *Last updated* date shown on the report page tells you whether the new setting applies.

The tool checks the report it reads and stops with a message when the addresses are empty.

## Other reports of the admin center

The tenant-wide reports *SharePoint activity* (users per day) and *SharePoint site usage, pages* (page views per day) are daily totals. They are useful as indicators, but they carry no site, so they cannot feed the inventory.

The **Active sites** page of the SharePoint admin center can be filtered on **Classic sites**, which gives a quick view of the classic estate and an export of it.
