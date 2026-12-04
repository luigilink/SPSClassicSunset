function Get-SPSSunsetOwnerAccount {
    <#
        .SYNOPSIS
        Sends one batch to Microsoft Graph that reads the accounts of up to 20 owners, and gives its answer as it is.

        .DESCRIPTION
        The only function that reads accounts. It is the last barrier before the tenant: the batch is checked again here, whatever the caller built (see
        Assert-SPSSunsetReadOnlyBatch), and nothing is sent unless it is 1 to 20 GETs of one user each. It needs the sign-in that
        Open-SPSSunsetTenantSession made. It gives what Graph answered, which is read by ConvertFrom-SPSSunsetGraphBatchResponse; a failure of the whole
        call (the network, a refusal of the batch itself) is thrown with its message.

        .PARAMETER Body
        The body of the batch (see Get-SPSSunsetGraphBatchRequest).

        .EXAMPLE
        Get-SPSSunsetOwnerAccount -Body $request.Body
    #>
    [CmdletBinding()]
    [OutputType([System.Object])]
    param
    (
        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [System.Object]
        $Body
    )

    Assert-SPSSunsetReadOnlyBatch -Body $Body

    Invoke-PnPGraphMethod -Url 'v1.0/$batch' -Method Post -Content ($Body | ConvertTo-Json -Depth 6 -Compress) -ContentType 'application/json' -ErrorAction Stop
}
