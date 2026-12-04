BeforeAll {
    $manifest = Join-Path -Path $PSScriptRoot -ChildPath '../src/Modules/SPSClassicSunset.Common/SPSClassicSunset.Common.psd1'
    $script:Module = Import-Module -Name $manifest -Force -PassThru
    $script:WikiFolder = Join-Path -Path $PSScriptRoot -ChildPath '../wiki'
}

Describe 'The generated wiki pages' {
    It 'has a committed <Name> page that matches the schema' -ForEach @(
        @{ Name = 'Configuration'; Generator = 'Get-SPSSunsetConfigurationPage' }
        @{ Name = 'Verdicts'; Generator = 'Get-SPSSunsetVerdictPage' }
        @{ Name = 'Inventory'; Generator = 'Get-SPSSunsetInventoryPage' }
        @{ Name = 'App-Registration'; Generator = 'Get-SPSSunsetAppRegistrationPage' }
    ) {
        $path = Join-Path -Path $script:WikiFolder -ChildPath "$Name.md"
        Test-Path -LiteralPath $path | Should -BeTrue -Because "wiki/$Name.md must exist: run tools/Update-Documentation.ps1"

        $committed = (Get-Content -LiteralPath $path -Raw) -replace "`r`n", "`n"
        $generated = & $script:Module { param($g) & $g } $Generator

        $committed | Should -BeExactly $generated -Because "wiki/$Name.md is out of date: run tools/Update-Documentation.ps1 and commit the result"
    }

    It 'documents every setting of the schema' {
        $page = Get-Content -LiteralPath (Join-Path -Path $script:WikiFolder -ChildPath 'Configuration.md') -Raw
        foreach ($row in @(& $script:Module { Get-SPSSunsetSettingSchema })) {
            $page | Should -Match ([regex]::Escape("``$($row.Name)``")) -Because "the page must document $($row.Name)"
        }
    }

    It 'documents every verdict of the catalog' {
        $page = Get-Content -LiteralPath (Join-Path -Path $script:WikiFolder -ChildPath 'Verdicts.md') -Raw
        foreach ($row in @(& $script:Module { Get-SPSSunsetVerdictCatalog })) {
            $page | Should -Match ([regex]::Escape("``$($row.Verdict)``")) -Because "the page must document $($row.Verdict)"
        }
    }

    It 'documents every template of the catalog' {
        $page = Get-Content -LiteralPath (Join-Path -Path $script:WikiFolder -ChildPath 'Verdicts.md') -Raw
        foreach ($row in @(& $script:Module { Get-SPSSunsetTemplateCatalog })) {
            $page | Should -Match ([regex]::Escape("``$($row.Template)``")) -Because "the page must document $($row.Template)"
        }
    }

    It 'documents every column of the inventory file' {
        $page = Get-Content -LiteralPath (Join-Path -Path $script:WikiFolder -ChildPath 'Inventory.md') -Raw
        foreach ($column in @(& $script:Module { Get-SPSSunsetInventoryColumn })) {
            $page | Should -Match ([regex]::Escape("``$($column.Name)``")) -Because "the page must document the column $($column.Name)"
        }
    }

    It 'documents every permission of the app' {
        $page = Get-Content -LiteralPath (Join-Path -Path $script:WikiFolder -ChildPath 'App-Registration.md') -Raw
        foreach ($row in @(& $script:Module { Get-SPSSunsetAppPermission })) {
            $page | Should -Match ([regex]::Escape("``$($row.Name)``")) -Because "the page must document $($row.Name)"
        }
    }

    It 'is linked from the sidebar and the home page' {
        foreach ($file in '_Sidebar.md', 'Home.md') {
            $text = Get-Content -LiteralPath (Join-Path -Path $script:WikiFolder -ChildPath $file) -Raw
            $text | Should -Match 'Configuration' -Because "$file must link to the Configuration page"
            $text | Should -Match 'Verdicts' -Because "$file must link to the Verdicts page"
            $text | Should -Match 'Inventory' -Because "$file must link to the Inventory page"
            $text | Should -Match 'App-Registration' -Because "$file must link to the App-Registration page"
        }
    }
}
