function Open-SPSSunsetTenantSession {
    <#
        .SYNOPSIS
        Signs a person in to the tenant with the app of the settings, and checks that the sign-in is the right one.

        .DESCRIPTION
        PnP.PowerShell opens a browser window on the domain of the tenant (interactive sign-in, with the ClientId of the settings). Then the token for Microsoft
        Graph is read and its claims are checked (see Assert-SPSSunsetSignIn): the app must be the ClientId, the tenant must be the one of TenantName, and the
        token must hold User.Read.All. A sign-in that is not the right one is closed and refused, and nothing is read with it. The tenant is never one that the
        tool refuses (see Assert-SPSSunsetAppTarget).

        Returns TenantId and Account (the sign-in name of the person, when the token says it).

        .PARAMETER TenantName
        The name of the tenant.

        .PARAMETER ClientId
        The ClientId of the app.

        .EXAMPLE
        Open-SPSSunsetTenantSession -TenantName contoso -ClientId $id
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.PSObject])]
    param
    (
        [Parameter(Mandatory = $true)]
        [System.String]
        $TenantName,

        [Parameter(Mandatory = $true)]
        [System.String]
        $ClientId
    )

    Assert-SPSSunsetAppTarget -TenantName $TenantName -ApplicationName 'SPSClassicSunset'
    $client = [System.Guid]::Empty
    if (-not [System.Guid]::TryParse($ClientId, [ref]$client) -or $client -eq [System.Guid]::Empty) {
        throw "ClientId: '$(ConvertTo-SPSSunsetVisibleText -Text $ClientId -AsciiOnly)' is not the ID of an app."
    }

    $name = $TenantName.Trim([System.Char[]](' ', "`t", "`r", "`n")).ToLowerInvariant()
    $tenantId = Get-SPSSunsetTenantId -TenantName $name
    Assert-SPSSunsetPnPModule

    Connect-PnPOnline -Url "https://$name.sharepoint.com" -Interactive -ClientId $client.ToString() -Tenant "$name.onmicrosoft.com" -ErrorAction Stop

    try {
        $token = Get-PnPAccessToken -ResourceTypeName Graph -Decoded -ErrorAction Stop
        $claims = @{}
        foreach ($claim in @($token.Claims)) {
            if ($claim.Type -and -not $claims.ContainsKey($claim.Type)) {
                $claims[$claim.Type] = $claim.Value
            }
        }

        Assert-SPSSunsetSignIn -Claim $claims -ClientId $client.ToString() -TenantId $tenantId -RequiredScope 'User.Read.All'
    }
    catch {
        $reason = $_.Exception.Message
        Disconnect-PnPOnline -ErrorAction SilentlyContinue
        throw $reason
    }

    [PSCustomObject]@{
        TenantId = $tenantId
        Account  = $(if ($claims.ContainsKey('upn')) { "$($claims['upn'])" } else { '' })
    }
}
