function Get-SPSSunsetSiteOwner {
    <#
        .SYNOPSIS
        Says what the usage report tells about the owner of a site, and whether that owner can be written to.

        .DESCRIPTION
        The usage report gives two columns for the owner of a site: Owner Principal Name (the sign-in name of the person, an address) and Owner
        Display Name. This function only reads what the report says; it asks the tenant nothing, so it cannot tell a person from a shared account,
        and cannot tell that an account is disabled. A later check through the tenant does that.

        The status is one of:

        - Account: the principal name is an address of the form name@domain, in ASCII, and not the name of a guest. It can be written to, after
          the check of the tenant.
        - Guest: the principal name is that of a guest (it holds #EXT#): an external person is not an owner that a project writes to.
        - Concealed: the principal name or the display name is a hash (32 hexadecimal characters), which is what a report that conceals the names shows.
          Either one is enough: a report that hashes the name of the owner has hidden the owner, whatever the other column says.
        - NoAddress: the report gives a name but no address (an owner that is a group, or an account that is gone).
        - NoOwner: the report gives neither an address nor a name.
        - Invalid: the principal name is not an address: spaces, hidden characters, characters that are not ASCII, no domain, or a length that no
          address has (more than 64 characters before the @, a part of the domain of more than 63, more than 254 in all). An address that is read
          wrongly is a mail that goes to somebody else, so it is not guessed.

        Mailable is true for Account only. Address is the address in lowercase for Account, and empty for the others.

        Returns Status, Mailable, Address and Reason (a sentence that says why, for the reports).

        .PARAMETER PrincipalName
        The Owner Principal Name of the report.

        .PARAMETER DisplayName
        The Owner Display Name of the report.

        .EXAMPLE
        Get-SPSSunsetSiteOwner -PrincipalName 'alex@contoso.com' -DisplayName 'Alex Example'
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.PSObject])]
    param
    (
        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [AllowEmptyString()]
        [System.String]
        $PrincipalName,

        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [AllowEmptyString()]
        [System.String]
        $DisplayName
    )

    $asciiSpace = [System.Char[]](' ', "`t", "`r", "`n")
    $principal = "$PrincipalName".Trim($asciiSpace)
    $name = "$DisplayName".Trim($asciiSpace)

    $result = {
        param($Status, $Address, $Reason)
        [PSCustomObject]@{ Status = $Status; Mailable = ($Status -ceq 'Account'); Address = $Address; Reason = $Reason }
    }

    $options = [System.Text.RegularExpressions.RegexOptions]::CultureInvariant
    $hash = '\A[0-9A-Fa-f]{32}\z'
    if (($principal -and [System.Text.RegularExpressions.Regex]::IsMatch($principal, $hash, $options)) -or ($name -and [System.Text.RegularExpressions.Regex]::IsMatch($name, $hash, $options))) {
        return & $result 'Concealed' '' 'The owner is a hash: the names are concealed in the report.'
    }

    if (-not $principal) {
        if ($name) {
            return & $result 'NoAddress' '' 'The report gives a name for the owner but no address: the owner may be a group, or an account that is gone.'
        }

        return & $result 'NoOwner' '' 'The report gives no owner for this site.'
    }

    if ($principal.IndexOf('#EXT#', [System.StringComparison]::OrdinalIgnoreCase) -ge 0) {
        return & $result 'Guest' '' 'The owner is a guest of the tenant (an external account).'
    }

    $local = "[A-Za-z0-9!#$%&'*+/=?^_``{|}~-]+(?:\.[A-Za-z0-9!#$%&'*+/=?^_``{|}~-]+)*"
    $label = '[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?'
    if ([System.Text.RegularExpressions.Regex]::IsMatch($principal, "\A$local@$label(?:\.$label)+\z", $options)) {
        # The limits of an address: 64 characters before the @, 63 in a part of the domain, 254 in all.
        $at = $principal.LastIndexOf('@')
        $tooLong = $principal.Length -gt 254 -or $at -gt 64
        foreach ($part in $principal.Substring($at + 1).Split('.')) {
            if ($part.Length -gt 63) {
                $tooLong = $true
            }
        }

        if (-not $tooLong) {
            return & $result 'Account' $principal.ToLowerInvariant() 'The report gives an address for the owner.'
        }
    }

    & $result 'Invalid' '' "The owner's sign-in name '$(ConvertTo-SPSSunsetVisibleText -Text $principal -AsciiOnly)' is not an address that the tool can use."
}
