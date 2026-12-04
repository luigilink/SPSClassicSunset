function ConvertTo-SPSSunsetWholeNumber {
    <#
        .SYNOPSIS
        Reads a whole number from a CSV cell, without ever depending on the culture.

        .DESCRIPTION
        Digits only, with an optional minus sign: the reports of Microsoft 365 write 6875070397, not 6,875,070,397. An empty value
        gives $null. A value that cannot be read throws: a spreadsheet that opens and saves a file can write a large number as
        1,07E+12, and a number that is read the wrong way would size a site wrongly.

        .PARAMETER Text
        The cell text.

        .EXAMPLE
        ConvertTo-SPSSunsetWholeNumber -Text '6875070397'
    #>
    [CmdletBinding()]
    [OutputType([System.Int64])]
    param
    (
        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [AllowEmptyString()]
        [System.Object]
        $Text
    )

    $value = "$Text".Trim()
    if (-not $value) {
        return $null
    }

    $number = [System.Int64]0
    if ($value.Length -le 19 -and [System.Text.RegularExpressions.Regex]::IsMatch($value, '\A-?[0-9]+\z', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant) -and [System.Int64]::TryParse($value, [System.Globalization.NumberStyles]::AllowLeadingSign, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$number)) {
        return $number
    }

    throw "'$value' is not a whole number. The reports write plain digits (6875070397); a spreadsheet may have rewritten the number (1,07E+12 or 6 875 070 397): download the report again."
}
