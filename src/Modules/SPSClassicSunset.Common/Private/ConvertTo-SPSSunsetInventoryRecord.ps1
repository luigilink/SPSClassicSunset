function ConvertTo-SPSSunsetInventoryRecord {
    <#
        .SYNOPSIS
        Builds the record of a site that the inventory keeps, from its row of the usage report and its verdict.

        .DESCRIPTION
        A site is kept when its verdict is CLASSIC or a REVIEW-...: the sites that are left out (SKIP-...) have no record. The record holds what the
        next steps need: the address and the template, the verdict and the family, what the report says about the owner (see Get-SPSSunsetSiteOwner),
        how long ago the site was active (see Get-SPSSunsetSiteActivity) and the size.

        A classic site that cannot be identified from the report gets a verdict to review, and keeps its family, so that it is never an actionable
        record:

        - a site with no address (the Site URL is empty) is REVIEW-NO-ADDRESS, whatever its site ID: it cannot be listed, found or written about;
        - a classic site whose owner cannot be written to (the status is not Account) is REVIEW-NO-OWNER: a person finds an owner.

        The address comes first: a site that has neither is REVIEW-NO-ADDRESS. The other verdicts are kept as they are, and the status of the owner is
        told on every record.

        .PARAMETER Row
        The record of Read-SPSSunsetUsageReport.

        .PARAMETER Verdict
        The verdict of Get-SPSSunsetSiteVerdict for the row.

        .PARAMETER Now
        The date of the run, in UTC.

        .EXAMPLE
        ConvertTo-SPSSunsetInventoryRecord -Row $row -Verdict $verdict -Now ([datetime]::UtcNow)
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.PSObject])]
    param
    (
        [Parameter(Mandatory = $true)]
        [System.Management.Automation.PSObject]
        $Row,

        [Parameter(Mandatory = $true)]
        [System.Management.Automation.PSObject]
        $Verdict,

        [Parameter(Mandatory = $true)]
        [System.DateTime]
        $Now
    )

    $owner = Get-SPSSunsetSiteOwner -PrincipalName $Row.OwnerPrincipalName -DisplayName $Row.OwnerDisplayName
    $activity = Get-SPSSunsetSiteActivity -LastActivityDate $Row.LastActivityDate -Now $Now

    $final = $Verdict.Verdict
    $note = $Verdict.Note
    if ($final -ceq 'CLASSIC') {
        if (-not $Row.SiteUrl) {
            $final = 'REVIEW-NO-ADDRESS'
            $note = 'The report gives no address (Site URL) for this site, so it cannot be listed, found or written about.'
        }
        elseif (-not $owner.Mailable) {
            $final = 'REVIEW-NO-OWNER'
            $note = $owner.Reason
        }
    }

    [PSCustomObject]@{
        Line                  = $Row.Line
        SiteId                = $Row.SiteId
        SiteUrl               = $Row.SiteUrl
        Template              = $Row.RootWebTemplate
        Verdict               = $final
        Family                = $Verdict.Family
        Note                  = $note
        OwnerDisplayName      = $Row.OwnerDisplayName
        OwnerPrincipalName    = $Row.OwnerPrincipalName
        OwnerStatus           = $owner.Status
        OwnerMailable         = $owner.Mailable
        OwnerAddress          = $owner.Address
        OwnerVerification     = 'NotChecked'
        OwnerMail             = ''
        OwnerEnabled          = $null
        OwnerUserType         = ''
        OwnerLicensed         = $null
        LastActivityDate      = $activity.LastActivityDate
        LastActivityKnown     = $activity.Known
        DaysSinceLastActivity = $activity.DaysSinceLastActivity
        FileCount             = $Row.FileCount
        ActiveFileCount       = $Row.ActiveFileCount
        PageViewCount         = $Row.PageViewCount
        StorageUsedBytes      = $Row.StorageUsedBytes
        ExternalSharing       = $Row.ExternalSharing
        GeoLocation           = $Row.GeoLocation
        SensitivityLabelId    = $Row.SensitivityLabelId
    }
}
