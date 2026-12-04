BeforeAll {
    $manifest = Join-Path -Path $PSScriptRoot -ChildPath '../src/Modules/SPSClassicSunset.Common/SPSClassicSunset.Common.psd1'
    $script:Module = Import-Module -Name $manifest -Force -PassThru
    . (Join-Path -Path $PSScriptRoot -ChildPath 'Helpers/UsageReport.ps1')

    $script:Catalog = @(& $script:Module { Get-SPSSunsetTemplateCatalog })
    $script:Verdicts = @(& $script:Module { Get-SPSSunsetVerdictCatalog })

    function script:Get-TestVerdict {
        param([AllowNull()][string]$Template, [AllowNull()][object]$IsDeleted = $false)

        & $script:Module { param($t, $d) Get-SPSSunsetSiteVerdict -Template $t -IsDeleted $d } $Template $IsDeleted
    }

    function script:Measure-TestReport {
        param([object[]]$Row)

        $path = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N') + '.csv')
        Write-UsageReport -Path $path -Row $Row
        & $script:Module { param($p) Measure-SPSSunsetUsageReport -Path $p } $path
    }
}

Describe 'The template catalog' {
    It 'has no label twice, whatever the case' {
        @($script:Catalog | Group-Object -Property { $_.Template.ToUpperInvariant() } | Where-Object { $_.Count -gt 1 }) | Should -HaveCount 0
    }

    It 'gives every row a kind that the tool knows, and a note' {
        foreach ($row in $script:Catalog) {
            $row.Template | Should -Not -BeNullOrEmpty
            $row.Kind | Should -BeIn 'Classic', 'Modern', 'System', 'TeamSite', 'Special'
            $row.Note | Should -Not -BeNullOrEmpty -Because $row.Template
        }
    }

    It 'gives a family to a classic template, and to no other' {
        foreach ($row in $script:Catalog) {
            if ($row.Kind -eq 'Classic') {
                $row.Family | Should -BeIn 'Publishing', 'Collaboration', 'Content' -Because $row.Template
            }
            else {
                $row.Family | Should -BeExactly '' -Because $row.Template
            }
        }
    }

    It 'writes a label without space at its ends, so that it can be compared as it is' {
        foreach ($row in $script:Catalog) {
            $row.Template | Should -BeExactly $row.Template.Trim()
        }
    }

    It 'has the labels that the real exports of Microsoft 365 use' {
        $labels = 'Group', 'Team Channel', 'Site Page Publishing', 'Team Site', 'Video Channel / Knowledge Magazine', 'Project Site', 'PointPublishing Personal', 'Blog', 'Enterprise Wiki',
        'Publishing Site', 'Project Web App Site', 'Document Center', 'eDiscovery', 'Video Portal', 'Tenant Admin Site', 'My Site Host', 'App Catalog Site', 'Compliance Policy Center',
        'Enterprise Search Center', 'Community Portal', 'Community Site', 'Basic Search Center', 'SharePoint Online Tenant Fundamental Site'
        foreach ($label in $labels) {
            (Get-TestVerdict -Template $label).Verdict | Should -Not -Be 'REVIEW-UNKNOWN-TEMPLATE' -Because "$label is a label of the reports"
        }
    }
}

Describe 'The verdict catalog' {
    It 'has no verdict twice, and a meaning for each' {
        @($script:Verdicts | Group-Object -Property Verdict | Where-Object { $_.Count -gt 1 }) | Should -HaveCount 0
        foreach ($row in $script:Verdicts) {
            $row.Meaning | Should -Not -BeNullOrEmpty
            $row.Verdict | Should -Match '\A(CLASSIC|SKIP-[A-Z]+|REVIEW-[A-Z-]+)\z'
        }
    }
}

Describe 'Get-SPSSunsetSiteVerdict' {
    It 'gives <Expected> to the template <Template>' -ForEach @(
        @{ Template = 'Enterprise Wiki'; Expected = 'CLASSIC'; Family = 'Publishing' }
        @{ Template = 'Publishing Site'; Expected = 'CLASSIC'; Family = 'Publishing' }
        @{ Template = 'Publishing Portal'; Expected = 'CLASSIC'; Family = 'Publishing' }
        @{ Template = 'Blog'; Expected = 'CLASSIC'; Family = 'Collaboration' }
        @{ Template = 'Project Site'; Expected = 'CLASSIC'; Family = 'Collaboration' }
        @{ Template = 'Community Site'; Expected = 'CLASSIC'; Family = 'Collaboration' }
        @{ Template = 'Document Center'; Expected = 'CLASSIC'; Family = 'Content' }
        @{ Template = 'Records Center'; Expected = 'CLASSIC'; Family = 'Content' }
        @{ Template = 'Team Site'; Expected = 'REVIEW-TEAM-SITE'; Family = '' }
        @{ Template = 'Enterprise Search Center'; Expected = 'REVIEW-SPECIAL-TEMPLATE'; Family = '' }
        @{ Template = 'Project Web App Site'; Expected = 'REVIEW-SPECIAL-TEMPLATE'; Family = '' }
        @{ Template = 'Group'; Expected = 'SKIP-MODERN'; Family = '' }
        @{ Template = 'Team Channel'; Expected = 'SKIP-MODERN'; Family = '' }
        @{ Template = 'App Catalog Site'; Expected = 'SKIP-SYSTEM'; Family = '' }
        @{ Template = 'Tenant Admin Site'; Expected = 'SKIP-SYSTEM'; Family = '' }
        @{ Template = 'My Site Host'; Expected = 'SKIP-SYSTEM'; Family = '' }
        @{ Template = 'Compliance Policy Center'; Expected = 'SKIP-SYSTEM'; Family = '' }
        @{ Template = 'eDiscovery'; Expected = 'SKIP-SYSTEM'; Family = '' }
    ) {
        $result = Get-TestVerdict -Template $Template

        $result.Verdict | Should -BeExactly $Expected
        $result.Family | Should -BeExactly $Family
        $result.Note | Should -Not -BeNullOrEmpty
    }

    It 'never keeps a site of the service: <Template>' -ForEach @(
        @{ Template = 'App Catalog Site' }, @{ Template = 'Tenant Admin Site' }, @{ Template = 'My Site Host' }, @{ Template = 'Compliance Policy Center' }
        @{ Template = 'eDiscovery' }, @{ Template = 'SharePoint Online Tenant Fundamental Site' }, @{ Template = 'Content Type Hub' }, @{ Template = 'Redirect Site' }
    ) {
        (Get-TestVerdict -Template $Template).Verdict | Should -BeExactly 'SKIP-SYSTEM'
    }

    It 'does not take a modern communication site for a classic publishing one, whatever its label says' {
        (Get-TestVerdict -Template 'Site Page Publishing').Verdict | Should -BeExactly 'SKIP-MODERN'
        (Get-TestVerdict -Template 'PointPublishing Personal').Verdict | Should -BeExactly 'SKIP-MODERN'
    }

    It 'gives SKIP-DELETED to a deleted site, whatever its template: <Template>' -ForEach @(
        @{ Template = 'Enterprise Wiki' }, @{ Template = 'Team Site' }, @{ Template = 'Group' }, @{ Template = 'App Catalog Site' }
        @{ Template = 'Something new' }, @{ Template = '' }, @{ Template = $null }
    ) {
        $result = Get-TestVerdict -Template $Template -IsDeleted $true

        $result.Verdict | Should -BeExactly 'SKIP-DELETED'
        $result.Family | Should -BeExactly ''
    }

    It 'finds a label written in another case, and with spaces of ASCII around it: <Written>' -ForEach @(
        @{ Written = 'enterprise wiki' }, @{ Written = 'ENTERPRISE WIKI' }, @{ Written = '  Enterprise Wiki ' }, @{ Written = "`tEnterprise Wiki`r`n" }
    ) {
        (Get-TestVerdict -Template $Written).Verdict | Should -BeExactly 'CLASSIC'
    }

    It 'finds the same labels under <Culture>, where the capital I is not always the letter i' -ForEach @(
        @{ Culture = 'tr-TR' }, @{ Culture = 'en-US' }, @{ Culture = 'fr-FR' }
    ) {
        $previous = [System.Globalization.CultureInfo]::CurrentCulture
        try {
            [System.Globalization.CultureInfo]::CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo($Culture)
            (Get-TestVerdict -Template 'PUBLISHING SITE').Verdict | Should -BeExactly 'CLASSIC'
            (Get-TestVerdict -Template 'publishing site').Verdict | Should -BeExactly 'CLASSIC'
            (Get-TestVerdict -Template 'EDISCOVERY').Verdict | Should -BeExactly 'SKIP-SYSTEM'
        }
        finally {
            [System.Globalization.CultureInfo]::CurrentCulture = $previous
        }
    }

    It 'gives REVIEW-UNKNOWN-TEMPLATE to <Name>, and never drops it' -ForEach @(
        @{ Name = 'a label that is not in the catalog'; Template = 'Something new'; Note = "The template 'Something new' is not in the catalog." }
        @{ Name = 'an empty label'; Template = ''; Note = 'The report gives no template for this site.' }
        @{ Name = 'a label of spaces'; Template = '   '; Note = 'The report gives no template for this site.' }
        @{ Name = 'no label'; Template = $null; Note = 'The report gives no template for this site.' }
        @{ Name = 'a label with a soft hyphen, which is not the label that it looks like'; Template = "Enterprise$([char]0xAD) Wiki"; Note = "The template 'Enterprise\u00AD Wiki' is not in the catalog." }
        @{ Name = 'a label with a zero-width space'; Template = "Group$([char]0x200B)"; Note = "The template 'Group\u200B' is not in the catalog." }
        @{ Name = 'a label with the Kelvin sign'; Template = "Blo$([char]0x212A)"; Note = "The template 'Blo\u212A' is not in the catalog." }
        @{ Name = 'a label with a non-breaking space at its end'; Template = "Enterprise Wiki$([char]0xA0)"; Note = "The template 'Enterprise Wiki\u00A0' is not in the catalog." }
        @{ Name = 'a label with a non-breaking space at its start'; Template = "$([char]0xA0)App Catalog Site"; Note = "The template '\u00A0App Catalog Site' is not in the catalog." }
        @{ Name = 'a label with a thin space at its end'; Template = "Group$([char]0x2009)"; Note = "The template 'Group\u2009' is not in the catalog." }
        @{ Name = 'a label with a byte order mark at its start'; Template = "$([char]0xFEFF)Blog"; Note = "The template '\uFEFFBlog' is not in the catalog." }
    ) {
        $result = Get-TestVerdict -Template $Template

        $result.Verdict | Should -BeExactly 'REVIEW-UNKNOWN-TEMPLATE'
        $result.Family | Should -BeExactly ''
        $result.Note | Should -BeExactly $Note
    }

    It 'gives REVIEW-UNKNOWN-STATE when the report does not say whether the site is deleted, whatever its template: <Template>' -ForEach @(
        @{ Template = 'Enterprise Wiki' }, @{ Template = 'Team Site' }, @{ Template = 'Group' }, @{ Template = 'App Catalog Site' }, @{ Template = 'Something new' }, @{ Template = '' }
    ) {
        $result = Get-TestVerdict -Template $Template -IsDeleted $null

        $result.Verdict | Should -BeExactly 'REVIEW-UNKNOWN-STATE'
        $result.Family | Should -BeExactly ''
        $result.Note | Should -BeLike '*does not say whether the site is deleted*'
    }

    It 'never gives CLASSIC to a site that is not known not to be deleted: every template of the catalog' {
        foreach ($row in $script:Catalog) {
            (Get-TestVerdict -Template $row.Template -IsDeleted $null).Verdict | Should -Not -Be 'CLASSIC' -Because $row.Template
        }
    }

    It 'gives SKIP-DELETED to a site that is said to be deleted, and not REVIEW-UNKNOWN-STATE' {
        (Get-TestVerdict -Template 'Enterprise Wiki' -IsDeleted $true).Verdict | Should -BeExactly 'SKIP-DELETED'
    }

    It 'only gives verdicts of the catalog' {
        $known = @($script:Verdicts | ForEach-Object { $_.Verdict })
        foreach ($row in $script:Catalog) {
            foreach ($deleted in $true, $false, $null) {
                (Get-TestVerdict -Template $row.Template -IsDeleted $deleted).Verdict | Should -BeIn $known
            }
        }
    }

    It 'gives a family only to a site that is CLASSIC' {
        foreach ($row in $script:Catalog) {
            $result = Get-TestVerdict -Template $row.Template
            if ($result.Verdict -ne 'CLASSIC') {
                $result.Family | Should -BeExactly '' -Because $row.Template
            }
        }
    }
}

Describe 'The verdicts of a report' {
    It 'counts the sites of each verdict, with the zeros, and the classic sites of each family' {
        $summary = Measure-TestReport -Row @(
            (New-UsageRow @{ 'Root Web Template' = 'Enterprise Wiki' })
            (New-UsageRow @{ 'Root Web Template' = 'Publishing Site' })
            (New-UsageRow @{ 'Root Web Template' = 'Blog' })
            (New-UsageRow @{ 'Root Web Template' = 'Document Center' })
            (New-UsageRow @{ 'Root Web Template' = 'Team Site' })
            (New-UsageRow @{ 'Root Web Template' = 'Team Site' })
            (New-UsageRow @{ 'Root Web Template' = 'Group' })
            (New-UsageRow @{ 'Root Web Template' = 'App Catalog Site' })
            (New-UsageRow @{ 'Root Web Template' = 'Enterprise Wiki'; 'Is Deleted' = 'True' })
            (New-UsageRow @{ 'Root Web Template' = 'Mystery' })
        )

        $summary.VerdictCount['CLASSIC'] | Should -Be 4
        $summary.VerdictCount['REVIEW-TEAM-SITE'] | Should -Be 2
        $summary.VerdictCount['SKIP-MODERN'] | Should -Be 1
        $summary.VerdictCount['SKIP-SYSTEM'] | Should -Be 1
        $summary.VerdictCount['SKIP-DELETED'] | Should -Be 1
        $summary.VerdictCount['REVIEW-UNKNOWN-TEMPLATE'] | Should -Be 1
        $summary.VerdictCount['REVIEW-SPECIAL-TEMPLATE'] | Should -Be 0
        $summary.FamilyCount['Publishing'] | Should -Be 2
        $summary.FamilyCount['Collaboration'] | Should -Be 1
        $summary.FamilyCount['Content'] | Should -Be 1
        (($summary.VerdictCount.Values | Measure-Object -Sum).Sum) | Should -Be $summary.RowCount
    }

    It 'gives a verdict to every site: the verdicts add up to the number of sites' {
        $summary = Measure-TestReport -Row @(1..7 | ForEach-Object { New-UsageRow @{ 'Root Web Template' = "Label $_" } })

        (($summary.VerdictCount.Values | Measure-Object -Sum).Sum) | Should -Be 7
        $summary.VerdictCount['REVIEW-UNKNOWN-TEMPLATE'] | Should -Be 7
    }

    It 'lists the templates that it does not know, the biggest first, and does not list a deleted site' {
        $rows = @(
            (New-UsageRow @{ 'Root Web Template' = 'Beta' })
            (New-UsageRow @{ 'Root Web Template' = 'Alpha' })
            (New-UsageRow @{ 'Root Web Template' = 'Alpha' })
            (New-UsageRow @{ 'Root Web Template' = 'Zeta' })
            (New-UsageRow @{ 'Root Web Template' = 'Gamma'; 'Is Deleted' = 'True' })
            (New-UsageRow @{ 'Root Web Template' = '' })
        )

        $unknown = @((Measure-TestReport -Row $rows).UnknownTemplate)

        @($unknown | ForEach-Object { "$($_.Template):$($_.Count)" }) | Should -Be @('Alpha:2', ':1', 'Beta:1', 'Zeta:1')
    }

    It 'does not take a label with a non-breaking space for the label that it looks like, in a report: CLASSIC is only for a label that is exactly in the catalog' {
        $summary = Measure-TestReport -Row @(
            (New-UsageRow @{ 'Root Web Template' = 'Enterprise Wiki' })
            (New-UsageRow @{ 'Root Web Template' = "Enterprise Wiki$([char]0xA0)" })
            (New-UsageRow @{ 'Root Web Template' = "App Catalog Site$([char]0x200B)" })
        )

        $summary.VerdictCount['CLASSIC'] | Should -Be 1
        $summary.VerdictCount['SKIP-SYSTEM'] | Should -Be 0
        $summary.VerdictCount['REVIEW-UNKNOWN-TEMPLATE'] | Should -Be 2
        @($summary.UnknownTemplate | ForEach-Object { ConvertTo-Json -InputObject $_.Template -Compress }) | Should -Contain ('"Enterprise Wiki' + [char]0xA0 + '"')
    }

    It 'gives REVIEW-UNKNOWN-STATE to a site whose Is Deleted cell is empty, and never CLASSIC, in a report' {
        $summary = Measure-TestReport -Row @(
            (New-UsageRow @{ 'Root Web Template' = 'Enterprise Wiki'; 'Is Deleted' = '' })
            (New-UsageRow @{ 'Root Web Template' = 'Enterprise Wiki'; 'Is Deleted' = 'False' })
            (New-UsageRow @{ 'Root Web Template' = 'Enterprise Wiki'; 'Is Deleted' = 'True' })
        )

        $summary.VerdictCount['CLASSIC'] | Should -Be 1
        $summary.VerdictCount['REVIEW-UNKNOWN-STATE'] | Should -Be 1
        $summary.VerdictCount['SKIP-DELETED'] | Should -Be 1
        $summary.LiveRowCount | Should -Be 2
        $summary.FamilyCount['Publishing'] | Should -Be 1
    }

    It 'lists 20 unknown templates at most' {
        $unknown = @((Measure-TestReport -Row @(1..30 | ForEach-Object { New-UsageRow @{ 'Root Web Template' = "Label $_" } })).UnknownTemplate)

        $unknown | Should -HaveCount 20
    }

    It 'has no unknown template when every label is in the catalog' {
        @((Measure-TestReport -Row @((New-UsageRow), (New-UsageRow @{ 'Root Web Template' = 'Group' }))).UnknownTemplate) | Should -HaveCount 0
    }
}
