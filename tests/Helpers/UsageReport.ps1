# Writes CSV files in the shapes that the usage report comes in, for the tests that read it. Everything in them is made up.

$script:UsageHeader = @(
    'Report Refresh Date', 'Site Id', 'Site URL', 'Owner Display Name', 'Is Deleted', 'Last Activity Date', 'Site Sensitivity Label Id',
    'External Sharing', 'Unmanaged Device Policy', 'Geo Location', 'File Count', 'Active File Count', 'Page View Count', 'Visited Page Count',
    'Anonymous Link Count', 'Company Link Count', 'Secure Link For Guest Count', 'Secure Link For Member Count', 'Storage Used (Byte)',
    'Storage Allocated (Byte)', 'Root Web Template', 'Owner Principal Name', 'Report Period'
)

# One row of the report, with the values of a made-up classic team site. An override replaces a value by the name of its column.
function script:New-UsageRow {
    param([hashtable]$Override = @{})

    $row = [ordered]@{
        'Report Refresh Date'          = '2026-10-26'
        'Site Id'                      = '11111111-2222-3333-4444-555555555555'
        'Site URL'                     = 'https://contoso.sharepoint.com/sites/ClassicDemo01'
        'Owner Display Name'           = 'Alex Example'
        'Is Deleted'                   = 'False'
        'Last Activity Date'           = '2026-09-30'
        'Site Sensitivity Label Id'    = ''
        'External Sharing'             = 'False'
        'Unmanaged Device Policy'      = 'None'
        'Geo Location'                 = 'EUR'
        'File Count'                   = '641'
        'Active File Count'            = '62'
        'Page View Count'              = '259'
        'Visited Page Count'           = '13'
        'Anonymous Link Count'         = '0'
        'Company Link Count'           = '0'
        'Secure Link For Guest Count'  = '0'
        'Secure Link For Member Count' = '4'
        'Storage Used (Byte)'          = '6875070397'
        'Storage Allocated (Byte)'     = '1073741824000'
        'Root Web Template'            = 'Team Site'
        'Owner Principal Name'         = 'alex@contoso.com'
        'Report Period'                = '30'
    }

    foreach ($key in $Override.Keys) {
        $row[$key] = $Override[$key]
    }

    $row
}

# The text of a CSV value: quoted when it holds the separator, a quote or a line break.
function script:ConvertTo-TestCsvField {
    param([string]$Value, [string]$Delimiter = ',')

    if ($Value.Contains($Delimiter) -or $Value.Contains('"') -or $Value.Contains("`n") -or $Value.Contains("`r")) {
        '"' + $Value.Replace('"', '""') + '"'
    }
    else {
        $Value
    }
}

# Writes a text as it is, in an encoding: Utf8Bom, Utf8, Utf16, Utf16BE or Windows1252.
function script:Write-TestCsvText {
    param([string]$Path, [string]$Text, [string]$Encoding = 'Utf8Bom')

    [System.Text.Encoding]::RegisterProvider([System.Text.CodePagesEncodingProvider]::Instance)
    $bytes = switch ($Encoding) {
        'Utf8Bom' { [byte[]](0xEF, 0xBB, 0xBF) + [System.Text.UTF8Encoding]::new($false).GetBytes($Text) }
        'Utf8' { [System.Text.UTF8Encoding]::new($false).GetBytes($Text) }
        'Utf16' { [byte[]](0xFF, 0xFE) + [System.Text.UnicodeEncoding]::new($false, $false).GetBytes($Text) }
        'Utf16BE' { [byte[]](0xFE, 0xFF) + [System.Text.UnicodeEncoding]::new($true, $false).GetBytes($Text) }
        'Windows1252' { [System.Text.Encoding]::GetEncoding(1252).GetBytes($Text) }
        default { throw "Unknown encoding '$Encoding'." }
    }

    if ($null -eq $bytes) {
        $bytes = [byte[]]::new(0)
    }

    [System.IO.File]::WriteAllBytes($Path, $bytes)
}

# Writes a usage report. Row is a list of rows (see New-UsageRow); Header defaults to the columns of the report. NewLine is the one that
# the program that saves the file puts between the lines, and Prefix is text before the header (a blank line, a sep= line).
function script:Write-UsageReport {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [object[]]$Row = @((New-UsageRow)),
        [string[]]$Header = $script:UsageHeader,
        [string]$Encoding = 'Utf8Bom',
        [string]$Delimiter = ',',
        [string]$NewLine = "`r`n",
        [string]$Prefix = '',
        [switch]$NoFinalNewLine
    )

    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add(($Header | ForEach-Object { ConvertTo-TestCsvField -Value $_ -Delimiter $Delimiter }) -join $Delimiter)
    foreach ($item in $Row) {
        $lines.Add((@($Header | ForEach-Object { ConvertTo-TestCsvField -Value ([string]$item[$_]) -Delimiter $Delimiter })) -join $Delimiter)
    }

    $text = $Prefix + ($lines -join $NewLine) + $(if ($NoFinalNewLine) { '' } else { $NewLine })
    Write-TestCsvText -Path $Path -Text $text -Encoding $Encoding
}
