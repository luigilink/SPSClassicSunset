# Change log for SPSClassicSunset

The format is based on and uses the types of changes according to [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Verification of the owners through Microsoft Graph (#16), off by default (`Inventory.VerifyOwners`, which needs `ClientId`). The tool asks Graph about the owners
  of the kept sites that the report gives an address for, each owner once, in batches of 20, **read-only**: only `GET /users/<name>` requests are sent, checked
  again in the adapter that sends them, and a test lets only that adapter call `Invoke-PnPGraphMethod`. A browser window opens, and the token is checked before
  anything is read: the app must be the `ClientId`, the tenant must be the one of `TenantName`, and the token must hold `User.Read.All`. An owner is `Verified`
  only when the account exists, is enabled, is a member and has a valid mail address; `NotFound`, `Guest`, `Disabled`, `NoMail` and `Error` (a refusal, a throttling
  that went on, an answer that does not say) are not mailable, and a classic site with such an owner is `REVIEW-NO-OWNER`. Throttling is asked again after the
  wait that Graph asks for. The inventory file has five new columns (`OwnerVerification`, `OwnerMail`, `OwnerEnabled`, `OwnerUserType`, `OwnerLicensed`); without
  the setting they say `NotChecked` and are otherwise empty. `User.Read.All` is now `Used` in the table of the permissions of the app.

### Fixed

- The registration script stopped with "PnP.PowerShell 0.0 3.4.1 is loaded, and the tool needs version 3.0.0 or later" on a machine that had PnP.PowerShell
  3.4.1 (found on the first live run, before anything was changed in the tenant). `Import-Module -PassThru` gives two modules: PnP.PowerShell and a
  helper module that it brings, `RegisterPnPAssemblyResolver` (version 0.0), and the check read the versions of both as one. The check now reads the
  modules that are loaded under the name `PnP.PowerShell` after the import, and takes the highest version. The tests give the check the modules that a
  machine can have (none, too old, recent enough, the helper first or last, nothing loaded after the import).

## [0.1.0] - 2026-12-04

### Added

- App registration (#10). `src/Register-SPSClassicSunsetApp.ps1` registers the Microsoft Entra app that the tool signs in with, in one guided run: the plan
  first (the tenant and the domain of the sign-in, the name of the app, each permission with what it is for, the roles that create the app and give the
  consent; `-WhatIf` stops there and asks nothing), then a typed confirmation of the name of the tenant (refused when the input is redirected), then the app,
  its permissions and its consent through PnP.PowerShell (a browser window that goes to the domain of the tenant that was typed; the sign-in with a device
  code is not offered, because it is not tied to that tenant), then the lines for the settings file. A Microsoft tenant is refused, in any case, and the adapter that
  changes the tenant checks again and rebuilds the plan itself: a plan with another domain or other permissions is refused. A failure says what became of
  the app and what to do (name taken, account refused, consent not given, unknown). The app is the kind that a person signs in with: **delegated, read-only
  permissions** (`Reports.Read.All` and `User.Read.All` of Microsoft Graph, status Planned: the tool does not call Graph yet), no certificate and no key to
  keep, and no permission lets the tool change anything in the tenant. The App-Registration page of the wiki is generated from the table of the permissions,
  and says how to do the same by hand. The new `ClientId` setting takes the ID of the app (not used yet). A test now checks that only the functions of
  `Private/Adapters/` call PnP.PowerShell, Microsoft Graph or the web (a command called with the name of its module, such as
  `PnP.PowerShell\Remove-PnPSite`, is seen as the command), that the only command that changes a tenant is the one that registers the app, and that
  `Invoke-Expression` is not used.
- Inventory file (#9). The Inventory phase writes the sites that it keeps (the classic sites and the sites to review) to `inventory-<time of the run>.csv`
  in `OutputFolder`: one line per site, 21 columns (address, site ID, verdict, family, template, what the report says about the owner, last activity and days
  since, size in whole megabytes, counts, sharing, geography, note, line of the report, time of the run), documented on the new Inventory page of the wiki,
  which is generated from the table of the columns. The file is made to be opened in Excel: UTF-8 with a byte order mark, Windows line endings, the separator
  of the new `CsvDelimiter` setting (`Culture` by default: a semicolon for French and German, a comma otherwise; `,`, `;` and `Tab` are accepted), ISO dates,
  sizes in megabytes, numbers with digits only, whatever the culture of the machine. A value that is unknown is an empty cell, never `0`. A text from the tenant
  that starts with `=`, `+`, `-`, `@`, a tab or a carriage return gets a leading apostrophe, so that a spreadsheet does not run it (CWE-1236). The lines are written as
  the sites arrive, to a partial file that takes its name only when it is complete: a run that stops half-way leaves no file that looks like the inventory, and
  an existing file is never overwritten. The file holds the names of the owners, so the output folder is checked before the report is read: a folder inside a
  repository or inside the folder of the tool (links followed) stops the tool. The phase says where the file is and how many sites it holds.
- Owners and last activity of the sites that are kept (#8, first part: what the report says). Each site that is `CLASSIC` or to review gets a record
  with its address, template, verdict and family, what the report says about its owner and how long ago it was active. The owner has a status:
  `Account` (an address in ASCII, `name@domain`, not a guest: it can be written to), `Guest` (`#EXT#`), `Concealed` (a hash), `NoAddress`, `NoOwner` or
  `Invalid` (spaces, hidden characters, letters that are not ASCII, no domain: an address is never repaired or guessed). A classic site whose owner
  cannot be written to is `REVIEW-NO-OWNER`, and a classic site for which the report gives no address is `REVIEW-NO-ADDRESS` (it cannot be listed,
  found or written about, so it is never an action); both keep their family. An owner is concealed when either the sign-in name or the display name
  is a hash, and an address is accepted only within the limits of an address (64 characters before the @, 63 in a part of the domain, 254 in all). The last activity is the `Last Activity Date` of the report, in days of the
  calendar in UTC up to the date of the run; a site without a date is a site for which the report has no data, and its number of days is empty, never
  read as a proof of inactivity. The phase counts the kept sites, the owners that can be written to and the sites without a last activity, and the
  records are given to the next steps. The memory follows the number of kept sites, not the size of the tenant (1,863 kept sites for a report of 259,000,
  read in 36 seconds). The report cannot tell a person from a shared account or say that an account is disabled: the check through the tenant is a
  separate feature.
- Detection of the classic sites (#7). Every site of the usage report gets a verdict from the label of its template (`Root Web Template`) and
  from whether it is deleted: `CLASSIC` (kept, with its family: Publishing, Collaboration or Content), `SKIP-DELETED`, `SKIP-MODERN`,
  `SKIP-SYSTEM` (the sites of the service: the app catalog, the admin site, the My Site host, the compliance policy center, eDiscovery... never
  kept, never listed for an action, never mailed about) or `REVIEW-...` (`REVIEW-TEAM-SITE`, because the report gives the label Team Site to a
  classic team site and to a modern one without a group; `REVIEW-SPECIAL-TEMPLATE`; `REVIEW-UNKNOWN-TEMPLATE`; `REVIEW-UNKNOWN-STATE` for a site
  whose `Is Deleted` cell is empty, because only a site that is known not to be deleted can be `CLASSIC`). A label that the catalog does
  not know is never dropped: its sites are to review and the tool names the label in a warning. Labels are compared one character at a time, and
  the text cells of the report are trimmed of the spaces of ASCII only, so a non-breaking space, a zero-width space or a soft hyphen does not make
  a label into another (`Enterprise Wiki` followed by a non-breaking space is unknown, not classic). The reader of the report gives `$null` for an
  `Is Deleted` cell that is empty, where it used to give `$false`. The phase counts the verdicts and the classic sites of each family. The templates and the
  verdicts are two tables of the module, and the new Verdicts page of the wiki is generated from them.
- Refusal of a usage report that conceals the names (#6). When the tenant conceals the names of the users, the groups and the sites in its
  reports, the report has no site address, the site IDs are zeros and the owners are hashes. The Inventory phase now stops when half of the
  sites that are not deleted, or more, have no address, and the message says how to turn the option off (Microsoft 365 admin center,
  Settings > Org settings > Services > Reports), that the change reaches the reports at their next refresh, and the date of the refresh
  of the report that was read. A report with fewer sites without an address, sites without a usable site ID, or owners that are hashes is
  read with a warning. A report that was refreshed more than `MaxReportAgeDays` days before the run (7 by default, new setting) is read with a
  warning too, because a change made after its refresh date is not in it. The report is still read as a stream, with counters only.
- Reading of the SharePoint site usage report (#5). The Inventory phase reads the export `SharePointSiteUsageDetail*.csv` of the
  Microsoft 365 admin center one site at a time, so that a report of 260,000 sites does not fill the memory (35 seconds for 259,000
  sites). The structure is read strictly: a quote that is never closed, text after a closing quote, a row that is cut short or has a
  value too many, a value under a column without a name, two columns with the same name, a column that lacks or that only looks like a
  required one (a soft hyphen, a zero-width space) stop the tool and name the file and the line. The encoding is read as Excel
  writes it: UTF-8 with or without a byte order mark, UTF-16, and Windows-1252 for a file without a mark that is not UTF-8, but a byte
  that does not fit after a byte order mark stops the tool instead of being replaced. The separator (comma, semicolon, tab, `sep=`
  line) is found from the header, and the blank lines and the empty rows that Excel adds are ignored. Each cell gets its type without
  depending on the culture: ISO dates (`CsvDateFormats` names the other formats that a spreadsheet may have written), flags (`True`,
  `False`, `VRAI`, `WAHR`...) and whole numbers written with digits only (a size that Excel rewrote as `1,07E+12` is refused).
  The setting `CsvDateFormats` is new.
- Entry script `src/SPSClassicSunset.ps1` (#4), with two parameters, `-ConfigFile` and `-Phase` (`Inventory`). The phase is the public function
  `Invoke-SPSSunsetInventory` of the module, so that it is tested offline. The script writes what it did as information (hidden with
  `-InformationAction SilentlyContinue`) and exits with `0` when the phase ended as planned, or with `1` on any error, after a message that
  starts with `SPSClassicSunset stopped:` and says that nothing was changed in the tenant. For now the phase checks the settings and stops:
  the reading of the usage report is added by the next features.
- Settings file (#3): a PowerShell data file read with `Import-PowerShellDataFile` (no code runs) and checked as a whole by
  `Get-SPSSunsetSetting`, with every problem reported at once. A schema is the single source of truth: an unknown setting stops
  the tool (the message suggests the closest name and says when a setting is in the wrong section), types are strict (a boolean
  is `$true` or `$false`, never the text `'false'`), a relative path is relative to the folder of the file, a key that looks like a
  password or a secret is refused, and the Microsoft corporate tenants (`microsoft`, `microsoftonline`) and the ones of
  `RefusedTenants` are refused. Names are compared one character at a time: `TenantName` is ASCII (the Kelvin sign and a dotted
  capital I are refused) and a hidden character in the name of a setting stops the tool instead of dropping the setting.
  The first settings are `TenantName`, `OutputFolder`, `RefusedTenants` and `Inventory.UsageReport`. The Configuration page of the wiki is
  generated from the schema by `tools/Update-Documentation.ps1`, and a test fails when it is out of date.
- Project skeleton: CI workflows (Pester on Windows and Linux, PSScriptAnalyzer, release, wiki sync), contribution
  files, issue and pull request templates, security policy, the common module `SPSClassicSunset.Common` (empty for now)
  and the first wiki pages.
