function Export-SPSSunsetInventory {
    <#
        .SYNOPSIS
        Writes the inventory file: the CSV that lists the sites that the inventory keeps.

        .DESCRIPTION
        One line per site, with the columns of Get-SPSSunsetInventoryColumn in that order. The file is written to be opened and saved again in a
        spreadsheet:

        - UTF-8 with a byte order mark, so that Excel reads the accents, Windows line endings, and the separator that the settings ask for (a
          semicolon for French).
        - Sizes in whole megabytes, dates in ISO 8601 and the time of the run in the compact form 20261028T163000Z, whatever the culture of the
          machine. A value that is unknown is an empty cell, never 0.
        - Texts that come from the tenant are neutralized against formula injection (CWE-1236).
        - GeneratedOn is the time of the run, the same on every line.

        The file holds the owners of the sites: personal data. It is written in OutputFolder, which is created when it is missing, and the caller
        has checked that it is not inside a repository (see Assert-SPSSunsetOutsideRepository).

        The file is named inventory-<time of the run>.csv. An existing file is never overwritten: it may have been reviewed, and a run that starts
        in the same second as an earlier one stops instead of replacing it.

        The records can come from the pipeline, and each line is written as soon as its record arrives, so that an inventory of 260,000 sites needs
        no more memory than one of 100. The lines go to a partial file in the same folder, which takes the name of the file only when it is complete,
        by a move that refuses to replace a file. A run that stops half-way (a record that cannot be written, a full disk, Ctrl+C) leaves no file that
        looks complete: a reader would take the lines written so far for the whole inventory. A character that UTF-8 cannot hold (half of a surrogate
        pair) is written as U+FFFD, because one odd name must not stop the inventory.

        Returns the full path of the file.

        .PARAMETER Row
        The records of the sites, as objects or as dictionaries (a hashtable), from the pipeline or as an array. A property or a key that a record
        does not have gives an empty cell.

        .PARAMETER OutputFolder
        The folder to write in. A relative folder is relative to the location of the PowerShell session.

        .PARAMETER Delimiter
        A comma, a semicolon or a tab. Default: the comma.

        .PARAMETER GeneratedOn
        The time of the run. Default: now.

        .PARAMETER Prefix
        The start of the file name. Default: inventory.

        .EXAMPLE
        $sites | Export-SPSSunsetInventory -OutputFolder .\Reports -Delimiter ';'
    #>
    [CmdletBinding()]
    [OutputType([System.String])]
    param
    (
        [Parameter(Mandatory = $true, ValueFromPipeline = $true)]
        [AllowNull()]
        [AllowEmptyCollection()]
        [System.Object]
        $Row,

        [Parameter(Mandatory = $true)]
        [System.String]
        $OutputFolder,

        [Parameter()]
        [ValidateSet(',', ';', "`t")]
        [System.Char]
        $Delimiter = ',',

        [Parameter()]
        [System.DateTime]
        $GeneratedOn = [System.DateTime]::UtcNow,

        [Parameter()]
        [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9._-]*$')]
        [System.String]
        $Prefix = 'inventory'
    )

    begin {
        $stream = $null
        $writer = $null
        $partial = ''
        $published = $false
        $number = 0

        $columns = @(Get-SPSSunsetInventoryColumn)
        $runCell = ConvertTo-SPSSunsetReportCell -Kind Run -Value $GeneratedOn
        $folder = Resolve-SPSSunsetFileSystemPath -Path $OutputFolder
        $null = [System.IO.Directory]::CreateDirectory($folder)

        $path = Join-Path -Path $folder -ChildPath "$Prefix-$runCell.csv"
        $existsMessage = "The inventory file '$path' already exists and is never overwritten. Wait a second and run again, or move the file."
        if (Test-Path -LiteralPath $path) {
            throw $existsMessage
        }

        $partial = '{0}.{1}.partial' -f $path, [System.Guid]::NewGuid().ToString('N').Substring(0, 8)
        $stream = [System.IO.File]::Open($partial, [System.IO.FileMode]::CreateNew, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
        $writer = [System.IO.StreamWriter]::new($stream, [System.Text.UTF8Encoding]::new($true, $false), 65536)
        $writer.Write((($columns | ForEach-Object { $_.Name }) -join $Delimiter) + "`r`n")
    }

    process {
        # A record that is null reaches the loop, where it is refused: it must not be dropped without a word.
        foreach ($record in @($Row)) {
            $number++
            $current = ''
            $isDictionary = $false
            try {
                if ($null -eq $record) {
                    throw 'the record is empty.'
                }

                $isDictionary = $record -is [System.Collections.IDictionary]
                $cells = foreach ($column in $columns) {
                    $current = $column.Name
                    $value = $null
                    if ($column.Kind -eq 'Run') {
                        $value = $GeneratedOn
                    }
                    elseif ($isDictionary) {
                        if ($record.Contains($column.Source)) {
                            $value = $record[$column.Source]
                        }
                    }
                    else {
                        $property = $record.PSObject.Properties[$column.Source]
                        if ($null -ne $property) {
                            $value = $property.Value
                        }
                    }

                    $cell = ConvertTo-SPSSunsetReportCell -Kind $column.Kind -Value $value
                    ConvertTo-SPSSunsetCsvField -Text $cell -Delimiter $Delimiter
                }
            }
            catch {
                $site = if ($isDictionary) { "$($record['SiteUrl'])" } elseif ($null -ne $record) { "$($record.SiteUrl)" } else { '' }
                $where = if ($site) { " ($site)" } else { '' }
                $what = if ($current) { ", column $current" } else { '' }
                throw "Cannot write row $number$where$what`: $($_.Exception.Message)"
            }

            $writer.Write(($cells -join $Delimiter) + "`r`n")
        }
    }

    end {
        $writer.Flush()
        $stream.Flush($true)
        $writer.Dispose()
        try {
            [System.IO.File]::Move($partial, $path)
        }
        catch [System.IO.IOException] {
            if (Test-Path -LiteralPath $path) {
                throw $existsMessage
            }

            throw
        }

        $published = $true
        $path
    }

    clean {
        if ($null -ne $writer) {
            $writer.Dispose()
        }
        elseif ($null -ne $stream) {
            $stream.Dispose()
        }

        if ($partial -and -not $published) {
            Remove-Item -LiteralPath $partial -Force -ErrorAction SilentlyContinue
        }
    }
}
