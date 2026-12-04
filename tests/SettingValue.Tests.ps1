BeforeAll {
    $manifest = Join-Path -Path $PSScriptRoot -ChildPath '../src/Modules/SPSClassicSunset.Common/SPSClassicSunset.Common.psd1'
    $script:Module = Import-Module -Name $manifest -Force -PassThru

    # A row of the schema for a type that the schema does not use yet: the reader of the values handles every type, so that
    # the settings that the next features add are checked by rules that are already tested.
    function script:Resolve-Row {
        param([hashtable]$Definition, $Value)
        $merged = @{ Name = 'Test'; Type = 'String'; Min = $null; Max = $null; Pattern = ''; PatternHint = ''; Values = @(); Kind = ''; MustExist = $false; AllowEmpty = $false; NoEcho = $false }
        foreach ($key in $Definition.Keys) {
            $merged[$key] = $Definition[$key]
        }

        $schemaRow = [PSCustomObject]$merged
        & $script:Module { param($r, $v, $f) Resolve-SPSSunsetSettingValue -Row $r -Value $v -BaseFolder $f } $schemaRow $Value $TestDrive
    }
}

Describe 'Resolve-SPSSunsetSettingValue' {
    Context 'Bool' {
        It 'accepts <Value>' -ForEach @(@{ Value = $true }, @{ Value = $false }) {
            (Resolve-Row -Definition @{ Type = 'Bool' } -Value $Value).Error | Should -BeExactly ''
        }

        It 'refuses the text <Value>, which would count as true' -ForEach @(@{ Value = 'false' }, @{ Value = 'true' }, @{ Value = '' }) {
            (Resolve-Row -Definition @{ Type = 'Bool' } -Value $Value).Error | Should -BeLike 'must be $true or $false*'
        }
    }

    Context 'Int' {
        It 'accepts a whole number inside the range' {
            $result = Resolve-Row -Definition @{ Type = 'Int'; Min = 1; Max = 10 } -Value 5

            $result.Error | Should -BeExactly ''
            $result.Value | Should -Be 5
        }

        It 'refuses <Name>' -ForEach @(
            @{ Name = 'the text 5'; Value = '5'; Message = 'must be a whole number*' }
            @{ Name = 'a decimal'; Value = 1.5; Message = 'must be a whole number*' }
            @{ Name = 'a number under the range'; Value = 0; Message = 'must be between 1 and 10*' }
            @{ Name = 'a number over the range'; Value = 11; Message = 'must be between 1 and 10*' }
            @{ Name = 'null'; Value = $null; Message = 'must be a whole number*' }
        ) {
            (Resolve-Row -Definition @{ Type = 'Int'; Min = 1; Max = 10 } -Value $Value).Error | Should -BeLike $Message
        }
    }

    Context 'Double' {
        It 'accepts a decimal inside the range' {
            (Resolve-Row -Definition @{ Type = 'Double'; Min = 0; Max = 10 } -Value 1.5).Error | Should -BeExactly ''
        }

        It 'refuses the text 1' {
            (Resolve-Row -Definition @{ Type = 'Double'; Min = 0; Max = 10 } -Value '1').Error | Should -BeLike 'must be a number*'
        }
    }

    Context 'Guid' {
        It 'gives a GUID in lowercase' {
            $result = Resolve-Row -Definition @{ Type = 'Guid' } -Value '11111111-AAAA-3333-4444-555555555555'

            $result.Error | Should -BeExactly ''
            $result.Value | Should -BeExactly '11111111-aaaa-3333-4444-555555555555'
        }

        It 'refuses <Name>' -ForEach @(
            @{ Name = 'a text that is not a GUID'; Value = 'abc' }
            @{ Name = 'a GUID of zeros'; Value = '00000000-0000-0000-0000-000000000000' }
            @{ Name = 'a number'; Value = 5 }
        ) {
            (Resolve-Row -Definition @{ Type = 'Guid' } -Value $Value).Error | Should -BeLike 'must be a GUID*'
        }
    }

    Context 'Choice and ChoiceList' {
        It 'reads a choice in another case, and gives the spelling of the schema' {
            $result = Resolve-Row -Definition @{ Type = 'Choice'; Values = @('Culture', 'Tab') } -Value ' TAB '

            $result.Error | Should -BeExactly ''
            $result.Value | Should -BeExactly 'Tab'
        }

        It 'refuses a value that is not a choice, and a hidden character' {
            (Resolve-Row -Definition @{ Type = 'Choice'; Values = @('Culture', 'Tab') } -Value 'Space').Error | Should -BeLike 'must be one of: Culture, Tab*'
            (Resolve-Row -Definition @{ Type = 'Choice'; Values = @('Culture', 'Tab') } -Value "Cult$([char]0x200B)ure").Error | Should -BeLike "*(now: 'Cult\u200Bure')."
        }

        It 'reads a list of choices, without a duplicate' {
            $result = Resolve-Row -Definition @{ Type = 'ChoiceList'; Values = @('ReadOnly', 'Unlock') } -Value @('readonly', 'READONLY')

            $result.Error | Should -BeExactly ''
            @($result.Value) | Should -Be @('ReadOnly')
        }

        It 'refuses a list that holds a value that is not a choice' {
            (Resolve-Row -Definition @{ Type = 'ChoiceList'; Values = @('ReadOnly', 'Unlock') } -Value @('ReadOnly', 'NoAccess')).Error | Should -BeLike 'must hold values among: ReadOnly, Unlock*'
        }
    }

    Context 'Lists' {
        It 'refuses an empty list unless the row allows it' {
            (Resolve-Row -Definition @{ Type = 'StringList' } -Value @()).Error | Should -BeLike 'must hold at least one value*'
            (Resolve-Row -Definition @{ Type = 'StringList'; AllowEmpty = $true } -Value @()).Error | Should -BeExactly ''
        }

        It 'refuses <Name>' -ForEach @(
            @{ Name = 'null'; Value = $null }
            @{ Name = 'a number'; Value = 5 }
            @{ Name = 'a hashtable'; Value = @{ a = 1 } }
            @{ Name = 'a list with a number in it'; Value = @('a', 5) }
            @{ Name = 'a list with an empty text in it'; Value = @('a', ' ') }
        ) {
            (Resolve-Row -Definition @{ Type = 'StringList'; AllowEmpty = $true } -Value $Value).Error | Should -Not -BeNullOrEmpty
        }
    }

    Context 'Path and PathList' {
        It 'gives a full path, relative to the folder of the settings file' {
            $result = Resolve-Row -Definition @{ Type = 'Path'; Kind = 'Folder' } -Value 'Reports/2026'

            $result.Error | Should -BeExactly ''
            $result.Value | Should -Be ([System.IO.Path]::GetFullPath((Join-Path -Path $TestDrive -ChildPath (Join-Path -Path 'Reports' -ChildPath '2026'))))
        }

        It 'checks that a file exists only when the row asks for it' {
            $row = [PSCustomObject]@{ Name = 'Test'; Type = 'Path'; Kind = 'File'; MustExist = $true }
            $missing = & $script:Module { param($r, $f) Resolve-SPSSunsetSettingValue -Row $r -Value 'nope.csv' -BaseFolder $f } $row $TestDrive
            $unchecked = & $script:Module { param($r, $f) Resolve-SPSSunsetSettingValue -Row $r -Value 'nope.csv' -BaseFolder $f -CheckExistence:$false } $row $TestDrive
            $checked = & $script:Module { param($r, $f) Resolve-SPSSunsetSettingValue -Row $r -Value 'nope.csv' -BaseFolder $f -CheckExistence } $row $TestDrive

            $missing.Error | Should -BeExactly ''
            $unchecked.Error | Should -BeExactly ''
            $checked.Error | Should -BeLike 'was not found*'
        }

        It 'refuses a path that is not text' {
            (Resolve-Row -Definition @{ Type = 'Path' } -Value 5).Error | Should -BeLike 'must be text*'
        }

        It 'gives an empty value for an empty path' {
            $result = Resolve-Row -Definition @{ Type = 'Path' } -Value ' '

            $result.Error | Should -BeExactly ''
            $result.Value | Should -BeExactly ''
        }
    }

    Context 'String' {
        It 'trims the text and applies the pattern' {
            (Resolve-Row -Definition @{ Type = 'String'; Pattern = '\A[a-z]+\z'; PatternHint = 'letters' } -Value ' abc ').Value | Should -BeExactly 'abc'
            (Resolve-Row -Definition @{ Type = 'String'; Pattern = '\A[a-z]+\z'; PatternHint = 'letters' } -Value 'ab1').Error | Should -BeLike 'must be letters (now: ''ab1'').'
        }

        It 'never repeats a value that may be a secret' {
            $result = Resolve-Row -Definition @{ Type = 'String'; Pattern = '\A[a-z]+\z'; PatternHint = 'letters'; NoEcho = $true } -Value 'ab1-secret'

            $result.Error | Should -Be 'must be letters.'
        }

        It 'refuses an empty text and a text that is not text' {
            (Resolve-Row -Definition @{ Type = 'String' } -Value ' ').Error | Should -BeLike 'must be a text that is not empty*'
            (Resolve-Row -Definition @{ Type = 'String' } -Value 5).Error | Should -BeLike 'must be a text that is not empty*'
        }
    }

    It 'refuses a type that it does not know' {
        (Resolve-Row -Definition @{ Type = 'Color' } -Value 'red').Error | Should -BeLike 'has a type the tool does not know*'
    }
}

Describe 'ConvertTo-SPSSunsetVisibleText' {
    It 'writes <Name> as \uXXXX' -ForEach @(
        @{ Name = 'a soft hyphen'; Text = "Site$([char]0xAD)Id"; Expected = 'Site\u00ADId'; AsciiOnly = $false }
        @{ Name = 'a zero-width space'; Text = "a$([char]0x200B)b"; Expected = 'a\u200Bb'; AsciiOnly = $false }
        @{ Name = 'a Kelvin sign, in ASCII only'; Text = "cont$([char]0x212A)so"; Expected = 'cont\u212Aso'; AsciiOnly = $true }
        @{ Name = 'an accented letter, in ASCII only'; Text = 'é'; Expected = '\u00E9'; AsciiOnly = $true }
    ) {
        $result = & $script:Module { param($t, $a) ConvertTo-SPSSunsetVisibleText -Text $t -AsciiOnly:$a } $Text $AsciiOnly

        $result | Should -BeExactly $Expected
    }

    It 'leaves a plain text and an accented letter alone when ASCII only is not asked' {
        & $script:Module { ConvertTo-SPSSunsetVisibleText -Text 'Contoso é' } | Should -BeExactly 'Contoso é'
        & $script:Module { ConvertTo-SPSSunsetVisibleText -Text '' } | Should -BeExactly ''
        & $script:Module { ConvertTo-SPSSunsetVisibleText -Text $null } | Should -BeExactly ''
    }
}

Describe 'The refused tenants' {
    It 'always has the Microsoft tenants first, once each, in lowercase' {
        $list = & $script:Module { Get-SPSSunsetRefusedTenantList -RefusedTenant 'Fabrikam', 'MICROSOFT', 'fabrikam' }

        @($list) | Should -Be @('microsoft', 'microsoftonline', 'fabrikam')
    }

    It 'refuses <Name>' -ForEach @(
        @{ Name = 'an empty name'; Tenant = '' }
        @{ Name = 'a null name'; Tenant = $null }
        @{ Name = 'microsoft in capitals'; Tenant = 'MICROSOFT' }
        @{ Name = 'microsoft with spaces around'; Tenant = ' microsoft ' }
    ) {
        & $script:Module { param($t) Test-SPSSunsetRefusedTenant -TenantName $t } $Tenant | Should -BeTrue
    }

    It 'does not refuse a tenant that is not listed' {
        & $script:Module { Test-SPSSunsetRefusedTenant -TenantName 'contoso' -RefusedTenant 'fabrikam' } | Should -BeFalse
    }
}

Describe 'The paths' {
    It 'resolves a path against the folder that it is given, not the current folder, and accepts both separators' {
        $result = & $script:Module { param($f) ConvertTo-SPSSunsetPath -Path 'a\b/c.csv' -BaseFolder $f } $TestDrive

        $result | Should -Be ([System.IO.Path]::GetFullPath((Join-Path -Path $TestDrive -ChildPath (Join-Path -Path 'a' -ChildPath (Join-Path -Path 'b' -ChildPath 'c.csv')))))
    }

    It 'leaves an absolute path alone' {
        $absolute = [System.IO.Path]::GetFullPath((Join-Path -Path $TestDrive -ChildPath 'x.csv'))

        & $script:Module { param($p, $f) ConvertTo-SPSSunsetPath -Path $p -BaseFolder $f } $absolute 'elsewhere' | Should -Be $absolute
    }

    It 'refuses a path of another provider' {
        { & $script:Module { Resolve-SPSSunsetFileSystemPath -Path 'Env:\PATH' } } | Should -Throw -ExpectedMessage '*not a path of the file system*'
    }
}
