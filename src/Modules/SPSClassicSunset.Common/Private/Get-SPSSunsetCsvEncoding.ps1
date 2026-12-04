function Get-SPSSunsetCsvEncoding {
    <#
        .SYNOPSIS
        Finds the encoding of a CSV file from its first bytes, without reading it into memory.

        .DESCRIPTION
        A byte order mark decides: UTF-8 (EF BB BF), UTF-16 little endian (FF FE) or big endian (FE FF). Without a mark, the file
        is read as UTF-8 when every byte is valid UTF-8, and as Windows-1252 otherwise: that is what French Excel writes for its
        first CSV format ("CSV (separated by semicolons)"), where an accented letter is one byte. The file is checked a block at a
        time, so that a file of several hundred megabytes does not fill the memory.

        The encoding that is returned throws on a byte that is not valid, except for Windows-1252, where every byte is a character:
        after a byte order mark the file says what it is, so a byte that does not fit is a damage, and a character that was replaced
        in a web address would change the address. The encoding of a file that has a mark carries the mark, so that a reader that
        is given it skips the mark, and a reader must not be asked to detect the encoding again: it would put back the one that
        replaces an invalid byte.

        The position of the stream is put back at its start.

        .PARAMETER Stream
        The stream of the file, which must be seekable.

        .EXAMPLE
        Get-SPSSunsetCsvEncoding -Stream $stream
    #>
    [CmdletBinding()]
    [OutputType([System.Text.Encoding])]
    param
    (
        [Parameter(Mandatory = $true)]
        [System.IO.Stream]
        $Stream
    )

    $null = $Stream.Seek(0, [System.IO.SeekOrigin]::Begin)
    $head = [System.Byte[]]::new(3)
    $count = $Stream.Read($head, 0, 3)
    $null = $Stream.Seek(0, [System.IO.SeekOrigin]::Begin)

    if ($count -ge 3 -and $head[0] -eq 0xEF -and $head[1] -eq 0xBB -and $head[2] -eq 0xBF) {
        return [System.Text.UTF8Encoding]::new($true, $true)
    }

    if ($count -ge 2 -and $head[0] -eq 0xFF -and $head[1] -eq 0xFE) {
        return [System.Text.UnicodeEncoding]::new($false, $true, $true)
    }

    if ($count -ge 2 -and $head[0] -eq 0xFE -and $head[1] -eq 0xFF) {
        return [System.Text.UnicodeEncoding]::new($true, $true, $true)
    }

    $decoder = [System.Text.UTF8Encoding]::new($false, $true).GetDecoder()
    $buffer = [System.Byte[]]::new(65536)
    $isUtf8 = $true
    try {
        while (($read = $Stream.Read($buffer, 0, $buffer.Length)) -gt 0) {
            $null = $decoder.GetCharCount($buffer, 0, $read, $false)
        }

        $null = $decoder.GetCharCount($buffer, 0, 0, $true)
    }
    catch [System.Text.DecoderFallbackException] {
        $isUtf8 = $false
    }

    $null = $Stream.Seek(0, [System.IO.SeekOrigin]::Begin)
    if ($isUtf8) {
        return [System.Text.UTF8Encoding]::new($false, $true)
    }

    try {
        [System.Text.Encoding]::RegisterProvider([System.Text.CodePagesEncodingProvider]::Instance)
    }
    catch {
        Write-Verbose -Message "The code pages provider was already registered: $($_.Exception.Message)"
    }

    [System.Text.Encoding]::GetEncoding(1252)
}
