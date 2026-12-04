function Get-SPSSunsetSiteVerdict {
    <#
        .SYNOPSIS
        Gives the verdict of a site from the label of its template and from whether it is deleted.

        .DESCRIPTION
        The rules, in this order:

        1. A site that is deleted is SKIP-DELETED, whatever its template.
        2. The label of the template is looked up in the template catalog (Get-SPSSunsetTemplateCatalog), one character at a time, whatever
           the case and the culture: a label that has a hidden character in it, or that is empty, is not the label that it looks like.
        3. Classic gives CLASSIC, with the family of the row. Modern gives SKIP-MODERN, System gives SKIP-SYSTEM, TeamSite gives REVIEW-TEAM-SITE and
           Special gives REVIEW-SPECIAL-TEMPLATE.
        4. A label that is not in the catalog gives REVIEW-UNKNOWN-TEMPLATE. A site is never dropped without a verdict.

        Returns Verdict, Family (empty unless the verdict is CLASSIC) and Note (what the catalog says about the template, or why the verdict is an
        unknown one).

        .PARAMETER Template
        The label of the template, as the report writes it (the Root Web Template column).

        .PARAMETER IsDeleted
        Whether the report says that the site is deleted.

        .PARAMETER Catalog
        The rows of Get-SPSSunsetTemplateCatalog, for a caller that gives a verdict to many sites and reads the catalog once.

        .EXAMPLE
        Get-SPSSunsetSiteVerdict -Template 'Enterprise Wiki' -IsDeleted $false
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.PSObject])]
    param
    (
        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [AllowEmptyString()]
        [System.String]
        $Template,

        [Parameter(Mandatory = $true)]
        [System.Boolean]
        $IsDeleted,

        [Parameter()]
        [System.Object[]]
        $Catalog = @(Get-SPSSunsetTemplateCatalog)
    )

    if ($IsDeleted) {
        return [PSCustomObject]@{ Verdict = 'SKIP-DELETED'; Family = ''; Note = 'The site is deleted.' }
    }

    $label = "$Template".Trim()
    $found = $null
    foreach ($row in $Catalog) {
        if ([System.String]::Equals($row.Template, $label, [System.StringComparison]::OrdinalIgnoreCase)) {
            $found = $row
            break
        }
    }

    if ($null -eq $found) {
        $note = if ($label) { "The template '$(ConvertTo-SPSSunsetVisibleText -Text $label -AsciiOnly)' is not in the catalog." } else { 'The report gives no template for this site.' }
        return [PSCustomObject]@{ Verdict = 'REVIEW-UNKNOWN-TEMPLATE'; Family = ''; Note = $note }
    }

    $verdict = switch ($found.Kind) {
        'Classic' { 'CLASSIC' }
        'Modern' { 'SKIP-MODERN' }
        'System' { 'SKIP-SYSTEM' }
        'TeamSite' { 'REVIEW-TEAM-SITE' }
        'Special' { 'REVIEW-SPECIAL-TEMPLATE' }
        default { 'REVIEW-UNKNOWN-TEMPLATE' }
    }

    [PSCustomObject]@{
        Verdict = $verdict
        Family  = $(if ($verdict -eq 'CLASSIC') { $found.Family } else { '' })
        Note    = $found.Note
    }
}
