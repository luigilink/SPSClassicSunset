BeforeAll {
    $script:ModuleRoot = Join-Path -Path $PSScriptRoot -ChildPath '../src/Modules/SPSClassicSunset.Common'
    $script:ManifestPath = Join-Path -Path $script:ModuleRoot -ChildPath 'SPSClassicSunset.Common.psd1'
}

Describe 'The adapters are the only place that reaches the tenant' {
    BeforeAll {
        $script:Files = @(Get-ChildItem -Path $script:ModuleRoot -Filter '*.ps1' -Recurse)
        $script:Tenant = '^(?:[A-Za-z]+-PnP[A-Za-z]*|Connect-[A-Za-z]+|Invoke-RestMethod|Invoke-WebRequest|Invoke-Mg[A-Za-z]*|[A-Za-z]+-Mg[A-Za-z]*)$'

        # The names of the commands that a syntax tree calls. The name of a command that is called with its module (PnP.PowerShell\Remove-PnPSite,
        # Microsoft.PowerShell.Utility\Invoke-RestMethod) is the name of the command without the module: the module is not a way round the checks.
        function script:Get-CommandUseFromAst {
            param([System.Management.Automation.Language.Ast]$Ast)

            $Ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object {
                $name = $_.GetCommandName()
                if ($name) { $name.Substring($name.LastIndexOf('\') + 1) }
            }
        }

        function script:Get-CommandUse {
            param([System.IO.FileInfo]$File)

            Get-CommandUseFromAst -Ast ([System.Management.Automation.Language.Parser]::ParseFile($File.FullName, [ref]$null, [ref]$null))
        }

        function script:Get-CommandUseFromText {
            param([string]$Text)

            Get-CommandUseFromAst -Ast ([System.Management.Automation.Language.Parser]::ParseInput($Text, [ref]$null, [ref]$null))
        }
    }

    It 'sees a command that is called with the name of its module, and in any case: <Text>' -ForEach @(
        @{ Text = 'PnP.PowerShell\Remove-PnPSite -Identity x'; Expected = 'Remove-PnPSite' }
        @{ Text = 'Microsoft.PowerShell.Utility\Invoke-RestMethod -Uri x'; Expected = 'Invoke-RestMethod' }
        @{ Text = '& PnP.PowerShell\Get-PnPTenantSite'; Expected = 'Get-PnPTenantSite' }
        @{ Text = "& 'Microsoft.PowerShell.Utility\Invoke-WebRequest' -Uri x"; Expected = 'Invoke-WebRequest' }
        @{ Text = 'invoke-restmethod -Uri x'; Expected = 'invoke-restmethod' }
        @{ Text = 'Microsoft.Graph.Authentication\Connect-MgGraph'; Expected = 'Connect-MgGraph' }
        @{ Text = 'Get-Item x | PnP.PowerShell\Set-PnPTenantSite'; Expected = 'Set-PnPTenantSite' }
    ) {
        $names = @(Get-CommandUseFromText -Text $Text)

        $names | Should -Contain $Expected
        @($names | Where-Object { $_ -match $script:Tenant }) | Should -Not -HaveCount 0 -Because 'the check must see it'
    }

    It 'does not take a command that does not reach the tenant for one that does: <Text>' -ForEach @(
        @{ Text = 'Get-ChildItem x' }, @{ Text = 'Microsoft.PowerShell.Utility\Write-Information x' }, @{ Text = 'Import-Module PnP.PowerShell' }
    ) {
        @(Get-CommandUseFromText -Text $Text | Where-Object { $_ -match $script:Tenant }) | Should -HaveCount 0
    }

    It 'has no call of Invoke-Expression in the module or the scripts: a command that is built from a text cannot be checked' {
        $all = @($script:Files) + @(Get-ChildItem -Path (Join-Path -Path $PSScriptRoot -ChildPath '../src') -Filter '*.ps1')
        $found = foreach ($file in $all) {
            foreach ($name in Get-CommandUse -File $file) {
                if ($name -in 'Invoke-Expression', 'iex') { "$($file.Name): $name" }
            }
        }

        @($found) | Should -HaveCount 0
    }

    It 'has no function outside Private/Adapters that calls PnP.PowerShell, Microsoft Graph or the web' {
        $offenders = foreach ($file in $script:Files) {
            if ($file.FullName -match '[\\/]Adapters[\\/]') { continue }
            foreach ($name in Get-CommandUse -File $file) {
                if ($name -match $script:Tenant) { "$($file.Name): $name" }
            }
        }

        @($offenders) | Should -HaveCount 0
    }

    It 'calls only the commands that were decided, each one only in the adapter that was decided' {
        # command -> the only adapters that may call it. A command that is not here reaches the tenant without a decision: add it here on purpose, with the
        # feature that needs it. Only Register-PnPEntraIDAppForInteractiveLogin changes a tenant; the others read.
        $allowed = @{
            'Register-PnPEntraIDAppForInteractiveLogin' = @('Register-SPSSunsetEntraApp.ps1')
            'Connect-PnPOnline'                         = @('Open-SPSSunsetTenantSession.ps1')
            'Get-PnPAccessToken'                        = @('Open-SPSSunsetTenantSession.ps1')
            'Disconnect-PnPOnline'                      = @('Open-SPSSunsetTenantSession.ps1', 'Close-SPSSunsetTenantSession.ps1')
            'Invoke-PnPGraphMethod'                     = @('Get-SPSSunsetOwnerAccount.ps1')
            'Invoke-RestMethod'                         = @('Get-SPSSunsetTenantId.ps1')
        }
        $offenders = foreach ($file in $script:Files | Where-Object { $_.FullName -match '[\\/]Adapters[\\/]' }) {
            foreach ($name in Get-CommandUse -File $file | Where-Object { $_ -match $script:Tenant } | Sort-Object -Unique) {
                $key = @($allowed.Keys | Where-Object { [System.String]::Equals($_, $name, [System.StringComparison]::OrdinalIgnoreCase) })
                if ($key.Count -eq 0) { "$($file.Name): $name is not a decided command" }
                elseif ($allowed[$key[0]] -cnotcontains $file.Name) { "$($file.Name): $name may only be called in $($allowed[$key[0]] -join ', ')" }
            }
        }

        @($offenders) | Should -HaveCount 0
    }

    It 'sends a batch to Graph only after the check that it is a read of users, in the same function' {
        $file = $script:Files | Where-Object { $_.Name -eq 'Get-SPSSunsetOwnerAccount.ps1' }
        $names = @(Get-CommandUse -File $file)

        $names | Should -Contain 'Assert-SPSSunsetReadOnlyBatch'
        $names | Should -Contain 'Invoke-PnPGraphMethod'
        [array]::IndexOf($names, 'Assert-SPSSunsetReadOnlyBatch') | Should -BeLessThan ([array]::IndexOf($names, 'Invoke-PnPGraphMethod'))
    }

    It 'reads the public configuration of a domain with a GET, and signs nothing in, in the only function that calls the web' {
        $file = $script:Files | Where-Object { $_.Name -eq 'Get-SPSSunsetTenantId.ps1' }
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$null)
        $calls = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] -and $node.GetCommandName() -eq 'Invoke-RestMethod' }, $true))

        $calls | Should -HaveCount 1
        $calls[0].Extent.Text | Should -Match '-Method Get'
        $calls[0].Extent.Text | Should -Match 'login\.microsoftonline\.com/\$domain/v2\.0/\.well-known/openid-configuration'
    }

    It 'has one function in each adapter, named as its file' {
        foreach ($file in $script:Files | Where-Object { $_.FullName -match '[\\/]Adapters[\\/]' }) {
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$null)
            $functions = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false))

            $functions | Should -HaveCount 1 -Because $file.Name
            $functions[0].Name | Should -BeExactly $file.BaseName
        }
    }

    It 'has no script outside the module that calls PnP.PowerShell or Graph either' {
        foreach ($script in Get-ChildItem -Path (Join-Path -Path $PSScriptRoot -ChildPath '../src') -Filter '*.ps1') {
            @(Get-CommandUse -File $script | Where-Object { $_ -match $script:Tenant }) | Should -HaveCount 0 -Because $script.Name
        }
    }
}

Describe 'SPSClassicSunset.Common module' {
    It 'has a valid manifest' {
        { Test-ModuleManifest -Path $script:ManifestPath -ErrorAction Stop } | Should -Not -Throw
    }

    It 'imports without an error' {
        { Import-Module -Name $script:ManifestPath -Force -ErrorAction Stop } | Should -Not -Throw
    }

    It 'requires PowerShell 7.4' {
        (Import-PowerShellDataFile -Path $script:ManifestPath).PowerShellVersion | Should -Be '7.4'
    }

    It 'has a version that is the one of the last release of the change log: the manifest is the single source of truth' {
        $version = (Import-PowerShellDataFile -Path $script:ManifestPath).ModuleVersion
        $log = Get-Content -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath '../CHANGELOG.md')
        $released = @($log | Where-Object { $_ -match '^## \[(\d+\.\d+\.\d+)\] - \d{4}-\d{2}-\d{2}$' } | ForEach-Object { $Matches[1] })

        $version | Should -Match '\A\d+\.\d+\.\d+\z'
        $released | Should -Not -HaveCount 0
        $version | Should -BeExactly $released[0] -Because 'ModuleVersion changes on a release branch, with the heading of the change log'
    }

    It 'keeps an Unreleased heading above the last release in the change log' {
        $log = Get-Content -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath '../CHANGELOG.md')
        $headings = @($log | Where-Object { $_ -match '^## \[' })

        $headings[0] | Should -BeExactly '## [Unreleased]'
    }
}
