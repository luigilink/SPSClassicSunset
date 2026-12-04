function ConvertFrom-SPSSunsetGraphBatchResponse {
    <#
        .SYNOPSIS
        Reads the answer of a Graph batch into one answer for each request.

        .DESCRIPTION
        A pure function. The answer can be a text (JSON), an object that was read from JSON, or a Newtonsoft object (what PnP.PowerShell may give), and it is
        read into the same thing: for each request, in a hashtable from the id of the request, Status (the HTTP status of the request, 0 when the batch has
        no answer for it), Body (the answer about the user, or $null) and RetryAfter (the seconds that Graph asks to wait on a 429, 0 otherwise).

        An id that the batch did not answer is given Status 0, never left out: a request that was sent and has no answer is not verified. An answer for an id
        that was not asked for is ignored.

        .PARAMETER Response
        What the call of the batch gave.

        .PARAMETER Id
        The ids that were asked for (the keys of the Id of Get-SPSSunsetGraphBatchRequest).

        .EXAMPLE
        ConvertFrom-SPSSunsetGraphBatchResponse -Response $answer -Id '1', '2'
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Hashtable])]
    param
    (
        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [System.Object]
        $Response,

        [Parameter(Mandatory = $true)]
        [System.String[]]
        $Id
    )

    $parsed = $null
    if ($null -ne $Response) {
        try {
            if ($Response -is [System.String]) {
                $parsed = $Response | ConvertFrom-Json -ErrorAction Stop
            }
            elseif ($Response.GetType().FullName -like 'Newtonsoft.*') {
                $parsed = $Response.ToString() | ConvertFrom-Json -ErrorAction Stop
            }
            elseif ($Response -is [System.Collections.IDictionary]) {
                $parsed = ($Response | ConvertTo-Json -Depth 20 -Compress) | ConvertFrom-Json -ErrorAction Stop
            }
            else {
                $parsed = $Response
            }
        }
        catch {
            $parsed = $null
        }
    }

    $answers = @{}
    foreach ($name in $Id) {
        $answers[$name] = [PSCustomObject]@{ Status = 0; Body = $null; RetryAfter = 0 }
    }

    $items = if ($null -ne $parsed -and $parsed.PSObject.Properties.Name -contains 'responses') { @($parsed.responses) } else { @() }
    foreach ($item in $items) {
        $key = "$($item.id)"
        if (-not $answers.ContainsKey($key)) {
            continue
        }

        $status = 0
        if ($null -ne $item.status) {
            $null = [System.Int32]::TryParse("$($item.status)", [ref]$status)
        }

        $retry = 0
        if ($status -eq 429 -and $null -ne $item.headers) {
            $header = @($item.headers.PSObject.Properties | Where-Object { $_.Name -eq 'Retry-After' })
            if ($header.Count -gt 0) {
                $null = [System.Int32]::TryParse("$($header[0].Value)", [ref]$retry)
            }
        }

        $answers[$key] = [PSCustomObject]@{ Status = $status; Body = $item.body; RetryAfter = $retry }
    }

    $answers
}
