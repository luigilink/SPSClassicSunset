function Get-SPSSunsetGraphBatchRequest {
    <#
        .SYNOPSIS
        Builds the body of one Microsoft Graph batch that reads the accounts of up to 20 owners.

        .DESCRIPTION
        A pure function, so that what is asked of Graph is tested without a sign-in. Each request is a GET of /users/<sign-in name> with a $select of the
        few properties that the check reads: nothing is written, and nothing but a user is asked for. The sign-in name goes in the address percent-encoded,
        so that an apostrophe, a plus or an at sign cannot change the request.

        Returns Body (what is sent: a requests list, each with an id, a method and a url) and Id (a hashtable from the id of a request to the sign-in name that
        it is about, which is how the answers are matched).

        .PARAMETER UserPrincipalName
        The sign-in names, 1 to 20.

        .EXAMPLE
        Get-SPSSunsetGraphBatchRequest -UserPrincipalName 'alex@contoso.com'
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.PSObject])]
    param
    (
        [Parameter(Mandatory = $true)]
        [ValidateCount(1, 20)]
        [System.String[]]
        $UserPrincipalName
    )

    $requests = [System.Collections.Generic.List[System.Collections.Specialized.OrderedDictionary]]::new()
    $ids = @{}
    $number = 0
    foreach ($name in $UserPrincipalName) {
        $number++
        $id = "$number"
        $ids[$id] = $name
        $requests.Add([ordered]@{
                id     = $id
                method = 'GET'
                url    = '/users/' + [System.Uri]::EscapeDataString($name) + '?$select=id,userPrincipalName,accountEnabled,userType,mail,displayName,assignedLicenses'
            })
    }

    [PSCustomObject]@{
        Body = [ordered]@{ requests = $requests.ToArray() }
        Id   = $ids
    }
}
