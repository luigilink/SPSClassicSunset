function Get-SPSSunsetCsvDelimiter {
    <#
        .SYNOPSIS
        Finds the separator of a CSV file from its header line.

        .DESCRIPTION
        A first line that reads sep=; (Excel writes it for some files) names the separator. Otherwise the separator is the one of
        the comma, the semicolon and the tab that appears the most often in the header line, outside quotes, and the comma when none
        appears: the reports of Microsoft 365 use the comma, and French and German Excel save a file with a semicolon.

        Only the first block of the file is read, and the position of the stream is put back at its start.

        .PARAMETER Stream
        The stream of the file, which must be seekable.

        .PARAMETER Encoding
        The encoding of the file (see Get-SPSSunsetCsvEncoding).

        .EXAMPLE
        Get-SPSSunsetCsvDelimiter -Stream $stream -Encoding $encoding
    #>
    [CmdletBinding()]
    [OutputType([System.String])]
    param
    (
        [Parameter(Mandatory = $true)]
        [System.IO.Stream]
        $Stream,

        [Parameter(Mandatory = $true)]
        [System.Text.Encoding]
        $Encoding
    )

    $null = $Stream.Seek(0, [System.IO.SeekOrigin]::Begin)
    $reader = [System.IO.StreamReader]::new($Stream, $Encoding, $true, 65536, $true)
    try {
        $buffer = [System.Char[]]::new(65536)
        $read = $reader.Read($buffer, 0, $buffer.Length)
        $text = [System.String]::new($buffer, 0, $read)
    }
    finally {
        $reader.Dispose()
        $null = $Stream.Seek(0, [System.IO.SeekOrigin]::Begin)
    }

    $header = $null
    foreach ($line in $text -split "`r`n|`n|`r") {
        if (-not $line.Trim()) {
            continue
        }

        $named = [System.Text.RegularExpressions.Regex]::Match($line.Trim(), '\Asep=(?<separator>.)\z', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)
        if ($named.Success) {
            return $named.Groups['separator'].Value
        }

        $header = $line
        break
    }

    if ($null -eq $header) {
        return ','
    }

    $counts = @{ ',' = 0; ';' = 0; "`t" = 0 }
    $inQuotes = $false
    foreach ($character in $header.ToCharArray()) {
        if ($character -eq '"') {
            $inQuotes = -not $inQuotes
        }
        elseif (-not $inQuotes -and $counts.ContainsKey([System.String]$character)) {
            $counts[[System.String]$character]++
        }
    }

    $best = ','
    foreach ($candidate in @(';', "`t")) {
        if ($counts[$candidate] -gt $counts[$best]) {
            $best = $candidate
        }
    }

    $best
}
