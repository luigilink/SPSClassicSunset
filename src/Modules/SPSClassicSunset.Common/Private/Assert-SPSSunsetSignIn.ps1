function Assert-SPSSunsetSignIn {
    <#
        .SYNOPSIS
        Stops when the sign-in that was made is not the one that was asked for: another app, another tenant, or a permission that is not there.

        .DESCRIPTION
        PnP.PowerShell signs a person in, and the account that signs in decides where the token is for: a person can sign in with an account of another
        tenant. So the claims of the token are checked before anything is read with it: the app (appid) must be the ClientId of the settings, the tenant
        (tid) must be the tenant of TenantName (read from the public configuration of its domain), and the scopes (scp) must hold every permission that is
        needed, which is not the case when the consent was not given. A claim that is missing is a refusal, not a pass.

        .PARAMETER Claim
        The claims of the token, as a hashtable from the name to the value.

        .PARAMETER ClientId
        The ClientId of the settings.

        .PARAMETER TenantId
        The ID of the tenant of TenantName.

        .PARAMETER RequiredScope
        The permissions that the token must hold.

        .EXAMPLE
        Assert-SPSSunsetSignIn -Claim $claims -ClientId $id -TenantId $tenant -RequiredScope 'User.Read.All'
    #>
    [CmdletBinding()]
    [OutputType([System.Void])]
    param
    (
        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [System.Collections.IDictionary]
        $Claim,

        [Parameter(Mandatory = $true)]
        [System.String]
        $ClientId,

        [Parameter(Mandatory = $true)]
        [System.String]
        $TenantId,

        [Parameter(Mandatory = $true)]
        [System.String[]]
        $RequiredScope
    )

    $values = @{}
    if ($null -ne $Claim) {
        foreach ($key in $Claim.Keys) {
            $values["$key"] = "$($Claim[$key])".Trim()
        }
    }

    $app = if ($values.ContainsKey('appid')) { $values['appid'] } else { '' }
    if (-not [System.String]::Equals($app, $ClientId, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "The token is for another app ('$(ConvertTo-SPSSunsetVisibleText -Text $app -AsciiOnly)') than the ClientId of the settings: nothing was read."
    }

    $tenant = if ($values.ContainsKey('tid')) { $values['tid'] } else { '' }
    if (-not [System.String]::Equals($tenant, $TenantId, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "The sign-in was made in another tenant ('$(ConvertTo-SPSSunsetVisibleText -Text $tenant -AsciiOnly)') than the one of TenantName: sign in with an account of that tenant. Nothing was read."
    }

    $scope = if ($values.ContainsKey('scp')) { $values['scp'] } else { '' }
    $granted = @($scope -split ' ' | Where-Object { $_ })
    $missing = @($RequiredScope | Where-Object { $needed = $_; -not ($granted | Where-Object { [System.String]::Equals($_, $needed, [System.StringComparison]::Ordinal) }) })
    if ($missing.Count -gt 0) {
        throw "The token does not hold the permission(s) $($missing -join ', '): the consent was not given, or the app does not have them. Grant the admin consent in the Microsoft Entra admin center (App registrations, the app, API permissions). Nothing was read."
    }
}
