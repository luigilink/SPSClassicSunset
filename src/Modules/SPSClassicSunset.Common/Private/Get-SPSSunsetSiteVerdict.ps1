function Get-SPSSunsetSiteVerdict {
    <#
        .SYNOPSIS
        Gives the verdict of a site from the label of its template and from whether it is deleted.

        .DESCRIPTION
        The rules, in this order:

        1. A site that is deleted is SKIP-DELETED, whatever its template.
        2. A site for which the report does not say whether it is deleted (IsDeleted is $null: the cell is empty) is REVIEW-UNKNOWN-STATE,
           whatever its template: only a site that is known not to be deleted can be CLASSIC.
        3. The label of the template is looked up in the template catalog (Get-SPSSunsetTemplateCatalog), one character at a time, whatever
           the case and the culture: a label that has a hidden character in it, or that is empty, is not the label that it looks like. Only
           the spaces, the tabs and the line breaks of ASCII around the label are ignored: a non-breaking space is a character of the label.
        4. Classic gives CLASSIC, with the family of the row. Modern gives SKIP-MODERN, System gives SKIP-SYSTEM, TeamSite gives REVIEW-TEAM-SITE and
           Special gives REVIEW-SPECIAL-TEMPLATE.
        5. A label that is not in the catalog gives REVIEW-UNKNOWN-TEMPLATE. A site is never dropped without a verdict.

        Returns Verdict, Family (empty unless the verdict is CLASSIC) and Note (what the catalog says about the template, or why the verdict is an
        unknown one).

        .PARAMETER Template
        The label of the template, as the report writes it (the Root Web Template column).

        .PARAMETER IsDeleted
        Whether the report says that the site is deleted: $true, $false, or $null when the report does not say.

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
        [AllowNull()]
        [System.Nullable[System.Boolean]]
        $IsDeleted,

        [Parameter()]
        [System.Object[]]
        $Catalog = @(Get-SPSSunsetTemplateCatalog)
    )

    if ($IsDeleted -eq $true) {
        return [PSCustomObject]@{ Verdict = 'SKIP-DELETED'; Family = ''; Note = 'The site is deleted.' }
    }

    if ($null -eq $IsDeleted) {
        return [PSCustomObject]@{ Verdict = 'REVIEW-UNKNOWN-STATE'; Family = ''; Note = 'The report does not say whether the site is deleted (the Is Deleted cell is empty).' }
    }

    $label = "$Template".Trim([System.Char[]](' ', "`t", "`r", "`n"))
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
