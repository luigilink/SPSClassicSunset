function Get-SPSSunsetVerdictPage {
    <#
        .SYNOPSIS
        Builds the text of the Verdicts page of the wiki from the verdict catalog and the template catalog.

        .DESCRIPTION
        The page is generated, so that a verdict or a template cannot exist without its documentation. tools/Update-Documentation.ps1 writes it,
        and a test fails when the committed page differs from this text. The text uses LF line endings.

        .EXAMPLE
        Get-SPSSunsetVerdictPage
    #>
    [CmdletBinding()]
    [OutputType([System.String])]
    param ()

    $tick = [System.Char]96
    $lines = [System.Collections.Generic.List[System.String]]::new()

    $lines.Add('# Verdicts')
    $lines.Add('')
    $lines.Add('> This page is generated from the verdict catalog and the template catalog of the module. Do not edit it by hand: change the catalogs, then run `tools/Update-Documentation.ps1`. A test fails when this page is out of date.')
    $lines.Add('')
    $lines.Add('Every site of the usage report gets a verdict, and never none: an action (`CLASSIC`), a `SKIP-...` (nothing to do, with the reason) or a `REVIEW-...` (a person must look at it).')
    $lines.Add('')
    $lines.Add('## Verdicts')
    $lines.Add('')
    $lines.Add('| Verdict | Meaning |')
    $lines.Add('|---------|---------|')
    foreach ($row in Get-SPSSunsetVerdictCatalog) {
        $lines.Add("| $tick$($row.Verdict)$tick | $($row.Meaning) |")
    }

    $lines.Add('')
    $lines.Add('## How the verdict is decided')
    $lines.Add('')
    $lines.Add('1. A site that is deleted is `SKIP-DELETED`, whatever its template.')
    $lines.Add('2. A site for which the report does not say whether it is deleted (the `Is Deleted` cell is empty) is `REVIEW-UNKNOWN-STATE`, whatever its template: only a site that is known not to be deleted can be `CLASSIC`.')
    $lines.Add('3. Otherwise the label of its template (the `Root Web Template` column of the report) is looked up in the table below, one character at a time, whatever the case. Only the spaces, the tabs and the line breaks of ASCII around the label are ignored: a non-breaking space, a zero-width space or a soft hyphen is a character of the label, so a label that has one is not the label that it looks like, and an empty label is unknown.')
    $lines.Add('4. A classic template gives `CLASSIC`, with its family. A modern template gives `SKIP-MODERN`, a template of the service gives `SKIP-SYSTEM`, `Team Site` gives `REVIEW-TEAM-SITE` and a special template gives `REVIEW-SPECIAL-TEMPLATE`.')
    $lines.Add('5. A label that is not in the table gives `REVIEW-UNKNOWN-TEMPLATE`. The tool names it in a warning, so that the table is completed: a site is never dropped without a verdict.')
    $lines.Add('6. A site that is `CLASSIC` but has no address in the report becomes `REVIEW-NO-ADDRESS`, and one whose owner cannot be written to from what the report says (see below) becomes `REVIEW-NO-OWNER`. The address comes first. They keep their family.')
    $lines.Add('')
    $lines.Add('The report names a template with its label in English, not with its code. The code, when it is known, is in the note.')
    $lines.Add('')
    $lines.Add('## The owner and the last activity')
    $lines.Add('')
    $lines.Add('The usage report gives the sign-in name of the owner and a display name. The tool reads what the report says and asks the tenant nothing, so it cannot tell a person from a shared account and cannot tell that an account is disabled.')
    $lines.Add('')
    $lines.Add('| Status of the owner | Meaning | Can be written to |')
    $lines.Add('|---------------------|---------|-------------------|')
    $lines.Add('| `Account` | The sign-in name is an address (ASCII, `name@domain`) that is not the name of a guest. | yes |')
    $lines.Add('| `Guest` | The sign-in name holds `#EXT#`: an external account. | no |')
    $lines.Add('| `Concealed` | The sign-in name or the display name is a hash: the names are concealed in the report. | no |')
    $lines.Add('| `NoAddress` | The report gives a name but no address (a group, or an account that is gone). | no |')
    $lines.Add('| `NoOwner` | The report gives neither. | no |')
    $lines.Add('| `Invalid` | The sign-in name is not an address that the tool can use (spaces, hidden characters, characters that are not ASCII, no domain, or a length that no address has: more than 64 characters before the @, more than 63 in a part of the domain, more than 254 in all). | no |')
    $lines.Add('')
    $lines.Add('An address is never repaired or guessed: a mail that is read wrongly goes to somebody else.')
    $lines.Add('')
    $lines.Add('With `Inventory.VerifyOwners` on, Microsoft Graph is asked about each owner that has an address (see [Getting Started](Getting-Started)): the owner is `Verified` only when the account exists, is enabled, is a member and has a valid mail address. `NotFound`, `Guest`, `Disabled`, `NoMail` and `Error` (a refusal, a throttling that went on, an answer that does not say) cannot be written to, and a `CLASSIC` site with such an owner becomes `REVIEW-NO-OWNER`.')
    $lines.Add('')
    $lines.Add('The last activity is the `Last Activity Date` of the report. A site without a date is a site for which the report has no data, not a site that was never active: the number of days is empty, and it is never read as a proof of inactivity. Days are counted in days of the calendar, in UTC, up to the date of the run, and never below zero.')
    $lines.Add('')
    $lines.Add('## Families of the classic sites')
    $lines.Add('')
    $lines.Add('- **Publishing:** the publishing sites and the wikis, which run on the classic publishing features.')
    $lines.Add('- **Collaboration:** the team-like classic sites (blog, project site, community site and portal, the classic team site of the SharePoint Online configuration).')
    $lines.Add('- **Content:** the document center and the records center.')
    $lines.Add('')
    $lines.Add('## Templates')
    $lines.Add('')
    $lines.Add('| Template (label of the report) | Kind | Family | Verdict | Note |')
    $lines.Add('|--------------------------------|------|--------|---------|------|')
    $catalog = @(Get-SPSSunsetTemplateCatalog)
    foreach ($row in $catalog) {
        $verdict = (Get-SPSSunsetSiteVerdict -Template $row.Template -IsDeleted $false -Catalog $catalog).Verdict
        $family = if ($row.Family) { $row.Family } else { '' }
        $lines.Add("| $tick$($row.Template)$tick | $($row.Kind) | $family | $tick$verdict$tick | $($row.Note) |")
    }

    $lines.Add('')
    $lines.Add('## What the kinds mean')
    $lines.Add('')
    $lines.Add('- **Classic:** a site that runs on a classic experience. It is kept in the inventory.')
    $lines.Add('- **Modern:** a modern site. It is left out.')
    $lines.Add('- **System:** a site of the service, that a tenant has once and that nobody retires (the admin site, the app catalog, the My Site host...). It is never kept, never listed for an action, and never mailed about.')
    $lines.Add('- **TeamSite:** the label `Team Site` does not say whether the site is a classic team site or a modern one without a Microsoft 365 group. A person looks at it.')
    $lines.Add('- **Special:** a known template that is neither plainly classic nor plainly modern. A person decides.')
    $lines.Add('')

    $lines -join "`n"
}
