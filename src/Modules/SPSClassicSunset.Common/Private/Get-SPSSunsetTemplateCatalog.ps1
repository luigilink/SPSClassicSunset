function Get-SPSSunsetTemplateCatalog {
    <#
        .SYNOPSIS
        Returns the table of the site templates that the usage report names, and what the tool does with each.

        .DESCRIPTION
        The usage report names the template of the root web of each site in its Root Web Template column, with the label of the template in
        English (Enterprise Wiki, Group, Team Channel...), not with its code. This table is the single source of truth for what a label means:
        Get-SPSSunsetSiteVerdict reads it, tools/Update-Documentation.ps1 reads it to write the Verdicts page of the wiki, and a test checks that
        every row is documented.

        Each row has Template (the label, compared one character at a time, whatever the case), Kind, Family and Note.

        Kind is one of:

        - Classic: a site that runs on a classic experience. It is kept in the inventory, with its Family.
        - Modern: a modern site (a Microsoft 365 group site, a communication site, a channel site). It is left out.
        - System: a site of the service, that a tenant has once and that nobody retires (the admin site, the app catalog, the My Site host...). It
          is never kept, never listed for an action, and never mailed about.
        - TeamSite: the label Team Site does not say whether the site is a classic team site or a modern one without a Microsoft 365 group,
          so a person has to look at it.
        - Special: a known template that is neither plainly classic nor plainly modern, for a person to look at.

        Family (for Classic only) is Publishing (the publishing sites and the wikis), Collaboration (the team-like sites) or Content (the document and
        records centers).

        A label that is not in this table is not guessed: the verdict is REVIEW-UNKNOWN-TEMPLATE.

        .EXAMPLE
        Get-SPSSunsetTemplateCatalog | Where-Object { $_.Kind -eq 'Classic' }
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.PSObject[]])]
    param ()

    $rows = @(
        @{ Template = 'Enterprise Wiki'; Kind = 'Classic'; Family = 'Publishing'; Note = 'ENTERWIKI#0, the classic wiki that runs on the publishing features.' }
        @{ Template = 'Publishing Site'; Kind = 'Classic'; Family = 'Publishing'; Note = 'PUBLISHING#0, the classic publishing site.' }
        @{ Template = 'Publishing Site with Workflow'; Kind = 'Classic'; Family = 'Publishing'; Note = 'CMSPUBLISHING#0, the classic publishing site with an approval workflow.' }
        @{ Template = 'Publishing Portal'; Kind = 'Classic'; Family = 'Publishing'; Note = 'BLANKINTERNETCONTAINER#0, the classic publishing portal.' }
        @{ Template = 'Blog'; Kind = 'Classic'; Family = 'Collaboration'; Note = 'BLOG#0, the classic blog.' }
        @{ Template = 'Project Site'; Kind = 'Classic'; Family = 'Collaboration'; Note = 'PROJECTSITE#0, the classic project site.' }
        @{ Template = 'Community Site'; Kind = 'Classic'; Family = 'Collaboration'; Note = 'COMMUNITY#0, the classic community site.' }
        @{ Template = 'Community Portal'; Kind = 'Classic'; Family = 'Collaboration'; Note = 'COMMUNITYPORTAL#0, the classic community portal.' }
        @{ Template = 'Team Site - SharePoint Online configuration'; Kind = 'Classic'; Family = 'Collaboration'; Note = 'EHS#1, the classic team site of the SharePoint Online configuration.' }
        @{ Template = 'Document Center'; Kind = 'Classic'; Family = 'Content'; Note = 'BDR#0, the classic document center.' }
        @{ Template = 'Records Center'; Kind = 'Classic'; Family = 'Content'; Note = 'OFFILE#1, the classic records center.' }

        @{ Template = 'Team Site'; Kind = 'TeamSite'; Family = ''; Note = 'STS#0 is a classic team site; STS#3 is a modern team site without a Microsoft 365 group. The report gives the same label to both.' }

        @{ Template = 'Enterprise Search Center'; Kind = 'Special'; Family = ''; Note = 'SRCHCEN#0, the classic search center: it is part of the search of the tenant, not a site that a team owns.' }
        @{ Template = 'Basic Search Center'; Kind = 'Special'; Family = ''; Note = 'SRCHCENTERLITE#0, the classic basic search center.' }
        @{ Template = 'Project Web App Site'; Kind = 'Special'; Family = ''; Note = 'PWA#0, a Project Online site: it follows the end of life of Project Online, not the one of the classic sites.' }
        @{ Template = 'Video Portal'; Kind = 'Special'; Family = ''; Note = 'The classic video portal of Office 365 Video.' }

        @{ Template = 'Group'; Kind = 'Modern'; Family = ''; Note = 'GROUP#0, a modern team site connected to a Microsoft 365 group.' }
        @{ Template = 'Team Channel'; Kind = 'Modern'; Family = ''; Note = 'TEAMCHANNEL#0 and #1, the site of a private or shared channel of Teams.' }
        @{ Template = 'Site Page Publishing'; Kind = 'Modern'; Family = ''; Note = 'SITEPAGEPUBLISHING#0, a modern communication site.' }
        @{ Template = 'Video Channel / Knowledge Magazine'; Kind = 'Modern'; Family = ''; Note = 'A modern topic or video site.' }
        @{ Template = 'PointPublishing Personal'; Kind = 'Modern'; Family = ''; Note = 'A modern personal publishing site (Sway, Stream and the like).' }

        @{ Template = 'Tenant Admin Site'; Kind = 'System'; Family = ''; Note = 'TENANTADMIN#0, the site of the SharePoint admin center.' }
        @{ Template = 'App Catalog Site'; Kind = 'System'; Family = ''; Note = 'APPCATALOG#0, the app catalog: it holds the apps of the tenant and cannot be retired.' }
        @{ Template = 'My Site Host'; Kind = 'System'; Family = ''; Note = 'SPSMSITEHOST#0, the host of the personal sites.' }
        @{ Template = 'Compliance Policy Center'; Kind = 'System'; Family = ''; Note = 'POLICYCTR#0, the site of the compliance policies.' }
        @{ Template = 'eDiscovery'; Kind = 'System'; Family = ''; Note = 'EDISC#0, an eDiscovery center.' }
        @{ Template = 'SharePoint Online Tenant Fundamental Site'; Kind = 'System'; Family = ''; Note = 'A site that the service creates for the tenant.' }
        @{ Template = 'Content Type Hub'; Kind = 'System'; Family = ''; Note = 'CONTENTTYPEHUB#0, the site that publishes the content types of the tenant.' }
        @{ Template = 'Redirect Site'; Kind = 'System'; Family = ''; Note = 'REDIRECTSITE#0, a site that redirects to another address.' }
    )

    foreach ($row in $rows) {
        [PSCustomObject]@{
            Template = $row.Template
            Kind     = $row.Kind
            Family   = $row.Family
            Note     = $row.Note
        }
    }
}
