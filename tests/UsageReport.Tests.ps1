BeforeAll {
    $manifest = Join-Path -Path $PSScriptRoot -ChildPath '../src/Modules/SPSClassicSunset.Common/SPSClassicSunset.Common.psd1'
    $script:Module = Import-Module -Name $manifest -Force -PassThru
    . (Join-Path -Path $PSScriptRoot -ChildPath 'Helpers/UsageReport.ps1')

    function script:New-ReportFile {
        param([object[]]$Row = @((New-UsageRow)), [hashtable]$Option = @{}, [string]$Name = 'SharePointSiteUsageDetail.csv')

        $folder = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
        $null = New-Item -Path $folder -ItemType Directory
        $path = Join-Path -Path $folder -ChildPath $Name
        Write-UsageReport -Path $path -Row $Row @Option
        $path
    }

    function script:Read-TestReport {
        param([string]$Path, [string[]]$DateFormat = @())

        @(& $script:Module { param($p, $f) Read-SPSSunsetUsageReport -Path $p -DateFormat $f } $Path $DateFormat)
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

Describe 'Read-SPSSunsetUsageReport' {
    Context 'A report as Microsoft 365 writes it' {
        BeforeAll {
            $script:Path = New-ReportFile -Row @(
                (New-UsageRow)
                (New-UsageRow @{ 'Site Id' = '{AAAAAAAA-2222-3333-4444-555555555555}'; 'Site URL' = 'https://contoso.sharepoint.com/sites/Old'; 'Is Deleted' = 'True'; 'Last Activity Date' = ''; 'Root Web Template' = 'Group'; 'External Sharing' = 'True' })
            )
            $script:Records = Read-TestReport -Path $script:Path
        }

        It 'gives one record per site, with the line where the row starts' {
            $script:Records | Should -HaveCount 2
            @($script:Records | ForEach-Object { $_.Line }) | Should -Be @(2, 3)
        }

        It 'gives the record the properties that the next features read, in order' {
            @($script:Records[0].PSObject.Properties.Name) | Should -Be @(
                'Line', 'ReportRefreshDate', 'SiteId', 'SiteUrl', 'OwnerDisplayName', 'IsDeleted', 'LastActivityDate', 'SensitivityLabelId',
                'ExternalSharing', 'UnmanagedDevicePolicy', 'GeoLocation', 'FileCount', 'ActiveFileCount', 'PageViewCount', 'VisitedPageCount',
                'AnonymousLinkCount', 'CompanyLinkCount', 'SecureLinkForGuestCount', 'SecureLinkForMemberCount', 'StorageUsedBytes',
                'StorageAllocatedBytes', 'ReportPeriod', 'RootWebTemplate', 'OwnerPrincipalName'
            )
        }

        It 'types the dates, in UTC' {
            $script:Records[0].ReportRefreshDate | Should -BeOfType ([datetime])
            $script:Records[0].ReportRefreshDate | Should -Be ([datetime]::new(2026, 10, 26, 0, 0, 0, [System.DateTimeKind]::Utc))
            $script:Records[0].ReportRefreshDate.Kind | Should -Be ([System.DateTimeKind]::Utc)
            $script:Records[0].LastActivityDate | Should -Be ([datetime]::new(2026, 9, 30, 0, 0, 0, [System.DateTimeKind]::Utc))
        }

        It 'gives $null for a date that is empty' {
            $script:Records[1].LastActivityDate | Should -BeNullOrEmpty
        }

        It 'types the flags' {
            $script:Records[0].IsDeleted | Should -BeFalse
            $script:Records[1].IsDeleted | Should -BeTrue
            $script:Records[0].ExternalSharing | Should -BeFalse
            $script:Records[1].ExternalSharing | Should -BeTrue
        }

        It 'types the counts and the sizes as whole numbers' {
            $script:Records[0].FileCount | Should -BeOfType ([long])
            $script:Records[0].FileCount | Should -Be 641
            $script:Records[0].StorageUsedBytes | Should -Be 6875070397
            $script:Records[0].StorageAllocatedBytes | Should -Be 1073741824000
            $script:Records[0].ReportPeriod | Should -Be 30
        }

        It 'gives the site ID as a lowercase GUID, without braces' {
            $script:Records[0].SiteId | Should -BeExactly '11111111-2222-3333-4444-555555555555'
            $script:Records[1].SiteId | Should -BeExactly 'aaaaaaaa-2222-3333-4444-555555555555'
        }

        It 'trims the text columns of the spaces of ASCII, and keeps every other space and hidden character: a label is read as it was written' {
            $nbsp = [string][char]0xA0
            $path = New-ReportFile -Row @(
                (New-UsageRow @{ 'Root Web Template' = "  Enterprise Wiki`t"; 'Site URL' = ' https://contoso.sharepoint.com/sites/a ' })
                (New-UsageRow @{ 'Root Web Template' = "Enterprise Wiki$nbsp"; 'Site URL' = "https://contoso.sharepoint.com/sites/b$nbsp" })
                (New-UsageRow @{ 'Root Web Template' = "$nbsp$([char]0x200B)Blog"; 'Owner Display Name' = "Alex$([char]0xAD)" })
            )

            $records = Read-TestReport -Path $path

            $records[0].RootWebTemplate | Should -BeExactly 'Enterprise Wiki'
            $records[0].SiteUrl | Should -BeExactly 'https://contoso.sharepoint.com/sites/a'
            $records[1].RootWebTemplate | Should -BeExactly "Enterprise Wiki$nbsp"
            $records[1].SiteUrl | Should -BeExactly "https://contoso.sharepoint.com/sites/b$nbsp"
            $records[2].RootWebTemplate | Should -BeExactly "$nbsp$([char]0x200B)Blog"
            $records[2].OwnerDisplayName | Should -BeExactly "Alex$([char]0xAD)"
        }

        It 'gives the text columns trimmed' {
            $script:Records[0].SiteUrl | Should -BeExactly 'https://contoso.sharepoint.com/sites/ClassicDemo01'
            $script:Records[0].RootWebTemplate | Should -BeExactly 'Team Site'
            $script:Records[0].OwnerDisplayName | Should -BeExactly 'Alex Example'
            $script:Records[0].OwnerPrincipalName | Should -BeExactly 'alex@contoso.com'
            $script:Records[0].GeoLocation | Should -BeExactly 'EUR'
            $script:Records[0].UnmanagedDevicePolicy | Should -BeExactly 'None'
        }
    }

    Context 'A report that conceals the names' {
        It 'is read as it is: empty address, all-zero site ID and a name that is a hash' {
            $path = New-ReportFile -Row @((New-UsageRow @{ 'Site Id' = '00000000-0000-0000-0000-000000000000'; 'Site URL' = ''; 'Owner Display Name' = '5C2D84CD7E64E3D6B3F2E4A0B1C9D8E7'; 'Owner Principal Name' = 'A91B3C4D5E6F708192A3B4C5D6E7F801' }))

            $record = (Read-TestReport -Path $path)[0]

            $record.SiteId | Should -BeExactly ''
            $record.SiteUrl | Should -BeExactly ''
            $record.OwnerDisplayName | Should -BeExactly '5C2D84CD7E64E3D6B3F2E4A0B1C9D8E7'
        }

        It 'gives an empty site ID for a value that is not a GUID' {
            (Read-TestReport -Path (New-ReportFile -Row @((New-UsageRow @{ 'Site Id' = 'not-a-guid' }))))[0].SiteId | Should -BeExactly ''
        }
    }

    Context 'A report that a spreadsheet saved again' {
        It 'reads <Name>' -ForEach @(
            @{ Name = 'a semicolon'; Option = @{ Delimiter = ';' } }
            @{ Name = 'Windows-1252'; Option = @{ Encoding = 'Windows1252'; Delimiter = ';' } }
            @{ Name = 'UTF-16'; Option = @{ Encoding = 'Utf16'; Delimiter = "`t" } }
            @{ Name = 'a file without a byte order mark'; Option = @{ Encoding = 'Utf8' } }
            @{ Name = 'a first line that names the separator'; Option = @{ Delimiter = ';'; Prefix = "sep=;`r`n" } }
            @{ Name = 'lines that end with a line feed'; Option = @{ NewLine = "`n" } }
            @{ Name = 'a file that has no line break at its end'; Option = @{ NoFinalNewLine = $true } }
        ) {
            $path = New-ReportFile -Row @((New-UsageRow @{ 'Owner Display Name' = 'Élodie Exemple' })) -Option $Option

            $record = (Read-TestReport -Path $path)[0]

            $record.OwnerDisplayName | Should -BeExactly 'Élodie Exemple'
            $record.StorageUsedBytes | Should -Be 6875070397
            $record.SiteUrl | Should -BeExactly 'https://contoso.sharepoint.com/sites/ClassicDemo01'
        }

        It 'reads the flags in the language of the spreadsheet: <Written>' -ForEach @(
            @{ Written = 'VRAI'; Expected = $true }, @{ Written = 'FAUX'; Expected = $false }
            @{ Written = 'WAHR'; Expected = $true }, @{ Written = 'FALSCH'; Expected = $false }
            @{ Written = 'true'; Expected = $true }, @{ Written = ' False '; Expected = $false }
        ) {
            $record = (Read-TestReport -Path (New-ReportFile -Row @((New-UsageRow @{ 'Is Deleted' = $Written }))))[0]

            $record.IsDeleted | Should -Be $Expected
        }

        It 'reads a date that the settings name a format for, and refuses it otherwise' {
            $path = New-ReportFile -Row @((New-UsageRow @{ 'Last Activity Date' = '30/09/2026'; 'Report Refresh Date' = '26/10/2026' }))

            (Read-TestReport -Path $path -DateFormat 'dd/MM/yyyy')[0].LastActivityDate | Should -Be ([datetime]::new(2026, 9, 30, 0, 0, 0, [System.DateTimeKind]::Utc))
            { Read-TestReport -Path $path } | Should -Throw -ExpectedMessage "*line 2, column 'Report Refresh Date'*'26/10/2026' is not a date*CsvDateFormats*"
        }

        It 'never reads a day and a month the wrong way round: <Written> with dd/MM/yyyy' -ForEach @(
            @{ Written = '03/04/2026'; Day = 3; Month = 4 }
            @{ Written = '12/01/2026'; Day = 12; Month = 1 }
        ) {
            $path = New-ReportFile -Row @((New-UsageRow @{ 'Last Activity Date' = $Written; 'Report Refresh Date' = '2026-10-26' }))

            $date = (Read-TestReport -Path $path -DateFormat 'dd/MM/yyyy')[0].LastActivityDate

            $date.Day | Should -Be $Day
            $date.Month | Should -Be $Month
        }
    }

    Context 'A value that cannot be read stops the tool, with the file, the line and the column' {
        It 'refuses <Name>' -ForEach @(
            @{ Name = 'a size that a spreadsheet wrote as a power of ten'; Override = @{ 'Storage Used (Byte)' = '1,07E+12' }; Message = "*'SharePointSiteUsageDetail.csv', line 3, column 'Storage Used (Byte)'*'1,07E+12' is not a whole number*" }
            @{ Name = 'a count with a decimal'; Override = @{ 'File Count' = '12.5' }; Message = "*line 3, column 'File Count'*is not a whole number*" }
            @{ Name = 'a count with a thousands separator'; Override = @{ 'Page View Count' = '1 234' }; Message = "*column 'Page View Count'*is not a whole number*" }
            @{ Name = 'a flag that is not one'; Override = @{ 'Is Deleted' = 'maybe' }; Message = "*column 'Is Deleted'*'maybe' is not a value the tool can read as true or false*" }
            @{ Name = 'a date that is not one'; Override = @{ 'Last Activity Date' = 'yesterday' }; Message = "*column 'Last Activity Date'*'yesterday' is not a date*" }
            @{ Name = 'a period that is not a number'; Override = @{ 'Report Period' = 'D30' }; Message = "*column 'Report Period'*is not a whole number*" }
        ) {
            $path = New-ReportFile -Row @((New-UsageRow), (New-UsageRow $Override))

            { Read-TestReport -Path $path } | Should -Throw -ExpectedMessage $Message
        }

        It 'refuses a report that lacks a column that the tool needs: <Column>' -ForEach @(
            @{ Column = 'Site Id' }, @{ Column = 'Site URL' }, @{ Column = 'Last Activity Date' }, @{ Column = 'Is Deleted' }, @{ Column = 'Root Web Template' }
        ) {
            $header = @($script:UsageHeader | Where-Object { $_ -ne $Column })
            $path = New-ReportFile -Option @{ Header = $header }

            { Read-TestReport -Path $path } | Should -Throw -ExpectedMessage "*lacks the column(s): $Column*"
        }

        It 'refuses a file that is not the usage report, and says what it has' {
            $folder = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
            $null = New-Item -Path $folder -ItemType Directory
            $path = Join-Path -Path $folder -ChildPath 'SharePointActivityUserCounts.csv'
            Write-TestCsvText -Path $path -Text "Report Refresh Date,Visited Page,Viewed Or Edited`r`n2026-10-26,1,2`r`n"

            { Read-TestReport -Path $path } | Should -Throw -ExpectedMessage "*'SharePointActivityUserCounts.csv' lacks the column(s): Site Id, Site URL*header are: Report Refresh Date, Visited Page, Viewed Or Edited*"
        }

        It 'refuses a row that is cut short, with its line' {
            $path = New-ReportFile
            Add-Content -LiteralPath $path -Value '2026-10-26,22222222-2222-3333-4444-555555555555,https://contoso.sharepoint.com/sites/Short' -Encoding utf8NoBOM

            { Read-TestReport -Path $path } | Should -Throw -ExpectedMessage '*has 3 value(s) at line 3*23 column(s)*'
        }
    }

    Context 'A column that is optional' {
        It 'gives $null for a column that the file does not have' {
            $header = @($script:UsageHeader | Where-Object { $_ -notin 'Owner Display Name', 'Owner Principal Name', 'Report Period', 'File Count', 'External Sharing', 'Report Refresh Date' })
            $record = (Read-TestReport -Path (New-ReportFile -Option @{ Header = $header }))[0]

            $record.OwnerDisplayName | Should -BeNullOrEmpty
            $record.OwnerPrincipalName | Should -BeNullOrEmpty
            $record.ReportPeriod | Should -BeNullOrEmpty
            $record.FileCount | Should -BeNullOrEmpty
            $record.ExternalSharing | Should -BeNullOrEmpty
            $record.ReportRefreshDate | Should -BeNullOrEmpty
            $record.SiteId | Should -BeExactly '11111111-2222-3333-4444-555555555555'
        }

        It 'gives $null for IsDeleted, for a count and for a flag, when the cell is empty: a site that is not said to be deleted is not a site that is not deleted' {
            $record = (Read-TestReport -Path (New-ReportFile -Row @((New-UsageRow @{ 'Is Deleted' = ''; 'File Count' = ''; 'External Sharing' = '' }))))[0]

            $record.IsDeleted | Should -BeNullOrEmpty
            $null -eq $record.IsDeleted | Should -BeTrue
            $record.FileCount | Should -BeNullOrEmpty
            $record.ExternalSharing | Should -BeNullOrEmpty
        }

        It 'gives $null for IsDeleted when the cell has only a non-breaking space, and $false when it says False' {
            $record = (Read-TestReport -Path (New-ReportFile -Row @((New-UsageRow @{ 'Is Deleted' = [string][char]0xA0 }), (New-UsageRow @{ 'Is Deleted' = 'False' }))))

            $null -eq $record[0].IsDeleted | Should -BeTrue
            $record[1].IsDeleted | Should -BeFalse
        }

        It 'gives $null for IsDeleted when the column is not in the file' {
            $header = @($script:UsageHeader | Where-Object { $_ -ne 'Is Deleted' })

            { Read-TestReport -Path (New-ReportFile -Option @{ Header = $header }) } | Should -Throw -ExpectedMessage '*lacks the column(s): Is Deleted*'
        }
    }

    Context 'It does not depend on the culture' {
        It 'reads the same report under <Culture>' -ForEach @(
            @{ Culture = 'en-US' }, @{ Culture = 'fr-FR' }, @{ Culture = 'de-DE' }, @{ Culture = 'tr-TR' }
        ) {
            $path = New-ReportFile -Row @((New-UsageRow @{ 'Is Deleted' = 'TRUE'; 'Root Web Template' = 'Site Page Publishing' }))

            Invoke-UnderCulture -Culture $Culture -Action {
                $record = (Read-TestReport -Path $path)[0]

                $record.IsDeleted | Should -BeTrue
                $record.StorageUsedBytes | Should -Be 6875070397
                $record.LastActivityDate | Should -Be ([datetime]::new(2026, 9, 30, 0, 0, 0, [System.DateTimeKind]::Utc))
                $record.RootWebTemplate | Should -BeExactly 'Site Page Publishing'
            }
        }
    }

    Context 'A report of many sites' {
        It 'streams 3,000 sites, one at a time, and stops reading when it is asked to' {
            $rows = foreach ($index in 1..3000) { New-UsageRow @{ 'Site Id' = [guid]::NewGuid().ToString(); 'Site URL' = "https://contoso.sharepoint.com/sites/s$index" } }
            $path = New-ReportFile -Row $rows

            $count = & $script:Module { param($p) $c = 0; Read-SPSSunsetUsageReport -Path $p | ForEach-Object { $c++ }; $c } $path
            $first = @(& $script:Module { param($p) Read-SPSSunsetUsageReport -Path $p | Select-Object -First 2 } $path)

            $count | Should -Be 3000
            $first | Should -HaveCount 2
            $first[1].SiteUrl | Should -BeExactly 'https://contoso.sharepoint.com/sites/s2'
        }
    }
}
