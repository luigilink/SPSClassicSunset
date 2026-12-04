# Design decisions

This page records the main decisions behind SPSClassicSunset and the facts they rest on. It changes only through a pull request, so that the reasons stay visible.

| # | Subject | Decision in one line |
|---|---------|----------------------|
| D1 | Name, license, versions | Public, MIT, 0.x pre-releases until a real run is validated |
| D2 | Architecture and settings | One script, one common module, settings in a `.psd1` file |
| D3 | Inventory source | The usage reports of Microsoft 365, not a loop over every site |
| D4 | Enrichment | Owners and activity only for the classic sites that the inventory keeps |
| D5 | Who decides | A person reviews the list and the mailing before anything is sent |
| D6 | Tests and CI | Offline Pester 6 tests, Windows and Linux CI |

## D1 - Name, license, versions

- **Name:** SPSClassicSunset, in the SPS* family. The SPO prefix is not used, because it belongs to Microsoft.
- **Visibility and license:** public repository, MIT license.
- **Versions:** 0.x pre-releases (tags `v0.*` are published as pre-releases). Version 1.0.0 comes only after a real run has been validated on a production tenant.

## D2 - Architecture and settings

- One entry script, `src/SPSClassicSunset.ps1`, with few parameters; everything else is a setting in a `.psd1` file read with `Import-PowerShellDataFile` (data only, no code runs).
- One common module, `SPSClassicSunset.Common`, with `Public/` and `Private/` functions named `<Verb>-SPSSunset<Noun>`.
- The module is offline by design: only the functions in `Private/Adapters/` call PnP.PowerShell or Microsoft Graph, so the tests run without a tenant.
- The settings file is validated as a whole before anything runs. An unknown key stops the tool.

## D3 - Inventory source

- On a large tenant, `Get-SPOSite` over every site takes too long, so the inventory starts from the **SharePoint site usage report** (one file for the whole tenant, one line per site, with the template, the owner, the last activity date and the size).
- The report must show names. A report with concealed names has no site address and no readable owner: the tool refuses it instead of guessing (see [Getting Started](Getting-Started)).
- The report is a snapshot: its *Last updated* date can lag behind the date of the export, and a change of the privacy setting reaches it only at the next refresh.

## D4 - Enrichment

- The report finds the classic sites; owners and last activity are read only for those sites, so the cost follows the number of classic sites and not the size of the tenant.
- The **Active sites** page of the SharePoint admin center can be filtered on classic sites and exported: it is an alternative entry point for the list of classic sites.

## D5 - A person decides

- The tool proposes, a person decides. Nothing is changed in the tenant and no mail is sent by default.
- A mailing is shown in a dry run first, then sent only after a typed confirmation, with a cap on the number of mails per run.

## D6 - Tests and CI

- Offline Pester 6 tests with made-up fixtures (`contoso`, made-up GUIDs), on Windows and Linux, and PSScriptAnalyzer on `src` and `tools`.
