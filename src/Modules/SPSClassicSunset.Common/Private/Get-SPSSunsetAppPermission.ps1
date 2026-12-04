function Get-SPSSunsetAppPermission {
    <#
        .SYNOPSIS
        Returns the permissions that the setup script asks for, with what the tool uses each one for.

        .DESCRIPTION
        This table is the single source of truth for the permissions of the Microsoft Entra app: the setup script requests exactly these, its plan
        shows each one with its reason, and the App-Registration page of the wiki is generated from it (tools/Update-Documentation.ps1), so that a
        security team reads what the code does.

        Every permission is read-only, and delegated: the tool acts as the person who signs in, and what that person may read in the tenant is the
        limit. No permission lets the tool change anything in the tenant.

        The tool calls Microsoft Graph only to verify the owners of the kept sites, and only when Inventory.VerifyOwners is on: User.Read.All is Used
        for that. Reports.Read.All is Planned: it is asked for now so that the app does not have to be registered again when the feature that uses it
        arrives (reading the usage report through Graph, instead of an export). A permission is added to this table in the pull request of the feature
        that needs it, and its status becomes Used.

        Each row has Resource (Graph), Name, Type (Delegated), Kind (Interactive), Status (Planned or Used), UsedBy (the feature) and Reason.

        .EXAMPLE
        Get-SPSSunsetAppPermission | Where-Object { $_.Kind -eq 'Interactive' }
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.PSObject[]])]
    param ()

    $rows = @(
        , @('Graph', 'Reports.Read.All', 'Delegated', 'Interactive', 'Planned', 'Reading the usage report through Graph', 'Lets the tool read the SharePoint site usage report through Microsoft Graph, as the person who signs in, instead of an export that a person downloads. Read-only. Planned: the tool reads the exported file today. The person who signs in needs a role that may read the reports (for example Reports Reader or Global Reader).')
        , @('Graph', 'User.Read.All', 'Delegated', 'Interactive', 'Used', 'Verifying the owners of the kept sites (Inventory.VerifyOwners)', 'Lets the tool read the accounts of the owners of the kept sites (whether the account exists, is enabled, is a member or a guest, and its mail address, one request for each owner, in batches of 20), as the person who signs in, to check that an owner can be written to. Read-only: only GET requests of /users are sent, and a check in the tool refuses anything else. Used only when the setting Inventory.VerifyOwners is on.')
    )

    foreach ($row in $rows) {
        [PSCustomObject]@{
            Resource = $row[0]
            Name     = $row[1]
            Type     = $row[2]
            Kind     = $row[3]
            Status   = $row[4]
            UsedBy   = $row[5]
            Reason   = $row[6]
        }
    }
}
