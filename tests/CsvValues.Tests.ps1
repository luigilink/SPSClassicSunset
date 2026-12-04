BeforeAll {
    $manifest = Join-Path -Path $PSScriptRoot -ChildPath '../src/Modules/SPSClassicSunset.Common/SPSClassicSunset.Common.psd1'
    $script:Module = Import-Module -Name $manifest -Force -PassThru
    . (Join-Path -Path $PSScriptRoot -ChildPath 'Helpers/UsageReport.ps1')
}

Describe 'ConvertTo-SPSSunsetWholeNumber' {
    It 'reads <Text> as <Expected>' -ForEach @(
        @{ Text = '0'; Expected = 0 }
        @{ Text = '641'; Expected = 641 }
        @{ Text = ' 42 '; Expected = 42 }
        @{ Text = '-5'; Expected = -5 }
        @{ Text = '6875070397'; Expected = 6875070397 }
        @{ Text = '27487790694400'; Expected = 27487790694400 }
        @{ Text = '9223372036854775807'; Expected = 9223372036854775807 }
    ) {
        (& $script:Module { param($t) ConvertTo-SPSSunsetWholeNumber -Text $t } $Text) | Should -Be $Expected
    }

    It 'gives $null for an empty value' {
        & $script:Module { ConvertTo-SPSSunsetWholeNumber -Text '  ' } | Should -BeNullOrEmpty
        & $script:Module { ConvertTo-SPSSunsetWholeNumber -Text $null } | Should -BeNullOrEmpty
    }

    It 'refuses <Text>' -ForEach @(
        @{ Text = '1,07E+12' }, @{ Text = '1.5' }, @{ Text = '1 234' }, @{ Text = '1,234' }, @{ Text = 'abc' }, @{ Text = '+5' }
        @{ Text = '9223372036854775808' }, @{ Text = '99999999999999999999' }, @{ Text = "$([char]0x0661)$([char]0x0662)" }, @{ Text = '--5' }
    ) {
        { & $script:Module { param($t) ConvertTo-SPSSunsetWholeNumber -Text $t } $Text } | Should -Throw -ExpectedMessage '*is not a whole number*'
    }

    It 'reads the same under <Culture>' -ForEach @(@{ Culture = 'fr-FR' }, @{ Culture = 'de-DE' }, @{ Culture = 'ar-SA' }) {
        $previous = [System.Globalization.CultureInfo]::CurrentCulture
        try {
            [System.Globalization.CultureInfo]::CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo($Culture)
            (& $script:Module { ConvertTo-SPSSunsetWholeNumber -Text '6875070397' }) | Should -Be 6875070397
        }
        finally {
            [System.Globalization.CultureInfo]::CurrentCulture = $previous
        }
    }
}

Describe 'ConvertTo-SPSSunsetId' {
    It 'gives <Expected> for <Value>' -ForEach @(
        @{ Value = '11111111-2222-3333-4444-555555555555'; Expected = '11111111-2222-3333-4444-555555555555' }
        @{ Value = 'AAAAAAAA-2222-3333-4444-555555555555'; Expected = 'aaaaaaaa-2222-3333-4444-555555555555' }
        @{ Value = '{AAAAAAAA-2222-3333-4444-555555555555}'; Expected = 'aaaaaaaa-2222-3333-4444-555555555555' }
        @{ Value = '00000000-0000-0000-0000-000000000000'; Expected = '' }
        @{ Value = ''; Expected = '' }
        @{ Value = $null; Expected = '' }
        @{ Value = 'abc'; Expected = '' }
    ) {
        (& $script:Module { param($v) ConvertTo-SPSSunsetId -Value $v } $Value) | Should -BeExactly $Expected
    }
}

Describe 'ConvertTo-SPSSunsetDate' {
    It 'reads <Text> as <Expected>, in UTC' -ForEach @(
        @{ Text = '2026-10-26'; Expected = '2026-10-26T00:00:00Z' }
        @{ Text = '2026-10-26T16:30:00Z'; Expected = '2026-10-26T16:30:00Z' }
        @{ Text = '2026-10-26 16:30'; Expected = '2026-10-26T16:30:00Z' }
        @{ Text = '20261026'; Expected = '2026-10-26T00:00:00Z' }
        @{ Text = '2026-10-26T18:30:00+02:00'; Expected = '2026-10-26T16:30:00Z' }
    ) {
        $date = & $script:Module { param($t) ConvertTo-SPSSunsetDate -Text $t } $Text

        $date.ToString('yyyy-MM-ddTHH:mm:ssZ', [System.Globalization.CultureInfo]::InvariantCulture) | Should -BeExactly $Expected
        $date.Kind | Should -Be ([System.DateTimeKind]::Utc)
    }

    It 'gives $null for an empty value' {
        & $script:Module { ConvertTo-SPSSunsetDate -Text ' ' } | Should -BeNullOrEmpty
    }

    It 'refuses a date that is not ISO unless the setting names its format: <Text>' -ForEach @(
        @{ Text = '26/10/2026' }, @{ Text = '10/26/2026' }, @{ Text = 'October 26, 2026' }, @{ Text = '2026-13-01' }
    ) {
        { & $script:Module { param($t) ConvertTo-SPSSunsetDate -Text $t } $Text } | Should -Throw -ExpectedMessage '*is not a date the tool can read*CsvDateFormats*'
    }

    It 'reads a date with a format of the setting, and the date patterns of the culture when it says Culture' {
        (& $script:Module { ConvertTo-SPSSunsetDate -Text '26/10/2026' -DateFormat 'dd/MM/yyyy' }).Day | Should -Be 26

        $previous = [System.Globalization.CultureInfo]::CurrentCulture
        try {
            [System.Globalization.CultureInfo]::CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo('fr-FR')
            (& $script:Module { ConvertTo-SPSSunsetDate -Text '26/10/2026' -DateFormat 'Culture' }).Month | Should -Be 10
        }
        finally {
            [System.Globalization.CultureInfo]::CurrentCulture = $previous
        }
    }
}

Describe 'ConvertTo-SPSSunsetBoolean' {
    It 'reads <Text> as <Expected>' -ForEach @(
        @{ Text = 'True'; Expected = $true }, @{ Text = 'False'; Expected = $false }
        @{ Text = 'VRAI'; Expected = $true }, @{ Text = 'FAUX'; Expected = $false }
        @{ Text = 'WAHR'; Expected = $true }, @{ Text = 'FALSCH'; Expected = $false }
        @{ Text = '1'; Expected = $true }, @{ Text = '0'; Expected = $false }
        @{ Text = ' true '; Expected = $true }
    ) {
        (& $script:Module { param($t) ConvertTo-SPSSunsetBoolean -Text $t } $Text) | Should -Be $Expected
    }

    It 'gives $null for an empty value, and refuses any other' {
        & $script:Module { ConvertTo-SPSSunsetBoolean -Text '' } | Should -BeNullOrEmpty
        { & $script:Module { ConvertTo-SPSSunsetBoolean -Text 'maybe' } } | Should -Throw -ExpectedMessage "*'maybe' is not a value the tool can read as true or false*"
    }
}

Describe 'Test-SPSSunsetColumnName' {
    It 'compares one character at a time, whatever the case' {
        & $script:Module { Test-SPSSunsetColumnName -Name 'Site Id', 'Site URL' -Column 'site id' } | Should -BeTrue
        & $script:Module { Test-SPSSunsetColumnName -Name 'Site Id' -Column 'SiteId' } | Should -BeFalse
        & $script:Module { param($n) Test-SPSSunsetColumnName -Name $n -Column 'Site Id' } "Site$([char]0xAD) Id" | Should -BeFalse
        & $script:Module { Test-SPSSunsetColumnName -Name @() -Column 'Site Id' } | Should -BeFalse
    }
}

Describe 'Get-SPSSunsetCsvEncoding and Get-SPSSunsetCsvDelimiter' {
    BeforeAll {
        function script:Get-TestEncoding {
            param([string]$Text, [string]$Encoding)

            $path = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N') + '.csv')
            Write-TestCsvText -Path $path -Text $Text -Encoding $Encoding
            $stream = [System.IO.File]::OpenRead($path)
            try {
                $result = & $script:Module { param($s) Get-SPSSunsetCsvEncoding -Stream $s } $stream
                [PSCustomObject]@{ Name = $result.WebName; Position = $stream.Position }
            }
            finally {
                $stream.Dispose()
            }
        }
    }

    It 'finds <Expected> for <Encoding>, and puts the position back at the start' -ForEach @(
        @{ Encoding = 'Utf8Bom'; Expected = 'utf-8' }
        @{ Encoding = 'Utf8'; Expected = 'utf-8' }
        @{ Encoding = 'Utf16'; Expected = 'utf-16' }
        @{ Encoding = 'Utf16BE'; Expected = 'utf-16BE' }
        @{ Encoding = 'Windows1252'; Expected = 'windows-1252' }
    ) {
        $result = Get-TestEncoding -Text "Name`r`nCafé`r`n" -Encoding $Encoding

        $result.Name | Should -BeExactly $Expected
        $result.Position | Should -Be 0
    }

    It 'reads a file of plain ASCII as UTF-8' {
        (Get-TestEncoding -Text "Name`r`nCafe`r`n" -Encoding Utf8).Name | Should -BeExactly 'utf-8'
    }

    It 'finds the separator <Expected> in <Text>' -ForEach @(
        @{ Text = "a,b,c`r`n"; Expected = ',' }
        @{ Text = "a;b;c`r`n"; Expected = ';' }
        @{ Text = "a`tb`tc`r`n"; Expected = "`t" }
        @{ Text = "a`r`n"; Expected = ',' }
        @{ Text = "`r`n`r`na;b`r`n"; Expected = ';' }
        @{ Text = "sep=|`r`na|b`r`n"; Expected = '|' }
        @{ Text = "a;b,c;d`r`n"; Expected = ';' }
        @{ Text = "a,b;c`r`n"; Expected = ',' }
        @{ Text = '"a;b;c";d,e' + "`r`n"; Expected = ',' }
    ) {
        $path = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N') + '.csv')
        Write-TestCsvText -Path $path -Text $Text -Encoding Utf8
        $stream = [System.IO.File]::OpenRead($path)
        try {
            $result = & $script:Module { param($s) Get-SPSSunsetCsvDelimiter -Stream $s -Encoding ([System.Text.UTF8Encoding]::new($false)) } $stream

            $result | Should -BeExactly $Expected
            $stream.Position | Should -Be 0
        }
        finally {
            $stream.Dispose()
        }
    }
}

Describe 'Get-SPSSunsetCsvLastLine' {
    It 'gives <Expected> for <Name>' -ForEach @(
        @{ Name = 'a file with a final line break'; Text = "A,B`r`n1,2`r`n3,4`r`n"; Expected = 3 }
        @{ Name = 'a file without a final line break'; Text = "A,B`r`n1,2`r`n3,4"; Expected = 3 }
        @{ Name = 'blank lines at the end'; Text = "A,B`r`n1,2`r`n`r`n   `r`n"; Expected = 2 }
        @{ Name = 'a value with a line break in the last row'; Text = "A,B`r`n1,`"x`r`ny`"`r`n"; Expected = 3 }
        @{ Name = 'lines that end with a line feed'; Text = "A,B`n1,2`n"; Expected = 2 }
        @{ Name = 'a file of one line'; Text = 'A,B'; Expected = 1 }
    ) {
        $path = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N') + '.csv')
        Write-TestCsvText -Path $path -Text $Text -Encoding Utf8
        $stream = [System.IO.File]::OpenRead($path)
        try {
            $result = & $script:Module { param($s) Get-SPSSunsetCsvLastLine -Stream $s -Encoding ([System.Text.UTF8Encoding]::new($false)) } $stream

            $result | Should -Be $Expected
            $stream.Position | Should -Be 0
        }
        finally {
            $stream.Dispose()
        }
    }

    It 'counts the lines of a file that is larger than one block' {
        $rows = foreach ($index in 1..9000) { "$index,$('x' * 20)" }
        $path = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N') + '.csv')
        Write-TestCsvText -Path $path -Text ("A,B`r`n" + ($rows -join "`r`n") + "`r`n`r`n") -Encoding Utf8
        $stream = [System.IO.File]::OpenRead($path)
        try {
            (& $script:Module { param($s) Get-SPSSunsetCsvLastLine -Stream $s -Encoding ([System.Text.UTF8Encoding]::new($false)) } $stream) | Should -Be 9001
        }
        finally {
            $stream.Dispose()
        }
    }
}
