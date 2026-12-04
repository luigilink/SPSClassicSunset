# SPSClassicSunset

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Contributor Covenant](https://img.shields.io/badge/Contributor%20Covenant-2.1-4baaaa.svg)](CODE_OF_CONDUCT.md)
[![SPSClassicSunset CI Pester Tests](https://github.com/luigilink/SPSClassicSunset/actions/workflows/pester.yml/badge.svg)](https://github.com/luigilink/SPSClassicSunset/actions/workflows/pester.yml)
[![PowerShell](https://img.shields.io/badge/PowerShell-7.4%2B-5391FE?logo=powershell&logoColor=white)](https://github.com/PowerShell/PowerShell)
[![PnP.PowerShell](https://img.shields.io/badge/PnP.PowerShell-3.x-0078D4)](https://www.powershellgallery.com/packages/PnP.PowerShell)

**SPSClassicSunset** is a PowerShell tool that inventories the **classic sites** of a **SharePoint Online** tenant (classic team sites, publishing portals, wikis, and the other sites that run on the classic experience), finds their owners and their last activity, and prepares their retirement: a prioritized list, an HTML dashboard and the notification of the owners.

> **Pre-release.** The tool is published in 0.x versions: [0.1.0](https://github.com/luigilink/SPSClassicSunset/releases) reads the usage report that you export and writes the inventory; the checks through the tenant come next. Read the release notes before you use it, and use it on a non-production tenant until a real run has been validated.

## Why

Microsoft is retiring the classic experiences of SharePoint Online step by step. On a large tenant, nobody knows which sites are still classic, who owns them, and whether anyone still uses them. A `Get-SPOSite` loop over hundreds of thousands of sites is far too slow to answer that, so SPSClassicSunset starts from the **usage reports** of Microsoft 365 (one file for the whole tenant), and only enriches the sites that need a closer look.

## How it works

1. **Inventory (read-only).** Reads the SharePoint site usage report, keeps the classic sites, and writes one line per site: address, template, owners, last activity, size.
2. **Prioritize.** Scores each site (inactive, no valid owner, publishing, …) and proposes waves of remediation.
3. **Report.** Builds a self-contained HTML dashboard to share with the people who run the project.
4. **Notify (after review).** Prepares the message of each owner, shows it in a dry run, and sends it only after a typed confirmation.

## Safeguards

- **Read-only by default.** Nothing is changed in the tenant, and no mail is sent, unless the settings and a typed confirmation say so.
- **Dry run first.** Every mailing is simulated before it is sent.
- **Capped runs.** A run sends at most a set number of mails.
- **Explicit verdicts.** Every site gets a verdict: an action, a `SKIP-...` (nothing to do, with the reason) or a `REVIEW-...` (a person must look at it).

## Requirements

- **PowerShell 7.4 or later** and **PnP.PowerShell 3.x**.
- **A Microsoft Entra app registration** for the sign-in (only to verify the owners).
- **Usage reports that show names.** In the Microsoft 365 admin center, under **Settings > Org settings > Services > Reports**, the option that conceals user, group and site names in all reports (its label reads *Conceal user, group, and site names in all reports*, or *Display concealed user, group, and site names in all reports*, depending on the admin center) must be **off**. If it is on, the reports have no site address and no readable owner, and the tool stops. The change reaches the reports at the next refresh of the report, not at once.
- **A role that can read the reports and the sites**, for instance Reports Reader and SharePoint Administrator.
- **To verify the owners through Microsoft Graph (optional, off by default):** the app registration that `src/Register-SPSClassicSunsetApp.ps1` creates, with read-only delegated permissions (see the [App registration](https://github.com/luigilink/SPSClassicSunset/wiki/App-Registration) page), and `VerifyOwners = $true` in the settings. Without it the Inventory phase signs in nowhere.

## Usage

```powershell
# Inventory (read-only): nothing is changed in the tenant and no mail is sent
pwsh ./src/SPSClassicSunset.ps1 -ConfigFile ./contoso.psd1 -Phase Inventory
```

The script has two parameters. Everything else is a setting in the `.psd1` file (see `src/config/SPSClassicSunset.example.psd1`). Its exit code is `0` when the phase ended as planned and `1` on an error. See [Getting Started](https://github.com/luigilink/SPSClassicSunset/wiki/Getting-Started).

## Quick links

- 📖 [Documentation (Wiki)](https://github.com/luigilink/SPSClassicSunset/wiki)
- 🚀 [Getting Started](https://github.com/luigilink/SPSClassicSunset/wiki/Getting-Started)
- 🧭 [Design decisions](https://github.com/luigilink/SPSClassicSunset/wiki/Design-Decisions)
- 📝 [Changelog](CHANGELOG.md)
- 🔒 [Security policy](SECURITY.md)
- 🤝 [Contributing](.github/CONTRIBUTING.md)

## Disclaimer

SPSClassicSunset is provided as is, without warranty (see [LICENSE](LICENSE)). It can send e-mails to the owners of sites: check the dry run before every real mailing, and start with a small batch.

## Code of conduct

This project adopts the [Contributor Covenant](CODE_OF_CONDUCT.md).
