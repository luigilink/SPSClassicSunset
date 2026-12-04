function Close-SPSSunsetTenantSession {
    <#
        .SYNOPSIS
        Closes the sign-in that Open-SPSSunsetTenantSession made.

        .DESCRIPTION
        Never throws: a sign-in that cannot be closed must not hide what happened before it.

        .EXAMPLE
        Close-SPSSunsetTenantSession
    #>
    [CmdletBinding()]
    [OutputType([System.Void])]
    param ()

    try {
        Disconnect-PnPOnline -ErrorAction Stop
    }
    catch {
        Write-Verbose -Message "The sign-in could not be closed: $($_.Exception.Message)"
    }
}
