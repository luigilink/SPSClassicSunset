BeforeAll {
    $script:Manifest = Join-Path -Path $PSScriptRoot -ChildPath '../src/Modules/SPSClassicSunset.Common/SPSClassicSunset.Common.psd1'

    # Get-Module and Import-Module are replaced inside the module, so that the check is tested with the modules that a machine can have, without
    # PnP.PowerShell and without touching the session. A fake module is an object with a name and a version, as Get-Module gives.
    function script:Install-ModuleStub {
        param([object[]]$Loaded = @(), [object[]]$Available = @(), [object[]]$LoadedAfterImport = $null)

        & $script:Module {
            param($loaded, $available, $afterImport)
            $script:Fake = @{ Loaded = @($loaded); Available = @($available); AfterImport = $afterImport; Imported = 0 }
            function script:Get-Module {
                param([string]$Name, [switch]$ListAvailable)
                if ($ListAvailable) { return @($script:Fake.Available) }
                @($script:Fake.Loaded)
            }
            function script:Import-Module {
                param([string]$Name, [version]$MinimumVersion, $ErrorAction)
                $script:Fake.Imported++
                if ($null -ne $script:Fake.AfterImport) { $script:Fake.Loaded = @($script:Fake.AfterImport) }
            }
        } $Loaded $Available $LoadedAfterImport
    }

    function script:New-FakeModule {
        param([string]$Name = 'PnP.PowerShell', [string]$Version)

        [PSCustomObject]@{ Name = $Name; Version = [version]$Version }
    }

    function script:Invoke-Assert {
        & $script:Module { Assert-SPSSunsetPnPModule }
    }

    function script:Get-ImportCount {
        & $script:Module { $script:Fake.Imported }
    }
}

Describe 'Assert-SPSSunsetPnPModule' {
    BeforeEach {
        $script:Module = Import-Module -Name $script:Manifest -Force -PassThru
    }

    It 'stops and says how to install it when it is not installed' {
        Install-ModuleStub

        { Invoke-Assert } | Should -Throw -ExpectedMessage '*PnP.PowerShell is not installed*Install-Module -Name PnP.PowerShell*'
        Get-ImportCount | Should -Be 0
    }

    It 'refuses a version that is installed and too old, without loading it: <Version>' -ForEach @(@{ Version = '2.12.0' }, @{ Version = '1.0.0' }, @{ Version = '2.99.99' }) {
        Install-ModuleStub -Available @(New-FakeModule -Version $Version)

        { Invoke-Assert } | Should -Throw -ExpectedMessage "*PnP.PowerShell $Version is too old*Update-Module*"
        Get-ImportCount | Should -Be 0
    }

    It 'loads a version that is installed and recent enough: <Version>' -ForEach @(@{ Version = '3.0.0' }, @{ Version = '3.4.1' }, @{ Version = '4.1.0' }) {
        Install-ModuleStub -Available @(New-FakeModule -Version $Version) -LoadedAfterImport @(New-FakeModule -Version $Version)

        { Invoke-Assert } | Should -Not -Throw
        Get-ImportCount | Should -Be 1
    }

    It 'uses the highest version that is installed, not the first one that it finds' {
        Install-ModuleStub -Available @((New-FakeModule -Version '2.12.0'), (New-FakeModule -Version '3.4.1')) -LoadedAfterImport @(New-FakeModule -Version '3.4.1')

        { Invoke-Assert } | Should -Not -Throw
    }

    It 'reads the version of PnP.PowerShell, not the one of the helper module that comes with it: the regression of the first live run' {
        # Import-Module -PassThru gives RegisterPnPAssemblyResolver 0.0 and PnP.PowerShell 3.4.1 together, and the check read "0.0 3.4.1" as the version.
        Install-ModuleStub -Available @(New-FakeModule -Version '3.4.1') -LoadedAfterImport @((New-FakeModule -Name 'RegisterPnPAssemblyResolver' -Version '0.0'), (New-FakeModule -Version '3.4.1'))

        { Invoke-Assert } | Should -Not -Throw
    }

    It 'accepts a module that is already loaded, whatever the order of the modules that carry the name: <Order>' -ForEach @(
        @{ Order = 'the helper first'; Loaded = @('0.0', '3.4.1') }
        @{ Order = 'the helper last'; Loaded = @('3.4.1', '0.0') }
        @{ Order = 'one module'; Loaded = @('3.4.1') }
        @{ Order = 'exactly the minimum'; Loaded = @('3.0.0') }
    ) {
        Install-ModuleStub -Loaded @($Loaded | ForEach-Object { New-FakeModule -Version $_ })

        { Invoke-Assert } | Should -Not -Throw
        Get-ImportCount | Should -Be 0 -Because 'a module that is loaded is used as it is'
    }

    It 'refuses a module that is already loaded and too old, and says to start a new session' {
        Install-ModuleStub -Loaded @(New-FakeModule -Version '2.12.0')

        { Invoke-Assert } | Should -Throw -ExpectedMessage '*PnP.PowerShell 2.12.0 is loaded*needs version 3.0.0 or later*new PowerShell session*'
        Get-ImportCount | Should -Be 0
    }

    It 'refuses when every module that is loaded is too old, helper included' {
        Install-ModuleStub -Loaded @((New-FakeModule -Version '0.0'), (New-FakeModule -Version '2.12.0'))

        { Invoke-Assert } | Should -Throw -ExpectedMessage '*PnP.PowerShell 2.12.0 is loaded*'
    }

    It 'says that it could not be loaded when nothing is loaded after the import' {
        Install-ModuleStub -Available @(New-FakeModule -Version '3.4.1') -LoadedAfterImport @()

        { Invoke-Assert } | Should -Throw -ExpectedMessage '*could not be loaded*'
    }
}
