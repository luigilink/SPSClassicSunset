BeforeAll {
    $manifest = Join-Path -Path $PSScriptRoot -ChildPath '../src/Modules/SPSClassicSunset.Common/SPSClassicSunset.Common.psd1'
    $script:Module = Import-Module -Name $manifest -Force -PassThru
    . (Join-Path -Path $PSScriptRoot -ChildPath 'Helpers/UsageReport.ps1')

    $script:Now = [datetime]::new(2026, 12, 4, 15, 0, 0, [System.DateTimeKind]::Utc)

    function script:Get-TestOwner {
        param([AllowNull()][string]$Principal, [AllowNull()][string]$Name = 'Alex Example')

        & $script:Module { param($p, $n) Get-SPSSunsetSiteOwner -PrincipalName $p -DisplayName $n } $Principal $Name
    }

    function script:Get-TestActivity {
        param([AllowNull()][object]$Date, [datetime]$Now = $script:Now)

        & $script:Module { param($d, $n) Get-SPSSunsetSiteActivity -LastActivityDate $d -Now $n } $Date $Now
    }

    function script:Measure-TestReport {
        param([object[]]$Row)

        $path = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N') + '.csv')
        Write-UsageReport -Path $path -Row $Row
        & $script:Module { param($p, $n) Measure-SPSSunsetUsageReport -Path $p -Now $n } $path $script:Now
    }
}

Describe 'Get-SPSSunsetSiteOwner' {
    It 'gives <Status> to <Name>' -ForEach @(
        @{ Name = 'an address'; Principal = 'alex@contoso.com'; Status = 'Account'; Mailable = $true; Address = 'alex@contoso.com' }
        @{ Name = 'an address in capitals, given in lowercase'; Principal = 'Alex.Example@Contoso.COM'; Status = 'Account'; Mailable = $true; Address = 'alex.example@contoso.com' }
        @{ Name = 'an address with spaces of ASCII around it'; Principal = "  alex@contoso.com`t"; Status = 'Account'; Mailable = $true; Address = 'alex@contoso.com' }
        @{ Name = 'an address with a plus and a subdomain'; Principal = 'alex+demo@mail.eu.contoso.co.uk'; Status = 'Account'; Mailable = $true; Address = 'alex+demo@mail.eu.contoso.co.uk' }
        @{ Name = 'an address with an apostrophe'; Principal = "o'brien@contoso.com"; Status = 'Account'; Mailable = $true; Address = "o'brien@contoso.com" }
        @{ Name = 'a tenant domain'; Principal = 'admin@contoso.onmicrosoft.com'; Status = 'Account'; Mailable = $true; Address = 'admin@contoso.onmicrosoft.com' }
        @{ Name = 'the name of a guest'; Principal = 'alex_fabrikam.com#EXT#@contoso.onmicrosoft.com'; Status = 'Guest'; Mailable = $false; Address = '' }
        @{ Name = 'the name of a guest in lowercase'; Principal = 'alex_fabrikam.com#ext#@contoso.onmicrosoft.com'; Status = 'Guest'; Mailable = $false; Address = '' }
        @{ Name = 'a hash'; Principal = '5C2D84CD7E64E3D6B3F2E4A0B1C9D8E7'; Status = 'Concealed'; Mailable = $false; Address = '' }
        @{ Name = 'a hash in lowercase'; Principal = '5c2d84cd7e64e3d6b3f2e4a0b1c9d8e7'; Status = 'Concealed'; Mailable = $false; Address = '' }
        @{ Name = 'no address and a name'; Principal = ''; Status = 'NoAddress'; Mailable = $false; Address = '' }
        @{ Name = 'a blank address and a name'; Principal = '   '; Status = 'NoAddress'; Mailable = $false; Address = '' }
        @{ Name = 'no address at all'; Principal = $null; Status = 'NoAddress'; Mailable = $false; Address = '' }
        @{ Name = 'a text that is not an address'; Principal = 'Alex Example'; Status = 'Invalid'; Mailable = $false; Address = '' }
        @{ Name = 'an address without a domain'; Principal = 'alex@contoso'; Status = 'Invalid'; Mailable = $false; Address = '' }
        @{ Name = 'an address without a name'; Principal = '@contoso.com'; Status = 'Invalid'; Mailable = $false; Address = '' }
        @{ Name = 'two addresses'; Principal = 'alex@contoso.com;sam@contoso.com'; Status = 'Invalid'; Mailable = $false; Address = '' }
        @{ Name = 'an address with a space inside'; Principal = 'alex @contoso.com'; Status = 'Invalid'; Mailable = $false; Address = '' }
        @{ Name = 'an address with two at signs'; Principal = 'a@b@contoso.com'; Status = 'Invalid'; Mailable = $false; Address = '' }
        @{ Name = 'a domain that starts with a hyphen'; Principal = 'alex@-contoso.com'; Status = 'Invalid'; Mailable = $false; Address = '' }
        @{ Name = 'a name that starts with a dot'; Principal = '.alex@contoso.com'; Status = 'Invalid'; Mailable = $false; Address = '' }
        @{ Name = 'a name with two dots in a row'; Principal = 'al..ex@contoso.com'; Status = 'Invalid'; Mailable = $false; Address = '' }
        @{ Name = 'an address with a hidden character: a soft hyphen'; Principal = "alex$([char]0xAD)@contoso.com"; Status = 'Invalid'; Mailable = $false; Address = '' }
        @{ Name = 'an address with a non-breaking space at its end'; Principal = "alex@contoso.com$([char]0xA0)"; Status = 'Invalid'; Mailable = $false; Address = '' }
        @{ Name = 'an address with a letter that is not ASCII'; Principal = 'élodie@contoso.com'; Status = 'Invalid'; Mailable = $false; Address = '' }
        @{ Name = 'an address with the Kelvin sign in its domain'; Principal = "alex@contoso$([char]0x212A).com"; Status = 'Invalid'; Mailable = $false; Address = '' }
        @{ Name = 'an address with a line break inside'; Principal = "alex@contoso.com`r`nbcc@fabrikam.com"; Status = 'Invalid'; Mailable = $false; Address = '' }
        @{ Name = 'a local part of 65 characters'; Principal = (('a' * 65) + '@contoso.com'); Status = 'Invalid'; Mailable = $false; Address = '' }
        @{ Name = 'a part of the domain of 64 characters'; Principal = ('alex@' + ('a' * 64) + '.contoso.com'); Status = 'Invalid'; Mailable = $false; Address = '' }
        @{ Name = 'a last part of the domain of 64 characters'; Principal = ('alex@contoso.' + ('a' * 64)); Status = 'Invalid'; Mailable = $false; Address = '' }
        @{ Name = 'an address of exactly 254 characters'; Principal = ('a@' + ((('b' * 63) + '.') * 3) + ('c' * 56) + '.com'); Status = 'Account'; Mailable = $true; Address = ('a@' + ((('b' * 63) + '.') * 3) + ('c' * 56) + '.com') }
        @{ Name = 'an address of 255 characters'; Principal = ('a@' + ((('b' * 63) + '.') * 3) + ('c' * 57) + '.com'); Status = 'Invalid'; Mailable = $false; Address = '' }
        @{ Name = 'a local part of exactly 64 characters'; Principal = (('a' * 64) + '@contoso.com'); Status = 'Account'; Mailable = $true; Address = (('a' * 64) + '@contoso.com') }
        @{ Name = 'a part of the domain of exactly 63 characters'; Principal = ('alex@' + ('a' * 63) + '.com'); Status = 'Account'; Mailable = $true; Address = ('alex@' + ('a' * 63) + '.com') }
    ) {
        $result = Get-TestOwner -Principal $Principal

        $result.Status | Should -BeExactly $Status
        $result.Mailable | Should -Be $Mailable
        $result.Address | Should -BeExactly $Address
        $result.Reason | Should -Not -BeNullOrEmpty
    }

    It 'gives Concealed when the display name is a hash, whatever the principal name says: <Name>' -ForEach @(
        @{ Name = 'an address'; Principal = 'alex@contoso.com' }
        @{ Name = 'no address'; Principal = '' }
        @{ Name = 'a guest'; Principal = 'g_x.com#EXT#@contoso.onmicrosoft.com' }
        @{ Name = 'a text that is not an address'; Principal = 'nobody' }
    ) {
        $result = Get-TestOwner -Principal $Principal -Name '5C2D84CD7E64E3D6B3F2E4A0B1C9D8E7'

        $result.Status | Should -BeExactly 'Concealed'
        $result.Mailable | Should -BeFalse
        $result.Address | Should -BeExactly ''
    }

    It 'does not take a name for a hash: <Name>' -ForEach @(
        @{ Name = 'a person'; Value = 'Alex Example' }
        @{ Name = 'a text of 32 letters that are not all hexadecimal'; Value = 'ABCDEFGHIJKLMNOPQRSTUVWXYZABCDEF' }
        @{ Name = 'a text of 31 hexadecimal characters'; Value = '5C2D84CD7E64E3D6B3F2E4A0B1C9D8E' }
    ) {
        (Get-TestOwner -Principal 'alex@contoso.com' -Name $Value).Status | Should -BeExactly 'Account'
    }

    It 'gives NoOwner when the report gives neither an address nor a name' {
        foreach ($name in $null, '', '  ') {
            $result = Get-TestOwner -Principal '' -Name $name

            $result.Status | Should -BeExactly 'NoOwner'
            $result.Mailable | Should -BeFalse
        }
    }

    It 'can be written to for Account only' {
        $mailable = foreach ($principal in 'alex@contoso.com', 'g_x.com#EXT#@contoso.onmicrosoft.com', '5C2D84CD7E64E3D6B3F2E4A0B1C9D8E7', '', 'nobody', 'a@b') {
            (Get-TestOwner -Principal $principal).Mailable
        }

        @($mailable) | Should -Be @($true, $false, $false, $false, $false, $false)
    }

    It 'writes the characters of an address that is not valid so that they can be read' {
        (Get-TestOwner -Principal "alex$([char]0xAD)@contoso.com").Reason | Should -BeLike "*'alex\u00AD@contoso.com'*"
    }

    It 'gives the same answer under <Culture>, where the capital I is not always the letter i' -ForEach @(@{ Culture = 'tr-TR' }, @{ Culture = 'fr-FR' }, @{ Culture = 'de-DE' }) {
        $previous = [System.Globalization.CultureInfo]::CurrentCulture
        try {
            [System.Globalization.CultureInfo]::CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo($Culture)
            $result = Get-TestOwner -Principal 'IRIS.KIWI@CONTOSO.COM'

            $result.Status | Should -BeExactly 'Account'
            $result.Address | Should -BeExactly 'iris.kiwi@contoso.com'
        }
        finally {
            [System.Globalization.CultureInfo]::CurrentCulture = $previous
        }
    }
}

Describe 'Get-SPSSunsetSiteActivity' {
    It 'counts <Days> day(s) for <Date>' -ForEach @(
        @{ Date = [datetime]::new(2026, 12, 4, 0, 0, 0, [System.DateTimeKind]::Utc); Days = 0 }
        @{ Date = [datetime]::new(2026, 12, 3, 23, 59, 0, [System.DateTimeKind]::Utc); Days = 1 }
        @{ Date = [datetime]::new(2026, 11, 4, 0, 0, 0, [System.DateTimeKind]::Utc); Days = 30 }
        @{ Date = [datetime]::new(2025, 12, 4, 0, 0, 0, [System.DateTimeKind]::Utc); Days = 365 }
        @{ Date = [datetime]::new(2026, 12, 5, 0, 0, 0, [System.DateTimeKind]::Utc); Days = 0 }
        @{ Date = [datetime]::new(2027, 6, 1, 0, 0, 0, [System.DateTimeKind]::Utc); Days = 0 }
    ) {
        $result = Get-TestActivity -Date $Date

        $result.Known | Should -BeTrue
        $result.DaysSinceLastActivity | Should -Be $Days
        $result.LastActivityDate.Kind | Should -Be ([System.DateTimeKind]::Utc)
    }

    It 'counts days of the calendar, not hours' {
        $last = [datetime]::new(2026, 12, 3, 23, 59, 0, [System.DateTimeKind]::Utc)

        (Get-TestActivity -Date $last -Now ([datetime]::new(2026, 12, 4, 0, 1, 0, [System.DateTimeKind]::Utc))).DaysSinceLastActivity | Should -Be 1
        (Get-TestActivity -Date $last -Now ([datetime]::new(2026, 12, 3, 23, 59, 59, [System.DateTimeKind]::Utc))).DaysSinceLastActivity | Should -Be 0
    }

    It 'says that it does not know, and gives no number of days, when the report gives no date' {
        $result = Get-TestActivity -Date $null

        $result.Known | Should -BeFalse
        $result.LastActivityDate | Should -BeNullOrEmpty
        $null -eq $result.DaysSinceLastActivity | Should -BeTrue
    }

    It 'gives the same answer under <Culture>' -ForEach @(@{ Culture = 'ar-SA' }, @{ Culture = 'th-TH' }, @{ Culture = 'fr-FR' }) {
        $previous = [System.Globalization.CultureInfo]::CurrentCulture
        try {
            [System.Globalization.CultureInfo]::CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo($Culture)

            (Get-TestActivity -Date ([datetime]::new(2026, 11, 4, 0, 0, 0, [System.DateTimeKind]::Utc))).DaysSinceLastActivity | Should -Be 30
        }
        finally {
            [System.Globalization.CultureInfo]::CurrentCulture = $previous
        }
    }
}

Describe 'The sites that the inventory keeps' {
    It 'keeps a record for each site that is CLASSIC or to review, and none for the others' {
        $summary = Measure-TestReport -Row @(
            (New-UsageRow @{ 'Site Id' = '11111111-0000-0000-0000-000000000001'; 'Root Web Template' = 'Enterprise Wiki' })
            (New-UsageRow @{ 'Site Id' = '11111111-0000-0000-0000-000000000002'; 'Root Web Template' = 'Team Site' })
            (New-UsageRow @{ 'Site Id' = '11111111-0000-0000-0000-000000000003'; 'Root Web Template' = 'Mystery' })
            (New-UsageRow @{ 'Site Id' = '11111111-0000-0000-0000-000000000004'; 'Root Web Template' = 'Group' })
            (New-UsageRow @{ 'Site Id' = '11111111-0000-0000-0000-000000000005'; 'Root Web Template' = 'App Catalog Site' })
            (New-UsageRow @{ 'Site Id' = '11111111-0000-0000-0000-000000000006'; 'Root Web Template' = 'Enterprise Wiki'; 'Is Deleted' = 'True' })
        )

        @($summary.Site) | Should -HaveCount 3
        @($summary.Site | ForEach-Object { $_.Verdict }) | Should -Be @('CLASSIC', 'REVIEW-TEAM-SITE', 'REVIEW-UNKNOWN-TEMPLATE')
        @($summary.Site | ForEach-Object { $_.SiteId }) | Should -Be @('11111111-0000-0000-0000-000000000001', '11111111-0000-0000-0000-000000000002', '11111111-0000-0000-0000-000000000003')
    }

    It 'gives the record what the next steps need' {
        $summary = Measure-TestReport -Row @(
            (New-UsageRow @{ 'Root Web Template' = 'Publishing Site'; 'Last Activity Date' = '2026-11-04'; 'Owner Principal Name' = 'Alex@Contoso.com'; 'File Count' = '12'; 'Storage Used (Byte)' = '4096' })
        )
        $site = $summary.Site[0]

        $site.SiteUrl | Should -BeExactly 'https://contoso.sharepoint.com/sites/ClassicDemo01'
        $site.Template | Should -BeExactly 'Publishing Site'
        $site.Verdict | Should -BeExactly 'CLASSIC'
        $site.Family | Should -BeExactly 'Publishing'
        $site.OwnerStatus | Should -BeExactly 'Account'
        $site.OwnerMailable | Should -BeTrue
        $site.OwnerAddress | Should -BeExactly 'alex@contoso.com'
        $site.OwnerDisplayName | Should -BeExactly 'Alex Example'
        $site.LastActivityKnown | Should -BeTrue
        $site.DaysSinceLastActivity | Should -Be 30
        $site.FileCount | Should -Be 12
        $site.StorageUsedBytes | Should -Be 4096
        $site.Line | Should -Be 2
    }

    It 'turns a classic site whose owner is a hash in the display name into REVIEW-NO-OWNER, even when the address looks right' {
        $summary = Measure-TestReport -Row @((New-UsageRow @{ 'Root Web Template' = 'Blog'; 'Owner Display Name' = '5C2D84CD7E64E3D6B3F2E4A0B1C9D8E7'; 'Owner Principal Name' = 'alex@contoso.com' }))

        $summary.Site[0].Verdict | Should -BeExactly 'REVIEW-NO-OWNER'
        $summary.Site[0].OwnerStatus | Should -BeExactly 'Concealed'
        $summary.Site[0].OwnerMailable | Should -BeFalse
    }

    It 'turns a classic site that has no address into REVIEW-NO-ADDRESS, whatever its site ID and its owner, and keeps its family: <Name>' -ForEach @(
        @{ Name = 'with a site ID'; Override = @{ 'Site URL' = '' } }
        @{ Name = 'with no site ID'; Override = @{ 'Site URL' = ''; 'Site Id' = '00000000-0000-0000-0000-000000000000' } }
        @{ Name = 'with no site ID and no owner'; Override = @{ 'Site URL' = ''; 'Site Id' = ''; 'Owner Principal Name' = ''; 'Owner Display Name' = '' } }
        @{ Name = 'with an owner that cannot be written to: the address comes first'; Override = @{ 'Site URL' = '   '; 'Owner Principal Name' = '' } }
    ) {
        $values = @{ 'Root Web Template' = 'Enterprise Wiki' }
        foreach ($key in $Override.Keys) { $values[$key] = $Override[$key] }
        $summary = Measure-TestReport -Row @((New-UsageRow $values), (New-UsageRow @{ 'Root Web Template' = 'Enterprise Wiki'; 'Site Id' = '22222222-2222-3333-4444-555555555555' }))

        $summary.Site[0].Verdict | Should -BeExactly 'REVIEW-NO-ADDRESS'
        $summary.Site[0].Family | Should -BeExactly 'Publishing'
        $summary.Site[0].Note | Should -BeLike '*no address (Site URL)*cannot be listed, found or written about*'
        $summary.Site[1].Verdict | Should -BeExactly 'CLASSIC'
        $summary.VerdictCount['REVIEW-NO-ADDRESS'] | Should -Be 1
        $summary.VerdictCount['CLASSIC'] | Should -Be 1
        $summary.FamilyCount['Publishing'] | Should -Be 2
    }

    It 'does not turn a site that is to review for another reason into REVIEW-NO-ADDRESS' {
        $summary = Measure-TestReport -Row @(
            (New-UsageRow @{ 'Root Web Template' = 'Team Site'; 'Site URL' = '' })
            (New-UsageRow @{ 'Root Web Template' = 'Mystery'; 'Site URL' = '' })
            (New-UsageRow @{ 'Root Web Template' = 'Blog'; 'Site URL' = 'https://contoso.sharepoint.com/sites/ok'; 'Site Id' = '' })
        )

        @($summary.Site | ForEach-Object { $_.Verdict }) | Should -Be @('REVIEW-TEAM-SITE', 'REVIEW-UNKNOWN-TEMPLATE', 'CLASSIC')
    }

    It 'turns a classic site whose owner cannot be written to into REVIEW-NO-OWNER, and keeps its family: <Name>' -ForEach @(
        @{ Name = 'no address'; Principal = ''; Status = 'NoAddress' }
        @{ Name = 'a guest'; Principal = 'alex_fabrikam.com#EXT#@contoso.onmicrosoft.com'; Status = 'Guest' }
        @{ Name = 'an address that is not valid'; Principal = 'alex@contoso'; Status = 'Invalid' }
        @{ Name = 'a hash'; Principal = '5C2D84CD7E64E3D6B3F2E4A0B1C9D8E7'; Status = 'Concealed' }
    ) {
        $summary = Measure-TestReport -Row @((New-UsageRow @{ 'Root Web Template' = 'Enterprise Wiki'; 'Owner Principal Name' = $Principal }))
        $site = $summary.Site[0]

        $site.Verdict | Should -BeExactly 'REVIEW-NO-OWNER'
        $site.Family | Should -BeExactly 'Publishing'
        $site.OwnerStatus | Should -BeExactly $Status
        $site.OwnerMailable | Should -BeFalse
        $site.Note | Should -Not -BeNullOrEmpty
        $summary.VerdictCount['REVIEW-NO-OWNER'] | Should -Be 1
        $summary.VerdictCount['CLASSIC'] | Should -Be 0
        $summary.FamilyCount['Publishing'] | Should -Be 1
    }

    It 'does not change the verdict of a site to review for its owner: it keeps its own reason, and tells the owner' {
        $summary = Measure-TestReport -Row @(
            (New-UsageRow @{ 'Root Web Template' = 'Team Site'; 'Owner Principal Name' = '' })
            (New-UsageRow @{ 'Root Web Template' = 'Mystery'; 'Owner Principal Name' = 'alex@contoso.com' })
        )

        $summary.Site[0].Verdict | Should -BeExactly 'REVIEW-TEAM-SITE'
        $summary.Site[0].OwnerStatus | Should -BeExactly 'NoAddress'
        $summary.Site[1].Verdict | Should -BeExactly 'REVIEW-UNKNOWN-TEMPLATE'
        $summary.Site[1].OwnerMailable | Should -BeTrue
    }

    It 'adds up the verdicts to the number of sites, REVIEW-NO-OWNER included' {
        $summary = Measure-TestReport -Row @(
            (New-UsageRow @{ 'Root Web Template' = 'Blog' })
            (New-UsageRow @{ 'Root Web Template' = 'Blog'; 'Owner Principal Name' = '' })
            (New-UsageRow @{ 'Root Web Template' = 'Group' })
            (New-UsageRow @{ 'Root Web Template' = 'Blog'; 'Is Deleted' = 'True' })
        )

        (($summary.VerdictCount.Values | Measure-Object -Sum).Sum) | Should -Be $summary.RowCount
        $summary.VerdictCount['CLASSIC'] | Should -Be 1
        $summary.VerdictCount['REVIEW-NO-OWNER'] | Should -Be 1
    }

    It 'does not read a missing date as a proof of inactivity' {
        $summary = Measure-TestReport -Row @((New-UsageRow @{ 'Root Web Template' = 'Blog'; 'Last Activity Date' = '' }))
        $site = $summary.Site[0]

        $site.LastActivityKnown | Should -BeFalse
        $null -eq $site.DaysSinceLastActivity | Should -BeTrue
        $site.Verdict | Should -BeExactly 'CLASSIC'
    }

    It 'counts the days from the date of the run that it is given' {
        $path = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N') + '.csv')
        Write-UsageReport -Path $path -Row @((New-UsageRow @{ 'Root Web Template' = 'Blog'; 'Last Activity Date' = '2026-11-04' }))

        $early = & $script:Module { param($p) Measure-SPSSunsetUsageReport -Path $p -Now ([datetime]::new(2026, 11, 14, 0, 0, 0, [System.DateTimeKind]::Utc)) } $path
        $late = & $script:Module { param($p) Measure-SPSSunsetUsageReport -Path $p -Now ([datetime]::new(2027, 11, 4, 0, 0, 0, [System.DateTimeKind]::Utc)) } $path

        $early.Site[0].DaysSinceLastActivity | Should -Be 10
        $late.Site[0].DaysSinceLastActivity | Should -Be 365
    }

    It 'keeps 1,500 classic sites of a report of 3,000, and nothing else' {
        $rows = foreach ($index in 1..3000) {
            New-UsageRow @{ 'Site Id' = '{0:x8}-2222-3333-4444-555555555555' -f $index; 'Root Web Template' = $(if ($index % 2 -eq 0) { 'Blog' } else { 'Group' }) }
        }

        $summary = Measure-TestReport -Row $rows

        @($summary.Site) | Should -HaveCount 1500
        $summary.VerdictCount['SKIP-MODERN'] | Should -Be 1500
    }
}
