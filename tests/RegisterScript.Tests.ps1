BeforeAll {
    $script:Script = (Resolve-Path -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath '../src/Register-SPSClassicSunsetApp.ps1')).ProviderPath
    $script:Pwsh = (Get-Process -Id $PID).Path

    # The script is run as a process of its own, and never past the plan: a run that goes on would ask a person to type the tenant, and these tests
    # have nobody to type it. Every case here stops before the question.
    function script:Invoke-RegisterScript {
        param([string[]]$Argument)

        $output = & $script:Pwsh -NoProfile -NonInteractive -File $script:Script @Argument 2>&1 | Out-String
        [PSCustomObject]@{ ExitCode = $LASTEXITCODE; Output = $output }
    }
}

Describe 'Register-SPSClassicSunsetApp.ps1' {
    Context 'What it is' {
        It 'requires PowerShell 7.4, as PnP.PowerShell 3.x does' {
            @(Get-Content -LiteralPath $script:Script | Where-Object { $_ -match '^#Requires' }) | Should -Be @('#Requires -Version 7.4')
        }

        It 'has two parameters of its own, and -WhatIf: there is no kind, no certificate, no folder and no device code to give' {
            $names = @((Get-Command -Name $script:Script).Parameters.Keys | Where-Object { $_ -notin [System.Management.Automation.Cmdlet]::CommonParameters -and $_ -notin [System.Management.Automation.Cmdlet]::OptionalCommonParameters })

            $names | Should -Be @('TenantName', 'ApplicationName')
            (Get-Command -Name $script:Script).Parameters.Keys | Should -Contain 'WhatIf'
        }

        It 'requires the tenant, and nothing else' {
            $parameters = (Get-Command -Name $script:Script).Parameters
            $parameters['TenantName'].Attributes.Mandatory | Should -Contain $true
            $parameters['ApplicationName'].Attributes.Mandatory | Should -Not -Contain $true
        }

        It 'explains itself and its parameters' {
            $help = Get-Help -Name $script:Script -Full

            $help.Synopsis | Should -Not -BeNullOrEmpty
            foreach ($name in 'TenantName', 'ApplicationName') {
                (@($help.parameters.parameter | Where-Object { $_.name -eq $name }).description.Text -join '') | Should -Not -BeNullOrEmpty -Because $name
            }

            @($help.examples.example) | Should -Not -HaveCount 0
        }
    }

    Context 'As a process of its own' {
        It 'shows the plan with -WhatIf, exits with 0, and asks nothing' {
            $result = Invoke-RegisterScript -Argument '-TenantName', 'contoso', '-WhatIf'

            $result.ExitCode | Should -Be 0
            $result.Output | Should -BeLike '*App registration plan (nothing has been changed yet):*Tenant:       contoso (contoso.onmicrosoft.com)*Reports.Read.All*User.Read.All*'
            $result.Output | Should -Not -BeLike '*Type the name of the tenant*'
        }

        It 'shows the plan for a name of app, with a browser window on the domain of the tenant' {
            $result = Invoke-RegisterScript -Argument '-TenantName', 'contoso', '-ApplicationName', 'My.App', '-WhatIf'

            $result.ExitCode | Should -Be 0
            $result.Output | Should -BeLike '*App name:     My.App*a browser window opens on contoso.onmicrosoft.com*'
        }

        It 'does not offer a device code: -DeviceLogin is not a parameter' {
            $null = & $script:Pwsh -NoProfile -NonInteractive -File $script:Script -TenantName contoso -DeviceLogin -WhatIf 2>&1

            $LASTEXITCODE | Should -Not -Be 0
        }

        It 'refuses a Microsoft tenant, in any case, with exit 1 and before it shows a plan: <Tenant>' -ForEach @(@{ Tenant = 'microsoft' }, @{ Tenant = 'MICROSOFTONLINE' }) {
            $result = Invoke-RegisterScript -Argument '-TenantName', $Tenant, '-WhatIf'

            $result.ExitCode | Should -Be 1
            $result.Output | Should -BeLike '*SPSClassicSunset app registration stopped:*is refused*'
            $result.Output | Should -Not -BeLike '*App registration plan*'
        }

        It 'refuses what is not the name of a tenant, with exit 1' {
            $result = Invoke-RegisterScript -Argument '-TenantName', 'https://contoso.sharepoint.com', '-WhatIf'

            $result.ExitCode | Should -Be 1
            $result.Output | Should -BeLike '*stopped:*is not the name of a tenant*'
        }

        It 'refuses a name of app that is not valid, with exit 1' {
            $result = Invoke-RegisterScript -Argument '-TenantName', 'contoso', '-ApplicationName', 'my app', '-WhatIf'

            $result.ExitCode | Should -Be 1
            $result.Output | Should -BeLike '*stopped:*is not a valid name*'
        }

        It 'exits with a code that is not 0 when the tenant is missing' {
            $null = & $script:Pwsh -NoProfile -NonInteractive -File $script:Script -WhatIf 2>&1

            $LASTEXITCODE | Should -Not -Be 0
        }

        It 'refuses a parameter that it does not have: a certificate is not part of this script' {
            $null = & $script:Pwsh -NoProfile -NonInteractive -File $script:Script -TenantName contoso -Kind Certificate -WhatIf 2>&1

            $LASTEXITCODE | Should -Not -Be 0
        }
    }
}
