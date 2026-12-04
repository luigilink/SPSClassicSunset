BeforeAll {
    $script:Manifest = Join-Path -Path $PSScriptRoot -ChildPath '../src/Modules/SPSClassicSunset.Common/SPSClassicSunset.Common.psd1'

    # The functions of the module are stubbed inside it, where the adapters look for them, and a stub of a command that changes a tenant is
    # the only way that such a command is ever called by a test: the module is loaded again before each test, so that no stub outlives it.
    function script:Install-Stub {
        param([hashtable]$Stub)

        & $script:Module {
            param($stubs)
            $script:StubLog = [System.Collections.Generic.List[System.String]]::new()
            foreach ($name in $stubs.Keys) {
                Set-Item -Path "function:script:$name" -Value ([scriptblock]::Create($stubs[$name]))
            }
        } $Stub
    }

    function script:Get-StubLog {
        @(& $script:Module { $script:StubLog.ToArray() })
    }

    # The record that Register-PnPEntraIDAppForInteractiveLogin writes, with the things that the tool must never pass on.
    $script:Record = @'
[PSCustomObject]@{ 'AzureAppId/ClientId' = '11111111-2222-3333-4444-555555555555'; 'Certificate Thumbprint' = 'ABCDEF'; 'Certificate Base64Encoded' = 'MIIK-the-private-key' }
'@

    function script:New-Plan {
        param([string]$Tenant = 'contoso', [string]$Name = 'SPSClassicSunset')

        & $script:Module { param($t, $n) Get-SPSSunsetAppPlan -TenantName $t -ApplicationName $n } $Tenant $Name
    }
}

Describe 'The permissions of the app' {
    BeforeEach {
        $script:Module = Import-Module -Name $script:Manifest -Force -PassThru
    }

    BeforeAll {
        $script:Permissions = @(& (Import-Module -Name $script:Manifest -Force -PassThru) { Get-SPSSunsetAppPermission })
    }

    It 'asks for the two read-only permissions of Microsoft Graph that were decided, and nothing else' {
        @($script:Permissions | ForEach-Object { "$($_.Resource) $($_.Name) $($_.Type)" } | Sort-Object) | Should -Be @('Graph Reports.Read.All Delegated', 'Graph User.Read.All Delegated')
    }

    It 'asks only for permissions that read: no write, no full control, no management' {
        foreach ($permission in $script:Permissions) {
            $permission.Name | Should -Match '\.Read(\.All)?\z' -Because $permission.Name
            $permission.Name | Should -Not -Match 'Write|FullControl|Manage|Delete|Send|Create' -Because $permission.Name
        }
    }

    It 'asks only for delegated permissions: the tool acts as the person who signs in' {
        foreach ($permission in $script:Permissions) {
            $permission.Type | Should -BeExactly 'Delegated'
            $permission.Kind | Should -BeExactly 'Interactive'
        }
    }

    It 'says for each permission what it is for, whether it is used yet, and by which feature' {
        foreach ($permission in $script:Permissions) {
            $permission.Reason | Should -Not -BeNullOrEmpty
            $permission.UsedBy | Should -Not -BeNullOrEmpty
            $permission.Status | Should -BeIn 'Planned', 'Used'
        }
    }

    It 'says which permission is used, and by which feature, and which one is only planned' {
        $byName = @{}
        foreach ($permission in $script:Permissions) { $byName[$permission.Name] = $permission }

        $byName['User.Read.All'].Status | Should -BeExactly 'Used'
        $byName['User.Read.All'].UsedBy | Should -BeLike '*Inventory.VerifyOwners*'
        $byName['User.Read.All'].Reason | Should -BeLike '*only GET requests of /users are sent*'
        $byName['Reports.Read.All'].Status | Should -BeExactly 'Planned'
    }

    It 'has no permission twice' {
        @($script:Permissions | Group-Object -Property Name | Where-Object { $_.Count -gt 1 }) | Should -HaveCount 0
    }
}

Describe 'Test-SPSSunsetAppName' {
    BeforeEach {
        $script:Module = Import-Module -Name $script:Manifest -Force -PassThru
    }

    It 'accepts <Name>' -ForEach @(
        @{ Name = 'SPSClassicSunset' }, @{ Name = 'a' }, @{ Name = '1' }, @{ Name = 'My.App-2_x' }, @{ Name = ('a' * 64) }, @{ Name = 'a_' }, @{ Name = 'a-' }
    ) {
        & $script:Module { param($n) Test-SPSSunsetAppName -Name $n } $Name | Should -BeTrue
    }

    It 'refuses <Why>' -ForEach @(
        @{ Why = 'an empty name'; Name = '' }
        @{ Why = 'no name'; Name = $null }
        @{ Why = 'a name of 65 characters'; Name = ('a' * 65) }
        @{ Why = 'a name that starts with a dot'; Name = '.app' }
        @{ Why = 'a name that starts with a dash'; Name = '-app' }
        @{ Why = 'a name that ends with a dot'; Name = 'app.' }
        @{ Why = 'a space'; Name = 'my app' }
        @{ Why = 'a line break at the end'; Name = "app`n" }
        @{ Why = 'a letter that is not ASCII'; Name = 'appé' }
        @{ Why = 'the Kelvin sign'; Name = "app$([char]0x212A)" }
        @{ Why = 'a zero-width space'; Name = "ap$([char]0x200B)p" }
        @{ Why = 'a slash'; Name = 'a/b' }
        @{ Why = 'a quote'; Name = "a'b" }
    ) {
        & $script:Module { param($n) Test-SPSSunsetAppName -Name $n } $Name | Should -BeFalse
    }
}

Describe 'Assert-SPSSunsetAppTarget' {
    BeforeEach {
        $script:Module = Import-Module -Name $script:Manifest -Force -PassThru
    }

    It 'accepts a tenant and a name' {
        { & $script:Module { Assert-SPSSunsetAppTarget -TenantName 'contoso' -ApplicationName 'SPSClassicSunset' } } | Should -Not -Throw
    }

    It 'refuses the tenant <Tenant>, in any case: the tool never runs on a Microsoft tenant' -ForEach @(
        @{ Tenant = 'microsoft' }, @{ Tenant = 'Microsoft' }, @{ Tenant = 'MICROSOFTONLINE' }, @{ Tenant = '  microsoft  ' }
    ) {
        { & $script:Module { param($t) Assert-SPSSunsetAppTarget -TenantName $t -ApplicationName 'SPSClassicSunset' } $Tenant } | Should -Throw -ExpectedMessage '*is refused*Microsoft corporate tenants*'
    }

    It 'refuses a tenant that is not the name of a tenant: <Why>' -ForEach @(
        @{ Why = 'a URL'; Tenant = 'https://contoso.sharepoint.com' }
        @{ Why = 'an address of SharePoint'; Tenant = 'contoso.sharepoint.com' }
        @{ Why = 'an empty name'; Tenant = '' }
        @{ Why = 'a space inside'; Tenant = 'con toso' }
        @{ Why = 'a name that starts with a hyphen'; Tenant = '-contoso' }
    ) {
        { & $script:Module { param($t) Assert-SPSSunsetAppTarget -TenantName $t -ApplicationName 'SPSClassicSunset' } $Tenant } | Should -Throw -ExpectedMessage "*TenantName*is not the name of a tenant*"
    }

    It 'writes the character of a tenant that is not ASCII as \uXXXX: the Kelvin sign is not a k' {
        { & $script:Module { param($t) Assert-SPSSunsetAppTarget -TenantName $t -ApplicationName 'SPSClassicSunset' } "cont$([char]0x212A)so" } | Should -Throw -ExpectedMessage '*cont\u212Aso*'
    }

    It 'refuses a name of app that is not valid, and writes it so that it can be read' {
        { & $script:Module { Assert-SPSSunsetAppTarget -TenantName 'contoso' -ApplicationName 'my app' } } | Should -Throw -ExpectedMessage "*ApplicationName: 'my app' is not a valid name*"
        { & $script:Module { param($n) Assert-SPSSunsetAppTarget -TenantName 'contoso' -ApplicationName $n } "app$([char]0xAD)" } | Should -Throw -ExpectedMessage '*app\u00AD*'
    }
}

Describe 'Get-SPSSunsetAppPlan and Format-SPSSunsetAppPlan' {
    BeforeEach {
        $script:Module = Import-Module -Name $script:Manifest -Force -PassThru
    }

    It 'names the tenant in lowercase and the domain of the sign-in' {
        $plan = New-Plan -Tenant 'Contoso'

        $plan.TenantName | Should -BeExactly 'contoso'
        $plan.TenantDomain | Should -BeExactly 'contoso.onmicrosoft.com'
        $plan.ApplicationName | Should -BeExactly 'SPSClassicSunset'
        $plan.Kind | Should -BeExactly 'Interactive'
    }

    It 'lowercases the tenant the same way under <Culture>, where the capital I is not always the letter i' -ForEach @(@{ Culture = 'tr-TR' }, @{ Culture = 'en-US' }) {
        $previous = [System.Globalization.CultureInfo]::CurrentCulture
        try {
            [System.Globalization.CultureInfo]::CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo($Culture)

            (New-Plan -Tenant 'KIWI-IKI').TenantName | Should -BeExactly 'kiwi-iki'
        }
        finally {
            [System.Globalization.CultureInfo]::CurrentCulture = $previous
        }
    }

    It 'signs in with a browser window, which goes to the domain of the tenant: there is no other sign-in' {
        (New-Plan).SignIn | Should -BeExactly 'Browser'
    }

    It 'plans the permissions of the table' {
        @((New-Plan).Permissions | ForEach-Object { $_.Name }) | Should -Be @('Reports.Read.All', 'User.Read.All')
    }

    It 'says first that nothing has been changed, and says each permission with its reason' {
        $plan = New-Plan
        $lines = @(& $script:Module { param($p) Format-SPSSunsetAppPlan -Plan $p } $plan)

        $lines[0] | Should -BeExactly 'App registration plan (nothing has been changed yet):'
        $text = $lines -join "`n"
        $text | Should -BeLike '*Tenant:       contoso (contoso.onmicrosoft.com)*'
        $text | Should -BeLike '*App name:     SPSClassicSunset*'
        foreach ($permission in $plan.Permissions) {
            $text | Should -BeLike "*$($permission.Resource) $($permission.Name) ($($permission.Status): $($permission.UsedBy)): $($permission.Reason)*"
        }

        $text | Should -BeLike '*read-only*'
        $text | Should -BeLike '*no permission lets the tool change anything in the tenant*'
        $text | Should -BeLike '*no certificate and no key to keep*'
        $text | Should -BeLike '*Grant admin consent*'
    }

    It 'says that a browser window opens on the domain of the tenant, and that an account of that tenant signs in' {
        (@(& $script:Module { param($p) Format-SPSSunsetAppPlan -Plan $p } (New-Plan)) -join "`n") | Should -BeLike '*Sign-in:      a browser window opens on contoso.onmicrosoft.com*Sign in with an account of that tenant*'
    }

    It 'does not offer a device code, which is not tied to the tenant that was typed' {
        (@(& $script:Module { param($p) Format-SPSSunsetAppPlan -Plan $p } (New-Plan)) -join "`n") | Should -Not -BeLike '*device code*'
        (& $script:Module { (Get-Command Get-SPSSunsetAppPlan).Parameters.Keys }) | Should -Not -Contain 'DeviceLogin'
        (& $script:Module { (Get-Command Register-SPSSunsetApp).Parameters.Keys }) | Should -Not -Contain 'DeviceLogin'
    }
}

Describe 'Confirm-SPSSunsetAppRegistration' {
    BeforeEach {
        $script:Module = Import-Module -Name $script:Manifest -Force -PassThru
    }

    It 'stops before it asks when the input is redirected, so that a script cannot confirm' {
        Install-Stub -Stub @{
            'Test-SPSSunsetInputRedirected' = '$true'
            'Read-Host'                     = '$script:StubLog.Add("asked"); "contoso"'
        }

        { & $script:Module { param($p) Confirm-SPSSunsetAppRegistration -Plan $p } (New-Plan) } | Should -Throw -ExpectedMessage '*input is redirected*not registered*Nothing was changed*'
        Get-StubLog | Should -HaveCount 0
    }

    It 'goes on when the tenant is typed: <Typed>' -ForEach @(
        @{ Typed = 'contoso' }, @{ Typed = 'CONTOSO' }, @{ Typed = '  Contoso  ' }
    ) {
        Install-Stub -Stub @{
            'Test-SPSSunsetInputRedirected' = '$false'
            'Read-Host'                     = ('"{0}"' -f $Typed)
        }

        { & $script:Module { param($p) Confirm-SPSSunsetAppRegistration -Plan $p } (New-Plan) } | Should -Not -Throw
    }

    It 'stops when something else is typed: <Typed>' -ForEach @(
        @{ Typed = 'fabrikam' }, @{ Typed = 'yes' }, @{ Typed = 'y' }, @{ Typed = '' }, @{ Typed = 'contoso.onmicrosoft.com' }, @{ Typed = 'contos0' }
    ) {
        Install-Stub -Stub @{
            'Test-SPSSunsetInputRedirected' = '$false'
            'Read-Host'                     = ('"{0}"' -f $Typed)
        }

        { & $script:Module { param($p) Confirm-SPSSunsetAppRegistration -Plan $p } (New-Plan) } | Should -Throw -ExpectedMessage '*does not match the tenant (contoso)*Nothing was changed*'
    }

    It 'says in the question what is registered: the app, the tenant, and every permission' {
        Install-Stub -Stub @{
            'Test-SPSSunsetInputRedirected' = '$false'
            'Read-Host'                     = 'param($Prompt) $script:StubLog.Add($Prompt); "contoso"'
        }

        & $script:Module { param($p) Confirm-SPSSunsetAppRegistration -Plan $p } (New-Plan)

        (@(Get-StubLog))[0] | Should -BeLike "Register the app 'SPSClassicSunset' (Interactive) in the tenant contoso, with the permissions Graph Reports.Read.All, Graph User.Read.All. Type the name of the tenant to go on"
    }
}

Describe 'Get-SPSSunsetAppFailureKind' {
    BeforeEach {
        $script:Module = Import-Module -Name $script:Manifest -Force -PassThru
    }

    It 'tells <Kind> from <Why>' -ForEach @(
        @{ Kind = 'AppExists'; Why = 'a name that is taken'; Message = "The application with name 'SPSClassicSunset' already exists." }
        @{ Kind = 'Forbidden'; Why = 'a refusal of Graph'; Message = 'Authorization_RequestDenied: Insufficient privileges to complete the operation.' }
        @{ Kind = 'Forbidden'; Why = 'a forbidden status'; Message = 'Response status code does not indicate success: 403 (Forbidden).' }
        @{ Kind = 'Forbidden'; Why = 'an error code'; Message = '{"error":{"code":"Forbidden","message":"x"}}' }
        @{ Kind = 'Consent'; Why = 'an error of the sign-in'; Message = 'AADSTS65001: The user or administrator has not consented to use the application.' }
        @{ Kind = 'Unknown'; Why = 'anything else'; Message = 'The network went away.' }
        @{ Kind = 'Unknown'; Why = 'nothing'; Message = '' }
        @{ Kind = 'AppExists'; Why = 'a message that says both: the first one wins'; Message = "The application with name 'x' already exists. AADSTS70000" }
    ) {
        & $script:Module { param($m) Get-SPSSunsetAppFailureKind -Message $m } $Message | Should -BeExactly $Kind
    }

    It 'says what to do after <Kind>' -ForEach @(
        @{ Kind = 'AppExists'; Like = "*An application named 'SPSClassicSunset' already exists in this tenant, so nothing was created*another name*-ApplicationName*" }
        @{ Kind = 'Forbidden'; Like = "*Microsoft Graph refused your account (denied)*does not prove it*'SPSClassicSunset'*" }
        @{ Kind = 'Consent'; Like = "*stopped at the sign-in or at the consent: denied*may have been created*ask an Application Administrator*to grant the admin consent*contoso.onmicrosoft.com/adminconsent?client_id=*" }
        @{ Kind = 'Unknown'; Like = "*stopped: denied*may or may not exist*delete it before you run the script again*" }
    ) {
        $text = & $script:Module { param($k, $p) Format-SPSSunsetAppFailure -Kind $k -Message 'denied.' -Plan $p } $Kind (New-Plan)

        $text | Should -BeLike $Like
    }
}

Describe 'Register-SPSSunsetEntraApp, the adapter that changes the tenant' {
    BeforeEach {
        $script:Module = Import-Module -Name $script:Manifest -Force -PassThru
    }

    BeforeEach {
        Install-Stub -Stub @{
            'Assert-SPSSunsetPnPModule'                    = '$script:StubLog.Add("module")'
            'Register-PnPEntraIDAppForInteractiveLogin'    = ('param([string]$ApplicationName, [string]$Tenant, [string[]]$GraphDelegatePermissions, [switch]$DeviceLogin) $script:StubLog.Add(("register {0}|{1}|{2}|{3}" -f $ApplicationName, $Tenant, ($GraphDelegatePermissions -join ","), (($PSBoundParameters.Keys | Where-Object { $_ -ne "ErrorAction" } | Sort-Object) -join ","))); ' + $script:Record)
        }
    }

    It 'gives the client ID, and nothing else of what the cmdlet reported: not the thumbprint, and never the private key' {
        $result = & $script:Module { param($p) Register-SPSSunsetEntraApp -Plan $p } (New-Plan)

        $result.ClientId | Should -BeExactly '11111111-2222-3333-4444-555555555555'
        @($result.PSObject.Properties.Name) | Should -Be @('ClientId')
        ($result | ConvertTo-Json -Compress) | Should -Not -Match 'MIIK|ABCDEF|Base64'
    }

    It 'sends the cmdlet exactly the plan of the tool: the name, the domain and the two permissions' {
        $null = & $script:Module { param($p) Register-SPSSunsetEntraApp -Plan $p } (New-Plan -Tenant 'Contoso' -Name 'My.App')

        @(Get-StubLog) | Should -Be @('module', 'register My.App|contoso.onmicrosoft.com|Reports.Read.All,User.Read.All|ApplicationName,GraphDelegatePermissions,Tenant')
    }

    It 'never gives the cmdlet a device login: only the name, the domain and the permissions go to it' {
        $null = & $script:Module { param($p) Register-SPSSunsetEntraApp -Plan $p } (New-Plan)

        (@(Get-StubLog))[1] | Should -Not -BeLike '*DeviceLogin*'
    }

    It 'refuses a plan whose sign-in is not Browser, and calls nothing, whatever the rest of the plan: <Written>' -ForEach @(
        @{ Written = 'DeviceCode' }, @{ Written = 'DeviceCod' }, @{ Written = 'browser' }, @{ Written = 'Browse' }, @{ Written = '' }, @{ Written = $null }, @{ Written = "Browser$([char]0x200B)" }
    ) {
        $plan = New-Plan
        $plan.SignIn = $Written

        { & $script:Module { param($p) Register-SPSSunsetEntraApp -Plan $p } $plan } | Should -Throw -ExpectedMessage '*sign-in of the plan is*the only one that the tool uses is Browser*nothing was registered*'
        Get-StubLog | Should -HaveCount 0
    }

    It 'writes a sign-in that is not Browser so that a hidden character can be read' {
        $plan = New-Plan
        $plan.SignIn = "Browser$([char]0x200B)"

        { & $script:Module { param($p) Register-SPSSunsetEntraApp -Plan $p } $plan } | Should -Throw -ExpectedMessage '*Browser\u200B*'
    }

    It 'does not register anything with -WhatIf' {
        $result = & $script:Module { param($p) Register-SPSSunsetEntraApp -Plan $p -WhatIf } (New-Plan)

        $result | Should -BeNullOrEmpty
        Get-StubLog | Should -Not -Contain 'register'
        @(Get-StubLog | Where-Object { $_ -like 'register*' }) | Should -HaveCount 0
    }

    It 'gives nothing when the cmdlet reported nothing: the sign-in was cancelled' {
        Install-Stub -Stub @{ 'Register-PnPEntraIDAppForInteractiveLogin' = '$script:StubLog.Add("register")' }

        (& $script:Module { param($p) Register-SPSSunsetEntraApp -Plan $p } (New-Plan)) | Should -BeNullOrEmpty
    }

    It 'refuses a client ID that is not one: <Value>' -ForEach @(
        @{ Value = 'not-a-guid' }, @{ Value = '00000000-0000-0000-0000-000000000000' }, @{ Value = '' }
    ) {
        Install-Stub -Stub @{ 'Register-PnPEntraIDAppForInteractiveLogin' = ('[PSCustomObject]@{{ ''AzureAppId/ClientId'' = ''{0}'' }}' -f $Value) }

        { & $script:Module { param($p) Register-SPSSunsetEntraApp -Plan $p } (New-Plan) } | Should -Throw -ExpectedMessage '*unexpected result*is not the client ID of an app*'
    }

    It 'refuses a tenant that the tool refuses, whatever the plan says, before it calls anything: <Tenant>' -ForEach @(@{ Tenant = 'microsoft' }, @{ Tenant = 'MicrosoftOnline' }) {
        $plan = [PSCustomObject]@{ TenantName = $Tenant; TenantDomain = "$Tenant.onmicrosoft.com"; ApplicationName = 'SPSClassicSunset'; Kind = 'Interactive'; SignIn = 'Browser'; Permissions = (New-Plan).Permissions }

        { & $script:Module { param($p) Register-SPSSunsetEntraApp -Plan $p } $plan } | Should -Throw -ExpectedMessage '*is refused*'
        Get-StubLog | Should -HaveCount 0
    }

    It 'refuses a plan that is not the plan of the tool, and calls nothing: <Why>' -ForEach @(
        @{ Why = 'another domain'; Change = { param($p) $p.TenantDomain = 'fabrikam.onmicrosoft.com' } }
        @{ Why = 'a permission that is added'; Change = { param($p) $p.Permissions = @($p.Permissions) + [PSCustomObject]@{ Resource = 'Graph'; Name = 'Directory.ReadWrite.All'; Type = 'Delegated' } } }
        @{ Why = 'a permission that is changed'; Change = { param($p) $p.Permissions = @([PSCustomObject]@{ Resource = 'Graph'; Name = 'Sites.FullControl.All'; Type = 'Application' }) } }
        @{ Why = 'a permission that is missing'; Change = { param($p) $p.Permissions = @($p.Permissions | Select-Object -First 1) } }
        @{ Why = 'another kind'; Change = { param($p) $p.Kind = 'Certificate' } }
    ) {
        $plan = New-Plan
        & $Change $plan

        { & $script:Module { param($p) Register-SPSSunsetEntraApp -Plan $p } $plan } | Should -Throw -ExpectedMessage '*is not the plan of the tenant*nothing was registered*'
        Get-StubLog | Should -HaveCount 0
    }

    It 'builds what it sends from its own plan, not from the one that it was given: another name in the plan does not reach the cmdlet' {
        $plan = New-Plan
        $plan | Add-Member -NotePropertyName Extra -NotePropertyValue 'x'

        $null = & $script:Module { param($p) Register-SPSSunsetEntraApp -Plan $p } $plan

        (@(Get-StubLog))[1] | Should -BeLike 'register SPSClassicSunset|contoso.onmicrosoft.com|*'
    }

    It 'does not pass on what the cmdlet writes on its streams' {
        Install-Stub -Stub @{ 'Register-PnPEntraIDAppForInteractiveLogin' = ('Write-Warning "token=SECRET"; Write-Verbose "token=SECRET" -Verbose; Write-Information "token=SECRET" -InformationAction Continue; ' + $script:Record) }

        $output = @(& $script:Module { param($p) Register-SPSSunsetEntraApp -Plan $p } (New-Plan) 3>&1 4>&1 5>&1 6>&1)

        ($output | Out-String) | Should -Not -Match 'SECRET'
    }

    It 'tells the message of a failure, and takes the original record out of $Error' {
        Install-Stub -Stub @{ 'Register-PnPEntraIDAppForInteractiveLogin' = 'throw "The application with name SPSClassicSunset already exists."' }
        $before = $global:Error.Count

        { & $script:Module { param($p) Register-SPSSunsetEntraApp -Plan $p } (New-Plan) } | Should -Throw -ExpectedMessage '*already exists*'
        @($global:Error | Where-Object { $_.Exception.Message -like '*already exists*' -and $_.Exception.GetType().Name -eq 'RuntimeException' -and $_.InvocationInfo.MyCommand.Name -eq 'Register-PnPEntraIDAppForInteractiveLogin' }) | Should -HaveCount 0
        $global:Error.Count | Should -BeLessOrEqual ($before + 2)
    }
}

Describe 'Register-SPSSunsetApp' {
    BeforeEach {
        $script:Module = Import-Module -Name $script:Manifest -Force -PassThru
    }

    BeforeEach {
        Install-Stub -Stub @{
            'Assert-SPSSunsetPnPModule'                 = '$script:StubLog.Add("module")'
            'Test-SPSSunsetInputRedirected'             = '$false'
            'Read-Host'                                 = '$script:StubLog.Add("typed"); "contoso"'
            'Register-PnPEntraIDAppForInteractiveLogin' = ('$script:StubLog.Add("register"); ' + $script:Record)
        }
    }

    It 'shows the plan and stops with -WhatIf: nothing is asked, nothing is registered' {
        $output = @(& $script:Module { Register-SPSSunsetApp -TenantName 'contoso' -WhatIf } 6>&1)
        $text = ($output | Where-Object { $_ -is [System.Management.Automation.InformationRecord] } | ForEach-Object { "$($_.MessageData)" }) -join "`n"

        $text | Should -BeLike '*App registration plan (nothing has been changed yet):*Graph Reports.Read.All*Graph User.Read.All*'
        Get-StubLog | Should -HaveCount 0
    }

    It 'asks for the tenant, registers the app, and says what to put in the settings' {
        $output = @(& $script:Module { Register-SPSSunsetApp -TenantName 'Contoso' } 6>&1)
        $result = $output | Where-Object { $_ -isnot [System.Management.Automation.InformationRecord] } | Select-Object -Last 1
        $text = ($output | Where-Object { $_ -is [System.Management.Automation.InformationRecord] } | ForEach-Object { "$($_.MessageData)" }) -join "`n"

        $result.TenantName | Should -BeExactly 'contoso'
        $result.ApplicationName | Should -BeExactly 'SPSClassicSunset'
        $result.ClientId | Should -BeExactly '11111111-2222-3333-4444-555555555555'
        @(Get-StubLog) | Should -Be @('module', 'typed', 'module', 'register')
        $text | Should -BeLike "*The app 'SPSClassicSunset' is registered in the tenant contoso, and the consent was given.*TenantName = 'contoso'*ClientId   = '11111111-2222-3333-4444-555555555555'*"
        $text | Should -Not -Match 'MIIK|ABCDEF|Base64'
    }

    It 'checks the tenant and the name before it shows anything: <Why>' -ForEach @(
        @{ Why = 'a Microsoft tenant'; Tenant = 'microsoft'; Name = 'SPSClassicSunset'; Message = '*is refused*' }
        @{ Why = 'a URL'; Tenant = 'https://contoso.sharepoint.com'; Name = 'SPSClassicSunset'; Message = '*is not the name of a tenant*' }
        @{ Why = 'a name of app that is not valid'; Tenant = 'contoso'; Name = 'my app'; Message = '*is not a valid name*' }
    ) {
        { & $script:Module { param($t, $n) Register-SPSSunsetApp -TenantName $t -ApplicationName $n -InformationAction SilentlyContinue } $Tenant $Name } | Should -Throw -ExpectedMessage $Message
        Get-StubLog | Should -HaveCount 0
    }

    It 'stops before the registration when the input is redirected' {
        Install-Stub -Stub @{ 'Test-SPSSunsetInputRedirected' = '$true' }

        { & $script:Module { Register-SPSSunsetApp -TenantName 'contoso' -InformationAction SilentlyContinue } } | Should -Throw -ExpectedMessage '*input is redirected*'
        Get-StubLog | Should -Not -Contain 'register'
    }

    It 'stops before the registration when another tenant is typed' {
        Install-Stub -Stub @{ 'Read-Host' = '$script:StubLog.Add("typed"); "fabrikam"' }

        { & $script:Module { Register-SPSSunsetApp -TenantName 'contoso' -InformationAction SilentlyContinue } } | Should -Throw -ExpectedMessage '*does not match the tenant*'
        Get-StubLog | Should -Not -Contain 'register'
    }

    It 'stops before the confirmation when PnP.PowerShell is not there' {
        Install-Stub -Stub @{ 'Assert-SPSSunsetPnPModule' = 'throw "PnP.PowerShell is not installed."' }

        { & $script:Module { Register-SPSSunsetApp -TenantName 'contoso' -InformationAction SilentlyContinue } } | Should -Throw -ExpectedMessage '*PnP.PowerShell is not installed*'
        Get-StubLog | Should -HaveCount 0
    }

    It 'says what became of the app when the registration fails: <Kind>' -ForEach @(
        @{ Kind = 'AppExists'; Error = "The application with name SPSClassicSunset already exists."; Like = '*already exists in this tenant, so nothing was created*' }
        @{ Kind = 'Forbidden'; Error = 'Authorization_RequestDenied'; Like = "*Microsoft Graph refused your account*look for an app named 'SPSClassicSunset'*" }
        @{ Kind = 'Consent'; Error = 'AADSTS65001: no consent'; Like = '*stopped at the sign-in or at the consent*may have been created*' }
        @{ Kind = 'Unknown'; Error = 'the network went away'; Like = '*may or may not exist in the tenant*' }
    ) {
        Install-Stub -Stub @{ 'Register-PnPEntraIDAppForInteractiveLogin' = ('throw "{0}"' -f $Error) }

        { & $script:Module { Register-SPSSunsetApp -TenantName 'contoso' -InformationAction SilentlyContinue } } | Should -Throw -ExpectedMessage $Like
    }

    It 'says that nothing came back when the sign-in is cancelled' {
        Install-Stub -Stub @{ 'Register-PnPEntraIDAppForInteractiveLogin' = '$script:StubLog.Add("register")' }

        { & $script:Module { Register-SPSSunsetApp -TenantName 'contoso' -InformationAction SilentlyContinue } } | Should -Throw -ExpectedMessage "*gave nothing back*sign-in was cancelled*look for an app named 'SPSClassicSunset'*"
    }

    It 'uses the name that it is given' {
        Install-Stub -Stub @{ 'Register-PnPEntraIDAppForInteractiveLogin' = ('param([string]$ApplicationName) $script:StubLog.Add("register $ApplicationName"); ' + $script:Record) }

        $result = & $script:Module { Register-SPSSunsetApp -TenantName 'contoso' -ApplicationName 'Other.Name' -InformationAction SilentlyContinue }

        $result.ApplicationName | Should -BeExactly 'Other.Name'
        Get-StubLog | Should -Contain 'register Other.Name'
    }
}

Describe 'Format-SPSSunsetAppResult' {
    BeforeEach {
        $script:Module = Import-Module -Name $script:Manifest -Force -PassThru
    }

    It 'says the lines for the settings file, and that no secret was written' {
        $plan = New-Plan
        $result = [PSCustomObject]@{ ClientId = '11111111-2222-3333-4444-555555555555' }
        $text = (@(& $script:Module { param($p, $r) Format-SPSSunsetAppResult -Plan $p -Result $r } $plan $result)) -join "`n"

        $text | Should -BeLike "*TenantName = 'contoso'*ClientId   = '11111111-2222-3333-4444-555555555555'*"
        $text | Should -BeLike '*uses the ClientId only when Inventory.VerifyOwners is $true*signs in nowhere*'
        $text | Should -BeLike '*no key to keep*'
    }
}
