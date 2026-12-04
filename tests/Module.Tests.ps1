BeforeAll {
    $script:ModuleRoot = Join-Path -Path $PSScriptRoot -ChildPath '../src/Modules/SPSClassicSunset.Common'
    $script:ManifestPath = Join-Path -Path $script:ModuleRoot -ChildPath 'SPSClassicSunset.Common.psd1'
}

Describe 'The adapters are the only place that reaches the tenant' {
    BeforeAll {
        $script:Files = @(Get-ChildItem -Path $script:ModuleRoot -Filter '*.ps1' -Recurse)
        $script:Tenant = '^(?:[A-Za-z]+-PnP[A-Za-z]*|Connect-[A-Za-z]+|Invoke-RestMethod|Invoke-WebRequest|Invoke-Mg[A-Za-z]*|[A-Za-z]+-Mg[A-Za-z]*)$'

        function script:Get-CommandUse {
            param([System.IO.FileInfo]$File)

            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($File.FullName, [ref]$null, [ref]$errors)
            $ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() } | Where-Object { $_ }
        }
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

    It 'calls only one command that changes a tenant, and it is the one that registers the app' {
        $allowed = @('Register-PnPEntraIDAppForInteractiveLogin')
        $used = foreach ($file in $script:Files | Where-Object { $_.FullName -match '[\\/]Adapters[\\/]' }) {
            foreach ($name in Get-CommandUse -File $file) {
                if ($name -match $script:Tenant) { $name }
            }
        }

        @($used | Sort-Object -Unique | Where-Object { $_ -notin $allowed }) | Should -HaveCount 0 -Because 'a command that is not in this list reaches the tenant: add it here on purpose, with the feature that needs it'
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

    It 'keeps the version at 0.0.0 until a release' {
        (Import-PowerShellDataFile -Path $script:ManifestPath).ModuleVersion | Should -Be '0.0.0'
    }
}
