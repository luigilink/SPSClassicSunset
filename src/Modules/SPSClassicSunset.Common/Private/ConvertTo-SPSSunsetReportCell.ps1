function ConvertTo-SPSSunsetReportCell {
    <#
        .SYNOPSIS
        Turns one value of a site record into the text of a cell of the inventory file.

        .DESCRIPTION
        The text never depends on the culture of the machine, so that a file written on a French server reads the same on an English one (see
        Get-SPSSunsetInventoryColumn for the kinds):

        - WholeNumber: digits only, no separator. A value that is missing, negative or not a number is unknown and gives an empty cell. It never
          gives 0, because 0 says that the value is known.
        - Megabytes: a size in bytes in whole megabytes (1,048,576 bytes), rounded half away from zero, with the same rules as WholeNumber.
        - Date: 2026-10-28 for a date at midnight UTC, otherwise 2026-10-28T16:30:00Z. A date with no time zone is taken as UTC, a local date is
          converted to UTC.
        - Run: 20261028T163000Z, the form that survives a spreadsheet.
        - Boolean: True or False. A value that is missing gives an empty cell.
        - Guid: lowercase, empty when the value is empty, not a GUID, or all zeros.
        - Text: neutralized against formula injection.

        A date or a flag that cannot be read throws: a file that says something wrong is worse than no file.

        .PARAMETER Kind
        Text, Guid, Boolean, WholeNumber, Megabytes, Date or Run.

        .PARAMETER Value
        The value of the record.

        .EXAMPLE
        ConvertTo-SPSSunsetReportCell -Kind Megabytes -Value 6875070397
    #>
    [CmdletBinding()]
    [OutputType([System.String])]
    param
    (
        [Parameter(Mandatory = $true)]
        [ValidateSet('Text', 'Guid', 'Boolean', 'WholeNumber', 'Megabytes', 'Date', 'Run')]
        [System.String]
        $Kind,

        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [AllowEmptyString()]
        [System.Object]
        $Value
    )

    $invariant = [System.Globalization.CultureInfo]::InvariantCulture

    $toUtc = {
        param($Item)
        if ($Item -is [System.DateTimeOffset]) {
            return $Item.UtcDateTime
        }

        if ($Item -is [System.DateTime]) {
            if ($Item.Kind -eq [System.DateTimeKind]::Local) {
                return $Item.ToUniversalTime()
            }

            return [System.DateTime]::SpecifyKind($Item, [System.DateTimeKind]::Utc)
        }

        ConvertTo-SPSSunsetDate -Text $Item
    }

    $toNumber = {
        param($Item)
        if ($null -eq $Item -or $Item -is [System.Boolean] -or $Item -is [System.DateTime]) {
            return $null
        }

        if ($Item -is [System.String]) {
            try {
                return ConvertTo-SPSSunsetWholeNumber -Text $Item
            }
            catch {
                return $null
            }
        }

        if ($Item -is [System.Int64] -or $Item -is [System.Int32] -or $Item -is [System.Int16] -or $Item -is [System.Byte]) {
            return [System.Int64]$Item
        }

        $null
    }

    switch ($Kind) {
        'Text' {
            return ConvertTo-SPSSunsetSafeText -Text $Value
        }

        'Guid' {
            return ConvertTo-SPSSunsetId -Value $Value
        }

        'Boolean' {
            if ($Value -is [System.Boolean]) {
                return $Value.ToString($invariant)
            }

            $flag = ConvertTo-SPSSunsetBoolean -Text $Value
            if ($null -eq $flag) {
                return ''
            }

            return $flag.ToString($invariant)
        }

        'WholeNumber' {
            $number = & $toNumber $Value
            if ($null -eq $number -or $number -lt 0) {
                return ''
            }

            return $number.ToString('D', $invariant)
        }

        'Megabytes' {
            $bytes = & $toNumber $Value
            if ($null -eq $bytes -or $bytes -lt 0) {
                return ''
            }

            $megabytes = [System.Math]::Round([System.Decimal]$bytes / 1048576, [System.MidpointRounding]::AwayFromZero)
            return $megabytes.ToString('0', $invariant)
        }

        'Date' {
            if ($null -eq $Value -or ($Value -is [System.String] -and -not $Value.Trim())) {
                return ''
            }

            $date = & $toUtc $Value
            if ($date.TimeOfDay -eq [System.TimeSpan]::Zero) {
                return $date.ToString('yyyy-MM-dd', $invariant)
            }

            return $date.ToString('yyyy-MM-ddTHH:mm:ss', $invariant) + 'Z'
        }

        'Run' {
            $date = & $toUtc $Value
            return $date.ToString('yyyyMMddTHHmmss', $invariant) + 'Z'
        }
    }
}
