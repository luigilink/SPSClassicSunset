# Verdicts

> This page is generated from the verdict catalog and the template catalog of the module. Do not edit it by hand: change the catalogs, then run `tools/Update-Documentation.ps1`. A test fails when this page is out of date.

Every site of the usage report gets a verdict, and never none: an action (`CLASSIC`), a `SKIP-...` (nothing to do, with the reason) or a `REVIEW-...` (a person must look at it).

## Verdicts

| Verdict | Meaning |
|---------|---------|
| `CLASSIC` | The site runs on a classic experience. It is kept in the inventory, with its family (Publishing, Collaboration or Content). |
| `REVIEW-NO-ADDRESS` | A classic site for which the report gives no address (Site URL). It cannot be listed, found or written about, so it is never an action. It keeps its family. A person finds the site. |
| `REVIEW-NO-OWNER` | A classic site whose owner cannot be written to from what the report says: no address, a guest, an address that is not valid, or a name that is concealed. It keeps its family. A person finds an owner. |
| `SKIP-DELETED` | The site is deleted. Nothing to do, and what is missing on its row does not say that the names are concealed. |
| `SKIP-MODERN` | A modern site (a Microsoft 365 group site, a communication site, a channel site). Nothing to do. |
| `SKIP-SYSTEM` | A site of the service (the admin site, the app catalog, the My Site host...). The tool never keeps it, never lists it for an action and never mails about it. |
| `REVIEW-TEAM-SITE` | The label Team Site covers a classic team site and a modern team site without a Microsoft 365 group. A person (or a later check through the tenant) tells which. |
| `REVIEW-SPECIAL-TEMPLATE` | A known template that is neither plainly classic nor plainly modern (a search center, a Project Online site, the classic video portal). A person decides. |
| `REVIEW-UNKNOWN-STATE` | The report does not say whether the site is deleted (the Is Deleted cell is empty). Only a site that is known not to be deleted can be CLASSIC, so a person looks at it. |
| `REVIEW-UNKNOWN-TEMPLATE` | The label of the template is empty or is not in the catalog. The site is never dropped without a word: a person looks at it, and the catalog is completed. |

## How the verdict is decided

1. A site that is deleted is `SKIP-DELETED`, whatever its template.
2. A site for which the report does not say whether it is deleted (the `Is Deleted` cell is empty) is `REVIEW-UNKNOWN-STATE`, whatever its template: only a site that is known not to be deleted can be `CLASSIC`.
3. Otherwise the label of its template (the `Root Web Template` column of the report) is looked up in the table below, one character at a time, whatever the case. Only the spaces, the tabs and the line breaks of ASCII around the label are ignored: a non-breaking space, a zero-width space or a soft hyphen is a character of the label, so a label that has one is not the label that it looks like, and an empty label is unknown.
4. A classic template gives `CLASSIC`, with its family. A modern template gives `SKIP-MODERN`, a template of the service gives `SKIP-SYSTEM`, `Team Site` gives `REVIEW-TEAM-SITE` and a special template gives `REVIEW-SPECIAL-TEMPLATE`.
5. A label that is not in the table gives `REVIEW-UNKNOWN-TEMPLATE`. The tool names it in a warning, so that the table is completed: a site is never dropped without a verdict.
6. A site that is `CLASSIC` but has no address in the report becomes `REVIEW-NO-ADDRESS`, and one whose owner cannot be written to from what the report says (see below) becomes `REVIEW-NO-OWNER`. The address comes first. They keep their family.

The report names a template with its label in English, not with its code. The code, when it is known, is in the note.

## The owner and the last activity

The usage report gives the sign-in name of the owner and a display name. The tool reads what the report says and asks the tenant nothing, so it cannot tell a person from a shared account and cannot tell that an account is disabled.

| Status of the owner | Meaning | Can be written to |
|---------------------|---------|-------------------|
| `Account` | The sign-in name is an address (ASCII, `name@domain`) that is not the name of a guest. | yes |
| `Guest` | The sign-in name holds `#EXT#`: an external account. | no |
| `Concealed` | The sign-in name or the display name is a hash: the names are concealed in the report. | no |
| `NoAddress` | The report gives a name but no address (a group, or an account that is gone). | no |
| `NoOwner` | The report gives neither. | no |
| `Invalid` | The sign-in name is not an address that the tool can use (spaces, hidden characters, characters that are not ASCII, no domain, or a length that no address has: more than 64 characters before the @, more than 63 in a part of the domain, more than 254 in all). | no |

An address is never repaired or guessed: a mail that is read wrongly goes to somebody else.

With `Inventory.VerifyOwners` on, Microsoft Graph is asked about each owner that has an address (see [Getting Started](Getting-Started)): the owner is `Verified` only when the account exists, is enabled, is a member and has a valid mail address. `NotFound`, `Guest`, `Disabled`, `NoMail` and `Error` (a refusal, a throttling that went on, an answer that does not say) cannot be written to, and a `CLASSIC` site with such an owner becomes `REVIEW-NO-OWNER`.

The last activity is the `Last Activity Date` of the report. A site without a date is a site for which the report has no data, not a site that was never active: the number of days is empty, and it is never read as a proof of inactivity. Days are counted in days of the calendar, in UTC, up to the date of the run, and never below zero.

## Families of the classic sites

- **Publishing:** the publishing sites and the wikis, which run on the classic publishing features.
- **Collaboration:** the team-like classic sites (blog, project site, community site and portal, the classic team site of the SharePoint Online configuration).
- **Content:** the document center and the records center.

## Templates

| Template (label of the report) | Kind | Family | Verdict | Note |
|--------------------------------|------|--------|---------|------|
| `Enterprise Wiki` | Classic | Publishing | `CLASSIC` | ENTERWIKI#0, the classic wiki that runs on the publishing features. |
| `Publishing Site` | Classic | Publishing | `CLASSIC` | PUBLISHING#0, the classic publishing site. |
| `Publishing Site with Workflow` | Classic | Publishing | `CLASSIC` | CMSPUBLISHING#0, the classic publishing site with an approval workflow. |
| `Publishing Portal` | Classic | Publishing | `CLASSIC` | BLANKINTERNETCONTAINER#0, the classic publishing portal. |
| `Blog` | Classic | Collaboration | `CLASSIC` | BLOG#0, the classic blog. |
| `Project Site` | Classic | Collaboration | `CLASSIC` | PROJECTSITE#0, the classic project site. |
| `Community Site` | Classic | Collaboration | `CLASSIC` | COMMUNITY#0, the classic community site. |
| `Community Portal` | Classic | Collaboration | `CLASSIC` | COMMUNITYPORTAL#0, the classic community portal. |
| `Team Site - SharePoint Online configuration` | Classic | Collaboration | `CLASSIC` | EHS#1, the classic team site of the SharePoint Online configuration. |
| `Document Center` | Classic | Content | `CLASSIC` | BDR#0, the classic document center. |
| `Records Center` | Classic | Content | `CLASSIC` | OFFILE#1, the classic records center. |
| `Team Site` | TeamSite |  | `REVIEW-TEAM-SITE` | STS#0 is a classic team site; STS#3 is a modern team site without a Microsoft 365 group. The report gives the same label to both. |
| `Enterprise Search Center` | Special |  | `REVIEW-SPECIAL-TEMPLATE` | SRCHCEN#0, the classic search center: it is part of the search of the tenant, not a site that a team owns. |
| `Basic Search Center` | Special |  | `REVIEW-SPECIAL-TEMPLATE` | SRCHCENTERLITE#0, the classic basic search center. |
| `Project Web App Site` | Special |  | `REVIEW-SPECIAL-TEMPLATE` | PWA#0, a Project Online site: it follows the end of life of Project Online, not the one of the classic sites. |
| `Video Portal` | Special |  | `REVIEW-SPECIAL-TEMPLATE` | The classic video portal of Office 365 Video. |
| `Group` | Modern |  | `SKIP-MODERN` | GROUP#0, a modern team site connected to a Microsoft 365 group. |
| `Team Channel` | Modern |  | `SKIP-MODERN` | TEAMCHANNEL#0 and #1, the site of a private or shared channel of Teams. |
| `Site Page Publishing` | Modern |  | `SKIP-MODERN` | SITEPAGEPUBLISHING#0, a modern communication site. |
| `Video Channel / Knowledge Magazine` | Modern |  | `SKIP-MODERN` | A modern topic or video site. |
| `PointPublishing Personal` | Modern |  | `SKIP-MODERN` | A modern personal publishing site (Sway, Stream and the like). |
| `Tenant Admin Site` | System |  | `SKIP-SYSTEM` | TENANTADMIN#0, the site of the SharePoint admin center. |
| `App Catalog Site` | System |  | `SKIP-SYSTEM` | APPCATALOG#0, the app catalog: it holds the apps of the tenant and cannot be retired. |
| `My Site Host` | System |  | `SKIP-SYSTEM` | SPSMSITEHOST#0, the host of the personal sites. |
| `Compliance Policy Center` | System |  | `SKIP-SYSTEM` | POLICYCTR#0, the site of the compliance policies. |
| `eDiscovery` | System |  | `SKIP-SYSTEM` | EDISC#0, an eDiscovery center. |
| `SharePoint Online Tenant Fundamental Site` | System |  | `SKIP-SYSTEM` | A site that the service creates for the tenant. |
| `Content Type Hub` | System |  | `SKIP-SYSTEM` | CONTENTTYPEHUB#0, the site that publishes the content types of the tenant. |
| `Redirect Site` | System |  | `SKIP-SYSTEM` | REDIRECTSITE#0, a site that redirects to another address. |

## What the kinds mean

- **Classic:** a site that runs on a classic experience. It is kept in the inventory.
- **Modern:** a modern site. It is left out.
- **System:** a site of the service, that a tenant has once and that nobody retires (the admin site, the app catalog, the My Site host...). It is never kept, never listed for an action, and never mailed about.
- **TeamSite:** the label `Team Site` does not say whether the site is a classic team site or a modern one without a Microsoft 365 group. A person looks at it.
- **Special:** a known template that is neither plainly classic nor plainly modern. A person decides.
