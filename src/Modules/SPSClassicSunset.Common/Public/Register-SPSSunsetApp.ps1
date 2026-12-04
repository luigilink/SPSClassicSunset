function Register-SPSSunsetApp {
    <#
        .SYNOPSIS
        Registers the Microsoft Entra app that the tool signs in with: plans it, asks for a typed confirmation, then registers it with its
        permissions and its consent, and says what to put in the settings file.

        .DESCRIPTION
        In this order, and the tenant is changed only at the end:

        1. The inputs are checked: the tenant (the name of a tenant, never the Microsoft corporate tenants) and the name of the app.
        2. The plan is shown as lines of information (see Format-SPSSunsetAppPlan): the tenant, the app, the permissions with what the tool uses each
           for, and the roles that create the app and give the consent. -WhatIf stops here: nothing is asked and nothing is created.
        3. A person types the name of the tenant (see Confirm-SPSSunsetAppRegistration). An input that is redirected stops the function before it
           asks.
        4. The app is registered by PnP.PowerShell (see Register-SPSSunsetEntraApp): it signs in (a browser window, or a device code), stops when an
           app of that name exists, creates the app and runs the consent. A failure is told with what became of the app and what to do (see
           Format-SPSSunsetAppFailure).
        5. The lines to paste in the settings file are shown.

        The app is the kind that a person signs in with: delegated, read-only permissions, no certificate and no key to keep. Nothing secret is written
        anywhere.

        Returns TenantName, ApplicationName and ClientId.

        .PARAMETER TenantName
        The name of the tenant (contoso for contoso.sharepoint.com).

        .PARAMETER ApplicationName
        The name of the app. Default: SPSClassicSunset.

        .PARAMETER DeviceLogin
        Signs in with a device code, for a machine without a browser.

        .EXAMPLE
        Register-SPSSunsetApp -TenantName contoso -WhatIf

        .EXAMPLE
        Register-SPSSunsetApp -TenantName contoso -InformationAction Continue
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([System.Management.Automation.PSObject])]
    param
    (
        [Parameter(Mandatory = $true)]
        [System.String]
        $TenantName,

        [Parameter()]
        [System.String]
        $ApplicationName = 'SPSClassicSunset',

        [Parameter()]
        [System.Management.Automation.SwitchParameter]
        $DeviceLogin
    )

    Assert-SPSSunsetAppTarget -TenantName $TenantName -ApplicationName $ApplicationName

    $plan = Get-SPSSunsetAppPlan -TenantName $TenantName -ApplicationName $ApplicationName -DeviceLogin:$DeviceLogin
    foreach ($line in Format-SPSSunsetAppPlan -Plan $plan) {
        Write-Information -MessageData $line
    }

    if (-not $PSCmdlet.ShouldProcess("the tenant $($plan.TenantName)", "Register the app $($plan.ApplicationName)")) {
        return
    }

    Assert-SPSSunsetPnPModule
    Confirm-SPSSunsetAppRegistration -Plan $plan

    $record = $null
    $failure = $null
    $finished = $false
    try {
        try {
            $record = Register-SPSSunsetEntraApp -Plan $plan
        }
        catch {
            $failure = $_.Exception.Message
        }

        $finished = $true
    }
    finally {
        # Ctrl+C is not caught by a catch.
        if (-not $finished) {
            Write-Warning -Message "The registration was interrupted. The app '$ApplicationName' may have been created in the tenant: look for it in the Microsoft Entra admin center (App registrations), and delete it before you run the script again if it is there."
        }
    }

    if ($null -ne $failure) {
        throw (Format-SPSSunsetAppFailure -Kind (Get-SPSSunsetAppFailureKind -Message $failure) -Message $failure -Plan $plan)
    }

    if ($null -eq $record) {
        throw "The registration gave nothing back: the sign-in was cancelled or did not complete, so no app was created as far as is known. Look for an app named '$ApplicationName' in the Microsoft Entra admin center (App registrations) before you run the script again."
    }

    $result = [PSCustomObject][ordered]@{
        TenantName      = $plan.TenantName
        ApplicationName = $plan.ApplicationName
        ClientId        = $record.ClientId
    }

    foreach ($line in Format-SPSSunsetAppResult -Plan $plan -Result $result) {
        Write-Information -MessageData $line
    }

    $result
}
