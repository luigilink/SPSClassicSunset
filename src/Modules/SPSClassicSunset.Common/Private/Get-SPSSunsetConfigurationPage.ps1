function Get-SPSSunsetConfigurationPage {
    <#
        .SYNOPSIS
        Builds the text of the Configuration page of the wiki from the settings schema.

        .DESCRIPTION
        The page is generated, so that a setting cannot exist without its documentation.
        tools/Update-Documentation.ps1 writes it, and a test fails when the committed page differs
        from this text. The text uses LF line endings.

        .EXAMPLE
        Get-SPSSunsetConfigurationPage
    #>
    [CmdletBinding()]
    [OutputType([System.String])]
    param ()

    $schema = @(Get-SPSSunsetSettingSchema)
    $lines = [System.Collections.Generic.List[System.String]]::new()

    $tick = [System.Char]96
    $quote = {
        param($Values)
        ($Values | ForEach-Object { "$tick$_$tick" }) -join ', '
    }

    $typeText = {
        param($Row)
        switch ($Row.Type) {
            'String' { 'text' }
            'Guid' { 'GUID' }
            'Path' { if ($Row.Kind -eq 'Folder') { 'folder path' } else { 'file path' } }
            'PathList' { 'list of file paths' }
            'StringList' { 'list of texts' }
            'Choice' { "one of $(& $quote $Row.Values)" }
            'ChoiceList' { "list of $(& $quote $Row.Values)" }
            'Int' { "whole number, $($Row.Min) to $($Row.Max)" }
            'Double' { "number, $($Row.Min) to $($Row.Max)" }
            'Bool' { '`$true` or `$false`' }
            default { $Row.Type }
        }
    }

    $phaseText = {
        param($Phases)
        if ($Phases.Count -eq 0) { return 'no' }
        ($Phases -join ', ')
    }

    $lines.Add('# Configuration')
    $lines.Add('')
    $lines.Add('> This page is generated from the settings schema of the module. Do not edit it by hand: change the schema, then run `tools/Update-Documentation.ps1`. A test fails when this page is out of date.')
    $lines.Add('')
    $lines.Add('SPSClassicSunset reads its settings from one PowerShell data file (`.psd1`). Copy [`src/config/SPSClassicSunset.example.psd1`](https://github.com/luigilink/SPSClassicSunset/blob/main/src/config/SPSClassicSunset.example.psd1), fill it in, and give it to the script:')
    $lines.Add('')
    $lines.Add('```powershell')
    $lines.Add('pwsh ./src/SPSClassicSunset.ps1 -ConfigFile ./contoso.psd1 -Phase Inventory')
    $lines.Add('```')
    $lines.Add('')
    $lines.Add('## How the file is read')
    $lines.Add('')
    $lines.Add('- The file holds data only. It is read with `Import-PowerShellDataFile`, so no code in it ever runs.')
    $lines.Add('- Shared settings are written at the top of the file. The settings of one phase are written in the section of that phase (`Inventory`).')
    $lines.Add('- The whole file is checked before anything runs, and every problem is reported at once.')
    $lines.Add('- An unknown setting stops the tool, so that a typo cannot silently disable a safeguard. The message suggests the closest name and says when a setting is in the wrong section.')
    $lines.Add('- Types are strict. A number is written `25`, not `''25''`, and a boolean is `$true` or `$false`, never `''false''` (a non-empty text would count as true).')
    $lines.Add('- A relative path is relative to the folder of the settings file, not to the current folder. Both `\` and `/` are accepted.')
    $lines.Add('- The required settings and the existence of the input files are checked for the requested phase only.')
    $lines.Add('- The tool refuses the Microsoft corporate tenants (`microsoft` and `microsoftonline`) whatever the settings say. `RefusedTenants` only adds names.')

    $sections = @(
        @{ Name = 'Shared'; Title = 'Shared settings'; Intro = 'Written at the top of the file.' }
        @{ Name = 'Inventory'; Title = 'Inventory section'; Intro = 'Written inside `Inventory = @{ ... }`. Only the Inventory phase uses them.' }
    )

    foreach ($section in $sections) {
        $lines.Add('')
        $lines.Add("## $($section.Title)")
        $lines.Add('')
        $lines.Add($section.Intro)
        $lines.Add('')
        $lines.Add('| Setting | Type | Default | Required in | Used by | Description |')
        $lines.Add('|---------|------|---------|-------------|---------|-------------|')
        foreach ($row in @($schema | Where-Object { $_.Section -eq $section.Name })) {
            $required = & $phaseText @($row.RequiredIn)
            $used = & $phaseText @($row.UsedIn)
            $lines.Add("| ``$($row.Name)`` | $(& $typeText $row) | $($row.DefaultText) | $required | $used | $($row.Description) |")
        }
    }

    $lines.Add('')
    $lines.Add('## Checks across settings')
    $lines.Add('')
    $lines.Add('- `TenantName` must not be a refused tenant.')
    $lines.Add('')

    $lines -join "`n"
}
