function Get-SPSSunsetOwnerVerification {
    <#
        .SYNOPSIS
        Says what Microsoft Graph tells about the account of an owner, and whether the owner can be written to.

        .DESCRIPTION
        A pure function: it reads the answer that Graph gave for one request of the batch (a status and a body) and gives the verification. The status is
        one of:

        - Verified: the account exists, is enabled, is a member, and has a mail address that is valid (see Get-SPSSunsetSiteOwner). The only one that can
          be written to, and Mail is the address of Graph, in lowercase: it may differ from the sign-in name.
        - NotFound: Graph has no such user (404).
        - Guest: the account is a guest (userType Guest).
        - Disabled: the account is disabled (accountEnabled is false). A shared mailbox is usually disabled, so it is caught here, but Graph does not
          say that an account is a shared mailbox, nor a service account.
        - NoMail: the account is enabled but has no mail address, or one that is not valid: there is nothing to write to.
        - Error: the answer could not be read or is not an answer about a user: a refusal (401, 403), a throttling that went on, a server error, a body without
          accountEnabled or userType. The owner is not verified, so he or she cannot be written to: a thing that is not known is never taken for good.

        Order: NotFound, then Error, then Guest, then Disabled, then NoMail, then Verified. Licensed says whether the account has a license, as information
        (an account of a person is usually licensed, and a service account often is not); it does not change the status.

        Returns Status, Mailable, Mail, Enabled, UserType, Licensed and Reason.

        .PARAMETER Status
        The HTTP status of the answer (0 when there is none).

        .PARAMETER Body
        The body of the answer: an object with accountEnabled, userType, mail and assignedLicenses, or $null.

        .EXAMPLE
        Get-SPSSunsetOwnerVerification -Status 200 -Body $body
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.PSObject])]
    param
    (
        [Parameter(Mandatory = $true)]
        [System.Int32]
        $Status,

        [Parameter()]
        [AllowNull()]
        [System.Object]
        $Body = $null
    )

    $result = {
        param($Verdict, $Reason, $Mail, $Enabled, $UserType, $Licensed)
        [PSCustomObject]@{
            Status   = $Verdict
            Mailable = ($Verdict -ceq 'Verified')
            Mail     = $Mail
            Enabled  = $Enabled
            UserType = $UserType
            Licensed = $Licensed
            Reason   = $Reason
        }
    }

    if ($Status -eq 404) {
        return & $result 'NotFound' 'Microsoft Graph has no account with this sign-in name: the owner may have left.' '' $null '' $null
    }

    if ($Status -ne 200) {
        $why = switch ($Status) {
            401 { 'Microsoft Graph refused the sign-in (401)' }
            403 { 'Microsoft Graph refused the account (403): the permission or the role is missing' }
            429 { 'Microsoft Graph is throttling and did not answer in the time that was given (429)' }
            0 { 'Microsoft Graph gave no answer for this owner' }
            default { "Microsoft Graph answered $Status" }
        }

        return & $result 'Error' "$why. The owner is not verified, so he or she cannot be written to." '' $null '' $null
    }

    $properties = if ($null -ne $Body) { @($Body.PSObject.Properties.Name) } else { @() }
    if ($properties -cnotcontains 'accountEnabled' -or $properties -cnotcontains 'userType' -or $Body.accountEnabled -isnot [System.Boolean]) {
        return & $result 'Error' 'The answer of Microsoft Graph does not say whether the account is enabled and what kind it is. The owner is not verified, so he or she cannot be written to.' '' $null '' $null
    }

    $enabled = [System.Boolean]$Body.accountEnabled
    $userType = "$($Body.userType)".Trim()
    $licensed = if ($properties -ccontains 'assignedLicenses') { @($Body.assignedLicenses).Count -gt 0 } else { $null }
    $mail = if ($properties -ccontains 'mail' -and $null -ne $Body.mail) { "$($Body.mail)".Trim() } else { '' }

    if ([System.String]::Equals($userType, 'Guest', [System.StringComparison]::OrdinalIgnoreCase)) {
        return & $result 'Guest' 'The account is a guest of the tenant.' '' $enabled $userType $licensed
    }

    if (-not $enabled) {
        return & $result 'Disabled' 'The account is disabled (the owner may have left, or the account is a shared mailbox).' '' $enabled $userType $licensed
    }

    $address = Get-SPSSunsetSiteOwner -PrincipalName $mail -DisplayName ''
    if ($address.Status -cne 'Account') {
        return & $result 'NoMail' 'The account has no mail address that the tool can use, so there is nothing to write to.' '' $enabled $userType $licensed
    }

    & $result 'Verified' 'Microsoft Graph says that the account exists, is enabled and has a mail address.' $address.Address $enabled $userType $licensed
}
