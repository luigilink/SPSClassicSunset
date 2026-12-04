function Assert-SPSSunsetReadOnlyBatch {
    <#
        .SYNOPSIS
        Stops when a Graph batch is anything but a read of users.

        .DESCRIPTION
        The last barrier before the tenant, in the adapter, whatever the caller built: a batch is sent only when it holds 1 to 20 requests, each a GET of
        /users/<one name> with a $select of plain property names and nothing else. A POST, a PATCH or a DELETE, another resource, a path with more than one
        segment, a query that is not the $select, a request without an id, or a batch with a property of its own (a dependency, a header, a body) stops the
        tool before anything is sent.

        .PARAMETER Body
        The body of the batch (see Get-SPSSunsetGraphBatchRequest).

        .EXAMPLE
        Assert-SPSSunsetReadOnlyBatch -Body $request.Body
    #>
    [CmdletBinding()]
    [OutputType([System.Void])]
    param
    (
        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [System.Object]
        $Body
    )

    $fail = { param($Reason) throw "The batch is not a read of users ($Reason), so nothing was sent." }

    if ($null -eq $Body -or $Body -isnot [System.Collections.IDictionary] -or @($Body.Keys).Count -ne 1 -or -not $Body.Contains('requests')) {
        & $fail 'it must have a requests list and nothing else'
    }

    $requests = @($Body['requests'])
    if ($requests.Count -lt 1 -or $requests.Count -gt 20) {
        & $fail "it has $($requests.Count) requests, and a batch has 1 to 20"
    }

    $seen = [System.Collections.Generic.HashSet[System.String]]::new([System.StringComparer]::Ordinal)
    foreach ($request in $requests) {
        if ($request -isnot [System.Collections.IDictionary]) {
            & $fail 'a request is not a set of properties'
        }

        $names = @($request.Keys | Sort-Object)
        if (($names -join ',') -cne 'id,method,url') {
            & $fail "a request has properties other than id, method and url ($($names -join ', '))"
        }

        if ("$($request['method'])" -cne 'GET') {
            & $fail "a request is a $("$($request['method'])") and not a GET"
        }

        if ("$($request['id'])" -notmatch '\A[0-9]{1,2}\z' -or -not $seen.Add("$($request['id'])")) {
            & $fail 'a request has no id, or an id that is used twice'
        }

        if (-not [System.Text.RegularExpressions.Regex]::IsMatch("$($request['url'])", '\A/users/[A-Za-z0-9%._~-]+\?\$select=[A-Za-z,]+\z', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)) {
            & $fail "a request is not a GET of /users/<one name> with a select: '$(ConvertTo-SPSSunsetVisibleText -Text "$($request['url'])" -AsciiOnly)'"
        }
    }
}
