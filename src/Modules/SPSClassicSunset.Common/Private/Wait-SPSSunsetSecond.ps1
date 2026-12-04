function Wait-SPSSunsetSecond {
    <#
        .SYNOPSIS
        Waits for a number of seconds.

        .DESCRIPTION
        A function of its own so that the tests can say that the tool waited without waiting.

        .PARAMETER Seconds
        The seconds to wait.

        .EXAMPLE
        Wait-SPSSunsetSecond -Seconds 5
    #>
    [CmdletBinding()]
    [OutputType([System.Void])]
    param
    (
        [Parameter(Mandatory = $true)]
        [System.Int32]
        $Seconds
    )

    Start-Sleep -Seconds $Seconds
}
