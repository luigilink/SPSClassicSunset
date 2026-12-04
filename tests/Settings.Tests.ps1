BeforeAll {
    $manifest = Join-Path -Path $PSScriptRoot -ChildPath '../src/Modules/SPSClassicSunset.Common/SPSClassicSunset.Common.psd1'
    $script:Module = Import-Module -Name $manifest -Force -PassThru
    $script:ExamplePath = Join-Path -Path $PSScriptRoot -ChildPath '../src/config/SPSClassicSunset.example.psd1'

    function script:New-TestConfig {
        param([string]$Body, [string]$Name = 'settings.psd1')
        $folder = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
        $null = New-Item -Path $folder -ItemType Directory
        $path = Join-Path -Path $folder -ChildPath $Name
        Set-Content -LiteralPath $path -Value $Body -Encoding utf8
        $path
    }

    # A settings file that has its usage report next to it, so that the Inventory phase finds it.
    function script:New-TestConfigWithReport {
        param([string]$Body)
        $path = New-TestConfig -Body $Body
        Set-Content -LiteralPath (Join-Path -Path (Split-Path -Path $path -Parent) -ChildPath 'usage.csv') -Value 'x'
        $path
    }

    function script:Get-TestSetting {
        param([string]$Path, [string]$Phase = 'Inventory')
        Get-SPSSunsetSetting -Path $Path -Phase $Phase
    }

    function script:Invoke-UnderCulture {
        param([string]$Culture, [scriptblock]$Action)

        $previous = [System.Globalization.CultureInfo]::CurrentCulture
        try {
            [System.Globalization.CultureInfo]::CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo($Culture)
            & $Action
        }
        finally {
            [System.Globalization.CultureInfo]::CurrentCulture = $previous
        }
    }

    function script:Get-TestRow {
        param([string]$Name)
        @(& $script:Module { Get-SPSSunsetSettingSchema } | Where-Object { $_.Name -ceq $Name })[0]
    }

    function script:Resolve-TestValue {
        param([string]$Name, $Value)
        & $script:Module { param($r, $v) Resolve-SPSSunsetSettingValue -Row $r -Value $v -BaseFolder '.' } (Get-TestRow -Name $Name) $Value
    }

    $script:Valid = @"
@{
    TenantName = 'Contoso'
    Inventory  = @{ UsageReport = 'usage.csv' }
}
"@
}

Describe 'Get-SPSSunsetSetting' {
    Context 'A valid file' {
        BeforeAll {
            $script:Path = New-TestConfigWithReport -Body $script:Valid
            $script:Folder = Split-Path -Path $script:Path -Parent
            $script:Setting = Get-TestSetting -Path $script:Path
        }

        It 'lowercases the tenant name and builds the URLs' {
            $script:Setting.TenantName | Should -Be 'contoso'
            $script:Setting.TenantUrl | Should -Be 'https://contoso.sharepoint.com'
            $script:Setting.AdminUrl | Should -Be 'https://contoso-admin.sharepoint.com'
        }

        It 'returns the phase and the path of the file' {
            $script:Setting.Phase | Should -Be 'Inventory'
            $script:Setting.ConfigPath | Should -Be $script:Path
            $script:Setting.ConfigFolder | Should -Be $script:Folder
        }

        It 'applies the defaults' {
            @($script:Setting.RefusedTenants) | Should -Be @('microsoft', 'microsoftonline')
        }

        It 'resolves the relative paths against the folder of the file, not the current folder' {
            $script:Setting.OutputFolder | Should -Be (Join-Path -Path $script:Folder -ChildPath 'Reports')
            $script:Setting.Inventory.UsageReport | Should -Be (Join-Path -Path $script:Folder -ChildPath 'usage.csv')
        }

        It 'always refuses the Microsoft tenants and adds the ones of the settings' {
            $path = New-TestConfigWithReport -Body ($script:Valid -replace 'Inventory  =', "RefusedTenants = @('ContosoProd')`n    Inventory  =")
            $setting = Get-TestSetting -Path $path

            $setting.RefusedTenants | Should -Contain 'microsoft'
            $setting.RefusedTenants | Should -Contain 'microsoftonline'
            $setting.RefusedTenants | Should -Contain 'contosoprod'
        }

        It 'has no date format by default, and takes the ones of the settings' {
            $script:Setting.CsvDateFormats | Should -HaveCount 0

            $path = New-TestConfigWithReport -Body ($script:Valid -replace 'Inventory  =', "CsvDateFormats = @('dd/MM/yyyy', 'Culture')`n    Inventory  =")

            @((Get-TestSetting -Path $path).CsvDateFormats) | Should -Be @('dd/MM/yyyy', 'Culture')
        }

        It 'allows a report to be 7 days old by default, and takes the limit of the settings' {
            $script:Setting.MaxReportAgeDays | Should -Be 7

            $path = New-TestConfigWithReport -Body ($script:Valid -replace 'Inventory  =', "MaxReportAgeDays = 30`n    Inventory  =")

            (Get-TestSetting -Path $path).MaxReportAgeDays | Should -Be 30
        }

        It 'refuses an age of the report that is <Name>' -ForEach @(
            @{ Name = 'zero'; Value = '0'; Message = '*MaxReportAgeDays*between 1 and 365*' }
            @{ Name = 'over a year'; Value = '366'; Message = '*MaxReportAgeDays*between 1 and 365*' }
            @{ Name = 'text'; Value = "'7'"; Message = '*MaxReportAgeDays*whole number*' }
            @{ Name = 'a decimal'; Value = '1.5'; Message = '*MaxReportAgeDays*whole number*' }
        ) {
            $path = New-TestConfigWithReport -Body ($script:Valid -replace 'Inventory  =', "MaxReportAgeDays = $Value`n    Inventory  =")

            { Get-TestSetting -Path $path } | Should -Throw -ExpectedMessage $Message
        }

        It 'refuses a date format that is not a list of texts' {
            $path = New-TestConfigWithReport -Body ($script:Valid -replace 'Inventory  =', "CsvDateFormats = 5`n    Inventory  =")

            { Get-TestSetting -Path $path } | Should -Throw -ExpectedMessage '*CsvDateFormats*must*'
        }

        It 'accepts a path with backslashes whatever the operating system' {
            $path = New-TestConfigWithReport -Body ($script:Valid -replace "'usage.csv'", "'.\usage.csv'")

            (Get-TestSetting -Path $path).Inventory.UsageReport | Should -Be (Join-Path -Path (Split-Path -Path $path -Parent) -ChildPath 'usage.csv')
        }
    }

    Context 'Problems in the file' {
        It 'stops on an unknown setting and suggests the closest one' {
            $path = New-TestConfigWithReport -Body "@{ TenantName = 'contoso'; OutputFolde = 'x'; Inventory = @{ UsageReport = 'usage.csv' } }"

            { Get-TestSetting -Path $path } | Should -Throw -ExpectedMessage "*Unknown setting 'OutputFolde'*Did you mean 'OutputFolder'*"
        }

        It 'says when a setting is in the wrong section: <Name>' -ForEach @(
            @{ Name = 'UsageReport at the top'; Body = "@{ TenantName = 'contoso'; UsageReport = 'usage.csv' }"; Message = "*'UsageReport' belongs in the Inventory section*" }
            @{ Name = 'a shared setting in Inventory'; Body = "@{ TenantName = 'contoso'; Inventory = @{ TenantName = 'x'; UsageReport = 'usage.csv' } }"; Message = "*'TenantName' is a shared setting*" }
        ) {
            $path = New-TestConfigWithReport -Body $Body

            { Get-TestSetting -Path $path } | Should -Throw -ExpectedMessage $Message
        }

        It 'says that a section must be a section' {
            $path = New-TestConfigWithReport -Body "@{ TenantName = 'contoso'; Inventory = 'usage.csv' }"

            { Get-TestSetting -Path $path } | Should -Throw -ExpectedMessage '*Inventory must be a section*'
        }

        It 'refuses <Name>' -ForEach @(
            @{ Name = 'a URL for the tenant name'; Body = "@{ TenantName = 'contoso.sharepoint.com'; Inventory = @{ UsageReport = 'usage.csv' } }"; Message = '*TenantName*not a URL*' }
            @{ Name = 'a number for the tenant name'; Body = "@{ TenantName = 5; Inventory = @{ UsageReport = 'usage.csv' } }"; Message = '*TenantName*must be a text*' }
            @{ Name = 'a text for the list of refused tenants'; Body = "@{ TenantName = 'contoso'; RefusedTenants = 5; Inventory = @{ UsageReport = 'usage.csv' } }"; Message = '*RefusedTenants*must*' }
            @{ Name = 'a number for the usage report'; Body = "@{ TenantName = 'contoso'; Inventory = @{ UsageReport = 5 } }"; Message = '*Inventory.UsageReport*must be text*' }
        ) {
            $path = New-TestConfigWithReport -Body $Body

            { Get-TestSetting -Path $path } | Should -Throw -ExpectedMessage $Message
        }

        It 'refuses the tenant <Tenant>' -ForEach @(
            @{ Tenant = 'microsoft' }
            @{ Tenant = 'Microsoft' }
            @{ Tenant = 'microsoftonline' }
        ) {
            $path = New-TestConfigWithReport -Body "@{ TenantName = '$Tenant'; Inventory = @{ UsageReport = 'usage.csv' } }"

            { Get-TestSetting -Path $path } | Should -Throw -ExpectedMessage '*is refused*'
        }

        It 'refuses a tenant listed in RefusedTenants' {
            $path = New-TestConfigWithReport -Body "@{ TenantName = 'contosoprod'; RefusedTenants = @('ContosoProd'); Inventory = @{ UsageReport = 'usage.csv' } }"

            { Get-TestSetting -Path $path } | Should -Throw -ExpectedMessage '*is refused*'
        }

        It 'needs the tenant name' {
            $path = New-TestConfigWithReport -Body "@{ Inventory = @{ UsageReport = 'usage.csv' } }"

            { Get-TestSetting -Path $path } | Should -Throw -ExpectedMessage '*TenantName: required for the Inventory phase*'
        }

        It 'needs the usage report for an Inventory' {
            $path = New-TestConfig -Body "@{ TenantName = 'contoso' }"

            { Get-TestSetting -Path $path } | Should -Throw -ExpectedMessage '*Inventory.UsageReport: required for the Inventory phase*'
        }

        It 'refuses an empty usage report path as a missing one' {
            $path = New-TestConfig -Body "@{ TenantName = 'contoso'; Inventory = @{ UsageReport = '  ' } }"

            { Get-TestSetting -Path $path } | Should -Throw -ExpectedMessage '*Inventory.UsageReport: required*'
        }

        It 'says that the usage report is missing, and where it looked' {
            $path = New-TestConfig -Body "@{ TenantName = 'contoso'; Inventory = @{ UsageReport = 'nope.csv' } }"

            { Get-TestSetting -Path $path } | Should -Throw -ExpectedMessage '*Inventory.UsageReport*was not found*nope.csv*'
        }

        It 'refuses a folder where a file is expected' {
            $path = New-TestConfig -Body "@{ TenantName = 'contoso'; Inventory = @{ UsageReport = '.' } }"

            { Get-TestSetting -Path $path } | Should -Throw -ExpectedMessage '*Inventory.UsageReport*was not found*'
        }

        It 'reports every problem at once' {
            $path = New-TestConfig -Body "@{ TenantName = 'x.y'; Execute = `$true; Inventory = @{ UsageReport = 'nope.csv' } }"
            $message = ''
            try { Get-TestSetting -Path $path } catch { $message = $_.Exception.Message }

            $message | Should -Match 'has 3 problem\(s\)'
            $message | Should -Match 'TenantName'
            $message | Should -Match "Unknown setting 'Execute'"
            $message | Should -Match 'Inventory.UsageReport'
        }

        It 'stops when the file does not exist' {
            { Get-TestSetting -Path (Join-Path -Path $TestDrive -ChildPath 'missing.psd1') } | Should -Throw -ExpectedMessage '*Settings file not found*'
        }

        It 'never runs code that is written in the file' {
            $marker = Join-Path -Path $TestDrive -ChildPath 'marker.txt'
            $path = New-TestConfig -Body "@{ TenantName = (New-Item -Path '$marker' -ItemType File -Force) }"

            { Get-TestSetting -Path $path } | Should -Throw -ExpectedMessage '*Cannot read the settings file*'
            Test-Path -LiteralPath $marker | Should -BeFalse
        }

        It 'stops when the file does not hold a hashtable' {
            $path = New-TestConfig -Body "'just a text'"

            { Get-TestSetting -Path $path } | Should -Throw
        }

        It 'refuses a phase that does not exist' {
            $path = New-TestConfigWithReport -Body $script:Valid

            { Get-TestSetting -Path $path -Phase Notify } | Should -Throw
        }
    }

    Context 'A password never goes in the settings file' {
        It 'refuses a key that holds a password or a secret, and says why: <Key>' -ForEach @(
            @{ Key = 'Password' }
            @{ Key = 'ClientSecret' }
            @{ Key = 'pwd' }
        ) {
            $path = New-TestConfigWithReport -Body "@{ TenantName = 'contoso'; $Key = 'x'; Inventory = @{ UsageReport = 'usage.csv' } }"

            { Get-TestSetting -Path $path } | Should -Throw -ExpectedMessage "*'$Key' looks like a password or a secret*"
        }

        It 'refuses it inside a section as well' {
            $path = New-TestConfigWithReport -Body "@{ TenantName = 'contoso'; Inventory = @{ UsageReport = 'usage.csv'; Password = 'x' } }"

            { Get-TestSetting -Path $path } | Should -Throw -ExpectedMessage '*Inventory section*looks like a password or a secret*'
        }
    }
}

Describe 'The settings schema' {
    BeforeAll {
        $script:Schema = @(& $script:Module { Get-SPSSunsetSettingSchema })
    }

    It 'describes every setting' {
        foreach ($row in $script:Schema) {
            $row.Name | Should -Not -BeNullOrEmpty
            $row.Description | Should -Not -BeNullOrEmpty
            $row.Section | Should -BeIn 'Shared', 'Inventory'
            $row.Type | Should -BeIn 'String', 'Guid', 'Path', 'PathList', 'StringList', 'Choice', 'ChoiceList', 'Int', 'Double', 'Bool'
        }
    }

    It 'has no duplicate name' {
        @($script:Schema | Group-Object -Property Name | Where-Object { $_.Count -gt 1 }) | Should -HaveCount 0
    }

    It 'gives a default that its own rules accept: <Name>' -ForEach @(
        @{ Name = 'RefusedTenants' }, @{ Name = 'CsvDateFormats' }, @{ Name = 'MaxReportAgeDays' }, @{ Name = 'CsvDelimiter' }, @{ Name = 'VerifyOwners' }
    ) {
        $row = $script:Schema | Where-Object { $_.Name -eq $Name }
        $result = & $script:Module { param($r, $f) Resolve-SPSSunsetSettingValue -Row $r -Value $r.Default -BaseFolder $f } $row $TestDrive

        $result.Error | Should -BeNullOrEmpty
    }

    It 'documents the default of <Name> as it is: <Expected>' -ForEach @(
        @{ Name = 'OutputFolder'; Expected = '`Reports`' }
        @{ Name = 'RefusedTenants'; Expected = '`@()`' }
        @{ Name = 'CsvDateFormats'; Expected = '`@()`' }
        @{ Name = 'MaxReportAgeDays'; Expected = '`7`' }
        @{ Name = 'CsvDelimiter'; Expected = '`Culture`' }
        @{ Name = 'VerifyOwners'; Expected = '`$false`' }
    ) {
        $row = $script:Schema | Where-Object { $_.Name -eq $Name }
        $text = switch ($row.Type) {
            'StringList' { '`@(' + ((@($row.Default) | ForEach-Object { "'$_'" }) -join ', ') + ')`' }
            'Choice' { '`' + $row.Default + '`' }
            'Bool' { '`$' + "$($row.Default)".ToLowerInvariant() + '`' }
            'Int' { '`' + [string]::Format([System.Globalization.CultureInfo]::InvariantCulture, '{0}', $row.Default) + '`' }
            default { '`' + $row.Default + '`' }
        }

        $row.DefaultText | Should -BeExactly $Expected
        $row.DefaultText | Should -BeExactly $text -Because 'DefaultText must describe the real default'
    }

    It 'is covered by the example file: every setting is written in it' {
        $text = Get-Content -LiteralPath $script:ExamplePath -Raw
        foreach ($row in $script:Schema) {
            $text | Should -Match "(?m)^\s*#?\s*$($row.Name)\s*=" -Because "the example file must show $($row.Name)"
        }
    }

    It 'has an example file whose values are all valid once uncommented' {
        $names = @($script:Schema | ForEach-Object { $_.Name }) -join '|'
        $lines = Get-Content -LiteralPath $script:ExamplePath | ForEach-Object { $_ -replace "^(\s*)#\s*((?:$names)\s*=)", '$1$2' }
        $path = Join-Path -Path $TestDrive -ChildPath 'uncommented.psd1'
        Set-Content -LiteralPath $path -Value $lines -Encoding utf8
        $data = Import-PowerShellDataFile -LiteralPath $path

        $problems = foreach ($row in $script:Schema) {
            $source = if ($row.Section -eq 'Shared') { $data } else { $data[$row.Section] }
            if (-not $source.ContainsKey($row.Name)) {
                "$($row.Name): not in the example"
                continue
            }

            $result = & $script:Module { param($r, $v, $f) Resolve-SPSSunsetSettingValue -Row $r -Value $v -BaseFolder $f } $row $source[$row.Name] $TestDrive
            if ($result.Error) {
                "$($row.Name): $($result.Error)"
            }
        }

        @($problems) | Should -HaveCount 0
    }

    It 'loads the example file as it is, once its input file exists' {
        $folder = Join-Path -Path $TestDrive -ChildPath 'example'
        $null = New-Item -Path $folder -ItemType Directory -Force
        Copy-Item -LiteralPath $script:ExamplePath -Destination (Join-Path -Path $folder -ChildPath 'contoso.psd1')
        Set-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'SharePointSiteUsageDetail.csv') -Value 'x'

        { Get-TestSetting -Path (Join-Path -Path $folder -ChildPath 'contoso.psd1') } | Should -Not -Throw
    }
}

Describe 'The names that the settings hold' {
    Context 'TenantName is ASCII, whatever the culture and the case folding' {
        It 'accepts <Name> under <Culture>' -ForEach @(
            foreach ($culture in 'en-US', 'fr-FR', 'de-DE', 'tr-TR') {
                @{ Culture = $culture; Name = 'a name in lowercase'; Value = 'contoso' }
                @{ Culture = $culture; Name = 'a name with a capital'; Value = 'Contoso' }
                @{ Culture = $culture; Name = 'a name in capitals'; Value = 'CONTOSO' }
                @{ Culture = $culture; Name = 'one letter'; Value = 'a' }
                @{ Culture = $culture; Name = 'a hyphen inside'; Value = 'a-b' }
                @{ Culture = $culture; Name = 'a digit first'; Value = '1abc' }
                @{ Culture = $culture; Name = 'the letters i and k in capitals, which a Turkish machine reads differently'; Value = 'KIWI-IKI' }
                @{ Culture = $culture; Name = 'a name of 63 characters'; Value = ('a' * 63) }
            }
        ) {
            Invoke-UnderCulture -Culture $Culture -Action {
                $result = Resolve-TestValue -Name 'TenantName' -Value $Value

                $result.Error | Should -BeExactly ''
                $result.Value | Should -BeExactly $Value
            }
        }

        It 'refuses <Name> under <Culture>, and writes the character that it is about as \uXXXX' -ForEach @(
            foreach ($culture in 'en-US', 'fr-FR', 'de-DE', 'tr-TR') {
                @{ Culture = $culture; Name = 'the Kelvin sign'; Value = "cont$([char]0x212A)so"; Shown = 'cont\u212Aso' }
                @{ Culture = $culture; Name = 'a capital I with a dot above'; Value = "cont$([char]0x0130)so"; Shown = 'cont\u0130so' }
                @{ Culture = $culture; Name = 'a dotless i'; Value = "cont$([char]0x0131)so"; Shown = 'cont\u0131so' }
                @{ Culture = $culture; Name = 'a full-width letter'; Value = "cont$([char]0xFF4F)so"; Shown = 'cont\uFF4Fso' }
                @{ Culture = $culture; Name = 'a soft hyphen'; Value = "cont$([char]0xAD)oso"; Shown = 'cont\u00ADoso' }
                @{ Culture = $culture; Name = 'a zero-width space'; Value = "cont$([char]0x200B)oso"; Shown = 'cont\u200Boso' }
                @{ Culture = $culture; Name = 'an accented letter'; Value = 'contoso-é'; Shown = 'contoso-\u00E9' }
                @{ Culture = $culture; Name = 'a name of 64 characters'; Value = ('a' * 64); Shown = ('a' * 64) }
                @{ Culture = $culture; Name = 'a name that starts with a hyphen'; Value = '-contoso'; Shown = '-contoso' }
                @{ Culture = $culture; Name = 'a URL'; Value = 'https://contoso.sharepoint.com'; Shown = 'https://contoso.sharepoint.com' }
                @{ Culture = $culture; Name = 'a space inside'; Value = 'con toso'; Shown = 'con toso' }
            }
        ) {
            Invoke-UnderCulture -Culture $Culture -Action {
                $result = Resolve-TestValue -Name 'TenantName' -Value $Value

                $result.Value | Should -BeNullOrEmpty
                $result.Error | Should -BeLike 'must be letters, digits and hyphens only*not a URL (now: ''*'').'
                $result.Error | Should -BeLike "*(now: '$Shown')."
            }
        }

        It 'lowercases the name that it accepts, under <Culture>' -ForEach @(
            @{ Culture = 'en-US' }
            @{ Culture = 'tr-TR' }
        ) {
            $path = New-TestConfigWithReport -Body "@{ TenantName = 'KIWI-IKI'; Inventory = @{ UsageReport = 'usage.csv' } }"
            Invoke-UnderCulture -Culture $Culture -Action {
                $setting = Get-TestSetting -Path $path

                $setting.TenantName | Should -BeExactly 'kiwi-iki'
                $setting.AdminUrl | Should -BeExactly 'https://kiwi-iki-admin.sharepoint.com'
            }
        }

        It 'refuses a Kelvin sign in the settings file, and does not read it as the letter k' {
            $path = New-TestConfigWithReport -Body "@{ TenantName = 'cont$([char]0x212A)so'; Inventory = @{ UsageReport = 'usage.csv' } }"

            { Get-TestSetting -Path $path } | Should -Throw -ExpectedMessage '*TenantName*(now: ''cont\u212Aso'')*'
        }
    }

    Context 'RefusedTenants holds tenant names only' {
        It 'refuses the entry <Name>, which could never be the name of a tenant, and writes it so that it can be read' -ForEach @(
            @{ Name = 'with a Kelvin sign'; Value = "cont$([char]0x212A)so"; Shown = 'cont\u212Aso' }
            @{ Name = 'with a dotted capital I'; Value = "$([char]0x0130)stanbul"; Shown = '\u0130stanbul' }
            @{ Name = 'that is the address of a site'; Value = 'contoso.sharepoint.com'; Shown = 'contoso.sharepoint.com' }
            @{ Name = 'that is the address of the admin site'; Value = 'contoso-admin.sharepoint.com'; Shown = 'contoso-admin.sharepoint.com' }
            @{ Name = 'with a space'; Value = 'con toso'; Shown = 'con toso' }
            @{ Name = 'with a zero-width space'; Value = "con$([char]0x200B)toso"; Shown = 'con\u200Btoso' }
        ) {
            $result = Resolve-TestValue -Name 'RefusedTenants' -Value @('fabrikam', $Value)

            @($result.Value) | Should -HaveCount 0
            $result.Error | Should -BeLike 'has an entry that must be letters, digits and hyphens only*not a URL (now: ''*'').'
            $result.Error | Should -BeLike "*(now: '$Shown')."
        }

        It 'accepts a list of tenant names, in any case, and an empty list' {
            (Resolve-TestValue -Name 'RefusedTenants' -Value @('Fabrikam', 'KIWI-IKI', '1abc')).Error | Should -BeExactly ''
            (Resolve-TestValue -Name 'RefusedTenants' -Value @()).Error | Should -BeExactly ''
        }

        It 'accepts one text where a list is expected' {
            $result = Resolve-TestValue -Name 'RefusedTenants' -Value 'Fabrikam'

            $result.Error | Should -BeExactly ''
            @($result.Value) | Should -Be @('Fabrikam')
        }

        It 'stops the tool when the settings file lists an entry that is not a tenant name' {
            $path = New-TestConfigWithReport -Body "@{ TenantName = 'contoso'; RefusedTenants = @('fabrikam', 'contoso.sharepoint.com'); Inventory = @{ UsageReport = 'usage.csv' } }"

            { Get-TestSetting -Path $path } | Should -Throw -ExpectedMessage '*RefusedTenants*has an entry that must be*(now: ''contoso.sharepoint.com'')*'
        }
    }

    Context 'The names of the settings are compared one character at a time' {
        BeforeAll {
            $script:Hidden = [string][char]0x200B
            $script:Soft = [string][char]0xAD
        }

        It 'stops on <Name>, and shows the hidden character, instead of dropping the setting without a word' -ForEach @(
            @{ Name = 'a shared setting with a zero-width space in its name'; Body = "@{{ TenantName = 'contosoprod'; 'Refused{0}Tenants' = @('contosoprod'); Inventory = @{{ UsageReport = 'usage.csv' }} }}"; Message = "*Unknown setting 'Refused\u200BTenants'*Did you mean 'RefusedTenants'*" }
            @{ Name = 'a shared setting with a soft hyphen in its name'; Body = "@{{ TenantName = 'contoso'; 'Output{1}Folder' = 'x'; Inventory = @{{ UsageReport = 'usage.csv' }} }}"; Message = "*Unknown setting 'Output\u00ADFolder'*Did you mean 'OutputFolder'*" }
            @{ Name = 'a section with a zero-width space in its name'; Body = "@{{ TenantName = 'contoso'; 'Inven{0}tory' = @{{ UsageReport = 'usage.csv' }} }}"; Message = "*Unknown setting 'Inven\u200Btory'*Did you mean 'Inventory'*" }
            @{ Name = 'a setting of a section with a zero-width space in its name'; Body = "@{{ TenantName = 'contoso'; Inventory = @{{ 'Usage{0}Report' = 'usage.csv' }} }}"; Message = "*Inventory section: Unknown setting 'Usage\u200BReport'*Did you mean 'UsageReport'*" }
        ) {
            $path = New-TestConfigWithReport -Body ($Body -f $script:Hidden, $script:Soft)

            { Get-TestSetting -Path $path } | Should -Throw -ExpectedMessage $Message
        }

        It 'still reads <Written> written in another case, under <Culture>' -ForEach @(
            foreach ($culture in 'en-US', 'tr-TR') {
                @{ Culture = $culture; Written = 'OUTPUTFOLDER'; Body = "@{ TenantName = 'contoso'; OUTPUTFOLDER = 'out'; Inventory = @{ UsageReport = 'usage.csv' } }"; Check = 'Shared' }
                @{ Culture = $culture; Written = 'outputfolder'; Body = "@{ TenantName = 'contoso'; outputfolder = 'out'; Inventory = @{ UsageReport = 'usage.csv' } }"; Check = 'Shared' }
                @{ Culture = $culture; Written = 'a section and a setting of it'; Body = "@{ TenantName = 'contoso'; inventory = @{ usagereport = 'usage.csv' } }"; Check = 'Inventory' }
            }
        ) {
            $path = New-TestConfigWithReport -Body $Body
            Invoke-UnderCulture -Culture $Culture -Action {
                $s = Get-TestSetting -Path $path

                switch ($Check) {
                    'Shared' { $s.OutputFolder | Should -Be (Join-Path -Path (Split-Path -Path $path -Parent) -ChildPath 'out') }
                    'Inventory' { $s.Inventory.UsageReport | Should -Be (Join-Path -Path (Split-Path -Path $path -Parent) -ChildPath 'usage.csv') }
                }
            }
        }

        It 'says where a setting belongs when it is written in another case in the wrong place: <Name>' -ForEach @(
            @{ Name = 'a shared setting in Inventory'; Body = "@{ TenantName = 'contoso'; Inventory = @{ tenantname = 'x' } }"; Message = "*'TenantName' is a shared setting*" }
            @{ Name = 'an Inventory setting at the top'; Body = "@{ TenantName = 'contoso'; usagereport = 'usage.csv' }"; Message = "*'UsageReport' belongs in the Inventory section*" }
        ) {
            $path = New-TestConfigWithReport -Body $Body

            { Get-TestSetting -Path $path } | Should -Throw -ExpectedMessage $Message
        }
    }
}

Describe 'Get-SPSSunsetSimilarName' {
    It 'suggests <Expected> for <Name>' -ForEach @(
        @{ Name = 'UsageReprt'; Expected = 'UsageReport' }
        @{ Name = 'usagereport'; Expected = 'UsageReport' }
        @{ Name = 'TenantNam'; Expected = 'TenantName' }
        @{ Name = 'OutputFolde'; Expected = 'OutputFolder' }
        @{ Name = 'Completely different'; Expected = '' }
    ) {
        $candidates = @('UsageReport', 'TenantName', 'OutputFolder', 'RefusedTenants')
        $result = & $script:Module { param($n, $c) Get-SPSSunsetSimilarName -Name $n -Candidate $c } $Name $candidates

        $result | Should -Be $Expected
    }
}
