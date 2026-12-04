BeforeAll {
    $manifest = Join-Path -Path $PSScriptRoot -ChildPath '../src/Modules/SPSClassicSunset.Common/SPSClassicSunset.Common.psd1'
    $script:Module = Import-Module -Name $manifest -Force -PassThru
    . (Join-Path -Path $PSScriptRoot -ChildPath 'Helpers/UsageReport.ps1')

    $script:Zero = '00000000-0000-0000-0000-000000000000'
    $script:Hash = '5C2D84CD7E64E3D6B3F2E4A0B1C9D8E7'

    function script:New-ReportFile {
        param([object[]]$Row)

        $path = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N') + '.csv')
        Write-UsageReport -Path $path -Row $Row
        $path
    }

    # A site as a report that shows the names writes it, with an ID of its own and an address.
    function script:New-VisibleRow {
        param([int]$Index, [hashtable]$Override = @{})

        $values = @{ 'Site Id' = '{0:x8}-2222-3333-4444-555555555555' -f $Index; 'Site URL' = "https://contoso.sharepoint.com/sites/s$Index" }
        foreach ($key in $Override.Keys) { $values[$key] = $Override[$key] }
        New-UsageRow $values
    }

    function script:Measure-TestReport {
        param([object[]]$Row)

        & $script:Module { param($p) Measure-SPSSunsetUsageReport -Path $p } (New-ReportFile -Row $Row)
    }

    function script:New-Summary {
        param([hashtable]$Override = @{})

        $values = @{ RowCount = 10; DeletedRowCount = 0; LiveRowCount = 10; EmptyUrlCount = 0; EmptySiteIdCount = 0; HashedOwnerCount = 0; FirstEmptyUrlLine = $null; ReportRefreshDate = [datetime]::new(2026, 10, 26, 0, 0, 0, [System.DateTimeKind]::Utc); ReportPeriod = 30 }
        foreach ($key in $Override.Keys) { $values[$key] = $Override[$key] }
        [PSCustomObject]$values
    }

    function script:Get-Check {
        param([object]$Summary, [datetime]$Now = [datetime]::new(2026, 10, 28, 0, 0, 0, [System.DateTimeKind]::Utc), [int]$MaxAgeDays = 7)

        & $script:Module { param($s, $n, $m) Get-SPSSunsetUsageReportCheck -Summary $s -ReportName 'usage.csv' -Now $n -MaxAgeDays $m } $Summary $Now $MaxAgeDays
    }
}

Describe 'Measure-SPSSunsetUsageReport' {
    It 'counts the sites, the deleted ones apart, and what says that the names are concealed' {
        $summary = Measure-TestReport -Row @(
            (New-VisibleRow -Index 1)
            (New-VisibleRow -Index 2 -Override @{ 'Site URL' = '' })
            (New-VisibleRow -Index 3 -Override @{ 'Site Id' = $script:Zero; 'Owner Display Name' = $script:Hash })
            (New-VisibleRow -Index 4 -Override @{ 'Owner Principal Name' = 'A91B3C4D5E6F708192A3B4C5D6E7F801' })
            (New-VisibleRow -Index 5 -Override @{ 'Is Deleted' = 'True'; 'Site URL' = ''; 'Site Id' = $script:Zero; 'Owner Display Name' = $script:Hash })
        )

        $summary.RowCount | Should -Be 5
        $summary.DeletedRowCount | Should -Be 1
        $summary.LiveRowCount | Should -Be 4
        $summary.EmptyUrlCount | Should -Be 1
        $summary.EmptySiteIdCount | Should -Be 1
        $summary.HashedOwnerCount | Should -Be 2
        $summary.FirstEmptyUrlLine | Should -Be 3
        $summary.ReportPeriod | Should -Be 30
        $summary.ReportRefreshDate | Should -Be ([datetime]::new(2026, 10, 26, 0, 0, 0, [System.DateTimeKind]::Utc))
    }

    It 'does not take a name for a hash: <Name>' -ForEach @(
        @{ Name = 'a person'; Value = 'Alex Example' }
        @{ Name = 'a name of 32 letters that are not all hexadecimal'; Value = 'ABCDEFGHIJKLMNOPQRSTUVWXYZABCDEF' }
        @{ Name = 'a hexadecimal text of 31 characters'; Value = '5C2D84CD7E64E3D6B3F2E4A0B1C9D8E' }
        @{ Name = 'a hexadecimal text of 33 characters'; Value = '5C2D84CD7E64E3D6B3F2E4A0B1C9D8E7F' }
        @{ Name = 'an address of mail'; Value = 'alex@contoso.com' }
    ) {
        (Measure-TestReport -Row @((New-VisibleRow -Index 1 -Override @{ 'Owner Display Name' = $Value }))).HashedOwnerCount | Should -Be 0
    }

    It 'takes a hash in lowercase, as it takes one in capitals' {
        (Measure-TestReport -Row @((New-VisibleRow -Index 1 -Override @{ 'Owner Display Name' = $script:Hash.ToLowerInvariant() }))).HashedOwnerCount | Should -Be 1
    }

    It 'gives zero for everything in a report that is all deleted' {
        $summary = Measure-TestReport -Row @((New-VisibleRow -Index 1 -Override @{ 'Is Deleted' = 'True'; 'Site URL' = '' }))

        $summary.LiveRowCount | Should -Be 0
        $summary.EmptyUrlCount | Should -Be 0
        $summary.FirstEmptyUrlLine | Should -BeNullOrEmpty
    }

    It 'streams a report of 3,000 sites' {
        $rows = foreach ($index in 1..3000) { New-VisibleRow -Index $index -Override @{ 'Site URL' = $(if ($index % 3 -eq 0) { '' } else { "https://contoso.sharepoint.com/sites/s$index" }) } }

        $summary = Measure-TestReport -Row $rows

        $summary.RowCount | Should -Be 3000
        $summary.EmptyUrlCount | Should -Be 1000
        $summary.FirstEmptyUrlLine | Should -Be 4
    }
}

Describe 'Get-SPSSunsetUsageReportCheck' {
    Context 'A report that shows the names' {
        It 'is not refused and has nothing to warn about' {
            $check = Get-Check -Summary (New-Summary)

            $check.Concealed | Should -BeFalse
            $check.Message | Should -BeExactly ''
            $check.Warning | Should -HaveCount 0
        }

        It 'is not refused when there is no site that is not deleted' {
            (Get-Check -Summary (New-Summary @{ RowCount = 3; DeletedRowCount = 3; LiveRowCount = 0 })).Concealed | Should -BeFalse
        }
    }

    Context 'A report that conceals the names' {
        It 'is refused when <Name>' -ForEach @(
            @{ Name = 'every site has no address, a zero ID and a hash for an owner'; Override = @{ EmptyUrlCount = 10; EmptySiteIdCount = 10; HashedOwnerCount = 10; FirstEmptyUrlLine = 2 } }
            @{ Name = 'only the addresses are missing, as in an export where the IDs and the owners are shown'; Override = @{ EmptyUrlCount = 10; FirstEmptyUrlLine = 2 } }
            @{ Name = 'exactly half of the sites have no address'; Override = @{ EmptyUrlCount = 5; FirstEmptyUrlLine = 7 } }
            @{ Name = 'a single site is all there is, and it has no address'; Override = @{ RowCount = 1; LiveRowCount = 1; EmptyUrlCount = 1; FirstEmptyUrlLine = 2 } }
        ) {
            $check = Get-Check -Summary (New-Summary $Override)

            $check.Concealed | Should -BeTrue
            $check.Message | Should -BeLike "The usage report 'usage.csv' conceals the names: *have no address (Site URL)*"
        }

        It 'says how to turn the option off, and that the change comes with the next refresh' {
            $check = Get-Check -Summary (New-Summary @{ EmptyUrlCount = 10; EmptySiteIdCount = 10; HashedOwnerCount = 4; FirstEmptyUrlLine = 2 })

            $check.Message | Should -BeLike '*10 of its 10 site(s) have no address (Site URL); 10 have no usable site ID (empty or all zeros); 4 have an owner that is a hash. The first one is at line 2.*'
            $check.Message | Should -BeLike "*Global Administrator*Settings > Org settings > Services > Reports*clear 'Display concealed user, group, and site names in all reports'*"
            $check.Message | Should -BeLike "*next refresh*refreshed on 2026-10-26*'Last updated' date*download the report again."
        }

        It 'counts the sites that are not deleted, the deleted ones do not tip the balance' {
            # 4 sites without an address, 8 live: below half. The 2 deleted ones are not counted.
            $check = Get-Check -Summary (New-Summary @{ RowCount = 10; DeletedRowCount = 2; LiveRowCount = 8; EmptyUrlCount = 3; FirstEmptyUrlLine = 5 })

            $check.Concealed | Should -BeFalse
        }

        It 'is refused when the date of the refresh is not known, and says so' {
            $check = Get-Check -Summary (New-Summary @{ EmptyUrlCount = 10; ReportRefreshDate = $null })

            $check.Message | Should -BeLike '*this one was refreshed on an unknown date*'
        }
    }

    Context 'A report that is read, with a warning' {
        It 'warns about the sites without an address when they are less than half, and does not refuse it' {
            $check = Get-Check -Summary (New-Summary @{ EmptyUrlCount = 4; FirstEmptyUrlLine = 9 })

            $check.Concealed | Should -BeFalse
            $check.Warning | Should -HaveCount 1
            $check.Warning[0] | Should -BeLike "4 of the 10 site(s) of 'usage.csv' have no address (Site URL)*The first one is at line 9.*for a person to look at.*"
        }

        It 'warns about the sites without a usable site ID' {
            $check = Get-Check -Summary (New-Summary @{ EmptySiteIdCount = 3 })

            $check.Concealed | Should -BeFalse
            $check.Warning | Should -HaveCount 1
            $check.Warning[0] | Should -BeLike "3 of the 10 site(s) of 'usage.csv' have no usable site ID*found by their address only."
        }

        It 'warns that the owners cannot be mailed when they are hashes and the addresses are shown' {
            $check = Get-Check -Summary (New-Summary @{ HashedOwnerCount = 10 })

            $check.Concealed | Should -BeFalse
            $check.Warning | Should -HaveCount 1
            $check.Warning[0] | Should -BeLike "10 of the 10 site(s) of 'usage.csv' have an owner that is a hash*cannot be mailed*"
        }

        It 'warns once for each thing, in the same run' {
            $check = Get-Check -Summary (New-Summary @{ EmptyUrlCount = 1; EmptySiteIdCount = 1; HashedOwnerCount = 1; FirstEmptyUrlLine = 2 }) -Now ([datetime]::new(2026, 12, 1, 0, 0, 0, [System.DateTimeKind]::Utc))

            $check.Warning | Should -HaveCount 4
        }
    }

    Context 'The age of the report' {
        It 'warns when the report is <Age> days old and the limit is 7: <Warns>' -ForEach @(
            @{ Age = 0; Warns = $false }
            @{ Age = 7; Warns = $false }
            @{ Age = 8; Warns = $true }
            @{ Age = 39; Warns = $true }
        ) {
            $now = [datetime]::new(2026, 10, 26, 18, 30, 0, [System.DateTimeKind]::Utc).AddDays($Age)

            $check = Get-Check -Summary (New-Summary) -Now $now

            @($check.Warning).Count | Should -Be $(if ($Warns) { 1 } else { 0 })
            if ($Warns) {
                $check.Warning[0] | Should -BeLike "*'usage.csv' was refreshed on 2026-10-26, $Age days before this run (the limit of MaxReportAgeDays is 7)*"
            }
        }

        It 'counts days of the calendar, not hours: a report of the evening of the 26th is 1 day old on the morning of the 27th' {
            $summary = New-Summary @{ ReportRefreshDate = [datetime]::new(2026, 10, 26, 23, 59, 0, [System.DateTimeKind]::Utc) }

            (Get-Check -Summary $summary -Now ([datetime]::new(2026, 10, 27, 0, 1, 0, [System.DateTimeKind]::Utc)) -MaxAgeDays 1).Warning | Should -HaveCount 0
            (Get-Check -Summary $summary -Now ([datetime]::new(2026, 10, 28, 0, 1, 0, [System.DateTimeKind]::Utc)) -MaxAgeDays 1).Warning | Should -HaveCount 1
        }

        It 'does not warn about a report that is dated in the future' {
            (Get-Check -Summary (New-Summary) -Now ([datetime]::new(2026, 10, 20, 0, 0, 0, [System.DateTimeKind]::Utc))).Warning | Should -HaveCount 0
        }

        It 'takes the limit that it is given' {
            $now = [datetime]::new(2026, 11, 20, 0, 0, 0, [System.DateTimeKind]::Utc)

            (Get-Check -Summary (New-Summary) -Now $now -MaxAgeDays 30).Warning | Should -HaveCount 0
            (Get-Check -Summary (New-Summary) -Now $now -MaxAgeDays 10).Warning | Should -HaveCount 1
        }

        It 'warns that the age cannot be checked when the report does not say when it was refreshed' {
            $check = Get-Check -Summary (New-Summary @{ ReportRefreshDate = $null })

            $check.Warning | Should -HaveCount 1
            $check.Warning[0] | Should -BeLike "*'usage.csv' does not say when it was refreshed*"
        }

        It 'writes the date the same way under <Culture>' -ForEach @(@{ Culture = 'fr-FR' }, @{ Culture = 'de-DE' }, @{ Culture = 'ar-SA' }, @{ Culture = 'th-TH' }) {
            $previous = [System.Globalization.CultureInfo]::CurrentCulture
            try {
                [System.Globalization.CultureInfo]::CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo($Culture)
                $check = Get-Check -Summary (New-Summary @{ EmptyUrlCount = 10 }) -Now ([datetime]::new(2026, 12, 1, 0, 0, 0, [System.DateTimeKind]::Utc))
            }
            finally {
                [System.Globalization.CultureInfo]::CurrentCulture = $previous
            }

            $check.Message | Should -BeLike '*refreshed on 2026-10-26*'
        }
    }
}
