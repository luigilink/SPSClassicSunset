BeforeAll {
    $manifest = Join-Path -Path $PSScriptRoot -ChildPath '../src/Modules/SPSClassicSunset.Common/SPSClassicSunset.Common.psd1'
    $script:Module = Import-Module -Name $manifest -Force -PassThru
    . (Join-Path -Path $PSScriptRoot -ChildPath 'Helpers/UsageReport.ps1')

    function script:New-TestFile {
        param([string]$Text, [string]$Encoding = 'Utf8', [string]$Name = 'data.csv')

        $folder = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
        $null = New-Item -Path $folder -ItemType Directory
        $path = Join-Path -Path $folder -ChildPath $Name
        Write-TestCsvText -Path $path -Text $Text -Encoding $Encoding
        $path
    }

    function script:Read-TestRecord {
        param([string]$Path, [string[]]$Required = @(), [string[]]$Optional = @())

        @(& $script:Module { param($p, $r, $o) Read-SPSSunsetCsvRecord -Path $p -RequiredColumn $r -OptionalColumn $o } $Path $Required $Optional)
    }
}

Describe 'Read-SPSSunsetCsvRecord' {
    Context 'The encoding' {
        It 'reads <Encoding>, with an accented letter in a value' -ForEach @(
            @{ Encoding = 'Utf8Bom' }
            @{ Encoding = 'Utf8' }
            @{ Encoding = 'Utf16' }
            @{ Encoding = 'Utf16BE' }
            @{ Encoding = 'Windows1252' }
        ) {
            $path = New-TestFile -Text "Name,City`r`nAlex,Saint-Étienne`r`n" -Encoding $Encoding

            $rows = Read-TestRecord -Path $path -Required 'Name', 'City'

            $rows | Should -HaveCount 1
            $rows[0].City | Should -BeExactly 'Saint-Étienne'
            $rows[0].Name | Should -BeExactly 'Alex'
        }

        It 'does not leave the byte order mark in the name of the first column' {
            $path = New-TestFile -Text "Name,City`r`nAlex,Lyon`r`n" -Encoding Utf8Bom

            (Read-TestRecord -Path $path)[0].PSObject.Properties.Name | Should -Be @('Name', 'City', 'Line')
        }

        It 'stops on a byte that is not valid UTF-8 after a byte order mark, and does not repair it' {
            $path = New-TestFile -Text "Name,City`r`nAlex,Lyon`r`n" -Encoding Utf8Bom
            $bytes = [System.IO.File]::ReadAllBytes($path)
            $bytes[$bytes.Length - 8] = 0xE9
            [System.IO.File]::WriteAllBytes($path, $bytes)

            { Read-TestRecord -Path $path } | Should -Throw -ExpectedMessage "*is damaged*not valid in its encoding*"
        }

        It 'reads a file that has no mark and is not UTF-8 as Windows-1252, and a file that is UTF-8 as UTF-8' {
            $legacy = New-TestFile -Text "Name`r`nCafé`r`n" -Encoding Windows1252
            $modern = New-TestFile -Text "Name`r`nCafé`r`n" -Encoding Utf8

            (Read-TestRecord -Path $legacy)[0].Name | Should -BeExactly 'Café'
            (Read-TestRecord -Path $modern)[0].Name | Should -BeExactly 'Café'
        }

        It 'reads a file that is larger than one block of the encoding check' {
            $rows = foreach ($index in 1..4000) { "row$index,$('x' * 40)" }
            $path = New-TestFile -Text ("Name,Value`r`n" + ($rows -join "`r`n") + "`r`nlast,é`r`n") -Encoding Utf8

            $result = Read-TestRecord -Path $path

            $result | Should -HaveCount 4001
            $result[4000].Value | Should -BeExactly 'é'
        }
    }

    Context 'The separator' {
        It 'finds <Name>' -ForEach @(
            @{ Name = 'the comma'; Text = "A,B,C`r`n1,2,3`r`n" }
            @{ Name = 'the semicolon'; Text = "A;B;C`r`n1;2;3`r`n" }
            @{ Name = 'the tab'; Text = "A`tB`tC`r`n1`t2`t3`r`n" }
            @{ Name = 'a separator that a first line names'; Text = "sep=;`r`nA;B;C`r`n1;2;3`r`n" }
            @{ Name = 'the separator when a quoted name holds another one'; Text = "A;`"B,B,B,B`";C`r`n1;2;3`r`n" }
        ) {
            $rows = Read-TestRecord -Path (New-TestFile -Text $Text)

            $rows | Should -HaveCount 1
            $rows[0].A | Should -BeExactly '1'
            $rows[0].C | Should -BeExactly '3'
        }

        It 'reads a file of one column' {
            $rows = Read-TestRecord -Path (New-TestFile -Text "Name`r`nAlex`r`nSam`r`n")

            $rows | Should -HaveCount 2
            $rows[1].Name | Should -BeExactly 'Sam'
        }
    }

    Context 'The shape of the rows' {
        It 'ignores the blank lines, and the empty rows that a spreadsheet adds' {
            $path = New-TestFile -Text "`r`n`r`nA,B`r`n1,2`r`n`r`n,`r`n3,4`r`n, `r`n"

            $rows = Read-TestRecord -Path $path

            $rows | Should -HaveCount 2
            $rows[1].A | Should -BeExactly '3'
        }

        It 'reads a quoted value that holds the separator, a quote and a line break' {
            $path = New-TestFile -Text "A,B`r`n`"one, two`",`"say `"`"hi`"`"`r`nnext line`"`r`n"

            $rows = Read-TestRecord -Path $path

            $rows | Should -HaveCount 1
            $rows[0].A | Should -BeExactly 'one, two'
            $rows[0].B | Should -BeExactly "say `"hi`"`r`nnext line"
        }

        It 'reads a file whose last line has no line break' {
            $rows = Read-TestRecord -Path (New-TestFile -Text "A,B`r`n1,2")

            $rows | Should -HaveCount 1
            $rows[0].B | Should -BeExactly '2'
        }

        It 'reads lines that end with <Name>' -ForEach @(
            @{ Name = 'a line feed'; NewLine = "`n" }
            @{ Name = 'a carriage return and a line feed'; NewLine = "`r`n" }
        ) {
            $rows = Read-TestRecord -Path (New-TestFile -Text "A,B${NewLine}1,2${NewLine}3,4${NewLine}")

            $rows | Should -HaveCount 2
        }

        It 'keeps the spaces inside a value, and finds the names of the columns once trimmed' {
            $rows = Read-TestRecord -Path (New-TestFile -Text "  A  , B`r`n x y ,2`r`n") -Required 'A', 'B'

            $rows[0].A | Should -BeExactly ' x y '
            $rows[0].B | Should -BeExactly '2'
        }

        It 'gives the line where each row starts, whatever the blank lines and the line breaks inside the values' {
            $path = New-TestFile -Text "A,B`r`n1,2`r`n`r`n3,`"x`r`ny`"`r`n5,6`r`n"

            $rows = Read-TestRecord -Path $path

            @($rows | ForEach-Object { $_.Line }) | Should -Be @(2, 4, 6)
        }

        It 'finds the line of the last row when the file has no line break at its end' {
            $rows = Read-TestRecord -Path (New-TestFile -Text "A,B`r`n1,2`r`n3,4")

            @($rows | ForEach-Object { $_.Line }) | Should -Be @(2, 3)
        }

        It 'finds the line of the last row when blank lines follow it, and when its value holds a line break' {
            $rows = Read-TestRecord -Path (New-TestFile -Text "A,B`r`n1,2`r`n`r`n3,`"x`r`ny`"`r`n`r`n`r`n")

            @($rows | ForEach-Object { $_.Line }) | Should -Be @(2, 4)
        }

        It 'names the line of the last row when it is cut short' {
            { Read-TestRecord -Path (New-TestFile -Text "A,B`r`n1,2`r`n`r`n3`r`n`r`n") } | Should -Throw -ExpectedMessage '*at line 4*cut short*'
        }

        It 'reads a file that has a header and no row' {
            Read-TestRecord -Path (New-TestFile -Text "A,B`r`n") -Required 'A' | Should -HaveCount 0
        }

        It 'ignores a value under a column that has no name when it is empty, and stops when it is not' {
            Read-TestRecord -Path (New-TestFile -Text "A,,B`r`n1,,2`r`n") | Should -HaveCount 1
            { Read-TestRecord -Path (New-TestFile -Text "A,,B`r`n1,x,2`r`n") } | Should -Throw -ExpectedMessage "*value under a column that has no name, at line 2*"
        }
    }

    Context 'A file that is not right stops the tool, with the file and the line' {
        It 'refuses a file that is not there' {
            { Read-TestRecord -Path (Join-Path -Path $TestDrive -ChildPath 'no-such-file.csv') } | Should -Throw -ExpectedMessage '*no-such-file.csv*was not found*'
        }

        It 'refuses an empty file, and a file that has no header' {
            { Read-TestRecord -Path (New-TestFile -Text '' -Name 'empty.csv') } | Should -Throw -ExpectedMessage "*'empty.csv' is empty*"
            { Read-TestRecord -Path (New-TestFile -Text "`r`n`r`n,,`r`n" -Name 'blank.csv') } | Should -Throw -ExpectedMessage "*'blank.csv' has no header line*"
        }

        It 'refuses a row that is cut short, and names the line' {
            { Read-TestRecord -Path (New-TestFile -Text "A,B,C`r`n1,2,3`r`n4,5`r`n" -Name 'short.csv') } | Should -Throw -ExpectedMessage "*'short.csv' has 2 value(s) at line 3*3 column(s)*cut short*"
        }

        It 'refuses a row that has a value too many, and names the line' {
            { Read-TestRecord -Path (New-TestFile -Text "A,B`r`n1,2`r`n3,4`r`n5,6,7`r`n" -Name 'long.csv') } | Should -Throw -ExpectedMessage "*'long.csv' has 3 value(s) at line 4*2 column(s)*a value too many*"
        }

        It 'names the line of a short row that follows a value with a line break' {
            { Read-TestRecord -Path (New-TestFile -Text "A,B`r`n`"x`r`ny`",2`r`n3`r`n") } | Should -Throw -ExpectedMessage '*at line 4*'
        }

        It 'refuses a quote that is never closed, and does not swallow the rows after it' {
            { Read-TestRecord -Path (New-TestFile -Text "A,B`r`n1,`"two`r`n3,4`r`n" -Name 'quote.csv') } | Should -Throw -ExpectedMessage "*'quote.csv' is not valid CSV*quote that is never closed*"
        }

        It 'refuses text after a closing quote' {
            { Read-TestRecord -Path (New-TestFile -Text "A,B`r`n1,`"two`"three`r`n") } | Should -Throw -ExpectedMessage '*is not valid CSV at line 2*'
        }

        It 'refuses two columns with the same name, whatever the case' {
            { Read-TestRecord -Path (New-TestFile -Text "A,a`r`n1,2`r`n") } | Should -Throw -ExpectedMessage "*has two columns named 'a'*"
        }

        It 'refuses a file that lacks a required column, and lists what it has' {
            { Read-TestRecord -Path (New-TestFile -Text "A,B`r`n1,2`r`n") -Required 'A', 'C', 'D' } | Should -Throw -ExpectedMessage '*lacks the column(s): C, D*header are: A, B*'
        }

        It 'checks the header when the file has no row' {
            { Read-TestRecord -Path (New-TestFile -Text "A,B`r`n") -Required 'C' } | Should -Throw -ExpectedMessage '*lacks the column(s): C*'
        }

        It 'finds a required column written in another case' {
            (Read-TestRecord -Path (New-TestFile -Text "site id,B`r`n1,2`r`n") -Required 'Site Id')[0].'site id' | Should -BeExactly '1'
        }

        It 'refuses a header that looks like a column that is wanted, and shows the hidden character: <Name>' -ForEach @(
            @{ Name = 'a soft hyphen'; Header = "Site$([char]0xAD) Id"; Shown = 'Site\u00AD Id' }
            @{ Name = 'a zero-width space'; Header = "Site$([char]0x200B) Id"; Shown = 'Site\u200B Id' }
            @{ Name = 'a non-breaking space'; Header = "Site$([char]0xA0)Id"; Shown = 'Site\u00A0Id' }
            @{ Name = 'a non-breaking space at the end'; Header = "Site Id$([char]0xA0)"; Shown = 'Site Id\u00A0' }
            @{ Name = 'a non-breaking space at the start'; Header = "$([char]0xA0)Site Id"; Shown = '\u00A0Site Id' }
        ) {
            $path = New-TestFile -Text "$Header,B`r`n1,2`r`n"

            { Read-TestRecord -Path $path -Required 'Site Id' } | Should -Throw -ExpectedMessage "*column '$Shown' that looks like 'Site Id'*"
        }

        It 'refuses a lookalike of an optional column too: the information would be lost without a message' {
            $path = New-TestFile -Text "Site Id,Owner$([char]0xAD) Display Name`r`n1,Alex`r`n"

            { Read-TestRecord -Path $path -Required 'Site Id' -Optional 'Owner Display Name' } | Should -Throw -ExpectedMessage "*looks like 'Owner Display Name'*"
        }

        It 'does not mistake an optional column that is not there for a lookalike' {
            (Read-TestRecord -Path (New-TestFile -Text "Site Id,B`r`n1,2`r`n") -Required 'Site Id' -Optional 'Owner Display Name') | Should -HaveCount 1
        }
    }

    Context 'It streams' {
        It 'gives the first record before it has read the rest, and does not stop on a row that it has not reached' {
            $path = New-TestFile -Text "A,B`r`n1,2`r`n3,4`r`n5`r`n"

            $first = @(& $script:Module { param($p) Read-SPSSunsetCsvRecord -Path $p | Select-Object -First 1 } $path)

            $first | Should -HaveCount 1
            $first[0].A | Should -BeExactly '1'
        }

        It 'reads a file of 20,000 rows one record at a time' {
            $lines = foreach ($index in 1..20000) { "$index,v$index" }
            $path = New-TestFile -Text ("A,B`r`n" + ($lines -join "`r`n") + "`r`n")

            $count = & $script:Module { param($p) $c = 0; Read-SPSSunsetCsvRecord -Path $p | ForEach-Object { $c++ }; $c } $path

            $count | Should -Be 20000
        }

        It 'gives the rows as arrays of texts, and the names and the line in the state, when it is given one' {
            $path = New-TestFile -Text "A,B`r`n1,2`r`n`r`n3,4`r`n"

            $result = & $script:Module {
                param($p)
                $state = @{}
                $seen = [System.Collections.Generic.List[string]]::new()
                Read-SPSSunsetCsvRecord -Path $p -State $state | ForEach-Object { $seen.Add("$($state.Line):$($_ -join '|')") }
                [PSCustomObject]@{ Names = $state.Names; Seen = $seen.ToArray() }
            } $path

            $result.Names | Should -Be @('A', 'B')
            $result.Seen | Should -Be @('2:1|2', '4:3|4')
        }

        It 'checks the same things in that mode' {
            $path = New-TestFile -Text "A,B`r`n1,2`r`n3`r`n"

            { & $script:Module { param($p) Read-SPSSunsetCsvRecord -Path $p -State @{} | Out-Null } $path } | Should -Throw -ExpectedMessage '*at line 3*cut short*'
        }
    }

    Context 'It does not depend on the culture' {
        It 'reads the same file under <Culture>' -ForEach @(
            @{ Culture = 'en-US' }, @{ Culture = 'fr-FR' }, @{ Culture = 'de-DE' }, @{ Culture = 'tr-TR' }
        ) {
            $path = New-TestFile -Text "SITE ID,Name`r`n1,Iris`r`n"
            $previous = [System.Globalization.CultureInfo]::CurrentCulture
            try {
                [System.Globalization.CultureInfo]::CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo($Culture)
                $rows = Read-TestRecord -Path $path -Required 'Site Id'
            }
            finally {
                [System.Globalization.CultureInfo]::CurrentCulture = $previous
            }

            $rows[0].Name | Should -BeExactly 'Iris'
        }
    }
}
