function Register-SPSSunsetEntraApp {
    <#
        .SYNOPSIS
        Registers the app in Microsoft Entra ID, with its permissions and its consent, and gives its client ID. This changes the tenant.

        .DESCRIPTION
        One operation, with the cmdlet of PnP.PowerShell for an app that a person signs in with: Register-PnPEntraIDAppForInteractiveLogin, with
        delegated permissions and no certificate. It signs in by itself (a browser window, which goes to the domain of the tenant), asks Microsoft Graph whether an app of
        that name exists and stops if it does, creates the app, and runs the consent. The target is checked first (see Assert-SPSSunsetAppTarget):
        never a tenant that the tool refuses.

        This is the last barrier before the tenant, so it trusts nothing of the plan but what it can rebuild: the plan is made again from the tenant,
        the name and the sign-in (see Get-SPSSunsetAppPlan), and the plan that was given must be that plan (the domain that the sign-in goes to and
        the permissions): a plan that names one tenant and another domain, or other permissions, is refused, and what goes to the cmdlet is what the
        tool would have planned.

        It gives ClientId, or nothing when the cmdlet reported nothing (the sign-in was cancelled). It never gives the other things that the cmdlet
        reports. What the cmdlet writes on the warning, verbose, debug and information streams is not passed on.

        .PARAMETER Plan
        The plan (see Get-SPSSunsetAppPlan).

        .EXAMPLE
        Register-SPSSunsetEntraApp -Plan $plan
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([System.Management.Automation.PSObject])]
    param
    (
        [Parameter(Mandatory = $true)]
        [System.Management.Automation.PSObject]
        $Plan
    )

    Assert-SPSSunsetAppTarget -TenantName $Plan.TenantName -ApplicationName $Plan.ApplicationName

    # The only sign-in is the browser one, which goes to the domain of the tenant: a value that is anything else (a device code, which is not tied to the
    # tenant that was typed, or a misspelling) fails here, and is never rebuilt as the browser one.
    if (-not [System.String]::Equals("$($Plan.SignIn)", 'Browser', [System.StringComparison]::Ordinal)) {
        throw "The sign-in of the plan is '$(ConvertTo-SPSSunsetVisibleText -Text "$($Plan.SignIn)" -AsciiOnly)', and the only one that the tool uses is Browser (a window that goes to the domain of the tenant): nothing was registered."
    }

    $canonical = Get-SPSSunsetAppPlan -TenantName $Plan.TenantName -ApplicationName $Plan.ApplicationName
    $given = @($Plan.Permissions | ForEach-Object { "$($_.Resource)|$($_.Name)|$($_.Type)" } | Sort-Object)
    $expected = @($canonical.Permissions | ForEach-Object { "$($_.Resource)|$($_.Name)|$($_.Type)" } | Sort-Object)
    if (-not [System.String]::Equals("$($Plan.TenantDomain)", $canonical.TenantDomain, [System.StringComparison]::Ordinal) -or -not [System.String]::Equals("$($Plan.Kind)", 'Interactive', [System.StringComparison]::Ordinal) -or ($given -join ',') -ne ($expected -join ',')) {
        throw "The plan is not the plan of the tenant '$($canonical.TenantName)' (the domain of the sign-in is '$(ConvertTo-SPSSunsetVisibleText -Text "$($Plan.TenantDomain)" -AsciiOnly)', and the permissions are not the ones of the tool): nothing was registered."
    }

    $Plan = $canonical
    Assert-SPSSunsetPnPModule

    if (-not $PSCmdlet.ShouldProcess("$($Plan.ApplicationName) in $($Plan.TenantDomain)", 'Register the app in Microsoft Entra ID')) {
        return
    }

    $arguments = @{
        ApplicationName          = $Plan.ApplicationName
        Tenant                   = $Plan.TenantDomain
        GraphDelegatePermissions = [string[]]@($Plan.Permissions | Where-Object { $_.Resource -eq 'Graph' } | ForEach-Object { $_.Name })
    }
    try {
        $output = @(Register-PnPEntraIDAppForInteractiveLogin @arguments -ErrorAction Stop 3>$null 4>$null 5>$null 6>$null)
    }
    catch {
        $original = $_
        $message = $original.Exception.Message

        # The $Error of a module is not the one of the session, which is the one that a person reads: the record is taken out of the global one,
        # found by its exception, so that the original text is told once, in the message that the caller builds.
        for ($index = $global:Error.Count - 1; $index -ge 0; $index--) {
            if ([System.Object]::ReferenceEquals($global:Error[$index].Exception, $original.Exception)) {
                $global:Error.RemoveAt($index)
            }
        }

        throw $message
    }

    $record = @($output | Where-Object { $null -ne $_ -and $null -ne $_.PSObject.Properties['AzureAppId/ClientId'] } | Select-Object -Last 1)
    if ($record.Count -eq 0) {
        return
    }

    $clientText = "$($record[0].PSObject.Properties['AzureAppId/ClientId'].Value)"
    $clientId = [System.Guid]::Empty
    if (-not [System.Guid]::TryParse($clientText, [ref]$clientId) -or $clientId -eq [System.Guid]::Empty) {
        throw "The registration returned an unexpected result: '$(ConvertTo-SPSSunsetVisibleText -Text $clientText -AsciiOnly)' is not the client ID of an app."
    }

    [PSCustomObject]@{
        ClientId = $clientId.ToString()
    }
}
