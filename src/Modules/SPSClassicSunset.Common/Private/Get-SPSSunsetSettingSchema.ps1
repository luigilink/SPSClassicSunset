function Get-SPSSunsetSettingSchema {
    <#
        .SYNOPSIS
        Returns the table that describes every key of the settings file.

        .DESCRIPTION
        This table is the single source of truth for the settings: Get-SPSSunsetSetting reads it to
        validate the file and to apply the defaults, tools/Update-Documentation.ps1 reads it to write
        the Configuration page, and a test checks that the example file mentions every key.

        Each row has: Section (Shared or Inventory; Shared keys are written at the top of the file,
        the others inside the section of their phase), Name, Type (String, Guid, Path, PathList,
        StringList, Choice, ChoiceList, Int, Double, Bool), Default, DefaultText (for the
        documentation), RequiredIn and UsedIn (phases), Min and Max, Pattern and PatternHint (for a
        String, and for each entry of a StringList: a .NET regular expression that is matched as it is
        written, one character at a time, with no case folding and no culture, so that the Kelvin sign
        and a dotted capital I are not the letters k and i), Values, Kind (File or Folder, for the
        paths), MustExist, AllowEmpty (lists), NoEcho (a String that may hold a secret by mistake: a
        message about it never tells what it was given) and Description.

        .EXAMPLE
        Get-SPSSunsetSettingSchema | Where-Object { $_.Section -eq 'Inventory' }
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.PSObject[]])]
    param ()

    $inventory = @('Inventory')

    $definitions = @(
        @{
            Section = 'Shared'; Name = 'TenantName'; Type = 'String'; RequiredIn = $inventory; UsedIn = $inventory
            Pattern = '\A[A-Za-z0-9][A-Za-z0-9-]{0,62}\z'
            PatternHint = 'letters, digits and hyphens only, starting with a letter or a digit, 63 characters at most: the first part of the SharePoint address (contoso for contoso.sharepoint.com), not a URL'
            Description = 'Name of the tenant: the first part of the SharePoint address (`contoso` for `contoso.sharepoint.com`).'
        }
        @{
            Section = 'Shared'; Name = 'ClientId'; Type = 'Guid'; UsedIn = $inventory
            Description = 'Application (client) ID of the Microsoft Entra app registration that the tool signs in with. The setup script `src/Register-SPSClassicSunsetApp.ps1` creates the app and shows it (see the [App registration](App-Registration) page). Required when `Inventory.VerifyOwners` is `$true`, and used only then.'
        }
        @{
            Section = 'Shared'; Name = 'OutputFolder'; Type = 'Path'; Kind = 'Folder'; UsedIn = $inventory
            Default = 'Reports'; DefaultText = '`Reports`'
            Description = 'Folder where the reports are written. It is created when missing. A relative path is relative to the folder of the settings file. Keep it outside the repository: the reports hold the names of sites and of people.'
        }
        @{
            Section = 'Shared'; Name = 'CsvDelimiter'; Type = 'Choice'; UsedIn = $inventory
            Values = @('Culture', ',', ';', 'Tab'); Default = 'Culture'; DefaultText = '`Culture`'
            Description = 'Separator of the CSV files the tool writes: `Culture` (the list separator of the current culture when it is a comma or a semicolon, a semicolon for French and German, a comma otherwise), `,`, `;` or `Tab`. The tool reads any of them.'
        }
        @{
            Section = 'Shared'; Name = 'CsvDateFormats'; Type = 'StringList'; UsedIn = $inventory; AllowEmpty = $true
            Default = @(); DefaultText = '`@()`'
            Description = 'Extra date formats accepted in the CSV files you provide, for example `dd/MM/yyyy`, for a file that a spreadsheet saved again. ISO 8601 dates (`2026-10-26`), which the reports of Microsoft 365 use, are always accepted. The value `Culture` also accepts the date patterns of the current culture. The tool never guesses a format, because a day and a month swapped would change how long a site has been inactive.'
        }
        @{
            Section = 'Shared'; Name = 'MaxReportAgeDays'; Type = 'Int'; UsedIn = $inventory
            Min = 1; Max = 365; Default = 7; DefaultText = '`7`'
            Description = 'A usage report that was refreshed more than this many days before the run is reported as old (a warning, not a refusal): a change made after its refresh date, in the tenant or in the setting that conceals the names, is not in it. The reports are refreshed every few days, so a report is rarely less than two days old.'
        }
        @{
            Section = 'Shared'; Name = 'RefusedTenants'; Type = 'StringList'; UsedIn = $inventory; AllowEmpty = $true
            Pattern = '\A[A-Za-z0-9][A-Za-z0-9-]{0,62}\z'
            PatternHint = 'letters, digits and hyphens only, starting with a letter or a digit, 63 characters at most: the first part of the SharePoint address (contoso for contoso.sharepoint.com), not a URL'
            Default = @(); DefaultText = '`@()`'
            Description = 'Tenant names that the tool refuses, in addition to the built-in list (`microsoft`, `microsoftonline`), which cannot be removed.'
        }
        @{
            Section = 'Inventory'; Name = 'UsageReport'; Type = 'Path'; Kind = 'File'; MustExist = $true; RequiredIn = $inventory; UsedIn = $inventory
            Description = 'The export of the SharePoint site usage report (`SharePointSiteUsageDetail*.csv`) of the Microsoft 365 admin center. The report must show the names of the sites and of their owners: the option that conceals them in all reports must be off (see [Getting Started](Getting-Started)). A relative path is relative to the folder of the settings file.'
        }
        @{
            Section = 'Inventory'; Name = 'VerifyOwners'; Type = 'Bool'; UsedIn = $inventory
            Default = $false; DefaultText = '`$false`'
            Description = 'Verifies the owners of the kept sites through Microsoft Graph: whether the account exists, is enabled, is a member (not a guest) and has a mail address. **Off by default: the Inventory phase then reads the report only and signs in nowhere.** When it is `$true` the tool opens a browser window (sign in with an account of the tenant of `TenantName`), needs `ClientId`, and reads the accounts of the owners, each one once, in batches, read-only (the `User.Read.All` permission of the app). The token is checked before anything is read: the app, the tenant and the permission must be the right ones. An owner that cannot be verified is not written to, and a classic site whose owner is not verified is `REVIEW-NO-OWNER`.'
        }
    )

    $template = [ordered]@{
        Section     = ''
        Name        = ''
        Type        = 'String'
        Default     = $null
        DefaultText = '(none)'
        RequiredIn  = @()
        UsedIn      = @()
        Min         = $null
        Max         = $null
        Pattern     = ''
        PatternHint = ''
        Values      = @()
        Kind        = ''
        MustExist   = $false
        AllowEmpty  = $false
        NoEcho      = $false
        Description = ''
    }

    foreach ($definition in $definitions) {
        $row = [ordered]@{}
        foreach ($property in $template.Keys) {
            if ($definition.ContainsKey($property)) {
                $row[$property] = $definition[$property]
            }
            else {
                $row[$property] = $template[$property]
            }
        }

        [PSCustomObject]$row
    }
}
