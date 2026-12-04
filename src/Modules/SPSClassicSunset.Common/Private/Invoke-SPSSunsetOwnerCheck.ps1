function Invoke-SPSSunsetOwnerCheck {
    <#
        .SYNOPSIS
        Verifies the owners of the kept sites through Microsoft Graph, and gives what it found for each one.

        .DESCRIPTION
        Opens the sign-in (see Open-SPSSunsetTenantSession: the token is checked for the app, the tenant and the permission), reads the accounts in batches of
        20 (see Get-SPSSunsetGraphBatchRequest), each owner once whatever the number of sites that he or she owns, and closes the sign-in whatever happens.

        A request that Graph throttles (429) or that fails on the server (503, 504) is asked again, up to 3 times, after the wait that Graph asks for (at most
        30 seconds each time). What still has no answer after that is Error: it is not verified, and the others are not lost. A sign-in that cannot be made, or
        that is not the right one, stops the function with nothing read.

        Returns a hashtable from the sign-in name, in lowercase, to Get-SPSSunsetOwnerVerification.

        .PARAMETER PrincipalName
        The sign-in names of the owners to verify (any case, with duplicates).

        .PARAMETER TenantName
        The name of the tenant.

        .PARAMETER ClientId
        The ClientId of the app.

        .PARAMETER MaxAttempts
        The number of times that a request is asked in all. Default: 4.

        .EXAMPLE
        Invoke-SPSSunsetOwnerCheck -PrincipalName 'alex@contoso.com' -TenantName contoso -ClientId $id
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Hashtable])]
    param
    (
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [AllowNull()]
        [System.String[]]
        $PrincipalName,

        [Parameter(Mandatory = $true)]
        [System.String]
        $TenantName,

        [Parameter(Mandatory = $true)]
        [System.String]
        $ClientId,

        [Parameter()]
        [ValidateRange(1, 10)]
        [System.Int32]
        $MaxAttempts = 4
    )

    $trim = [System.Char[]](' ', "`t", "`r", "`n")
    $owners = [System.Collections.Generic.List[System.String]]::new()
    $seen = [System.Collections.Generic.HashSet[System.String]]::new([System.StringComparer]::Ordinal)
    foreach ($name in $PrincipalName) {
        $key = "$name".Trim($trim).ToLowerInvariant()
        if ($key -and $seen.Add($key)) {
            $owners.Add($key)
        }
    }

    $table = @{}
    if ($owners.Count -eq 0) {
        return $table
    }

    $null = Open-SPSSunsetTenantSession -TenantName $TenantName -ClientId $ClientId
    try {
        $pending = @($owners)
        $attempt = 0
        while ($pending.Count -gt 0 -and $attempt -lt $MaxAttempts) {
            $attempt++
            $again = [System.Collections.Generic.List[System.String]]::new()
            $wait = 0

            for ($start = 0; $start -lt $pending.Count; $start += 20) {
                $slice = @($pending[$start..([System.Math]::Min($start + 19, $pending.Count - 1))])
                $request = Get-SPSSunsetGraphBatchRequest -UserPrincipalName $slice
                $answers = ConvertFrom-SPSSunsetGraphBatchResponse -Response (Get-SPSSunsetOwnerAccount -Body $request.Body) -Id @($request.Id.Keys)

                foreach ($id in $request.Id.Keys) {
                    $answer = $answers[$id]
                    $owner = $request.Id[$id]
                    if ($answer.Status -in 429, 503, 504 -and $attempt -lt $MaxAttempts) {
                        $again.Add($owner)
                        $wait = [System.Math]::Max($wait, [System.Math]::Min($answer.RetryAfter, 30))
                    }
                    else {
                        $table[$owner] = Get-SPSSunsetOwnerVerification -Status $answer.Status -Body $answer.Body
                    }
                }
            }

            $pending = @($again)
            if ($pending.Count -gt 0) {
                Wait-SPSSunsetSecond -Seconds ([System.Math]::Max($wait, 1))
            }
        }

        foreach ($owner in $pending) {
            $table[$owner] = Get-SPSSunsetOwnerVerification -Status 429
        }
    }
    finally {
        Close-SPSSunsetTenantSession
    }

    $table
}
