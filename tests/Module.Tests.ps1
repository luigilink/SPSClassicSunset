BeforeAll {
    $script:ModuleRoot = Join-Path -Path $PSScriptRoot -ChildPath '../src/Modules/SPSClassicSunset.Common'
    $script:ManifestPath = Join-Path -Path $script:ModuleRoot -ChildPath 'SPSClassicSunset.Common.psd1'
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
