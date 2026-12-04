function Read-SPSSunsetCsvRecord {
    <#
        .SYNOPSIS
        Reads a CSV file as a stream of records, one at a time, so that a file of hundreds of thousands of lines does not fill the memory.

        .DESCRIPTION
        The structure is read strictly and the encoding tolerantly, because the files are the exports of Microsoft 365 that a person may
        have opened and saved again in a spreadsheet:

        - The separator is found from the header line (comma, semicolon or tab, and a first line sep= is skipped).
        - UTF-8, with a byte order mark or not, and UTF-16 are read, and a file without a mark that is not valid UTF-8 is read as
          Windows-1252. After a byte order mark, a byte that does not fit the encoding stops the tool, because a replaced character
          changes a web address.
        - The blank lines, and the empty rows that a spreadsheet adds (only separators), are ignored.
        - A quote that is never closed, text after a closing quote, a row that is cut short or that has a value too many, a value
          under a column that has no name and two columns with the same name stop the tool, and the message names the file and the
          line, because a row that is dropped or shifted is a site that is lost.
        - The names of the columns are compared one character at a time, whatever the case and the culture. A header that looks like a
          column that is wanted but is not spelled like it (a soft hyphen, a zero-width space, a non-breaking space) stops the tool
          and shows the hidden character.

        The records are written to the pipeline as they are read. Each has one property per column, named as in the header, and
        a property named Line with the line of the file where the row starts. A file that another program (Excel) has open is read;
        if it cannot be, the message says so.

        With -State, the function is faster and does less: it writes each row as an array of texts, in the order of the header, and
        puts the names of the columns in State.Names before the first row and the line where the row starts in State.Line before
        each row. The checks are the same.

        .PARAMETER Path
        Path of the CSV file. A relative path is relative to the location of the PowerShell session.

        .PARAMETER RequiredColumn
        Names of the columns that must exist (the case is ignored). The header is checked even when the file has no row.

        .PARAMETER OptionalColumn
        Names of the columns that the file may have. They are not required, but a header that looks like one of them without being
        spelled like it stops the tool.

        .PARAMETER State
        A hashtable that receives the names of the columns (Names) and the line of the current row (Line), and makes the function write
        each row as an array of texts instead of a record. Used by the readers that type the cells (see Read-SPSSunsetUsageReport).

        .EXAMPLE
        Read-SPSSunsetCsvRecord -Path .\SharePointSiteUsageDetail.csv -RequiredColumn 'Site Id', 'Site URL'
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.PSObject])]
    param
    (
        [Parameter(Mandatory = $true)]
        [System.String]
        $Path,

        [Parameter()]
        [System.String[]]
        $RequiredColumn = @(),

        [Parameter()]
        [System.String[]]
        $OptionalColumn = @(),

        [Parameter()]
        [System.Collections.Hashtable]
        $State
    )

    $fullPath = Resolve-SPSSunsetFileSystemPath -Path $Path
    $name = Split-Path -Path $fullPath -Leaf
    if (-not (Test-Path -LiteralPath $fullPath -PathType Leaf)) {
        throw "The file '$fullPath' was not found."
    }

    try {
        $stream = [System.IO.FileStream]::new($fullPath, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite, 65536)
    }
    catch [System.IO.IOException] {
        throw "The file '$name' cannot be read: $($_.Exception.Message) Close it in the program that has it open (Excel, for instance), then run the tool again."
    }

    $parser = $null
    try {
        if ($stream.Length -eq 0) {
            throw "The file '$name' is empty."
        }

        Add-Type -AssemblyName Microsoft.VisualBasic
        $encoding = Get-SPSSunsetCsvEncoding -Stream $stream
        try {
            $delimiter = Get-SPSSunsetCsvDelimiter -Stream $stream -Encoding $encoding
        }
        catch {
            if ($_.Exception.GetBaseException() -is [System.Text.DecoderFallbackException]) {
                throw "The file '$name' is damaged: it holds a byte that is not valid in its encoding, in its first lines. The tool does not repair it, because a replaced character would change a web address. Download the report again."
            }

            throw
        }

        $parser = [Microsoft.VisualBasic.FileIO.TextFieldParser]::new($stream, $encoding, $false)
        $parser.TextFieldType = [Microsoft.VisualBasic.FileIO.FieldType]::Delimited
        $parser.SetDelimiters($delimiter)
        $parser.HasFieldsEnclosedInQuotes = $true
        $parser.TrimWhiteSpace = $false

        # One call that wraps the parser, so that a problem of the file is told with its name and its line, whatever the parser says.
        $readFields = {
            try {
                , $parser.ReadFields()
            }
            catch {
                $inner = $_.Exception.GetBaseException()
                if ($inner -is [System.Text.DecoderFallbackException]) {
                    throw "The file '$name' is damaged: it holds a byte that is not valid in its encoding, near line $($parser.LineNumber). The tool does not repair it, because a replaced character would change a web address. Download the report again."
                }

                if ($inner -is [Microsoft.VisualBasic.FileIO.MalformedLineException]) {
                    throw "The file '$name' is not valid CSV at line $($parser.ErrorLineNumber): a quote that is never closed, or text after a closing quote. Download the report again, or fix the line."
                }

                throw
            }
        }

        $header = $null
        while (-not $parser.EndOfData) {
            $row = & $readFields
            # The line that names the separator (sep=;) is not the header. It reads as one text, or as sep= and an empty value when the
            # separator that it names splits it.
            if (($row.Count -eq 1 -and $row[0].Trim() -match '\Asep=.\z') -or ($row.Count -eq 2 -and $row[0].Trim() -eq 'sep=' -and -not $row[1].Trim())) {
                continue
            }

            if (@($row | Where-Object { $_.Trim() }).Count -eq 0) {
                continue
            }

            $header = $row
            break
        }

        if ($null -eq $header) {
            throw "The file '$name' has no header line."
        }

        # A name is trimmed of the spaces of ASCII only: a non-breaking space at its end would otherwise make Site Id{NBSP} into Site Id.
        $asciiSpace = [System.Char[]](' ', "`t", "`r", "`n")
        $names = @($header | ForEach-Object { $_.Trim($asciiSpace) })
        $width = $names.Count
        $seen = [System.Collections.Generic.HashSet[System.String]]::new([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($column in $names) {
            if ($column -and -not $seen.Add($column)) {
                throw "The file '$name' has two columns named '$(ConvertTo-SPSSunsetVisibleText -Text $column)'."
            }
        }

        # A header that looks like a wanted column without being spelled like it: the information would be lost without a message.
        $lookalike = {
            param($Text)
            [System.Text.RegularExpressions.Regex]::Replace([System.Text.RegularExpressions.Regex]::Replace($Text, '[\p{Cc}\p{Cf}]', ''), '\p{Zs}', ' ').Trim($asciiSpace)
        }

        foreach ($wanted in @($RequiredColumn) + @($OptionalColumn)) {
            if ($seen.Contains($wanted)) {
                continue
            }

            foreach ($column in $names) {
                if ([System.String]::Equals((& $lookalike $column), $wanted, [System.StringComparison]::OrdinalIgnoreCase)) {
                    throw "The file '$name' has a column '$(ConvertTo-SPSSunsetVisibleText -Text $column)' that looks like '$wanted' but is not spelled like it: a hidden character is in the name. Fix the header, or download the report again."
                }
            }
        }

        $missing = @($RequiredColumn | Where-Object { -not $seen.Contains($_) })
        if ($missing.Count -gt 0) {
            throw "The file '$name' lacks the column(s): $($missing -join ', '). Is it the right report? The columns of its header are: $(($names | Where-Object { $_ } | ForEach-Object { ConvertTo-SPSSunsetVisibleText -Text $_ }) -join ', ')."
        }

        $useState = $PSBoundParameters.ContainsKey('State')
        if ($useState) {
            $State['Names'] = $names
        }

        while (-not $parser.EndOfData) {
            $row = & $readFields
            $after = $parser.LineNumber

            # The line where the row starts: the line before the one that is read next, minus the line breaks inside its values.
            $inside = 0
            if ($after -gt 0) {
                foreach ($value in $row) {
                    $inside += ($value.Length - $value.Replace("`n", '').Length)
                }
            }

            # The parser does not say where the last row starts: the end of the last row is the last line of the file that is not blank.
            if ($after -gt 0) {
                $line = $after - 1 - $inside
            }
            else {
                # A stream of its own: the parser still holds the first one.
                $second = [System.IO.FileStream]::new($fullPath, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite, 65536)
                try {
                    $line = (Get-SPSSunsetCsvLastLine -Stream $second -Encoding $encoding) - $inside
                }
                finally {
                    $second.Dispose()
                }
            }

            if (@($row | Where-Object { $_.Trim() }).Count -eq 0) {
                continue
            }

            if ($row.Count -ne $width) {
                $problem = if ($row.Count -lt $width) { 'a row that is cut short' } else { 'a value too many' }
                throw "The file '$name' has $($row.Count) value(s) at line $line, and its header has $width column(s) ($problem). Fix the line, or download the report again."
            }

            for ($index = 0; $index -lt $width; $index++) {
                if (-not $names[$index] -and $row[$index].Trim()) {
                    throw "The file '$name' has a value under a column that has no name, at line $line."
                }
            }

            if ($useState) {
                $State['Line'] = $line
                , $row
                continue
            }

            $record = [System.Collections.Specialized.OrderedDictionary]::new()
            for ($index = 0; $index -lt $width; $index++) {
                if ($names[$index]) {
                    $record[$names[$index]] = $row[$index]
                }
            }

            $record['Line'] = $line
            [PSCustomObject]$record
        }
    }
    finally {
        if ($null -ne $parser) {
            $parser.Dispose()
        }

        $stream.Dispose()
    }
}
