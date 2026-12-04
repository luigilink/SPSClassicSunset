function Get-SPSSunsetCsvLastLine {
    <#
        .SYNOPSIS
        Gives the number of the last line of a CSV file that is not blank, reading the file a block at a time.

        .DESCRIPTION
        The CSV parser knows the line where a row starts, except for the last row of the file. The last line that is not blank is the end
        of the last row, because a row ends with a value or with the quote that closes it.

        The position of the stream is put back at its start.

        .PARAMETER Stream
        The stream of the file, which must be seekable.

        .PARAMETER Encoding
        The encoding of the file (see Get-SPSSunsetCsvEncoding).

        .EXAMPLE
        Get-SPSSunsetCsvLastLine -Stream $stream -Encoding $encoding
    #>
    [CmdletBinding()]
    [OutputType([System.Int64])]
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
    $reader = [System.IO.StreamReader]::new($Stream, $Encoding, $false, 65536, $true)
    try {
        $buffer = [System.Char[]]::new(65536)
        $breaks = [System.Int64]0
        $last = [System.Int64]0
        while (($read = $reader.Read($buffer, 0, $buffer.Length)) -gt 0) {
            $chunk = [System.String]::new($buffer, 0, $read)
            $content = $chunk.TrimEnd().Length
            if ($content -gt 0) {
                $before = $chunk.Substring(0, $content)
                $last = $breaks + ($before.Length - $before.Replace("`n", '').Length) + 1
            }

            $breaks += $chunk.Length - $chunk.Replace("`n", '').Length
        }

        $last
    }
    finally {
        $reader.Dispose()
        $null = $Stream.Seek(0, [System.IO.SeekOrigin]::Begin)
    }
}
