function Format-SPSSunsetAppResult {
    <#
        .SYNOPSIS
        Says what was registered and what to put in the settings file, in lines.

        .DESCRIPTION
        The lines that the setup script shows at the end: the app and its ID, the lines to paste in the settings file (no secret is ever written, and
        there is none), and the next step.

        .PARAMETER Plan
        The plan (see Get-SPSSunsetAppPlan).

        .PARAMETER Result
        What the registration gave: ClientId.

        .EXAMPLE
        Format-SPSSunsetAppResult -Plan $plan -Result $result
    #>
    [CmdletBinding()]
    [OutputType([System.String[]])]
    param
    (
        [Parameter(Mandatory = $true)]
        [System.Management.Automation.PSObject]
        $Plan,

        [Parameter(Mandatory = $true)]
        [System.Management.Automation.PSObject]
        $Result
    )

    $lines = [System.Collections.Generic.List[System.String]]::new()
    $lines.Add("The app '$($Plan.ApplicationName)' is registered in the tenant $($Plan.TenantName), and the consent was given.")
    $lines.Add('Put this in your settings file:')
    $lines.Add("    TenantName = '$($Plan.TenantName)'")
    $lines.Add("    ClientId   = '$($Result.ClientId)'")
    $lines.Add('The tool uses the ClientId only when Inventory.VerifyOwners is $true in the settings: it then verifies the owners of the kept sites through Microsoft Graph. Otherwise it reads the usage report that you export and signs in nowhere (see the Getting-Started page).')
    $lines.Add('Nothing secret was written to a file of the repository or to the settings, and there is no key to keep.')
    $lines.ToArray()
}
