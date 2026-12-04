BeforeAll {
    $manifest = Join-Path -Path $PSScriptRoot -ChildPath '../src/Modules/SPSClassicSunset.Common/SPSClassicSunset.Common.psd1'
    $script:Module = Import-Module -Name $manifest -Force -PassThru
    . (Join-Path -Path $PSScriptRoot -ChildPath 'Helpers/UsageReport.ps1')

    $script:Run = [datetime]::new(2026, 12, 4, 15, 30, 0, [System.DateTimeKind]::Utc)

    # A record of a kept site, as the Inventory phase builds it.
    function script:New-Site {
        param([hashtable]$Override = @{})

        $values = [ordered]@{
            Line                  = 2
            SiteId                = '11111111-2222-3333-4444-555555555555'
            SiteUrl               = 'https://contoso.sharepoint.com/sites/ClassicDemo01'
            Template              = 'Enterprise Wiki'
            Verdict               = 'CLASSIC'
            Family                = 'Publishing'
            Note                  = 'ENTERWIKI#0, the classic wiki that runs on the publishing features.'
            OwnerDisplayName      = 'Alex Example'
            OwnerPrincipalName    = 'alex@contoso.com'
            OwnerStatus           = 'Account'
            OwnerMailable         = $true
            OwnerAddress          = 'alex@contoso.com'
            LastActivityDate      = [datetime]::new(2026, 9, 30, 0, 0, 0, [System.DateTimeKind]::Utc)
            LastActivityKnown     = $true
            DaysSinceLastActivity = [long]65
            FileCount             = [long]641
            ActiveFileCount       = [long]62
            PageViewCount         = [long]259
            StorageUsedBytes      = [long]6875070397
            ExternalSharing       = $false
            GeoLocation           = 'EUR'
            SensitivityLabelId    = '98bfef05-272b-45bb-9b5b-de15b806a5e7'
        }
        foreach ($key in $Override.Keys) { $values[$key] = $Override[$key] }
        [PSCustomObject]$values
    }

    function script:New-OutputFolder {
        $folder = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
        $folder
    }

    function script:Export-TestInventory {
        param([object[]]$Site, [string]$Folder = (New-OutputFolder), [char]$Delimiter = ',', [datetime]$GeneratedOn = $script:Run)

        & $script:Module { param($s, $f, $d, $g) @($s) | Export-SPSSunsetInventory -OutputFolder $f -Delimiter $d -GeneratedOn $g } $Site $Folder $Delimiter $GeneratedOn
    }

    function script:Read-TestInventory {
        param([string]$Path)

        @(& $script:Module { param($p) Read-SPSSunsetCsvRecord -Path $p } $Path)
    }

    function script:Invoke-UnderCulture {
        param([string]$Culture, [scriptblock]$Action)

        $previous = [System.Globalization.CultureInfo]::CurrentCulture
        try {
            [System.Globalization.CultureInfo]::CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo($Culture)
            & $Action
        }
        finally {
            [System.Globalization.CultureInfo]::CurrentCulture = $previous
        }
    }
}

Describe 'The columns of the inventory file' {
    BeforeAll {
        $script:Columns = @(& $script:Module { Get-SPSSunsetInventoryColumn })
    }

    It 'has no column twice, a kind that the tool knows, and a description' {
        @($script:Columns | Group-Object -Property Name | Where-Object { $_.Count -gt 1 }) | Should -HaveCount 0
        foreach ($column in $script:Columns) {
            $column.Name | Should -Match '\A[A-Za-z]+\z'
            $column.Kind | Should -BeIn 'Text', 'Guid', 'Boolean', 'WholeNumber', 'Megabytes', 'Date', 'Run'
            $column.Description | Should -Not -BeNullOrEmpty
        }
    }

    It 'takes every cell from a property that the record of a kept site has, except the time of the run' {
        $path = Join-Path -Path $TestDrive -ChildPath 'columns.csv'
        Write-UsageReport -Path $path -Row @((New-UsageRow @{ 'Root Web Template' = 'Enterprise Wiki' }))
        $site = (& $script:Module { param($p) Measure-SPSSunsetUsageReport -Path $p } $path).Site[0]
        $properties = @($site.PSObject.Properties.Name)

        foreach ($column in $script:Columns) {
            if ($column.Kind -eq 'Run') {
                $column.Source | Should -BeExactly ''
            }
            else {
                $column.Source | Should -BeIn $properties -Because $column.Name
            }
        }
    }

    It 'writes the time of the run last' {
        $script:Columns[-1].Name | Should -BeExactly 'GeneratedOn'
        $script:Columns[-1].Kind | Should -BeExactly 'Run'
    }

    It 'starts with the address and the ID, so that a person finds the site first' {
        @($script:Columns[0..1] | ForEach-Object { $_.Name }) | Should -Be @('Url', 'SiteId')
    }
}

Describe 'ConvertTo-SPSSunsetReportCell' {
    It 'writes <Value> as <Expected> for <Kind>' -ForEach @(
        @{ Kind = 'WholeNumber'; Value = [long]641; Expected = '641' }
        @{ Kind = 'WholeNumber'; Value = [long]0; Expected = '0' }
        @{ Kind = 'WholeNumber'; Value = [int]7; Expected = '7' }
        @{ Kind = 'WholeNumber'; Value = [long]6875070397; Expected = '6875070397' }
        @{ Kind = 'WholeNumber'; Value = [long]27487790694400; Expected = '27487790694400' }
        @{ Kind = 'WholeNumber'; Value = $null; Expected = '' }
        @{ Kind = 'WholeNumber'; Value = [long]-1; Expected = '' }
        @{ Kind = 'WholeNumber'; Value = $true; Expected = '' }
        @{ Kind = 'WholeNumber'; Value = '42'; Expected = '42' }
        @{ Kind = 'WholeNumber'; Value = 'abc'; Expected = '' }
        @{ Kind = 'WholeNumber'; Value = 12.5; Expected = '' }
        @{ Kind = 'Megabytes'; Value = [long]0; Expected = '0' }
        @{ Kind = 'Megabytes'; Value = [long]1048576; Expected = '1' }
        @{ Kind = 'Megabytes'; Value = [long]524287; Expected = '0' }
        @{ Kind = 'Megabytes'; Value = [long]524288; Expected = '1' }
        @{ Kind = 'Megabytes'; Value = [long]1572864; Expected = '2' }
        @{ Kind = 'Megabytes'; Value = [long]6875070397; Expected = '6557' }
        @{ Kind = 'Megabytes'; Value = [long]27487790694400; Expected = '26214400' }
        @{ Kind = 'Megabytes'; Value = $null; Expected = '' }
        @{ Kind = 'Megabytes'; Value = [long]-5; Expected = '' }
        @{ Kind = 'Boolean'; Value = $true; Expected = 'True' }
        @{ Kind = 'Boolean'; Value = $false; Expected = 'False' }
        @{ Kind = 'Boolean'; Value = $null; Expected = '' }
        @{ Kind = 'Boolean'; Value = 'VRAI'; Expected = 'True' }
        @{ Kind = 'Guid'; Value = 'AAAAAAAA-2222-3333-4444-555555555555'; Expected = 'aaaaaaaa-2222-3333-4444-555555555555' }
        @{ Kind = 'Guid'; Value = '00000000-0000-0000-0000-000000000000'; Expected = '' }
        @{ Kind = 'Guid'; Value = ''; Expected = '' }
        @{ Kind = 'Guid'; Value = 'abc'; Expected = '' }
        @{ Kind = 'Date'; Value = [datetime]::new(2026, 9, 30, 0, 0, 0, [System.DateTimeKind]::Utc); Expected = '2026-09-30' }
        @{ Kind = 'Date'; Value = [datetime]::new(2026, 9, 30, 16, 30, 5, [System.DateTimeKind]::Utc); Expected = '2026-09-30T16:30:05Z' }
        @{ Kind = 'Date'; Value = [datetime]::new(2026, 9, 30); Expected = '2026-09-30' }
        @{ Kind = 'Date'; Value = [datetimeoffset]::new(2026, 9, 30, 18, 30, 0, [timespan]::FromHours(2)); Expected = '2026-09-30T16:30:00Z' }
        @{ Kind = 'Date'; Value = '2026-09-30'; Expected = '2026-09-30' }
        @{ Kind = 'Date'; Value = $null; Expected = '' }
        @{ Kind = 'Date'; Value = '  '; Expected = '' }
        @{ Kind = 'Run'; Value = [datetime]::new(2026, 12, 4, 15, 30, 0, [System.DateTimeKind]::Utc); Expected = '20261204T153000Z' }
        @{ Kind = 'Text'; Value = 'Alex Example'; Expected = 'Alex Example' }
        @{ Kind = 'Text'; Value = $null; Expected = '' }
        @{ Kind = 'Text'; Value = ''; Expected = '' }
    ) {
        (& $script:Module { param($k, $v) ConvertTo-SPSSunsetReportCell -Kind $k -Value $v } $Kind $Value) | Should -BeExactly $Expected
    }

    It 'converts a local date to UTC' {
        $local = [datetime]::SpecifyKind([datetime]::new(2026, 9, 30, 12, 0, 0), [System.DateTimeKind]::Local)
        $expected = $local.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ss', [System.Globalization.CultureInfo]::InvariantCulture) + 'Z'

        (& $script:Module { param($v) ConvertTo-SPSSunsetReportCell -Kind Date -Value $v } $local) | Should -BeExactly $expected
    }

    It 'takes a date with no time zone as UTC' {
        $unspecified = [datetime]::new(2026, 9, 30, 12, 0, 0, [System.DateTimeKind]::Unspecified)

        (& $script:Module { param($v) ConvertTo-SPSSunsetReportCell -Kind Date -Value $v } $unspecified) | Should -BeExactly '2026-09-30T12:00:00Z'
    }

    It 'refuses a date that it cannot read, and a flag that it cannot read: a file that says something wrong is worse than no file' {
        { & $script:Module { ConvertTo-SPSSunsetReportCell -Kind Date -Value 'yesterday' } } | Should -Throw -ExpectedMessage '*is not a date*'
        { & $script:Module { ConvertTo-SPSSunsetReportCell -Kind Boolean -Value 'maybe' } } | Should -Throw -ExpectedMessage '*true or false*'
    }

    It 'writes the same cells under <Culture>' -ForEach @(@{ Culture = 'fr-FR' }, @{ Culture = 'de-DE' }, @{ Culture = 'ar-SA' }, @{ Culture = 'th-TH' }, @{ Culture = 'tr-TR' }) {
        Invoke-UnderCulture -Culture $Culture -Action {
            (& $script:Module { ConvertTo-SPSSunsetReportCell -Kind Megabytes -Value ([long]6875070397) }) | Should -BeExactly '6557'
            (& $script:Module { ConvertTo-SPSSunsetReportCell -Kind WholeNumber -Value ([long]1234567) }) | Should -BeExactly '1234567'
            (& $script:Module { ConvertTo-SPSSunsetReportCell -Kind Date -Value ([datetime]::new(2026, 9, 30, 0, 0, 0, [System.DateTimeKind]::Utc)) }) | Should -BeExactly '2026-09-30'
            (& $script:Module { ConvertTo-SPSSunsetReportCell -Kind Run -Value ([datetime]::new(2026, 12, 4, 15, 30, 0, [System.DateTimeKind]::Utc)) }) | Should -BeExactly '20261204T153000Z'
            (& $script:Module { ConvertTo-SPSSunsetReportCell -Kind Boolean -Value $true }) | Should -BeExactly 'True'
        }
    }
}

Describe 'ConvertTo-SPSSunsetSafeText' {
    It 'puts an apostrophe before a text that a spreadsheet would run: <Written>' -ForEach @(
        @{ Written = '=HYPERLINK("http://example.com")' }, @{ Written = '+1+1' }, @{ Written = '-2+3' }, @{ Written = '@SUM(A1)' }
        @{ Written = "`tcmd" }, @{ Written = "`rcmd" }, @{ Written = '=' }
    ) {
        (& $script:Module { param($t) ConvertTo-SPSSunsetSafeText -Text $t } $Written) | Should -BeExactly ("'" + $Written)
    }

    It 'leaves any other text alone: <Written>' -ForEach @(
        @{ Written = 'Alex Example' }, @{ Written = 'https://contoso.sharepoint.com' }, @{ Written = 'a=b' }, @{ Written = '1+1' }, @{ Written = "'already" }, @{ Written = ' =leading space' }
    ) {
        (& $script:Module { param($t) ConvertTo-SPSSunsetSafeText -Text $t } $Written) | Should -BeExactly $Written
    }

    It 'gives an empty text for nothing' {
        (& $script:Module { ConvertTo-SPSSunsetSafeText -Text $null }) | Should -BeExactly ''
    }
}

Describe 'ConvertTo-SPSSunsetCsvField' {
    It 'writes <Name> as it is, or between quotes' -ForEach @(
        @{ Name = 'a plain text'; Text = 'Alex'; Delimiter = ','; Expected = 'Alex' }
        @{ Name = 'an empty text'; Text = ''; Delimiter = ','; Expected = '' }
        @{ Name = 'a text with the delimiter'; Text = 'a,b'; Delimiter = ','; Expected = '"a,b"' }
        @{ Name = 'a text with a comma when the delimiter is a semicolon'; Text = 'a,b'; Delimiter = ';'; Expected = 'a,b' }
        @{ Name = 'a text with a semicolon when the delimiter is one'; Text = 'a;b'; Delimiter = ';'; Expected = '"a;b"' }
        @{ Name = 'a text with a quote'; Text = 'say "hi"'; Delimiter = ','; Expected = '"say ""hi"""' }
        @{ Name = 'a text with a line break'; Text = "a`r`nb"; Delimiter = ','; Expected = "`"a`r`nb`"" }
        @{ Name = 'a text with a tab'; Text = "a`tb"; Delimiter = ','; Expected = "`"a`tb`"" }
        @{ Name = 'a text that starts with a space'; Text = ' a'; Delimiter = ','; Expected = '" a"' }
        @{ Name = 'a text that ends with a space'; Text = 'a '; Delimiter = ','; Expected = '"a "' }
        @{ Name = 'a tab as the delimiter'; Text = "a`tb"; Delimiter = "`t"; Expected = "`"a`tb`"" }
    ) {
        (& $script:Module { param($t, $d) ConvertTo-SPSSunsetCsvField -Text $t -Delimiter ([char]$d) } $Text $Delimiter) | Should -BeExactly $Expected
    }
}

Describe 'Export-SPSSunsetInventory' {
    Context 'The file' {
        It 'is named inventory- and the time of the run, in the folder that it creates' {
            $folder = New-OutputFolder

            $path = Export-TestInventory -Site @((New-Site)) -Folder $folder

            $path | Should -Be (Join-Path -Path $folder -ChildPath 'inventory-20261204T153000Z.csv')
            Test-Path -LiteralPath $path | Should -BeTrue
        }

        It 'starts with a UTF-8 byte order mark, uses Windows line endings and ends with one' {
            $bytes = [System.IO.File]::ReadAllBytes((Export-TestInventory -Site @((New-Site))))

            $bytes[0..2] | Should -Be @(0xEF, 0xBB, 0xBF)
            $text = [System.Text.UTF8Encoding]::new($false).GetString($bytes, 3, $bytes.Length - 3)
            $text | Should -Match '\r\n\z'
            ($text -replace '\r\n', '').Contains("`n") | Should -BeFalse
        }

        It 'writes the header, with the columns of the table in order' {
            $path = Export-TestInventory -Site @((New-Site))
            $header = [System.IO.File]::ReadAllText($path).TrimStart([char]0xFEFF).Split("`r`n")[0]
            $columns = @(& $script:Module { Get-SPSSunsetInventoryColumn } | ForEach-Object { $_.Name })

            $header | Should -BeExactly ($columns -join ',')
        }

        It 'writes only the header when no site is kept' {
            $path = Export-TestInventory -Site @()

            [System.IO.File]::ReadAllText($path).TrimStart([char]0xFEFF).Split("`r`n", [System.StringSplitOptions]::RemoveEmptyEntries) | Should -HaveCount 1
            Read-TestInventory -Path $path | Should -HaveCount 0
        }

        It 'leaves no partial file behind when it is done' {
            $folder = New-OutputFolder
            $null = Export-TestInventory -Site @((New-Site)) -Folder $folder

            @(Get-ChildItem -LiteralPath $folder -Filter '*.partial') | Should -HaveCount 0
            @(Get-ChildItem -LiteralPath $folder) | Should -HaveCount 1
        }

        It 'never overwrites a file, and says so' {
            $folder = New-OutputFolder
            $path = Export-TestInventory -Site @((New-Site)) -Folder $folder
            $before = [System.IO.File]::ReadAllBytes($path)

            { Export-TestInventory -Site @((New-Site @{ SiteUrl = 'https://contoso.sharepoint.com/sites/Other' })) -Folder $folder } | Should -Throw -ExpectedMessage '*already exists and is never overwritten*'

            [System.IO.File]::ReadAllBytes($path) | Should -Be $before
            @(Get-ChildItem -LiteralPath $folder) | Should -HaveCount 1
        }

        It 'writes another file for another run' {
            $folder = New-OutputFolder
            $first = Export-TestInventory -Site @((New-Site)) -Folder $folder
            $second = Export-TestInventory -Site @((New-Site)) -Folder $folder -GeneratedOn $script:Run.AddSeconds(1)

            $first | Should -Not -Be $second
            @(Get-ChildItem -LiteralPath $folder) | Should -HaveCount 2
        }

        It 'leaves no file that looks complete when a record cannot be written, and names the row, the site and the column' {
            $folder = New-OutputFolder
            $sites = @((New-Site), (New-Site @{ SiteUrl = 'https://contoso.sharepoint.com/sites/Broken'; LastActivityDate = 'not a date' }), (New-Site))

            { Export-TestInventory -Site $sites -Folder $folder } | Should -Throw -ExpectedMessage '*Cannot write row 2 (https://contoso.sharepoint.com/sites/Broken), column LastActivity*is not a date*'

            @(Get-ChildItem -LiteralPath $folder -ErrorAction SilentlyContinue) | Should -HaveCount 0
        }

        It 'refuses an empty record' {
            { Export-TestInventory -Site @((New-Site), $null) } | Should -Throw -ExpectedMessage '*Cannot write row 2*the record is empty*'
        }

        It 'refuses a prefix that is not a name of file' {
            { & $script:Module { @() | Export-SPSSunsetInventory -OutputFolder $args[0] -Prefix '../x' } (New-OutputFolder) } | Should -Throw
        }
    }

    Context 'The lines' {
        It 'writes a site as one line, with every value in its column' {
            $path = Export-TestInventory -Site @((New-Site))
            $record = (Read-TestInventory -Path $path)[0]

            $record.Url | Should -BeExactly 'https://contoso.sharepoint.com/sites/ClassicDemo01'
            $record.SiteId | Should -BeExactly '11111111-2222-3333-4444-555555555555'
            $record.Verdict | Should -BeExactly 'CLASSIC'
            $record.Family | Should -BeExactly 'Publishing'
            $record.Template | Should -BeExactly 'Enterprise Wiki'
            $record.OwnerDisplayName | Should -BeExactly 'Alex Example'
            $record.OwnerPrincipalName | Should -BeExactly 'alex@contoso.com'
            $record.OwnerStatus | Should -BeExactly 'Account'
            $record.OwnerMailable | Should -BeExactly 'True'
            $record.LastActivity | Should -BeExactly '2026-09-30'
            $record.DaysSinceLastActivity | Should -BeExactly '65'
            $record.StorageUsedMB | Should -BeExactly '6557'
            $record.FileCount | Should -BeExactly '641'
            $record.ActiveFileCount | Should -BeExactly '62'
            $record.PageViewCount | Should -BeExactly '259'
            $record.ExternalSharing | Should -BeExactly 'False'
            $record.GeoLocation | Should -BeExactly 'EUR'
            $record.SensitivityLabelId | Should -BeExactly '98bfef05-272b-45bb-9b5b-de15b806a5e7'
            $record.Note | Should -BeLike 'ENTERWIKI#0*'
            $record.ReportLine | Should -BeExactly '2'
            $record.GeneratedOn | Should -BeExactly '20261204T153000Z'
        }

        It 'does not write the address that the tool derives, only what the report says about the owner' {
            $path = Export-TestInventory -Site @((New-Site))

            [System.IO.File]::ReadAllText($path) | Should -Not -Match 'OwnerAddress'
        }

        It 'writes an empty cell for what is unknown, never 0' {
            $site = New-Site @{ LastActivityDate = $null; LastActivityKnown = $false; DaysSinceLastActivity = $null; StorageUsedBytes = $null; FileCount = $null; ExternalSharing = $null; SensitivityLabelId = '' }

            $record = (Read-TestInventory -Path (Export-TestInventory -Site @($site)))[0]

            foreach ($column in 'LastActivity', 'DaysSinceLastActivity', 'StorageUsedMB', 'FileCount', 'ExternalSharing', 'SensitivityLabelId') {
                $record.$column | Should -BeExactly '' -Because $column
            }
        }

        It 'writes a size of 0 as 0, since 0 is known' {
            (Read-TestInventory -Path (Export-TestInventory -Site @((New-Site @{ StorageUsedBytes = [long]0; FileCount = [long]0 }))))[0].StorageUsedMB | Should -BeExactly '0'
        }

        It 'takes records that are dictionaries, and a property that a record does not have gives an empty cell' {
            $path = Export-TestInventory -Site @(@{ SiteUrl = 'https://contoso.sharepoint.com/sites/A'; Verdict = 'CLASSIC' })
            $record = (Read-TestInventory -Path $path)[0]

            $record.Url | Should -BeExactly 'https://contoso.sharepoint.com/sites/A'
            $record.Verdict | Should -BeExactly 'CLASSIC'
            $record.SiteId | Should -BeExactly ''
            $record.StorageUsedMB | Should -BeExactly ''
            $record.GeneratedOn | Should -BeExactly '20261204T153000Z'
        }

        It 'writes the time of the run on every line, whatever the record says' {
            $path = Export-TestInventory -Site @((New-Site), (New-Site @{ SiteUrl = 'https://contoso.sharepoint.com/sites/B' }))

            @(Read-TestInventory -Path $path | ForEach-Object { $_.GeneratedOn } | Select-Object -Unique) | Should -Be @('20261204T153000Z')
        }

        It 'keeps the order of the records' {
            $sites = foreach ($index in 1..5) { New-Site @{ SiteUrl = "https://contoso.sharepoint.com/sites/s$index" } }

            @(Read-TestInventory -Path (Export-TestInventory -Site $sites) | ForEach-Object { $_.Url }) | Should -Be @(1..5 | ForEach-Object { "https://contoso.sharepoint.com/sites/s$_" })
        }
    }

    Context 'A text that comes from the tenant' {
        It 'is never a formula: <Name>' -ForEach @(
            @{ Name = 'an owner name that starts with ='; Property = 'OwnerDisplayName'; Column = 'OwnerDisplayName'; Value = '=HYPERLINK("http://example.com","click")' }
            @{ Name = 'an owner name that starts with +'; Property = 'OwnerDisplayName'; Column = 'OwnerDisplayName'; Value = '+cmd|calc' }
            @{ Name = 'an owner name that starts with @'; Property = 'OwnerDisplayName'; Column = 'OwnerDisplayName'; Value = '@SUM(1+1)' }
            @{ Name = 'a sign-in name that starts with -'; Property = 'OwnerPrincipalName'; Column = 'OwnerPrincipalName'; Value = '-2+3@contoso.com' }
            @{ Name = 'a template that starts with ='; Property = 'Template'; Column = 'Template'; Value = '=1+1' }
        ) {
            $record = (Read-TestInventory -Path (Export-TestInventory -Site @((New-Site @{ $Property = $Value }))))[0]

            $record.$Column | Should -BeExactly ("'" + $Value)
        }
    }

    Context 'Whatever is in a text, the file reads back as it was written' {
        It 'with <Name>, separated by <Delimiter>' -ForEach @(
            foreach ($delimiter in ',', ';', "`t") {
                @{ Name = 'a delimiter, a quote and a line break'; Delimiter = $delimiter; Value = ('Smith, "Alex"; the' + "`t" + 'one' + "`r`n" + 'second line') }
                @{ Name = 'accents and letters that are not Latin'; Delimiter = $delimiter; Value = 'Élodie Müller Ωmega 日本語' }
                @{ Name = 'spaces at both ends'; Delimiter = $delimiter; Value = '  padded  ' }
                @{ Name = 'a hidden character'; Delimiter = $delimiter; Value = "Alex$([char]0x200B) Example$([char]0xAD)" }
            }
        ) {
            $path = Export-TestInventory -Site @((New-Site @{ OwnerDisplayName = $Value })) -Delimiter ([char]$Delimiter)
            $record = (Read-TestInventory -Path $path)[0]

            $record.OwnerDisplayName | Should -BeExactly $Value
            $record.Verdict | Should -BeExactly 'CLASSIC'
            $record.GeneratedOn | Should -BeExactly '20261204T153000Z'
        }

        It 'writes half of a surrogate pair as U+FFFD instead of stopping' {
            $lone = [string][char]0xD83D
            $record = (Read-TestInventory -Path (Export-TestInventory -Site @((New-Site @{ OwnerDisplayName = "Alex$lone" }))))[0]

            $record.OwnerDisplayName | Should -BeExactly "Alex$([char]0xFFFD)"
        }

        It 'writes an emoji as it is' {
            $emoji = [char]::ConvertFromUtf32(0x1F600)

            (Read-TestInventory -Path (Export-TestInventory -Site @((New-Site @{ OwnerDisplayName = "Alex $emoji" }))))[0].OwnerDisplayName | Should -BeExactly "Alex $emoji"
        }
    }

    Context 'The same file on every machine' {
        It 'writes the same bytes under <Culture>' -ForEach @(@{ Culture = 'fr-FR' }, @{ Culture = 'de-DE' }, @{ Culture = 'ar-SA' }, @{ Culture = 'th-TH' }, @{ Culture = 'tr-TR' }) {
            $reference = [System.IO.File]::ReadAllBytes((Export-TestInventory -Site @((New-Site))))
            Invoke-UnderCulture -Culture $Culture -Action {
                $bytes = [System.IO.File]::ReadAllBytes((Export-TestInventory -Site @((New-Site))))

                $bytes | Should -Be $reference
            }
        }
    }

    Context 'An inventory of many sites' {
        It 'streams 5,000 sites from the pipeline, one line each' {
            $folder = New-OutputFolder
            $path = & $script:Module {
                param($f, $g)
                1..5000 | ForEach-Object {
                    [PSCustomObject]@{ SiteUrl = "https://contoso.sharepoint.com/sites/s$_"; SiteId = '11111111-2222-3333-4444-555555555555'; Verdict = 'CLASSIC'; StorageUsedBytes = [long]($_ * 1048576) }
                } | Export-SPSSunsetInventory -OutputFolder $f -GeneratedOn $g
            } $folder $script:Run

            $records = Read-TestInventory -Path $path

            $records | Should -HaveCount 5000
            $records[4999].Url | Should -BeExactly 'https://contoso.sharepoint.com/sites/s5000'
            $records[4999].StorageUsedMB | Should -BeExactly '5000'
        }
    }
}

Describe 'Assert-SPSSunsetOutsideRepository' {
    BeforeAll {
        function script:Assert-Outside {
            param([string]$Path, [string]$ToolRoot = '')

            & $script:Module { param($p, $t) Assert-SPSSunsetOutsideRepository -Path $p -ToolRoot $t } $Path $ToolRoot
        }
    }

    It 'accepts a folder that is not in a repository, even when it does not exist' {
        { Assert-Outside -Path (Join-Path -Path $TestDrive -ChildPath 'reports/2026') } | Should -Not -Throw
    }

    It 'refuses a folder inside a repository, and says where the repository is: <Name>' -ForEach @(
        @{ Name = 'the root of the repository'; Relative = '' }
        @{ Name = 'a folder in it'; Relative = 'Reports' }
        @{ Name = 'a folder that does not exist yet, deep in it'; Relative = 'a/b/c' }
    ) {
        $repository = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
        $null = New-Item -Path (Join-Path -Path $repository -ChildPath '.git') -ItemType Directory -Force
        $target = if ($Relative) { Join-Path -Path $repository -ChildPath $Relative } else { $repository }

        { Assert-Outside -Path $target } | Should -Throw -ExpectedMessage "*is inside a repository*names and the addresses of people*"
    }

    It 'refuses a folder inside a worktree, where .git is a file' {
        $worktree = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
        $null = New-Item -Path $worktree -ItemType Directory -Force
        Set-Content -LiteralPath (Join-Path -Path $worktree -ChildPath '.git') -Value 'gitdir: /somewhere/else'

        { Assert-Outside -Path (Join-Path -Path $worktree -ChildPath 'Reports') } | Should -Throw -ExpectedMessage '*is inside a repository*'
    }

    It 'refuses a folder inside the folder of the tool, whatever the case of its name: <Written>' -ForEach @(
        @{ Written = 'tool' }, @{ Written = 'tool/Reports' }, @{ Written = 'TOOL/reports' }
    ) {
        $root = Join-Path -Path $TestDrive -ChildPath 'tool'
        $null = New-Item -Path $root -ItemType Directory -Force

        { Assert-Outside -Path (Join-Path -Path $TestDrive -ChildPath $Written) -ToolRoot $root } | Should -Throw -ExpectedMessage '*is inside the folder of the tool*'
    }

    It 'accepts a folder next to the folder of the tool, and one whose name starts with the name of it' {
        $root = Join-Path -Path $TestDrive -ChildPath 'tool'
        $null = New-Item -Path $root -ItemType Directory -Force

        { Assert-Outside -Path (Join-Path -Path $TestDrive -ChildPath 'tool-reports') -ToolRoot $root } | Should -Not -Throw
        { Assert-Outside -Path (Join-Path -Path $TestDrive -ChildPath 'reports') -ToolRoot $root } | Should -Not -Throw
    }

    It 'refuses a link to a folder of a repository: the folder is judged by where it leads' -Skip:($IsWindows) {
        $repository = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
        $null = New-Item -Path (Join-Path -Path $repository -ChildPath '.git') -ItemType Directory -Force
        $null = New-Item -Path (Join-Path -Path $repository -ChildPath 'Reports') -ItemType Directory -Force
        $link = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType SymbolicLink -Path $link -Target (Join-Path -Path $repository -ChildPath 'Reports')

        { Assert-Outside -Path $link } | Should -Throw -ExpectedMessage '*is inside a repository*the folder leads there*'
    }
}

Describe 'The output folder in the settings' {
    BeforeAll {
        function script:New-ConfigWith {
            param([string]$Body)

            $folder = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
            $null = New-Item -Path $folder -ItemType Directory
            Set-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'usage.csv') -Value 'x'
            $path = Join-Path -Path $folder -ChildPath 'settings.psd1'
            Set-Content -LiteralPath $path -Encoding utf8 -Value "@{ TenantName = 'contoso'; $Body; Inventory = @{ UsageReport = 'usage.csv' } }"
            $path
        }
    }

    It 'gives <Expected> for CsvDelimiter = <Value>, whatever the culture: <Culture>' -ForEach @(
        @{ Culture = 'en-US'; Value = ','; Expected = ',' }
        @{ Culture = 'fr-FR'; Value = ','; Expected = ',' }
        @{ Culture = 'en-US'; Value = ';'; Expected = ';' }
        @{ Culture = 'de-DE'; Value = ';'; Expected = ';' }
        @{ Culture = 'en-US'; Value = 'Tab'; Expected = "`t" }
        @{ Culture = 'fr-FR'; Value = 'Tab'; Expected = "`t" }
    ) {
        $path = New-ConfigWith -Body "CsvDelimiter = '$Value'"
        Invoke-UnderCulture -Culture $Culture -Action {
            (Get-SPSSunsetSetting -Path $path -Phase Inventory).CsvDelimiterChar | Should -BeExactly ([char]$Expected)
        }
    }

    It 'follows the list separator of the culture by default, when it is a comma or a semicolon: <Culture> gives <Expected>' -ForEach @(
        @{ Culture = 'en-US'; Expected = ',' }
        @{ Culture = 'fr-FR'; Expected = ';' }
        @{ Culture = 'de-DE'; Expected = ';' }
        @{ Culture = 'tr-TR'; Expected = ';' }
        @{ Culture = 'ja-JP'; Expected = ',' }
    ) {
        $path = New-ConfigWith -Body "OutputFolder = 'x'"
        Invoke-UnderCulture -Culture $Culture -Action {
            $expected = if ([System.Globalization.CultureInfo]::CurrentCulture.TextInfo.ListSeparator -ceq ';') { ';' } else { ',' }

            (Get-SPSSunsetSetting -Path $path -Phase Inventory).CsvDelimiterChar | Should -BeExactly ([char]$expected)
        }
    }

    It 'refuses a separator that is not one of the four: <Value>' -ForEach @(@{ Value = '|' }, @{ Value = 'tab' + 'x' }, @{ Value = '' }) {
        $path = New-ConfigWith -Body "CsvDelimiter = '$Value'"

        { Get-SPSSunsetSetting -Path $path -Phase Inventory } | Should -Throw -ExpectedMessage '*CsvDelimiter*'
    }

    It 'reads a separator written in another case, and gives the spelling of the schema' {
        $path = New-ConfigWith -Body "CsvDelimiter = 'TAB'"

        (Get-SPSSunsetSetting -Path $path -Phase Inventory).CsvDelimiter | Should -BeExactly 'Tab'
    }
}
