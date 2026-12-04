function Get-SPSSunsetVerdictCatalog {
    <#
        .SYNOPSIS
        Returns the table of the verdicts that a site can get, and what each one means.

        .DESCRIPTION
        Every site of the usage report gets a verdict, and never none: a site is an action (CLASSIC), a SKIP-... (nothing to do, with the
        reason) or a REVIEW-... (a person must look at it). The table is the single source of truth: Get-SPSSunsetSiteVerdict gives only
        these, tools/Update-Documentation.ps1 writes the Verdicts page of the wiki from it, and a test checks that every verdict is documented.

        .EXAMPLE
        Get-SPSSunsetVerdictCatalog
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.PSObject[]])]
    param ()

    $rows = @(
        @{ Verdict = 'CLASSIC'; Meaning = 'The site runs on a classic experience. It is kept in the inventory, with its family (Publishing, Collaboration or Content).' }
        @{ Verdict = 'REVIEW-NO-ADDRESS'; Meaning = 'A classic site for which the report gives no address (Site URL). It cannot be listed, found or written about, so it is never an action. It keeps its family. A person finds the site.' }
        @{ Verdict = 'REVIEW-NO-OWNER'; Meaning = 'A classic site whose owner cannot be written to from what the report says: no address, a guest, an address that is not valid, or a name that is concealed. It keeps its family. A person finds an owner.' }
        @{ Verdict = 'SKIP-DELETED'; Meaning = 'The site is deleted. Nothing to do, and what is missing on its row does not say that the names are concealed.' }
        @{ Verdict = 'SKIP-MODERN'; Meaning = 'A modern site (a Microsoft 365 group site, a communication site, a channel site). Nothing to do.' }
        @{ Verdict = 'SKIP-SYSTEM'; Meaning = 'A site of the service (the admin site, the app catalog, the My Site host...). The tool never keeps it, never lists it for an action and never mails about it.' }
        @{ Verdict = 'REVIEW-TEAM-SITE'; Meaning = 'The label Team Site covers a classic team site and a modern team site without a Microsoft 365 group. A person (or a later check through the tenant) tells which.' }
        @{ Verdict = 'REVIEW-SPECIAL-TEMPLATE'; Meaning = 'A known template that is neither plainly classic nor plainly modern (a search center, a Project Online site, the classic video portal). A person decides.' }
        @{ Verdict = 'REVIEW-UNKNOWN-STATE'; Meaning = 'The report does not say whether the site is deleted (the Is Deleted cell is empty). Only a site that is known not to be deleted can be CLASSIC, so a person looks at it.' }
        @{ Verdict = 'REVIEW-UNKNOWN-TEMPLATE'; Meaning = 'The label of the template is empty or is not in the catalog. The site is never dropped without a word: a person looks at it, and the catalog is completed.' }
    )

    foreach ($row in $rows) {
        [PSCustomObject]@{
            Verdict = $row.Verdict
            Meaning = $row.Meaning
        }
    }
}
