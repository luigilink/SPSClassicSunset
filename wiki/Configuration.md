# Configuration

> This page is generated from the settings schema of the module. Do not edit it by hand: change the schema, then run `tools/Update-Documentation.ps1`. A test fails when this page is out of date.

SPSClassicSunset reads its settings from one PowerShell data file (`.psd1`). Copy [`src/config/SPSClassicSunset.example.psd1`](https://github.com/luigilink/SPSClassicSunset/blob/main/src/config/SPSClassicSunset.example.psd1), fill it in, and give it to the script:

```powershell
pwsh ./src/SPSClassicSunset.ps1 -ConfigFile ./contoso.psd1 -Phase Inventory
```

## How the file is read

- The file holds data only. It is read with `Import-PowerShellDataFile`, so no code in it ever runs.
- Shared settings are written at the top of the file. The settings of one phase are written in the section of that phase (`Inventory`).
- The whole file is checked before anything runs, and every problem is reported at once.
- An unknown setting stops the tool, so that a typo cannot silently disable a safeguard. The message suggests the closest name and says when a setting is in the wrong section.
- Types are strict. A number is written `25`, not `'25'`, and a boolean is `$true` or `$false`, never `'false'` (a non-empty text would count as true).
- A relative path is relative to the folder of the settings file, not to the current folder. Both `\` and `/` are accepted.
- The required settings and the existence of the input files are checked for the requested phase only.
- The tool refuses the Microsoft corporate tenants (`microsoft` and `microsoftonline`) whatever the settings say. `RefusedTenants` only adds names.

## Shared settings

Written at the top of the file.

| Setting | Type | Default | Required in | Used by | Description |
|---------|------|---------|-------------|---------|-------------|
| `TenantName` | text | (none) | Inventory | Inventory | Name of the tenant: the first part of the SharePoint address (`contoso` for `contoso.sharepoint.com`). |
| `ClientId` | GUID | (none) | no | Inventory | Application (client) ID of the Microsoft Entra app registration that the tool signs in with. The setup script `src/Register-SPSClassicSunsetApp.ps1` creates the app and shows it (see the [App registration](App-Registration) page). Required when `Inventory.VerifyOwners` is `$true`, and used only then. |
| `OutputFolder` | folder path | `Reports` | no | Inventory | Folder where the reports are written. It is created when missing. A relative path is relative to the folder of the settings file. Keep it outside the repository: the reports hold the names of sites and of people. |
| `CsvDelimiter` | one of `Culture`, `,`, `;`, `Tab` | `Culture` | no | Inventory | Separator of the CSV files the tool writes: `Culture` (the list separator of the current culture when it is a comma or a semicolon, a semicolon for French and German, a comma otherwise), `,`, `;` or `Tab`. The tool reads any of them. |
| `CsvDateFormats` | list of texts | `@()` | no | Inventory | Extra date formats accepted in the CSV files you provide, for example `dd/MM/yyyy`, for a file that a spreadsheet saved again. ISO 8601 dates (`2026-10-26`), which the reports of Microsoft 365 use, are always accepted. The value `Culture` also accepts the date patterns of the current culture. The tool never guesses a format, because a day and a month swapped would change how long a site has been inactive. |
| `MaxReportAgeDays` | whole number, 1 to 365 | `7` | no | Inventory | A usage report that was refreshed more than this many days before the run is reported as old (a warning, not a refusal): a change made after its refresh date, in the tenant or in the setting that conceals the names, is not in it. The reports are refreshed every few days, so a report is rarely less than two days old. |
| `RefusedTenants` | list of texts | `@()` | no | Inventory | Tenant names that the tool refuses, in addition to the built-in list (`microsoft`, `microsoftonline`), which cannot be removed. |

## Inventory section

Written inside `Inventory = @{ ... }`. Only the Inventory phase uses them.

| Setting | Type | Default | Required in | Used by | Description |
|---------|------|---------|-------------|---------|-------------|
| `UsageReport` | file path | (none) | Inventory | Inventory | The export of the SharePoint site usage report (`SharePointSiteUsageDetail*.csv`) of the Microsoft 365 admin center. The report must show the names of the sites and of their owners: the option that conceals them in all reports must be off (see [Getting Started](Getting-Started)). A relative path is relative to the folder of the settings file. |
| `VerifyOwners` | `$true` or `$false` | `$false` | no | Inventory | Verifies the owners of the kept sites through Microsoft Graph: whether the account exists, is enabled, is a member (not a guest) and has a mail address. **Off by default: the Inventory phase then reads the report only and signs in nowhere.** When it is `$true` the tool opens a browser window (sign in with an account of the tenant of `TenantName`), needs `ClientId`, and reads the accounts of the owners, each one once, in batches, read-only (the `User.Read.All` permission of the app). The token is checked before anything is read: the app, the tenant and the permission must be the right ones. An owner that cannot be verified is not written to, and a classic site whose owner is not verified is `REVIEW-NO-OWNER`. |

## Checks across settings

- `TenantName` must not be a refused tenant.
