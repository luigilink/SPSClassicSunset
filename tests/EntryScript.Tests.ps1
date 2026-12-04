BeforeAll {
    $script:Manifest = Join-Path -Path $PSScriptRoot -ChildPath '../src/Modules/SPSClassicSunset.Common/SPSClassicSunset.Common.psd1'
    $script:Module = Import-Module -Name $script:Manifest -Force -PassThru
    $script:Script = (Resolve-Path -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath '../src/SPSClassicSunset.ps1')).ProviderPath
    $script:Pwsh = (Get-Process -Id $PID).Path
    . (Join-Path -Path $PSScriptRoot -ChildPath 'Helpers/UsageReport.ps1')

    # Runs the script in this process and gives its exit code, the lines of information that it wrote and its errors.
    function script:Invoke-EntryScript {
        param([hashtable]$Parameter)

        $global:LASTEXITCODE = $null
        $output = @(& $script:Script @Parameter 2>&1 3>&1 6>&1)
        [PSCustomObject]@{
            ExitCode = $global:LASTEXITCODE
            Info     = @($output | Where-Object { $_ -is [System.Management.Automation.InformationRecord] } | ForEach-Object { "$($_.MessageData)" })
            Errors   = @($output | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] } | ForEach-Object { "$($_.Exception.Message)" })
            Other    = @($output | Where-Object { $_ -isnot [System.Management.Automation.InformationRecord] -and $_ -isnot [System.Management.Automation.ErrorRecord] })
        }
    }

    # A folder with a settings file and the usage report that it names.
    function script:New-RunFolder {
        param([string]$Settings = '')

        $folder = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
        $null = New-Item -Path $folder -ItemType Directory
        Write-UsageReport -Path (Join-Path -Path $folder -ChildPath 'usage.csv') -Row @(
            (New-UsageRow)
            (New-UsageRow @{ 'Site Id' = '22222222-2222-3333-4444-555555555555'; 'Is Deleted' = 'True' })
        )
        $config = Join-Path -Path $folder -ChildPath 'contoso.psd1'
        Set-Content -LiteralPath $config -Encoding utf8 -Value "@{ TenantName = 'contoso'; Inventory = @{ UsageReport = 'usage.csv' }; $Settings }"
        [PSCustomObject]@{ Folder = $folder; Config = $config; Reports = (Join-Path -Path $folder -ChildPath 'Reports') }
    }
}

Describe 'SPSClassicSunset.ps1' {
    Context 'What it is' {
        It 'requires PowerShell 7.4, as PnP.PowerShell 3.x does' {
            @(Get-Content -LiteralPath $script:Script | Where-Object { $_ -match '^#Requires' }) | Should -Be @('#Requires -Version 7.4')
        }

        It 'has no parameter but the settings file and the phase: what a run can do is written in a file that can be reviewed' {
            $names = @((Get-Command -Name $script:Script).Parameters.Keys | Where-Object { $_ -notin [System.Management.Automation.Cmdlet]::CommonParameters })

            $names | Should -Be @('ConfigFile', 'Phase')
        }

        It 'takes Inventory as the phase, and nothing else' {
            $set = (Get-Command -Name $script:Script).Parameters['Phase'].Attributes | Where-Object { $_ -is [System.Management.Automation.ValidateSetAttribute] }

            @($set.ValidValues) | Should -Be @('Inventory')
            { & $script:Script -ConfigFile 'settings.psd1' -Phase 'Scan' } | Should -Throw
        }

        It 'requires both parameters' {
            foreach ($name in 'ConfigFile', 'Phase') {
                (Get-Command -Name $script:Script).Parameters[$name].Attributes.Mandatory | Should -Contain $true
            }
        }

        It 'explains itself and its two parameters' {
            $help = Get-Help -Name $script:Script -Full

            $help.Synopsis | Should -Not -BeNullOrEmpty
            foreach ($name in 'ConfigFile', 'Phase') {
                (@($help.parameters.parameter | Where-Object { $_.name -eq $name }).description.Text -join '') | Should -Not -BeNullOrEmpty -Because $name
            }

            @($help.examples.example) | Should -Not -HaveCount 0
        }

        It 'is a few lines: the phase is a public function of the module, so that it is tested offline' {
            @(Get-Content -LiteralPath $script:Script).Count | Should -BeLessThan 80
            (Get-Content -LiteralPath $script:Script -Raw) | Should -Match 'Invoke-SPSSunsetInventory'
        }
    }

    Context 'The Inventory phase' {
        It 'checks the settings, tells how it went, and exits with 0' {
            $run = New-RunFolder

            $result = Invoke-EntryScript -Parameter @{ ConfigFile = $run.Config; Phase = 'Inventory' }

            $result.ExitCode | Should -Be 0
            $result.Errors | Should -HaveCount 0
            $result.Info[0] | Should -BeLike "SPSClassicSunset inventory: the settings of '*contoso.psd1' are valid (tenant 'contoso')."
            ($result.Info -join "`n") | Should -BeLike '*The usage report has 2 site(s), 1 of them deleted. It was refreshed on 2026-10-26, over 30 days.*'
            ($result.Info -join "`n") | Should -BeLike '*Classic sites: 0.*'
            ($result.Info -join "`n") | Should -BeLike '*Kept sites: 1. Owner with an address that can be written to: 1. Without: 0. Last activity not given by the report: 0.*'
            ($result.Info -join "`n") | Should -BeLike "*Inventory file: '*inventory-*.csv' (1 site(s)).*"
            ($result.Info -join "`n") | Should -BeLike '*The owners were not verified through the tenant (Inventory.VerifyOwners is off)*Nothing was changed in the tenant.*'
        }

        It 'writes the inventory file in the output folder, and nothing else' {
            $run = New-RunFolder

            $null = Invoke-EntryScript -Parameter @{ ConfigFile = $run.Config; Phase = 'Inventory' }

            $files = @(Get-ChildItem -LiteralPath $run.Reports -File)
            $files | Should -HaveCount 1
            $files[0].Name | Should -BeLike 'inventory-*Z.csv'
        }

        It 'writes the inventory file where the settings say, and reads back what it wrote' {
            $run = New-RunFolder -Settings "OutputFolder = 'out/deeper'; CsvDelimiter = ';'"
            Write-UsageReport -Path (Join-Path -Path $run.Folder -ChildPath 'usage.csv') -Row @(
                (New-UsageRow @{ 'Root Web Template' = 'Enterprise Wiki'; 'Storage Used (Byte)' = '3145728' })
            )

            $result = Invoke-EntryScript -Parameter @{ ConfigFile = $run.Config; Phase = 'Inventory' }
            $file = Get-ChildItem -LiteralPath (Join-Path -Path $run.Folder -ChildPath 'out/deeper') -File | Select-Object -First 1
            $lines = [System.IO.File]::ReadAllText($file.FullName).Split("`r`n", [System.StringSplitOptions]::RemoveEmptyEntries)

            $result.ExitCode | Should -Be 0
            $lines | Should -HaveCount 2
            $lines[0] | Should -BeLike 'Url;SiteId;Verdict;Family;Template;*;GeneratedOn'
            $lines[1] | Should -BeLike 'https://contoso.sharepoint.com/sites/ClassicDemo01;11111111-2222-3333-4444-555555555555;CLASSIC;Publishing;Enterprise Wiki;*;3;*'
        }

        It 'exits with 1 before it reads the report when the output folder is inside a repository, and writes nothing' {
            $run = New-RunFolder
            $repository = Join-Path -Path $run.Folder -ChildPath 'a-repository'
            $null = New-Item -Path (Join-Path -Path $repository -ChildPath '.git') -ItemType Directory -Force
            Set-Content -LiteralPath $run.Config -Encoding utf8 -Value "@{ TenantName = 'contoso'; OutputFolder = 'a-repository/Reports'; Inventory = @{ UsageReport = 'usage.csv' } }"

            $result = Invoke-EntryScript -Parameter @{ ConfigFile = $run.Config; Phase = 'Inventory' }

            $result.ExitCode | Should -Be 1
            $result.Errors[0] | Should -BeLike 'SPSClassicSunset stopped: The folder*is inside a repository*names and the addresses of people*OutputFolder*'
            ($result.Info -join "`n") | Should -Not -BeLike '*Reading the usage report*'
            Test-Path -LiteralPath (Join-Path -Path $repository -ChildPath 'Reports') | Should -BeFalse
        }

        It 'exits with 1 and writes nothing when the report is refused: no inventory file of a report that conceals the names' {
            $run = New-RunFolder
            Write-UsageReport -Path (Join-Path -Path $run.Folder -ChildPath 'usage.csv') -Row @((New-UsageRow @{ 'Site URL' = '' }))

            $result = Invoke-EntryScript -Parameter @{ ConfigFile = $run.Config; Phase = 'Inventory' }

            $result.ExitCode | Should -Be 1
            Test-Path -LiteralPath $run.Reports | Should -BeFalse
        }

        It 'shows no line when it is asked not to' {
            # SilentlyContinue hides the lines on the screen, but the redirection of the test still reads the stream: Ignore does not write them at all.
            $run = New-RunFolder

            $result = Invoke-EntryScript -Parameter @{ ConfigFile = $run.Config; Phase = 'Inventory'; InformationAction = 'Ignore' }

            $result.ExitCode | Should -Be 0
            $result.Info | Should -HaveCount 0
        }

        It 'shows the information unless the person who runs it asks otherwise: <Name>' -ForEach @(
            @{ Name = 'nothing asked'; Extra = @{}; Shown = $true }
            @{ Name = 'Continue'; Extra = @{ InformationAction = 'Continue' }; Shown = $true }
            @{ Name = 'Ignore'; Extra = @{ InformationAction = 'Ignore' }; Shown = $false }
        ) {
            $run = New-RunFolder

            $result = Invoke-EntryScript -Parameter (@{ ConfigFile = $run.Config; Phase = 'Inventory' } + $Extra)

            ($result.Info.Count -gt 0) | Should -Be $Shown
        }

        It 'takes the settings file as it was typed, a relative path included' {
            $run = New-RunFolder
            Push-Location -LiteralPath $run.Folder
            try {
                $result = Invoke-EntryScript -Parameter @{ ConfigFile = './contoso.psd1'; Phase = 'Inventory' }
            }
            finally {
                Pop-Location
            }

            $result.ExitCode | Should -Be 0
        }

        It 'exits with 1, writes the message, and says that nothing was changed, when the settings file is not there' {
            $result = Invoke-EntryScript -Parameter @{ ConfigFile = (Join-Path -Path $TestDrive -ChildPath 'no-such-file.psd1'); Phase = 'Inventory' }

            $result.ExitCode | Should -Be 1
            $result.Errors | Should -HaveCount 1
            $result.Errors[0] | Should -BeLike 'SPSClassicSunset stopped: *no-such-file*Nothing was changed in the tenant: the inventory only reads. Fix the problem and run it again.'
        }

        It 'exits with 1 and names the setting when a setting is wrong' {
            $run = New-RunFolder -Settings 'NoSuchSetting = 1'

            $result = Invoke-EntryScript -Parameter @{ ConfigFile = $run.Config; Phase = 'Inventory' }

            $result.ExitCode | Should -Be 1
            $result.Errors[0] | Should -BeLike 'SPSClassicSunset stopped: *NoSuchSetting*'
            Test-Path -LiteralPath $run.Reports | Should -BeFalse
        }

        It 'exits with 1 and refuses a Microsoft tenant' {
            $run = New-RunFolder
            Set-Content -LiteralPath $run.Config -Encoding utf8 -Value "@{ TenantName = 'microsoft'; Inventory = @{ UsageReport = 'usage.csv' } }"

            $result = Invoke-EntryScript -Parameter @{ ConfigFile = $run.Config; Phase = 'Inventory' }

            $result.ExitCode | Should -Be 1
            $result.Errors[0] | Should -BeLike '*is refused*'
        }

        It 'exits with 1, and says how to turn the option off, when the report conceals the names, and writes nothing' {
            $run = New-RunFolder
            Write-UsageReport -Path (Join-Path -Path $run.Folder -ChildPath 'usage.csv') -Row @(
                (New-UsageRow @{ 'Site Id' = '00000000-0000-0000-0000-000000000000'; 'Site URL' = ''; 'Owner Display Name' = '5C2D84CD7E64E3D6B3F2E4A0B1C9D8E7' })
                (New-UsageRow @{ 'Site Id' = '00000000-0000-0000-0000-000000000000'; 'Site URL' = ''; 'Owner Display Name' = 'A91B3C4D5E6F708192A3B4C5D6E7F801' })
            )

            $result = Invoke-EntryScript -Parameter @{ ConfigFile = $run.Config; Phase = 'Inventory' }

            $result.ExitCode | Should -Be 1
            $result.Errors[0] | Should -BeLike "SPSClassicSunset stopped: The usage report 'usage.csv' conceals the names: 2 of its 2 site(s) have no address*Nothing was changed in the tenant*"
            Test-Path -LiteralPath $run.Reports | Should -BeFalse
        }

        It 'counts the classic sites by family, the sites to review and the sites that are left out' {
            $run = New-RunFolder
            Write-UsageReport -Path (Join-Path -Path $run.Folder -ChildPath 'usage.csv') -Row @(
                (New-UsageRow @{ 'Root Web Template' = 'Enterprise Wiki' })
                (New-UsageRow @{ 'Root Web Template' = 'Publishing Site' })
                (New-UsageRow @{ 'Root Web Template' = 'Blog' })
                (New-UsageRow @{ 'Root Web Template' = 'Team Site' })
                (New-UsageRow @{ 'Root Web Template' = 'Group' })
                (New-UsageRow @{ 'Root Web Template' = 'App Catalog Site' })
                (New-UsageRow @{ 'Root Web Template' = 'Blog'; 'Is Deleted' = 'True' })
            )

            $result = Invoke-EntryScript -Parameter @{ ConfigFile = $run.Config; Phase = 'Inventory' }
            $text = $result.Info -join "`n"

            $result.ExitCode | Should -Be 0
            $text | Should -BeLike '*Classic sites: 3 (Publishing 2, Collaboration 1, Content 0), 0 of them without an address, 0 without an owner to write to.*'
            $text | Should -BeLike '*To review: 1 team site(s) that may be classic or modern, 0 of a special template, 0 of a template that the tool does not know, 0 that the report does not say are deleted or not.*'
            $text | Should -BeLike '*Left out: 1 modern site(s), 1 site(s) of the service, 1 deleted site(s).*'
        }

        It 'counts a site whose Is Deleted cell is empty as to review, not as classic' {
            $run = New-RunFolder
            Write-UsageReport -Path (Join-Path -Path $run.Folder -ChildPath 'usage.csv') -Row @(
                (New-UsageRow @{ 'Root Web Template' = 'Enterprise Wiki'; 'Is Deleted' = '' })
                (New-UsageRow @{ 'Root Web Template' = 'Enterprise Wiki' })
            )

            $result = Invoke-EntryScript -Parameter @{ ConfigFile = $run.Config; Phase = 'Inventory' }
            $text = $result.Info -join "`n"

            $text | Should -BeLike '*Classic sites: 1 (Publishing 1, Collaboration 0, Content 0), 0 of them without an address, 0 without an owner to write to.*'
            $text | Should -BeLike '*1 that the report does not say are deleted or not.*'
        }

        It 'counts the classic sites that have no address, the ones that have no owner to write to, and the sites without a last activity' {
            $run = New-RunFolder
            Write-UsageReport -Path (Join-Path -Path $run.Folder -ChildPath 'usage.csv') -Row @(
                (New-UsageRow @{ 'Root Web Template' = 'Enterprise Wiki' })
                (New-UsageRow @{ 'Root Web Template' = 'Enterprise Wiki'; 'Owner Principal Name' = ''; 'Last Activity Date' = '' })
                (New-UsageRow @{ 'Root Web Template' = 'Blog'; 'Owner Principal Name' = 'g_x.com#EXT#@contoso.onmicrosoft.com' })
                (New-UsageRow @{ 'Root Web Template' = 'Blog'; 'Site URL' = ''; 'Site Id' = '00000000-0000-0000-0000-000000000000' })
            )

            $result = Invoke-EntryScript -Parameter @{ ConfigFile = $run.Config; Phase = 'Inventory' }
            $text = $result.Info -join "`n"

            $result.ExitCode | Should -Be 0
            $text | Should -BeLike '*Classic sites: 4 (Publishing 2, Collaboration 2, Content 0), 1 of them without an address, 2 without an owner to write to.*'
            $text | Should -BeLike '*Kept sites: 4. Owner with an address that can be written to: 2. Without: 2. Last activity not given by the report: 1.*'
        }

        It 'names the templates that it does not know, in a warning, and still exits with 0' {
            $run = New-RunFolder
            Write-UsageReport -Path (Join-Path -Path $run.Folder -ChildPath 'usage.csv') -Row @(
                (New-UsageRow @{ 'Root Web Template' = 'Mystery' })
                (New-UsageRow @{ 'Root Web Template' = "Gr$([char]0xE9)ro" })
            )

            $result = Invoke-EntryScript -Parameter @{ ConfigFile = $run.Config; Phase = 'Inventory' }
            $warning = @($result.Other | Where-Object { $_ -is [System.Management.Automation.WarningRecord] } | ForEach-Object { $_.Message }) -join "`n"

            $result.ExitCode | Should -Be 0
            $warning | Should -BeLike "*templates that the tool does not know*'Gr\u00E9ro' (1)*'Mystery' (1)*"
        }

        It 'exits with 1, with the file, the line and the column, when the usage report holds a value that cannot be read' {
            $run = New-RunFolder
            Write-UsageReport -Path (Join-Path -Path $run.Folder -ChildPath 'usage.csv') -Row @((New-UsageRow), (New-UsageRow @{ 'Storage Used (Byte)' = '1,07E+12' }))

            $result = Invoke-EntryScript -Parameter @{ ConfigFile = $run.Config; Phase = 'Inventory' }

            $result.ExitCode | Should -Be 1
            $result.Errors[0] | Should -BeLike "SPSClassicSunset stopped: *'usage.csv', line 3, column 'Storage Used (Byte)'*Nothing was changed in the tenant*"
        }

        It 'exits with 1 when the usage report has no row' {
            $run = New-RunFolder
            Write-UsageReport -Path (Join-Path -Path $run.Folder -ChildPath 'usage.csv') -Row @()

            $result = Invoke-EntryScript -Parameter @{ ConfigFile = $run.Config; Phase = 'Inventory' }

            $result.ExitCode | Should -Be 1
            $result.Errors[0] | Should -BeLike "*The usage report 'usage.csv' has no row*"
        }

        It 'exits with 1 when the file is not the usage report' {
            $run = New-RunFolder
            Set-Content -LiteralPath (Join-Path -Path $run.Folder -ChildPath 'usage.csv') -Value 'x'

            $result = Invoke-EntryScript -Parameter @{ ConfigFile = $run.Config; Phase = 'Inventory' }

            $result.ExitCode | Should -Be 1
            $result.Errors[0] | Should -BeLike "*'usage.csv' lacks the column(s): Site Id*"
        }

        It 'reads a date in the format that the settings name' {
            $run = New-RunFolder -Settings "CsvDateFormats = @('dd/MM/yyyy')"
            Write-UsageReport -Path (Join-Path -Path $run.Folder -ChildPath 'usage.csv') -Row @((New-UsageRow @{ 'Report Refresh Date' = '26/10/2026'; 'Last Activity Date' = '30/09/2026' }))

            $result = Invoke-EntryScript -Parameter @{ ConfigFile = $run.Config; Phase = 'Inventory' }

            $result.ExitCode | Should -Be 0
            ($result.Info -join "`n") | Should -BeLike '*refreshed on 2026-10-26*'
        }

        It 'exits with 1 and says which file is missing when the usage report is not there' {
            $run = New-RunFolder
            Remove-Item -LiteralPath (Join-Path -Path $run.Folder -ChildPath 'usage.csv')

            $result = Invoke-EntryScript -Parameter @{ ConfigFile = $run.Config; Phase = 'Inventory' }

            $result.ExitCode | Should -Be 1
            $result.Errors[0] | Should -BeLike '*Inventory.UsageReport*was not found*usage.csv*'
        }
    }

    Context 'As a process of its own' {
        It 'exits with 0 for a valid run' {
            $run = New-RunFolder

            $output = & $script:Pwsh -NoProfile -File $script:Script -ConfigFile $run.Config -Phase Inventory 6>&1 2>&1 | Out-String

            $LASTEXITCODE | Should -Be 0
            $output | Should -BeLike '*the settings of*are valid*'
        }

        It 'exits with 1 and says which file is missing' {
            $missing = Join-Path -Path $TestDrive -ChildPath 'no-such-file.psd1'

            $output = & $script:Pwsh -NoProfile -File $script:Script -ConfigFile $missing -Phase Inventory 2>&1 | Out-String

            $LASTEXITCODE | Should -Be 1
            $output | Should -BeLike '*SPSClassicSunset stopped:*no-such-file.psd1*Nothing was changed in the tenant*'
        }

        It 'exits with a code that is not 0 when a parameter is missing' {
            $null = & $script:Pwsh -NoProfile -NonInteractive -File $script:Script -Phase Inventory 2>&1

            $LASTEXITCODE | Should -Not -Be 0
        }

        It 'exits with a code that is not 0 for a phase that does not exist' {
            $null = & $script:Pwsh -NoProfile -NonInteractive -File $script:Script -ConfigFile 'x.psd1' -Phase Scan 2>&1

            $LASTEXITCODE | Should -Not -Be 0
        }
    }
}

Describe 'Invoke-SPSSunsetInventory' {
    It 'gives the records of the sites that it keeps, for the next steps' {
        $run = New-RunFolder
        Write-UsageReport -Path (Join-Path -Path $run.Folder -ChildPath 'usage.csv') -Row @(
            (New-UsageRow @{ 'Root Web Template' = 'Enterprise Wiki' })
            (New-UsageRow @{ 'Root Web Template' = 'Group' })
        )

        $result = Invoke-SPSSunsetInventory -ConfigFile $run.Config -Now ([datetime]::new(2026, 10, 30, 0, 0, 0, [System.DateTimeKind]::Utc)) -InformationAction SilentlyContinue -WarningAction SilentlyContinue

        @($result.Site) | Should -HaveCount 1
        $result.Site[0].Verdict | Should -BeExactly 'CLASSIC'
        $result.Site[0].DaysSinceLastActivity | Should -Be 30
    }

    It 'gives the tenant, the usage report of the settings and what the report says about itself' {
        $run = New-RunFolder

        $result = Invoke-SPSSunsetInventory -ConfigFile $run.Config -InformationAction SilentlyContinue -WarningAction SilentlyContinue

        $result.TenantName | Should -Be 'contoso'
        $result.UsageReport | Should -Be (Join-Path -Path $run.Folder -ChildPath 'usage.csv')
        $result.RowCount | Should -Be 2
        $result.DeletedRowCount | Should -Be 1
        $result.ReportPeriod | Should -Be 30
        $result.ReportRefreshDate | Should -Be ([datetime]::new(2026, 10, 26, 0, 0, 0, [System.DateTimeKind]::Utc))
    }

    It 'refuses a report that conceals the names, and says how to turn the option off' {
        $run = New-RunFolder
        Write-UsageReport -Path (Join-Path -Path $run.Folder -ChildPath 'usage.csv') -Row @((New-UsageRow @{ 'Site Id' = '00000000-0000-0000-0000-000000000000'; 'Site URL' = '' }))

        { Invoke-SPSSunsetInventory -ConfigFile $run.Config -InformationAction SilentlyContinue } | Should -Throw -ExpectedMessage "*conceals the names*Display concealed user, group, and site names in all reports*next refresh*"
    }

    It 'warns, and reads the report, when a report is old: the limit is the setting MaxReportAgeDays' {
        $run = New-RunFolder
        $now = [datetime]::new(2026, 11, 10, 12, 0, 0, [System.DateTimeKind]::Utc)

        $old = @(Invoke-SPSSunsetInventory -ConfigFile $run.Config -Now $now -InformationAction SilentlyContinue 3>&1 | Where-Object { $_ -is [System.Management.Automation.WarningRecord] })
        $fresh = @(Invoke-SPSSunsetInventory -ConfigFile $run.Config -Now ([datetime]::new(2026, 10, 30, 12, 0, 0, [System.DateTimeKind]::Utc)) -InformationAction SilentlyContinue 3>&1 | Where-Object { $_ -is [System.Management.Automation.WarningRecord] })

        $old | Should -HaveCount 1
        $old[0].Message | Should -BeLike "*'usage.csv' was refreshed on 2026-10-26, 15 days before this run (the limit of MaxReportAgeDays is 7)*"
        $fresh | Should -HaveCount 0
    }

    It 'takes the age that the settings allow' {
        $run = New-RunFolder -Settings 'MaxReportAgeDays = 30'
        $now = [datetime]::new(2026, 11, 10, 12, 0, 0, [System.DateTimeKind]::Utc)

        @(Invoke-SPSSunsetInventory -ConfigFile $run.Config -Now $now -InformationAction SilentlyContinue 3>&1 | Where-Object { $_ -is [System.Management.Automation.WarningRecord] }) | Should -HaveCount 0
    }

    It 'tells that the date and the period are unknown when the report does not state them' {
        $run = New-RunFolder
        $header = @($script:UsageHeader | Where-Object { $_ -notin 'Report Refresh Date', 'Report Period' })
        Write-UsageReport -Path (Join-Path -Path $run.Folder -ChildPath 'usage.csv') -Header $header

        $info = @(Invoke-SPSSunsetInventory -ConfigFile $run.Config -WarningAction SilentlyContinue 6>&1 | Where-Object { $_ -is [System.Management.Automation.InformationRecord] } | ForEach-Object { "$($_.MessageData)" })

        ($info -join "`n") | Should -BeLike '*refreshed on an unknown date, over an unknown period.*'
    }

    It 'stops on a wrong setting, with the message of the settings' {
        $run = New-RunFolder -Settings 'NoSuchSetting = 1'

        { Invoke-SPSSunsetInventory -ConfigFile $run.Config -InformationAction SilentlyContinue } | Should -Throw -ExpectedMessage '*Unknown setting*NoSuchSetting*'
    }
}
