function Get-SPSSunsetInventoryPage {
    <#
        .SYNOPSIS
        Builds the text of the Inventory page of the wiki from the table of the columns.

        .DESCRIPTION
        The page is generated, so that a column cannot exist without its documentation. tools/Update-Documentation.ps1 writes it, and a test fails
        when the committed page differs from this text. The text uses LF line endings.

        .EXAMPLE
        Get-SPSSunsetInventoryPage
    #>
    [CmdletBinding()]
    [OutputType([System.String])]
    param ()

    $tick = [System.Char]96
    $lines = [System.Collections.Generic.List[System.String]]::new()

    $lines.Add('# Inventory file')
    $lines.Add('')
    $lines.Add('> This page is generated from the table of the columns of the module. Do not edit it by hand: change the table, then run `tools/Update-Documentation.ps1`. A test fails when this page is out of date.')
    $lines.Add('')
    $lines.Add('The Inventory phase writes one CSV file, `inventory-<time of the run>.csv` (for example `inventory-20261028T163000Z.csv`), in the `OutputFolder` of the settings. It has one line per site that the inventory keeps: the classic sites and the sites to review. The sites that are left out (modern, of the service, deleted) are not in it.')
    $lines.Add('')
    $lines.Add('## How the file is written')
    $lines.Add('')
    $lines.Add('- **Made to be opened in a spreadsheet.** UTF-8 with a byte order mark, so that Excel reads the accents; Windows line endings; and the separator of the `CsvDelimiter` setting (a semicolon for French and German by default, a comma otherwise).')
    $lines.Add('- **The same on every machine.** Dates are ISO 8601 (`2026-10-28`), the time of the run is `20261028T163000Z`, sizes are whole megabytes, numbers have digits only. Nothing depends on the culture of the machine that wrote the file. Excel shows an ISO date in the format of its language and, when it saves the file again, may write it in that format: name the format in `CsvDateFormats` to read it back.')
    $lines.Add('- **Unknown is empty, never 0.** A value that the report does not give (a last activity, a size) is an empty cell: `0` would say that the value is known.')
    $lines.Add('- **A text from the tenant is never a formula.** A text that starts with `=`, `+`, `-`, `@`, a tab or a carriage return gets a leading apostrophe, so that a spreadsheet does not run it (CSV injection, CWE-1236).')
    $lines.Add('- **A file that is half written is never left.** The lines go to a `.partial` file that takes its name only when it is complete. A run that stops half-way leaves no file that looks like the inventory.')
    $lines.Add('- **Never overwritten.** An existing file is not replaced: a run that starts in the same second as an earlier one stops.')
    $lines.Add('- **Personal data.** The file holds the names and the sign-in names of the owners. The output folder is checked before the report is read, and the tool refuses a folder that is inside a repository or inside the folder of the tool, so that the file cannot be committed. The `.gitignore` of the repository also blocks `*.csv` and `Reports/`.')
    $lines.Add('')
    $lines.Add('## Columns')
    $lines.Add('')
    $lines.Add('| Column | Kind | Description |')
    $lines.Add('|--------|------|-------------|')
    foreach ($column in Get-SPSSunsetInventoryColumn) {
        $lines.Add("| $tick$($column.Name)$tick | $($column.Kind) | $($column.Description) |")
    }

    $lines.Add('')
    $lines.Add('## Kinds of values')
    $lines.Add('')
    $lines.Add('- **Text:** a text that comes from the tenant, neutralized against formula injection.')
    $lines.Add('- **Guid:** a GUID in lowercase. Empty when the value is empty, is not a GUID or is all zeros.')
    $lines.Add('- **Boolean:** `True` or `False`.')
    $lines.Add('- **WholeNumber:** digits only. Unknown stays empty.')
    $lines.Add('- **Megabytes:** a size in bytes written as whole megabytes (1 MB = 1,048,576 bytes), rounded half away from zero. Unknown stays empty.')
    $lines.Add('- **Date:** ISO 8601, in UTC (`2026-10-28`).')
    $lines.Add('- **Run:** the time of the run, in the compact form `20261028T163000Z`.')
    $lines.Add('')

    $lines -join "`n"
}
