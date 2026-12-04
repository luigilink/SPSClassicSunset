function Assert-SPSSunsetAppTarget {
    <#
        .SYNOPSIS
        Stops, right before an app is registered, when the tenant is one that the tool refuses or the name of the app is not valid.

        .DESCRIPTION
        The setup script checks its inputs first, and the adapter that registers the app checks again with this function, whatever the caller did:
        the registration creates an object in a tenant, and it is never done in a tenant that the tool refuses. It uses the rules of the settings: the
        name of the tenant is ASCII, read one character at a time, and it is not microsoft or microsoftonline in any case.

        .PARAMETER TenantName
        The name of the tenant (contoso for contoso.sharepoint.com).

        .PARAMETER ApplicationName
        The name of the app.

        .EXAMPLE
        Assert-SPSSunsetAppTarget -TenantName contoso -ApplicationName SPSClassicSunset
    #>
    [CmdletBinding()]
    [OutputType([System.Void])]
    param
    (
        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [AllowEmptyString()]
        [System.String]
        $TenantName,

        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [AllowEmptyString()]
        [System.String]
        $ApplicationName
    )

    $name = "$TenantName".Trim([System.Char[]](' ', "`t", "`r", "`n"))
    if (-not (Test-SPSSunsetTenantName -Name $name)) {
        throw "TenantName: '$(ConvertTo-SPSSunsetVisibleText -Text $name -AsciiOnly)' is not the name of a tenant: use letters, digits and hyphens only, starting with a letter or a digit, 63 characters at most: the first part of the SharePoint address (contoso for contoso.sharepoint.com), not a URL."
    }

    if (Test-SPSSunsetRefusedTenant -TenantName $name) {
        throw "TenantName: the tenant '$name' is refused. The tool never runs on the Microsoft corporate tenants."
    }

    if (-not (Test-SPSSunsetAppName -Name $ApplicationName)) {
        throw "ApplicationName: '$(ConvertTo-SPSSunsetVisibleText -Text "$ApplicationName" -AsciiOnly)' is not a valid name: use 1 to 64 letters, digits, dots, dashes or underscores, starting with a letter or a digit."
    }
}
