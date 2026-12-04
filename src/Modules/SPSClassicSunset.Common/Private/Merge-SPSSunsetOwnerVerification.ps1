function Merge-SPSSunsetOwnerVerification {
    <#
        .SYNOPSIS
        Gives the records of the kept sites what Microsoft Graph said about their owners.

        .DESCRIPTION
        A pure function. A record whose owner has an address according to the report (OwnerStatus Account) is given the verification of that owner (a
        hashtable from the sign-in name, in lowercase, to Get-SPSSunsetOwnerVerification): OwnerVerification, OwnerEnabled, OwnerUserType, OwnerLicensed and
        OwnerMail, and OwnerMailable and OwnerAddress become what Graph says. An owner that has no verification in the table is Error: it was asked for and
        nothing came back, so he or she is not verified.

        A site that is CLASSIC whose owner is not verified becomes REVIEW-NO-OWNER, with the reason of Graph as its note, and keeps its family. The verdict of
        any other site is left as it is. A record whose owner is not an Account according to the report keeps OwnerVerification NotChecked: Graph was not asked.

        Returns Site (the records) and ClassicToReview (how many sites went from CLASSIC to REVIEW-NO-OWNER), so that the counts of the verdicts can follow.

        .PARAMETER Site
        The records of the kept sites.

        .PARAMETER Verification
        A hashtable from the sign-in name, in lowercase, to the verification of that owner.

        .EXAMPLE
        Merge-SPSSunsetOwnerVerification -Site $sites -Verification $table
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.PSObject])]
    param
    (
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [System.Object[]]
        $Site,

        [Parameter(Mandatory = $true)]
        [System.Collections.IDictionary]
        $Verification
    )

    $changed = 0
    $merged = foreach ($record in $Site) {
        if ($record.OwnerStatus -cne 'Account') {
            $record
            continue
        }

        $key = "$($record.OwnerPrincipalName)".Trim([System.Char[]](' ', "`t", "`r", "`n")).ToLowerInvariant()
        $check = if ($Verification.Contains($key)) { $Verification[$key] } else { Get-SPSSunsetOwnerVerification -Status 0 }

        $copy = [ordered]@{}
        foreach ($property in $record.PSObject.Properties) {
            $copy[$property.Name] = $property.Value
        }

        $copy['OwnerVerification'] = $check.Status
        $copy['OwnerEnabled'] = $check.Enabled
        $copy['OwnerUserType'] = $check.UserType
        $copy['OwnerLicensed'] = $check.Licensed
        $copy['OwnerMail'] = $check.Mail
        $copy['OwnerMailable'] = $check.Mailable
        $copy['OwnerAddress'] = $check.Mail

        if ($record.Verdict -ceq 'CLASSIC' -and -not $check.Mailable) {
            $copy['Verdict'] = 'REVIEW-NO-OWNER'
            $copy['Note'] = $check.Reason
            $changed++
        }

        [PSCustomObject]$copy
    }

    [PSCustomObject]@{ Site = @($merged); ClassicToReview = $changed }
}
