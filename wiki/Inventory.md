# Inventory file

> This page is generated from the table of the columns of the module. Do not edit it by hand: change the table, then run `tools/Update-Documentation.ps1`. A test fails when this page is out of date.

The Inventory phase writes one CSV file, `inventory-<time of the run>.csv` (for example `inventory-20261028T163000Z.csv`), in the `OutputFolder` of the settings. It has one line per site that the inventory keeps: the classic sites and the sites to review. The sites that are left out (modern, of the service, deleted) are not in it.

## How the file is written

- **Made to be opened in a spreadsheet.** UTF-8 with a byte order mark, so that Excel reads the accents; Windows line endings; and the separator of the `CsvDelimiter` setting (a semicolon for French and German by default, a comma otherwise).
- **The same on every machine.** Dates are ISO 8601 (`2026-10-28`), the time of the run is `20261028T163000Z`, sizes are whole megabytes, numbers have digits only. Nothing depends on the culture of the machine that wrote the file. Excel shows an ISO date in the format of its language and, when it saves the file again, may write it in that format: name the format in `CsvDateFormats` to read it back.
- **Unknown is empty, never 0.** A value that the report does not give (a last activity, a size) is an empty cell: `0` would say that the value is known.
- **A text from the tenant is never a formula.** A text that starts with `=`, `+`, `-`, `@`, a tab or a carriage return gets a leading apostrophe, so that a spreadsheet does not run it (CSV injection, CWE-1236).
- **A file that is half written is never left.** The lines go to a `.partial` file that takes its name only when it is complete. A run that stops half-way leaves no file that looks like the inventory.
- **Never overwritten.** An existing file is not replaced: a run that starts in the same second as an earlier one stops.
- **Personal data.** The file holds the names and the sign-in names of the owners. The output folder is checked before the report is read, and the tool refuses a folder that is inside a repository or inside the folder of the tool, so that the file cannot be committed. The `.gitignore` of the repository also blocks `*.csv` and `Reports/`.

## Columns

| Column | Kind | Description |
|--------|------|-------------|
| `Url` | Text | The address of the site. |
| `SiteId` | Guid | The ID of the site, in lowercase. Empty when the report has none. |
| `Verdict` | Text | What the tool concluded: CLASSIC, or a REVIEW- verdict (see the Verdicts page). The sites that are left out are not in the file. |
| `Family` | Text | The family of a classic site: Publishing, Collaboration or Content. Empty for a site that is not classic. |
| `Template` | Text | The template of the site, as the report writes it (for example Enterprise Wiki). |
| `OwnerDisplayName` | Text | The name of the owner, as the report writes it. |
| `OwnerPrincipalName` | Text | The sign-in name of the owner, as the report writes it. |
| `OwnerStatus` | Text | What the report says about the owner: Account, Guest, Concealed, NoAddress, NoOwner or Invalid (see the Verdicts page). |
| `OwnerMailable` | Boolean | True when the owner has an address that can be written to: as far as the report says, or, when the owners were verified, as far as Microsoft Graph says. |
| `OwnerVerification` | Text | What Microsoft Graph says about the owner: Verified, NotFound, Guest, Disabled, NoMail or Error. NotChecked when the owners were not verified (the setting `Inventory.VerifyOwners` is off) or when the report gives no address to ask about. |
| `OwnerMail` | Text | The mail address of the owner as Microsoft Graph gives it, in lowercase. It may differ from the sign-in name. Empty unless the owner is Verified. |
| `OwnerEnabled` | Boolean | True when the account of the owner is enabled, according to Microsoft Graph. Empty when it was not verified. |
| `OwnerUserType` | Text | The kind of account of the owner according to Microsoft Graph (Member or Guest). Empty when it was not verified. |
| `OwnerLicensed` | Boolean | True when the account of the owner has a license, according to Microsoft Graph, for information: an account of a person is usually licensed, and a service account often is not. It decides nothing. |
| `LastActivity` | Date | The last activity date of the report. Empty when the report gives none: that is not a proof of inactivity. |
| `DaysSinceLastActivity` | WholeNumber | The days of the calendar between LastActivity and the day of the run. Empty when LastActivity is. |
| `StorageUsedMB` | Megabytes | The storage in use, in whole megabytes. |
| `FileCount` | WholeNumber | The number of files. |
| `ActiveFileCount` | WholeNumber | The number of files that were active over the period of the report. |
| `PageViewCount` | WholeNumber | The number of page views over the period of the report. |
| `ExternalSharing` | Boolean | True when the site can be shared with people outside the organization. |
| `GeoLocation` | Text | The geography of the site (for example EUR). |
| `SensitivityLabelId` | Guid | The ID of the sensitivity label of the site, empty when it has none. |
| `Note` | Text | Why the site has its verdict, in a sentence. |
| `ReportLine` | WholeNumber | The line of the usage report where the site is, to find it again. |
| `GeneratedOn` | Run | The time of the run, in UTC, the same on every line. |

## Kinds of values

- **Text:** a text that comes from the tenant, neutralized against formula injection.
- **Guid:** a GUID in lowercase. Empty when the value is empty, is not a GUID or is all zeros.
- **Boolean:** `True` or `False`.
- **WholeNumber:** digits only. Unknown stays empty.
- **Megabytes:** a size in bytes written as whole megabytes (1 MB = 1,048,576 bytes), rounded half away from zero. Unknown stays empty.
- **Date:** ISO 8601, in UTC (`2026-10-28`).
- **Run:** the time of the run, in the compact form `20261028T163000Z`.
