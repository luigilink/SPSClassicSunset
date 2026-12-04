function Test-SPSSunsetAppName {
    <#
        .SYNOPSIS
        Tells whether a text is a name that the setup script accepts for the app.

        .DESCRIPTION
        One to 64 characters of ASCII (letters, digits, dots, dashes and underscores), starting with a letter or a digit and not ending with a dot,
        matched as it is written: one character at a time, with no case folding and no culture (the Kelvin sign and a zero-width space are not letters
        of a name), and with \A and \z, so that a line break at the end is not ignored.

        .PARAMETER Name
        The text to check.

        .EXAMPLE
        Test-SPSSunsetAppName -Name 'SPSClassicSunset'
    #>
    [CmdletBinding()]
    [OutputType([System.Boolean])]
    param
    (
        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [AllowEmptyString()]
        [System.String]
        $Name
    )

    [System.Text.RegularExpressions.Regex]::IsMatch("$Name", '\A[A-Za-z0-9](?:[A-Za-z0-9._-]{0,62}[A-Za-z0-9_-])?\z', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)
}
