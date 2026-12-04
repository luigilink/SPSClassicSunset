function Get-SPSSunsetTenantId {
    <#
        .SYNOPSIS
        Reads the ID of a tenant from the public OpenID configuration of its domain.

        .DESCRIPTION
        Nothing is signed in: the configuration of a domain is public, and its token endpoint carries the ID of the tenant. The sign-in is later checked
        against this ID (see Assert-SPSSunsetSignIn), so that an account of another tenant cannot be used. The domain is <tenant>.onmicrosoft.com, and the
        name of the tenant is checked first (see Assert-SPSSunsetAppTarget).

        .PARAMETER TenantName
        The name of the tenant (contoso for contoso.sharepoint.com).

        .EXAMPLE
        Get-SPSSunsetTenantId -TenantName contoso
    #>
    [CmdletBinding()]
    [OutputType([System.String])]
    param
    (
        [Parameter(Mandatory = $true)]
        [System.String]
        $TenantName
    )

    Assert-SPSSunsetAppTarget -TenantName $TenantName -ApplicationName 'SPSClassicSunset'
    $domain = "$($TenantName.Trim([System.Char[]](' ', "`t", "`r", "`n")).ToLowerInvariant()).onmicrosoft.com"

    try {
        $configuration = Invoke-RestMethod -Uri "https://login.microsoftonline.com/$domain/v2.0/.well-known/openid-configuration" -Method Get -ErrorAction Stop
    }
    catch {
        throw "The ID of the tenant '$domain' could not be read from its public configuration ($($_.Exception.Message.Trim().TrimEnd('.'))), so the sign-in cannot be checked: nothing was read."
    }

    $match = [System.Text.RegularExpressions.Regex]::Match("$($configuration.token_endpoint)", '\Ahttps://login\.microsoftonline\.com/(?<id>[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})/', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)
    if (-not $match.Success) {
        throw "The public configuration of '$domain' does not hold the ID of the tenant, so the sign-in cannot be checked: nothing was read."
    }

    $match.Groups['id'].Value.ToLowerInvariant()
}
