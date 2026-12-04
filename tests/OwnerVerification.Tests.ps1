BeforeAll {
    $manifest = Join-Path -Path $PSScriptRoot -ChildPath '../src/Modules/SPSClassicSunset.Common/SPSClassicSunset.Common.psd1'
    $script:Manifest = $manifest
    . (Join-Path -Path $PSScriptRoot -ChildPath 'Helpers/UsageReport.ps1')

    function script:New-Body {
        param([hashtable]$Override = @{})

        $values = [ordered]@{ id = '11111111-2222-3333-4444-555555555555'; userPrincipalName = 'alex@contoso.com'; accountEnabled = $true; userType = 'Member'; mail = 'Alex.Example@Contoso.com'; displayName = 'Alex Example'; assignedLicenses = @(@{ skuId = 'x' }) }
        foreach ($key in $Override.Keys) { $values[$key] = $Override[$key] }
        [PSCustomObject]$values
    }

    function script:Get-Check {
        param([int]$Status = 200, $Body = (New-Body))

        & $script:Module { param($s, $b) Get-SPSSunsetOwnerVerification -Status $s -Body $b } $Status $Body
    }

    # The stubs live in the module, where the adapters are looked up, and the module is loaded again before each test so that none outlives it.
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

    function script:Get-StubLog { @(& $script:Module { $script:StubLog.ToArray() }) }
}

Describe 'Get-SPSSunsetOwnerVerification' {
    BeforeEach { $script:Module = Import-Module -Name $script:Manifest -Force -PassThru }

    It 'verifies an account that exists, is enabled, is a member and has a mail address, and gives the address in lowercase' {
        $check = Get-Check

        $check.Status | Should -BeExactly 'Verified'
        $check.Mailable | Should -BeTrue
        $check.Mail | Should -BeExactly 'alex.example@contoso.com'
        $check.Enabled | Should -BeTrue
        $check.UserType | Should -BeExactly 'Member'
        $check.Licensed | Should -BeTrue
    }

    It 'says that an account is <Status>, and that it cannot be written to: <Name>' -ForEach @(
        @{ Name = 'gone'; Status = 'NotFound'; Call = { Get-Check -Status 404 -Body $null } }
        @{ Name = 'a guest'; Status = 'Guest'; Call = { Get-Check -Body (New-Body @{ userType = 'Guest' }) } }
        @{ Name = 'a guest written in another case'; Status = 'Guest'; Call = { Get-Check -Body (New-Body @{ userType = 'guest' }) } }
        @{ Name = 'disabled'; Status = 'Disabled'; Call = { Get-Check -Body (New-Body @{ accountEnabled = $false }) } }
        @{ Name = 'a guest that is also disabled: the guest comes first'; Status = 'Guest'; Call = { Get-Check -Body (New-Body @{ userType = 'Guest'; accountEnabled = $false }) } }
        @{ Name = 'without a mail address'; Status = 'NoMail'; Call = { Get-Check -Body (New-Body @{ mail = $null }) } }
        @{ Name = 'with an empty mail address'; Status = 'NoMail'; Call = { Get-Check -Body (New-Body @{ mail = '  ' }) } }
        @{ Name = 'with a mail address that is not valid'; Status = 'NoMail'; Call = { Get-Check -Body (New-Body @{ mail = 'alex@contoso' }) } }
        @{ Name = 'with a mail address that has a hidden character'; Status = 'NoMail'; Call = { Get-Check -Body (New-Body @{ mail = "alex$([char]0x200B)@contoso.com" }) } }
        @{ Name = 'with two mail addresses'; Status = 'NoMail'; Call = { Get-Check -Body (New-Body @{ mail = 'a@contoso.com;b@contoso.com' }) } }
    ) {
        $check = & $Call

        $check.Status | Should -BeExactly $Status
        $check.Mailable | Should -BeFalse
        $check.Mail | Should -BeExactly ''
        $check.Reason | Should -Not -BeNullOrEmpty
    }

    It 'never takes what it does not know for good: <Name>' -ForEach @(
        @{ Name = 'a refusal (401)'; Status = 401; Body = $null }
        @{ Name = 'a refusal (403)'; Status = 403; Body = $null }
        @{ Name = 'a throttling that went on (429)'; Status = 429; Body = $null }
        @{ Name = 'a server error (500)'; Status = 500; Body = $null }
        @{ Name = 'no answer (0)'; Status = 0; Body = $null }
        @{ Name = 'a body that is empty'; Status = 200; Body = $null }
        @{ Name = 'a body without accountEnabled'; Status = 200; Body = [PSCustomObject]@{ userType = 'Member'; mail = 'a@contoso.com' } }
        @{ Name = 'a body without userType'; Status = 200; Body = [PSCustomObject]@{ accountEnabled = $true; mail = 'a@contoso.com' } }
        @{ Name = 'accountEnabled that is the text true'; Status = 200; Body = [PSCustomObject]@{ accountEnabled = 'true'; userType = 'Member'; mail = 'a@contoso.com' } }
        @{ Name = 'accountEnabled that is null'; Status = 200; Body = [PSCustomObject]@{ accountEnabled = $null; userType = 'Member'; mail = 'a@contoso.com' } }
    ) {
        $check = Get-Check -Status $Status -Body $Body

        $check.Status | Should -BeExactly 'Error'
        $check.Mailable | Should -BeFalse
    }

    It 'tells a license for information, and does not let it decide' {
        (Get-Check -Body (New-Body @{ assignedLicenses = @() })).Status | Should -BeExactly 'Verified'
        (Get-Check -Body (New-Body @{ assignedLicenses = @() })).Licensed | Should -BeFalse
        $withoutProperty = [PSCustomObject]@{ accountEnabled = $true; userType = 'Member'; mail = 'a@contoso.com' }
        $null -eq (Get-Check -Body $withoutProperty).Licensed | Should -BeTrue
        (Get-Check -Body $withoutProperty).Status | Should -BeExactly 'Verified'
    }

    It 'says why: a throttling, a refusal, a missing permission' {
        (Get-Check -Status 429 -Body $null).Reason | Should -BeLike '*throttling*(429)*cannot be written to*'
        (Get-Check -Status 403 -Body $null).Reason | Should -BeLike '*refused the account (403)*permission or the role is missing*'
        (Get-Check -Status 404 -Body $null).Reason | Should -BeLike '*may have left*'
    }
}

Describe 'Get-SPSSunsetGraphBatchRequest' {
    BeforeEach { $script:Module = Import-Module -Name $script:Manifest -Force -PassThru }

    It 'builds a GET of one user for each name, with a select, and an id that gives the name back' {
        $request = & $script:Module { Get-SPSSunsetGraphBatchRequest -UserPrincipalName 'alex@contoso.com', 'sam@contoso.com' }

        @($request.Body.requests) | Should -HaveCount 2
        $request.Body.requests[0].method | Should -BeExactly 'GET'
        $request.Body.requests[0].id | Should -BeExactly '1'
        $request.Body.requests[0].url | Should -BeExactly '/users/alex%40contoso.com?$select=id,userPrincipalName,accountEnabled,userType,mail,displayName,assignedLicenses'
        $request.Id['1'] | Should -BeExactly 'alex@contoso.com'
        $request.Id['2'] | Should -BeExactly 'sam@contoso.com'
    }

    It 'writes a name so that it cannot change the request: <Written>' -ForEach @(
        @{ Written = "o'brien@contoso.com"; Part = 'o%27brien%40contoso.com' }
        @{ Written = 'a+b@contoso.com'; Part = 'a%2Bb%40contoso.com' }
        @{ Written = 'a/../b@contoso.com'; Part = 'a%2F..%2Fb%40contoso.com' }
        @{ Written = 'a?b=c@contoso.com'; Part = 'a%3Fb%3Dc%40contoso.com' }
        @{ Written = 'a b@contoso.com'; Part = 'a%20b%40contoso.com' }
    ) {
        $request = & $script:Module { param($n) Get-SPSSunsetGraphBatchRequest -UserPrincipalName $n } $Written

        $request.Body.requests[0].url | Should -BeLike "/users/${Part}[?]`$select=*"
        { & $script:Module { param($b) Assert-SPSSunsetReadOnlyBatch -Body $b } $request.Body } | Should -Not -Throw
    }

    It 'takes 1 to 20 names, and no more' {
        { & $script:Module { Get-SPSSunsetGraphBatchRequest -UserPrincipalName @() } } | Should -Throw
        { & $script:Module { Get-SPSSunsetGraphBatchRequest -UserPrincipalName @(1..21 | ForEach-Object { "u$_@contoso.com" }) } } | Should -Throw
        (& $script:Module { Get-SPSSunsetGraphBatchRequest -UserPrincipalName @(1..20 | ForEach-Object { "u$_@contoso.com" }) }).Body.requests | Should -HaveCount 20
    }
}

Describe 'Assert-SPSSunsetReadOnlyBatch, the last barrier before the tenant' {
    BeforeEach { $script:Module = Import-Module -Name $script:Manifest -Force -PassThru }

    BeforeAll {
        function script:New-Request { param([hashtable]$Override = @{}) $v = [ordered]@{ id = '1'; method = 'GET'; url = '/users/alex%40contoso.com?$select=id,mail' }; foreach ($k in $Override.Keys) { $v[$k] = $Override[$k] }; $v }
        function script:Test-Batch { param($Body) & $script:Module { param($b) Assert-SPSSunsetReadOnlyBatch -Body $b } $Body }
    }

    It 'accepts a read of users' {
        { Test-Batch -Body ([ordered]@{ requests = @((New-Request)) }) } | Should -Not -Throw
    }

    It 'refuses <Why>, and says that nothing was sent' -ForEach @(
        @{ Why = 'a POST'; Body = { [ordered]@{ requests = @((New-Request @{ method = 'POST' })) } } }
        @{ Why = 'a PATCH'; Body = { [ordered]@{ requests = @((New-Request @{ method = 'PATCH' })) } } }
        @{ Why = 'a DELETE'; Body = { [ordered]@{ requests = @((New-Request @{ method = 'DELETE' })) } } }
        @{ Why = 'a method written in lowercase'; Body = { [ordered]@{ requests = @((New-Request @{ method = 'get' })) } } }
        @{ Why = 'another resource'; Body = { [ordered]@{ requests = @((New-Request @{ url = '/groups/x?$select=id' })) } } }
        @{ Why = 'a path of two segments'; Body = { [ordered]@{ requests = @((New-Request @{ url = '/users/a/memberOf?$select=id' })) } } }
        @{ Why = 'a path that goes up'; Body = { [ordered]@{ requests = @((New-Request @{ url = '/users/../groups?$select=id' })) } } }
        @{ Why = 'a query that is not a select'; Body = { [ordered]@{ requests = @((New-Request @{ url = '/users/a?$expand=memberOf' })) } } }
        @{ Why = 'no select'; Body = { [ordered]@{ requests = @((New-Request @{ url = '/users/a' })) } } }
        @{ Why = 'a second query'; Body = { [ordered]@{ requests = @((New-Request @{ url = '/users/a?$select=id&$filter=x' })) } } }
        @{ Why = 'a request with a body'; Body = { [ordered]@{ requests = @((New-Request @{ body = @{ accountEnabled = $false } })) } } }
        @{ Why = 'a request with headers'; Body = { [ordered]@{ requests = @((New-Request @{ headers = @{ a = 'b' } })) } } }
        @{ Why = 'a request with a dependency'; Body = { [ordered]@{ requests = @((New-Request @{ dependsOn = @('1') })) } } }
        @{ Why = 'a request without an id'; Body = { $r = New-Request; $r.Remove('id'); [ordered]@{ requests = @($r) } } }
        @{ Why = 'an id that is used twice'; Body = { [ordered]@{ requests = @((New-Request), (New-Request)) } } }
        @{ Why = 'an id that is not a number'; Body = { [ordered]@{ requests = @((New-Request @{ id = 'abc' })) } } }
        @{ Why = 'a batch of no request'; Body = { [ordered]@{ requests = @() } } }
        @{ Why = 'a batch of 21 requests'; Body = { [ordered]@{ requests = @(1..21 | ForEach-Object { New-Request @{ id = "$_" } }) } } }
        @{ Why = 'a property of its own'; Body = { [ordered]@{ requests = @((New-Request)); extra = 1 } } }
        @{ Why = 'nothing'; Body = { $null } }
        @{ Why = 'a text'; Body = { 'GET /users' } }
        @{ Why = 'a request that is a text'; Body = { [ordered]@{ requests = @('GET /users/a') } } }
    ) {
        { Test-Batch -Body (& $Body) } | Should -Throw -ExpectedMessage '*The batch is not a read of users*nothing was sent*'
    }

    It 'does not send what it refuses: the adapter checks again, whatever the caller built' {
        Install-Stub -Stub @{
            'Assert-SPSSunsetPnPModule' = '$script:StubLog.Add("module")'
            'Invoke-PnPGraphMethod'     = '$script:StubLog.Add("graph"); "{}"'
        }
        $bad = [ordered]@{ requests = @((New-Request @{ method = 'DELETE' })) }

        { & $script:Module { param($b) Get-SPSSunsetOwnerAccount -Body $b } $bad } | Should -Throw -ExpectedMessage '*not a read of users*'
        Get-StubLog | Should -HaveCount 0
    }

    It 'sends a batch that is a read of users, as a POST of the batch itself to v1.0' {
        Install-Stub -Stub @{ 'Invoke-PnPGraphMethod' = 'param($Url, $Method, $Content, $ContentType) $script:StubLog.Add("$Method $Url $ContentType"); $script:StubLog.Add($Content); "{}"' }
        $request = & $script:Module { Get-SPSSunsetGraphBatchRequest -UserPrincipalName 'alex@contoso.com' }

        $null = & $script:Module { param($b) Get-SPSSunsetOwnerAccount -Body $b } $request.Body

        $log = Get-StubLog
        $log[0] | Should -BeExactly 'Post v1.0/$batch application/json'
        ($log[1] | ConvertFrom-Json).requests[0].method | Should -BeExactly 'GET'
    }
}

Describe 'ConvertFrom-SPSSunsetGraphBatchResponse' {
    BeforeEach { $script:Module = Import-Module -Name $script:Manifest -Force -PassThru }

    BeforeAll {
        $script:Json = '{"responses":[{"id":"1","status":200,"body":{"accountEnabled":true,"userType":"Member","mail":"a@contoso.com"}},{"id":"2","status":404,"body":{"error":{"code":"Request_ResourceNotFound"}}},{"id":"3","status":429,"headers":{"Retry-After":"7"},"body":{}},{"id":"9","status":200,"body":{}}]}'
        function script:Read-Batch { param($Response, [string[]]$Id = @('1', '2', '3', '4')) & $script:Module { param($r, $i) ConvertFrom-SPSSunsetGraphBatchResponse -Response $r -Id $i } $Response $Id }
    }

    It 'reads a text, an object read from JSON and a dictionary into the same answers: <Form>' -ForEach @(
        @{ Form = 'a text'; Make = { $script:Json } }
        @{ Form = 'an object'; Make = { $script:Json | ConvertFrom-Json } }
        @{ Form = 'a dictionary'; Make = { $script:Json | ConvertFrom-Json -AsHashtable } }
    ) {
        $answers = Read-Batch -Response (& $Make)

        $answers['1'].Status | Should -Be 200
        $answers['1'].Body.accountEnabled | Should -BeTrue
        $answers['2'].Status | Should -Be 404
        $answers['3'].Status | Should -Be 429
        $answers['3'].RetryAfter | Should -Be 7
    }

    It 'gives an answer to every request that was sent, 0 when the batch has none, and ignores an id that was not asked for' {
        $answers = Read-Batch -Response $script:Json

        $answers.Keys | Sort-Object | Should -Be @('1', '2', '3', '4')
        $answers['4'].Status | Should -Be 0
        $answers.ContainsKey('9') | Should -BeFalse
    }

    It 'gives 0 for every request when the answer is nothing, is not JSON, or has no responses: <Form>' -ForEach @(
        @{ Form = 'nothing'; Response = $null }, @{ Form = 'text that is not JSON'; Response = 'not json {' }, @{ Form = 'JSON without responses'; Response = '{"value":[]}' }, @{ Form = 'an empty text'; Response = '' }
    ) {
        $answers = Read-Batch -Response $Response

        foreach ($id in '1', '2', '3', '4') { $answers[$id].Status | Should -Be 0 }
    }
}

Describe 'Assert-SPSSunsetSignIn' {
    BeforeEach { $script:Module = Import-Module -Name $script:Manifest -Force -PassThru }

    BeforeAll {
        $script:App = 'b79ed0a7-3f1b-4114-ba1f-5eb91a26436a'
        $script:Tenant = 'a933a697-0b6c-43eb-8ada-c0bc479c3f65'
        function script:Assert-Token { param($Claim) & $script:Module { param($c, $a, $t) Assert-SPSSunsetSignIn -Claim $c -ClientId $a -TenantId $t -RequiredScope 'User.Read.All' } $Claim $script:App $script:Tenant }
        function script:New-Claim { param([hashtable]$Override = @{}) $v = @{ appid = $script:App; tid = $script:Tenant; scp = 'Reports.Read.All User.Read.All profile openid email' }; foreach ($k in $Override.Keys) { $v[$k] = $Override[$k] }; $v }
    }

    It 'accepts the right app, the right tenant and the permission, whatever the case of the IDs' {
        { Assert-Token -Claim (New-Claim) } | Should -Not -Throw
        { Assert-Token -Claim (New-Claim @{ appid = $script:App.ToUpperInvariant(); tid = $script:Tenant.ToUpperInvariant() }) } | Should -Not -Throw
    }

    It 'refuses <Why>, and says that nothing was read' -ForEach @(
        @{ Why = 'another app'; Claim = { New-Claim @{ appid = '11111111-2222-3333-4444-555555555555' } }; Message = '*another app*nothing was read*' }
        @{ Why = 'no app'; Claim = { $c = New-Claim; $c.Remove('appid'); $c }; Message = '*another app*' }
        @{ Why = 'another tenant: an account that is homed elsewhere'; Claim = { New-Claim @{ tid = '99999999-2222-3333-4444-555555555555' } }; Message = '*another tenant*sign in with an account of that tenant*Nothing was read*' }
        @{ Why = 'no tenant'; Claim = { $c = New-Claim; $c.Remove('tid'); $c }; Message = '*another tenant*' }
        @{ Why = 'a missing permission'; Claim = { New-Claim @{ scp = 'Reports.Read.All profile' } }; Message = '*does not hold the permission(s) User.Read.All*Grant the admin consent*Nothing was read*' }
        @{ Why = 'no permission at all'; Claim = { New-Claim @{ scp = '' } }; Message = '*does not hold the permission(s) User.Read.All*' }
        @{ Why = 'no scp claim'; Claim = { $c = New-Claim; $c.Remove('scp'); $c }; Message = '*does not hold the permission(s)*' }
        @{ Why = 'a permission that only looks like the one that is needed'; Claim = { New-Claim @{ scp = 'User.Read.All.Extra user.read.all' } }; Message = '*does not hold the permission(s) User.Read.All*' }
        @{ Why = 'no claims'; Claim = { $null }; Message = '*another app*' }
    ) {
        { Assert-Token -Claim (& $Claim) } | Should -Throw -ExpectedMessage $Message
    }

    It 'writes a value that is not ASCII so that it can be read' {
        { Assert-Token -Claim (New-Claim @{ tid = "a933$([char]0x200B)" }) } | Should -Throw -ExpectedMessage '*\u200B*'
    }
}

Describe 'Merge-SPSSunsetOwnerVerification' {
    BeforeEach { $script:Module = Import-Module -Name $script:Manifest -Force -PassThru }

    BeforeAll {
        function script:New-Site {
            param([hashtable]$Override = @{})
            $v = [ordered]@{ SiteUrl = 'https://contoso.sharepoint.com/sites/a'; Verdict = 'CLASSIC'; Family = 'Publishing'; Note = 'n'; OwnerPrincipalName = 'Alex@Contoso.com'; OwnerStatus = 'Account'; OwnerMailable = $true; OwnerAddress = 'alex@contoso.com'; OwnerVerification = 'NotChecked'; OwnerMail = ''; OwnerEnabled = $null; OwnerUserType = ''; OwnerLicensed = $null }
            foreach ($k in $Override.Keys) { $v[$k] = $Override[$k] }
            [PSCustomObject]$v
        }
        function script:Merge { param($Site, $Table) & $script:Module { param($s, $t) Merge-SPSSunsetOwnerVerification -Site $s -Verification $t } $Site $Table }
        function script:Check { param($Status, $Body) & $script:Module { param($s, $b) Get-SPSSunsetOwnerVerification -Status $s -Body $b } $Status $Body }
    }

    It 'gives a verified owner what Graph says, and keeps a classic site classic' {
        $table = @{ 'alex@contoso.com' = (Check 200 (New-Body @{ mail = 'alex.example@contoso.com' })) }

        $merged = Merge -Site @((New-Site)) -Table $table

        $site = $merged.Site[0]
        $site.Verdict | Should -BeExactly 'CLASSIC'
        $site.OwnerVerification | Should -BeExactly 'Verified'
        $site.OwnerMailable | Should -BeTrue
        $site.OwnerAddress | Should -BeExactly 'alex.example@contoso.com'
        $site.OwnerMail | Should -BeExactly 'alex.example@contoso.com'
        $site.OwnerEnabled | Should -BeTrue
        $site.OwnerUserType | Should -BeExactly 'Member'
        $site.OwnerLicensed | Should -BeTrue
        $merged.ClassicToReview | Should -Be 0
    }

    It 'turns a classic site whose owner is <Status> into REVIEW-NO-OWNER, keeps its family, and says why' -ForEach @(
        @{ Status = 'NotFound'; Check = { Check 404 $null } }
        @{ Status = 'Disabled'; Check = { Check 200 (New-Body @{ accountEnabled = $false }) } }
        @{ Status = 'Guest'; Check = { Check 200 (New-Body @{ userType = 'Guest' }) } }
        @{ Status = 'NoMail'; Check = { Check 200 (New-Body @{ mail = $null }) } }
        @{ Status = 'Error'; Check = { Check 403 $null } }
    ) {
        $merged = Merge -Site @((New-Site)) -Table @{ 'alex@contoso.com' = (& $Check) }

        $site = $merged.Site[0]
        $site.Verdict | Should -BeExactly 'REVIEW-NO-OWNER'
        $site.Family | Should -BeExactly 'Publishing'
        $site.OwnerVerification | Should -BeExactly $Status
        $site.OwnerMailable | Should -BeFalse
        $site.OwnerAddress | Should -BeExactly ''
        $site.Note | Should -Not -BeExactly 'n'
        $merged.ClassicToReview | Should -Be 1
    }

    It 'never leaves an owner that was asked for and did not come back as good: no entry in the table is Error' {
        $merged = Merge -Site @((New-Site)) -Table @{}

        $merged.Site[0].OwnerVerification | Should -BeExactly 'Error'
        $merged.Site[0].Verdict | Should -BeExactly 'REVIEW-NO-OWNER'
    }

    It 'finds the owner whatever the case and the spaces of the sign-in name' {
        $table = @{ 'alex@contoso.com' = (Check 200 (New-Body)) }

        (Merge -Site @((New-Site @{ OwnerPrincipalName = '  ALEX@CONTOSO.COM ' })) -Table $table).Site[0].OwnerVerification | Should -BeExactly 'Verified'
    }

    It 'leaves a site that is not classic with its own verdict, and tells the verification on its record' {
        $table = @{ 'alex@contoso.com' = (Check 200 (New-Body @{ accountEnabled = $false })) }
        $merged = Merge -Site @((New-Site @{ Verdict = 'REVIEW-TEAM-SITE'; Family = '' })) -Table $table

        $merged.Site[0].Verdict | Should -BeExactly 'REVIEW-TEAM-SITE'
        $merged.Site[0].OwnerVerification | Should -BeExactly 'Disabled'
        $merged.ClassicToReview | Should -Be 0
    }

    It 'does not ask Graph about an owner that the report gives no address for, and does not change the site' {
        $site = New-Site @{ OwnerStatus = 'NoAddress'; OwnerPrincipalName = ''; OwnerMailable = $false; OwnerAddress = ''; Verdict = 'REVIEW-NO-OWNER' }

        $merged = Merge -Site @($site) -Table @{}

        $merged.Site[0].OwnerVerification | Should -BeExactly 'NotChecked'
        $merged.Site[0].Verdict | Should -BeExactly 'REVIEW-NO-OWNER'
    }

    It 'keeps the number of sites and their order, and counts the sites that changed' {
        $table = @{ 'a@contoso.com' = (Check 200 (New-Body)); 'b@contoso.com' = (Check 404 $null) }
        $sites = @((New-Site @{ SiteUrl = 'u1'; OwnerPrincipalName = 'a@contoso.com' }), (New-Site @{ SiteUrl = 'u2'; OwnerPrincipalName = 'b@contoso.com' }), (New-Site @{ SiteUrl = 'u3'; OwnerPrincipalName = 'b@contoso.com' }))

        $merged = Merge -Site $sites -Table $table

        @($merged.Site | ForEach-Object { $_.SiteUrl }) | Should -Be @('u1', 'u2', 'u3')
        $merged.ClassicToReview | Should -Be 2
    }

    It 'handles no site' {
        (Merge -Site @() -Table @{}).Site | Should -HaveCount 0
    }
}

Describe 'Invoke-SPSSunsetOwnerCheck, with the adapters stubbed' {
    BeforeEach {
        $script:Module = Import-Module -Name $script:Manifest -Force -PassThru
        Install-Stub -Stub @{
            'Open-SPSSunsetTenantSession'  = '$script:StubLog.Add("open"); [PSCustomObject]@{ TenantId = "t"; Account = "a" }'
            'Close-SPSSunsetTenantSession' = '$script:StubLog.Add("close")'
            'Wait-SPSSunsetSecond'         = 'param($Seconds) $script:StubLog.Add("wait $Seconds")'
            'Get-SPSSunsetOwnerAccount'    = 'param($Body) $script:Calls = 1 + [int]$script:Calls; $script:StubLog.Add("batch " + @($Body.requests).Count); $items = foreach ($r in $Body.requests) { $name = [uri]::UnescapeDataString(($r.url -split "/")[2].Split("?")[0]); $ok = $name -notlike "gone*"; [ordered]@{ id = $r.id; status = $(if ($ok) { 200 } else { 404 }); body = $(if ($ok) { [ordered]@{ accountEnabled = $true; userType = "Member"; mail = $name } } else { @{} }) } }; ([ordered]@{ responses = @($items) } | ConvertTo-Json -Depth 6)'
        }
    }

    BeforeAll {
        function script:Run-Check { param([string[]]$Name, [int]$MaxAttempts = 4) & $script:Module { param($n, $m) Invoke-SPSSunsetOwnerCheck -PrincipalName $n -TenantName contoso -ClientId '11111111-2222-3333-4444-555555555555' -MaxAttempts $m } $Name $MaxAttempts }
    }

    It 'verifies each owner once, whatever the case and the duplicates, and returns them in lowercase' {
        $table = Run-Check -Name @('Alex@Contoso.com', 'alex@contoso.com', ' ALEX@contoso.com ', 'sam@contoso.com')

        $table.Keys | Sort-Object | Should -Be @('alex@contoso.com', 'sam@contoso.com')
        $table['alex@contoso.com'].Status | Should -BeExactly 'Verified'
        (Get-StubLog) | Should -Contain 'batch 2'
    }

    It 'reads the owners in batches of 20' {
        $names = @(1..45 | ForEach-Object { "user$_@contoso.com" })

        $table = Run-Check -Name $names

        $table.Count | Should -Be 45
        @(Get-StubLog | Where-Object { $_ -like 'batch *' }) | Should -Be @('batch 20', 'batch 20', 'batch 5')
    }

    It 'opens the sign-in once before the first batch, and closes it after the last' {
        $null = Run-Check -Name @('a@contoso.com')

        @(Get-StubLog) | Should -Be @('open', 'batch 1', 'close')
    }

    It 'does not sign in when there is nobody to verify' {
        (Run-Check -Name @()).Count | Should -Be 0
        (Run-Check -Name @('', '  ')).Count | Should -Be 0
        Get-StubLog | Should -HaveCount 0
    }

    It 'says NotFound for an owner that Graph does not know, and keeps the others' {
        $table = Run-Check -Name @('gone@contoso.com', 'alex@contoso.com')

        $table['gone@contoso.com'].Status | Should -BeExactly 'NotFound'
        $table['alex@contoso.com'].Status | Should -BeExactly 'Verified'
    }

    It 'closes the sign-in when a batch fails, and says why' {
        Install-Stub -Stub @{
            'Open-SPSSunsetTenantSession'  = '$script:StubLog.Add("open")'
            'Close-SPSSunsetTenantSession' = '$script:StubLog.Add("close")'
            'Get-SPSSunsetOwnerAccount'    = 'throw "The network went away."'
        }

        { Run-Check -Name @('a@contoso.com') } | Should -Throw -ExpectedMessage '*network went away*'
        @(Get-StubLog) | Should -Be @('open', 'close')
    }

    It 'does not read anything when the sign-in is not the right one, and does not close what was not opened' {
        Install-Stub -Stub @{
            'Open-SPSSunsetTenantSession'  = 'throw "The sign-in was made in another tenant."'
            'Close-SPSSunsetTenantSession' = '$script:StubLog.Add("close")'
            'Get-SPSSunsetOwnerAccount'    = '$script:StubLog.Add("batch"); "{}"'
        }

        { Run-Check -Name @('a@contoso.com') } | Should -Throw -ExpectedMessage '*another tenant*'
        @(Get-StubLog | Where-Object { $_ -eq 'batch' }) | Should -HaveCount 0
    }

    Context 'Throttling' {
        It 'asks again what Graph throttled, after the wait that it asks for, and keeps what was answered' {
            Install-Stub -Stub @{
                'Open-SPSSunsetTenantSession'  = '$script:StubLog.Add("open")'
                'Close-SPSSunsetTenantSession' = '$script:StubLog.Add("close")'
                'Wait-SPSSunsetSecond'         = 'param($Seconds) $script:StubLog.Add("wait $Seconds")'
                'Get-SPSSunsetOwnerAccount'    = 'param($Body) $script:Calls = 1 + [int]$script:Calls; $script:StubLog.Add("batch " + @($Body.requests).Count); $items = foreach ($r in $Body.requests) { $name = [uri]::UnescapeDataString(($r.url -split "/")[2].Split("?")[0]); if ($name -like "slow*" -and $script:Calls -lt 2) { [ordered]@{ id = $r.id; status = 429; headers = @{ "Retry-After" = "7" }; body = @{} } } else { [ordered]@{ id = $r.id; status = 200; body = [ordered]@{ accountEnabled = $true; userType = "Member"; mail = $name } } } }; ([ordered]@{ responses = @($items) } | ConvertTo-Json -Depth 6)'
            }

            $table = Run-Check -Name @('slow@contoso.com', 'alex@contoso.com')

            $table['slow@contoso.com'].Status | Should -BeExactly 'Verified'
            $table['alex@contoso.com'].Status | Should -BeExactly 'Verified'
            @(Get-StubLog) | Should -Be @('open', 'batch 2', 'wait 7', 'batch 1', 'close')
        }

        It 'waits at most 30 seconds, and at least 1' -ForEach @(@{ Ask = 600; Expected = 30 }, @{ Ask = 0; Expected = 1 }) {
            Install-Stub -Stub @{
                'Open-SPSSunsetTenantSession'  = 'return'
                'Close-SPSSunsetTenantSession' = 'return'
                'Wait-SPSSunsetSecond'         = 'param($Seconds) $script:StubLog.Add("wait $Seconds")'
                'Get-SPSSunsetOwnerAccount'    = 'param($Body) $script:Calls = 1 + [int]$script:Calls; $items = foreach ($r in $Body.requests) { if ($script:Calls -lt 2) { [ordered]@{ id = $r.id; status = 429; headers = @{ "Retry-After" = "__ASK__" }; body = @{} } } else { [ordered]@{ id = $r.id; status = 200; body = [ordered]@{ accountEnabled = $true; userType = "Member"; mail = "a@contoso.com" } } } }; ([ordered]@{ responses = @($items) } | ConvertTo-Json -Depth 6)'.Replace('__ASK__', "$Ask")
            }

            $null = Run-Check -Name @('a@contoso.com')

            (Get-StubLog) | Should -Contain "wait $Expected"
        }

        It 'gives Error to what is still throttled after the attempts, and does not lose the others' {
            Install-Stub -Stub @{
                'Open-SPSSunsetTenantSession'  = 'return'
                'Close-SPSSunsetTenantSession' = 'return'
                'Wait-SPSSunsetSecond'         = 'param($Seconds) $script:StubLog.Add("wait")'
                'Get-SPSSunsetOwnerAccount'    = 'param($Body) $script:StubLog.Add("batch"); $items = foreach ($r in $Body.requests) { $name = [uri]::UnescapeDataString(($r.url -split "/")[2].Split("?")[0]); if ($name -like "slow*") { [ordered]@{ id = $r.id; status = 429; body = @{} } } else { [ordered]@{ id = $r.id; status = 200; body = [ordered]@{ accountEnabled = $true; userType = "Member"; mail = $name } } } }; ([ordered]@{ responses = @($items) } | ConvertTo-Json -Depth 6)'
            }

            $table = Run-Check -Name @('slow@contoso.com', 'alex@contoso.com') -MaxAttempts 3

            $table['slow@contoso.com'].Status | Should -BeExactly 'Error'
            $table['slow@contoso.com'].Mailable | Should -BeFalse
            $table['alex@contoso.com'].Status | Should -BeExactly 'Verified'
            @(Get-StubLog | Where-Object { $_ -eq 'batch' }).Count | Should -Be 3
        }

        It 'does not ask again for an answer that is a refusal: 403 is told at once' {
            Install-Stub -Stub @{
                'Open-SPSSunsetTenantSession'  = 'return'
                'Close-SPSSunsetTenantSession' = 'return'
                'Wait-SPSSunsetSecond'         = '$script:StubLog.Add("wait")'
                'Get-SPSSunsetOwnerAccount'    = 'param($Body) $script:StubLog.Add("batch"); ([ordered]@{ responses = @($Body.requests | ForEach-Object { [ordered]@{ id = $_.id; status = 403; body = @{} } }) } | ConvertTo-Json -Depth 6)'
            }

            $table = Run-Check -Name @('a@contoso.com')

            $table['a@contoso.com'].Status | Should -BeExactly 'Error'
            @(Get-StubLog) | Should -Be @('batch')
        }
    }
}

Describe 'The inventory phase with the owners verified' {
    BeforeEach {
        $script:Module = Import-Module -Name $script:Manifest -Force -PassThru
        Install-Stub -Stub @{
            'Open-SPSSunsetTenantSession'  = '$script:StubLog.Add("open"); [PSCustomObject]@{ TenantId = "t"; Account = "a" }'
            'Close-SPSSunsetTenantSession' = '$script:StubLog.Add("close")'
            'Get-SPSSunsetOwnerAccount'    = 'param($Body) $script:StubLog.Add("batch"); $items = foreach ($r in $Body.requests) { $name = [uri]::UnescapeDataString(($r.url -split "/")[2].Split("?")[0]); $body = if ($name -like "off*") { [ordered]@{ accountEnabled = $false; userType = "Member"; mail = $name } } elseif ($name -like "guest*") { [ordered]@{ accountEnabled = $true; userType = "Guest"; mail = $name } } else { [ordered]@{ accountEnabled = $true; userType = "Member"; mail = "verified." + $name; assignedLicenses = @(@{ skuId = "x" }) } }; [ordered]@{ id = $r.id; status = 200; body = $body } }; ([ordered]@{ responses = @($items) } | ConvertTo-Json -Depth 6)'
        }
    }

    BeforeAll {
        function script:New-Run {
            param([string]$Settings = "VerifyOwners = `$true", [object[]]$Row)

            $folder = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
            $null = New-Item -Path $folder -ItemType Directory
            Write-UsageReport -Path (Join-Path -Path $folder -ChildPath 'usage.csv') -Row $Row
            $config = Join-Path -Path $folder -ChildPath 'contoso.psd1'
            Set-Content -LiteralPath $config -Encoding utf8 -Value "@{ TenantName = 'contoso'; ClientId = '11111111-2222-3333-4444-555555555555'; Inventory = @{ UsageReport = 'usage.csv'; $Settings } }"
            [PSCustomObject]@{ Folder = $folder; Config = $config; Reports = (Join-Path -Path $folder -ChildPath 'Reports') }
        }

        function script:Invoke-Phase { param($Run) $null = & $script:Module { param($c) Invoke-SPSSunsetInventory -ConfigFile $c -InformationAction SilentlyContinue -WarningAction SilentlyContinue } $Run.Config }
        function script:Invoke-PhaseInfo { param($Run) @(& $script:Module { param($c) Invoke-SPSSunsetInventory -ConfigFile $c -WarningAction SilentlyContinue 6>&1 } $Run.Config | Where-Object { $_ -is [System.Management.Automation.InformationRecord] } | ForEach-Object { "$($_.MessageData)" }) -join "`n" }
    }

    It 'verifies the owners, turns the classic sites whose owner is not good into REVIEW-NO-OWNER, and writes what Graph said in the file' {
        $run = New-Run -Row @(
            (New-UsageRow @{ 'Site Id' = '11111111-0000-0000-0000-000000000001'; 'Site URL' = 'https://contoso.sharepoint.com/sites/ok'; 'Root Web Template' = 'Blog'; 'Owner Principal Name' = 'alex@contoso.com' })
            (New-UsageRow @{ 'Site Id' = '11111111-0000-0000-0000-000000000002'; 'Site URL' = 'https://contoso.sharepoint.com/sites/off'; 'Root Web Template' = 'Blog'; 'Owner Principal Name' = 'off@contoso.com' })
            (New-UsageRow @{ 'Site Id' = '11111111-0000-0000-0000-000000000003'; 'Site URL' = 'https://contoso.sharepoint.com/sites/guest'; 'Root Web Template' = 'Blog'; 'Owner Principal Name' = 'guest@contoso.com' })
            (New-UsageRow @{ 'Site Id' = '11111111-0000-0000-0000-000000000004'; 'Site URL' = 'https://contoso.sharepoint.com/sites/team'; 'Root Web Template' = 'Team Site'; 'Owner Principal Name' = 'off@contoso.com' })
            (New-UsageRow @{ 'Site Id' = '11111111-0000-0000-0000-000000000005'; 'Site URL' = 'https://contoso.sharepoint.com/sites/modern'; 'Root Web Template' = 'Group'; 'Owner Principal Name' = 'alex@contoso.com' })
        )

        $result = & $script:Module { param($c) Invoke-SPSSunsetInventory -ConfigFile $c -InformationAction SilentlyContinue -WarningAction SilentlyContinue } $run.Config
        $rows = @(& $script:Module { param($p) Read-SPSSunsetCsvRecord -Path $p } $result.InventoryFile)

        $result.VerdictCount['CLASSIC'] | Should -Be 1
        $result.VerdictCount['REVIEW-NO-OWNER'] | Should -Be 2
        $result.VerdictCount['REVIEW-TEAM-SITE'] | Should -Be 1
        $rows | Should -HaveCount 4
        $ok = $rows | Where-Object { $_.Url -like '*/ok' }
        $ok.Verdict | Should -BeExactly 'CLASSIC'
        $ok.OwnerVerification | Should -BeExactly 'Verified'
        $ok.OwnerMail | Should -BeExactly 'verified.alex@contoso.com'
        $ok.OwnerEnabled | Should -BeExactly 'True'
        $ok.OwnerUserType | Should -BeExactly 'Member'
        $ok.OwnerLicensed | Should -BeExactly 'True'
        $off = $rows | Where-Object { $_.Url -like '*/off' }
        $off.Verdict | Should -BeExactly 'REVIEW-NO-OWNER'
        $off.OwnerVerification | Should -BeExactly 'Disabled'
        $off.OwnerMailable | Should -BeExactly 'False'
        $off.OwnerMail | Should -BeExactly ''
        ($rows | Where-Object { $_.Url -like '*/guest' }).OwnerVerification | Should -BeExactly 'Guest'
        ($rows | Where-Object { $_.Url -like '*/team' }).Verdict | Should -BeExactly 'REVIEW-TEAM-SITE'
    }

    It 'reads each owner once for all the sites that he or she owns' {
        $run = New-Run -Row @(1..6 | ForEach-Object { New-UsageRow @{ 'Site Id' = ('11111111-0000-0000-0000-{0:d12}' -f $_); 'Site URL' = "https://contoso.sharepoint.com/sites/s$_"; 'Root Web Template' = 'Blog'; 'Owner Principal Name' = 'alex@contoso.com' } })

        Invoke-Phase -Run $run

        @(Get-StubLog) | Should -Be @('open', 'batch', 'close')
    }

    It 'tells how many owners were verified, and how' {
        $run = New-Run -Row @(
            (New-UsageRow @{ 'Site Id' = '11111111-0000-0000-0000-000000000001'; 'Site URL' = 'https://contoso.sharepoint.com/sites/a'; 'Root Web Template' = 'Blog'; 'Owner Principal Name' = 'alex@contoso.com' })
            (New-UsageRow @{ 'Site Id' = '11111111-0000-0000-0000-000000000002'; 'Site URL' = 'https://contoso.sharepoint.com/sites/b'; 'Root Web Template' = 'Blog'; 'Owner Principal Name' = 'off@contoso.com' })
        )

        $text = Invoke-PhaseInfo -Run $run

        $text | Should -BeLike '*Verifying the owners through Microsoft Graph: 2 site(s)*sign in with an account of the tenant ''contoso''*'
        $text | Should -BeLike '*Owners verified through Microsoft Graph: Disabled 1, Verified 1. Nothing was changed in the tenant.*'
        $text | Should -BeLike '*Classic sites: 2 (Publishing 0, Collaboration 2, Content 0), 0 of them without an address, 1 without an owner to write to.*'
    }

    It 'asks Graph about the owners that the report gives an address for, and about no other' {
        $run = New-Run -Row @(
            (New-UsageRow @{ 'Site Id' = '11111111-0000-0000-0000-000000000001'; 'Site URL' = 'https://contoso.sharepoint.com/sites/a'; 'Root Web Template' = 'Blog'; 'Owner Principal Name' = '' })
        )

        Invoke-Phase -Run $run

        @(Get-StubLog) | Should -HaveCount 0
    }

    It 'does not sign in and does not verify when the setting is off, and says so' {
        $run = New-Run -Settings "VerifyOwners = `$false" -Row @((New-UsageRow @{ 'Root Web Template' = 'Blog' }))

        $text = Invoke-PhaseInfo -Run $run

        Get-StubLog | Should -HaveCount 0
        $text | Should -BeLike '*The owners were not verified through the tenant (Inventory.VerifyOwners is off)*'
    }

    It 'writes NotChecked in the file when the owners were not verified' {
        $run = New-Run -Settings "VerifyOwners = `$false" -Row @((New-UsageRow @{ 'Root Web Template' = 'Blog' }))

        $result = & $script:Module { param($c) Invoke-SPSSunsetInventory -ConfigFile $c -InformationAction SilentlyContinue -WarningAction SilentlyContinue } $run.Config
        $row = @(& $script:Module { param($p) Read-SPSSunsetCsvRecord -Path $p } $result.InventoryFile)[0]

        $row.OwnerVerification | Should -BeExactly 'NotChecked'
        $row.OwnerMail | Should -BeExactly ''
        $row.OwnerEnabled | Should -BeExactly ''
    }

    It 'writes no file when the sign-in is refused: the phase stops before the file' {
        Install-Stub -Stub @{ 'Open-SPSSunsetTenantSession' = 'throw "The sign-in was made in another tenant."'; 'Close-SPSSunsetTenantSession' = 'return' }
        $run = New-Run -Row @((New-UsageRow @{ 'Root Web Template' = 'Blog' }))

        { & $script:Module { param($c) Invoke-SPSSunsetInventory -ConfigFile $c -InformationAction SilentlyContinue -WarningAction SilentlyContinue } $run.Config } | Should -Throw -ExpectedMessage '*another tenant*'
        Test-Path -LiteralPath $run.Reports | Should -BeFalse
    }
}

Describe 'The settings of the owner check' {
    BeforeEach { $script:Module = Import-Module -Name $script:Manifest -Force -PassThru }

    BeforeAll {
        function script:New-Config {
            param([string]$Body)
            $folder = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
            $null = New-Item -Path $folder -ItemType Directory
            Set-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'usage.csv') -Value 'x'
            $path = Join-Path -Path $folder -ChildPath 'settings.psd1'
            Set-Content -LiteralPath $path -Encoding utf8 -Value $Body
            $path
        }
    }

    It 'does not verify the owners by default, and needs no ClientId for it' {
        $setting = Get-SPSSunsetSetting -Path (New-Config -Body "@{ TenantName = 'contoso'; Inventory = @{ UsageReport = 'usage.csv' } }") -Phase Inventory

        $setting.Inventory.VerifyOwners | Should -BeFalse
    }

    It 'needs the ClientId when the owners are verified, and says where to get it' {
        { Get-SPSSunsetSetting -Path (New-Config -Body "@{ TenantName = 'contoso'; Inventory = @{ UsageReport = 'usage.csv'; VerifyOwners = `$true } }") -Phase Inventory } | Should -Throw -ExpectedMessage '*ClientId: required when Inventory.VerifyOwners is $true*Register-SPSClassicSunsetApp.ps1*'
    }

    It 'takes the ClientId and the setting together' {
        $setting = Get-SPSSunsetSetting -Path (New-Config -Body "@{ TenantName = 'contoso'; ClientId = '11111111-2222-3333-4444-555555555555'; Inventory = @{ UsageReport = 'usage.csv'; VerifyOwners = `$true } }") -Phase Inventory

        $setting.Inventory.VerifyOwners | Should -BeTrue
        $setting.ClientId | Should -BeExactly '11111111-2222-3333-4444-555555555555'
    }

    It 'refuses a ClientId that is not an ID, or is all zeros, and a setting that is text' {
        { Get-SPSSunsetSetting -Path (New-Config -Body "@{ TenantName = 'contoso'; ClientId = 'abc'; Inventory = @{ UsageReport = 'usage.csv'; VerifyOwners = `$true } }") -Phase Inventory } | Should -Throw -ExpectedMessage '*ClientId*GUID*'
        { Get-SPSSunsetSetting -Path (New-Config -Body "@{ TenantName = 'contoso'; ClientId = '00000000-0000-0000-0000-000000000000'; Inventory = @{ UsageReport = 'usage.csv' } }") -Phase Inventory } | Should -Throw -ExpectedMessage '*ClientId*GUID*'
        { Get-SPSSunsetSetting -Path (New-Config -Body "@{ TenantName = 'contoso'; Inventory = @{ UsageReport = 'usage.csv'; VerifyOwners = 'true' } }") -Phase Inventory } | Should -Throw -ExpectedMessage '*VerifyOwners*$true or $false*'
    }

    It 'accepts a ClientId that is given and not used' {
        { Get-SPSSunsetSetting -Path (New-Config -Body "@{ TenantName = 'contoso'; ClientId = '11111111-2222-3333-4444-555555555555'; Inventory = @{ UsageReport = 'usage.csv' } }") -Phase Inventory } | Should -Not -Throw
    }
}
