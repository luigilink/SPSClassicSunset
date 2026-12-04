# SPSClassicSunset

SPSClassicSunset is a PowerShell tool (PnP.PowerShell) that inventories the classic sites of a SharePoint Online tenant, finds their owners and last activity, and prepares their retirement: a prioritized list, an HTML dashboard and the notification of the owners.

> **Pre-release.** 0.1.0 reads the usage report that you export and writes the inventory; the checks through the tenant come next. Use the tool on a non-production tenant until a real run has been validated.

## Safeguards

* **Read-only by default:** nothing is changed in the tenant, and no mail is sent, unless the settings and a typed confirmation say so.
* **Dry run first:** every mailing is simulated before it is sent.
* **Capped runs:** a run sends at most a set number of mails.
* **Explicit verdicts:** every site gets a verdict, an action, a `SKIP-...` (nothing to do, with the reason) or a `REVIEW-...` (a person must look at it).

## Pages

* [Getting Started](./Getting-Started)
* [Configuration](./Configuration)
* [Verdicts](./Verdicts)
* [Inventory file](./Inventory)
* [App registration](./App-Registration)
* [Design decisions](./Design-Decisions)
* [Release process](./Release-Process)
