# SPSClassicSunset - Release Notes

## [0.1.0] - 2026-12-04

First pre-release. SPSClassicSunset reads the **SharePoint site usage report** that you export from the Microsoft 365 admin center, finds the **classic sites**
of a SharePoint Online tenant, and writes an **inventory file** that opens in Excel: one line per classic site or site to review, with its verdict, its family,
what the report says about its owner, its last activity and its size. It is **read-only**: it changes nothing in the tenant, and sends no mail. It was built
for large tenants: a report of about 260,000 sites is read in about 35 seconds, one site at a time.

### Added

- **Inventory phase.** `pwsh ./src/SPSClassicSunset.ps1 -ConfigFile ./contoso.psd1 -Phase Inventory`. Reads the export (UTF-8, UTF-16 or Windows-1252, any
  separator, as Excel saves it), refuses a report that **conceals the names** with the way to turn the option off, warns about an old report, and gives
  every site a verdict. [Wiki](https://github.com/luigilink/SPSClassicSunset/wiki/Getting-Started) (#3, #4, #5, #6).
- **Classic sites and verdicts.** `CLASSIC` with a family (Publishing, Collaboration, Content); the sites of the service (**app catalog**, admin site, My Site
  host...), the modern sites and the deleted ones are left out; `REVIEW-...` for what a person must look at (`Team Site`, special or unknown templates, no
  owner, no address). A template that the tool does not know is never dropped. [Wiki](https://github.com/luigilink/SPSClassicSunset/wiki/Verdicts) (#7, #8).
- **Owner and last activity**, as the report says them: an address that can be written to, a guest, a concealed or invalid name; a missing date is never read
  as inactivity. [Wiki](https://github.com/luigilink/SPSClassicSunset/wiki/Verdicts) (#8).
- **Inventory file.** `inventory-<time of the run>.csv`: UTF-8 with a byte order mark, the separator of your language, ISO dates, unknown values empty (never 0),
  no formula injection, never half written, never overwritten, and never in a repository. [Wiki](https://github.com/luigilink/SPSClassicSunset/wiki/Inventory) (#9).
- **App registration script.** `src/Register-SPSClassicSunsetApp.ps1` registers the Microsoft Entra app that the next features will sign in with: the plan
  first (`-WhatIf`), a typed confirmation of the tenant, **read-only delegated permissions** only (`Reports.Read.All`, `User.Read.All`), a browser sign-in, no
  certificate and no key to keep. [Wiki](https://github.com/luigilink/SPSClassicSunset/wiki/App-Registration) (#10).

### Upgrade notes

- This is the first release: there is nothing to upgrade. Copy `config\SPSClassicSunset.example.psd1`, fill in `TenantName` and `Inventory.UsageReport`, and run
  the Inventory phase. The tool needs **PowerShell 7.4 or later**. PnP.PowerShell 3 is needed only by the app registration script.
- **Turn off the option that conceals names in the reports** (Microsoft 365 admin center, Settings, Org settings, Services, Reports), then export the report after
  its next refresh: with the names concealed, the tool stops. See [Getting Started](https://github.com/luigilink/SPSClassicSunset/wiki/Getting-Started).
- The inventory holds **the names and the sign-in names of the owners**: keep the output folder outside any repository (the tool checks it).
- Pre-release: the settings and the columns of the file may change in a 0.x version, and the change log says when they do.

### What has been tested

- About 900 automated tests pass on Windows and Linux (continuous integration) with PowerShell 7, and the code analysis is clean. The tests use made-up data only.
- The reading of the report was run on exports of two real tenants, one of about 259,000 sites and one of about 10,000: the structure, the encoding, the
  verdicts and the owners of the first one, and the refusal of a report that conceals the names with both. The inventory file was read back with an independent
  CSV reader on a made-up report of 20,000 sites.
- **The app registration script has not been run against a real tenant yet**: its plan, its refusals and the adapter are tested with a stand-in for the
  PnP.PowerShell command. Start with `-WhatIf` on a lab tenant, and tell what happens (https://github.com/luigilink/SPSClassicSunset/issues).
- **The inventory file has not been opened in Excel on a French or a German machine in this release**; the separator, the byte order mark and the formats were
  checked by tests and with another reader.

### Known issues

- The owner is read from the report: the tool cannot tell a person from a shared account, nor say that an account is disabled (issue 16).
- The label `Team Site` is shared by classic and modern team sites, so these sites are to review (issue 17).
- The tool does not call Microsoft Graph yet: the permissions of the app are marked *Planned*.

### Not in this release

- Checks through the tenant (owners, the `Team Site` template), scoring and waves, the HTML dashboard, and the mails to the owners (0.1.1, 0.2.0 and 0.3.0).
- A sign-in with a certificate for a run that nobody watches (issue 20).

A full list of changes in each version can be found in the [change log](CHANGELOG.md)
