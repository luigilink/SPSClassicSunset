# Copilot instructions for SPSClassicSunset

SPSClassicSunset is a PowerShell 7.4+ tool that inventories the classic sites of a SharePoint Online tenant, finds their owners and last activity, and sends mails to the owners. A wrong verdict or a wrong recipient reaches real people. When you review a pull request, look for correctness and safety first.

## What to check, in this order

1. **Safeguards must fail closed.** Any path that returns a mailing or an action verdict when an input is missing, blank, malformed, `NaN` or unexpected is a defect. An unknown input must give a `SKIP-` or `REVIEW-` verdict, or stop the tool. Nothing is sent without the dry run and the typed confirmation.
2. **Settings.** A typo, a wrong type or a key in the wrong section must stop the tool, never weaken a safeguard. The Microsoft corporate tenants are always refused.
3. **Matching.** Sites are matched across reports, CSV files and the tenant by site ID first and by a normalized URL second. Look for two spellings of one URL that do not match, and for two different sites that do. A report with concealed names has no URL: it must be refused, not guessed.
4. **Recipients.** An owner is a person with a verified address. A hashed or concealed name, a group, a guest or a disabled account must never receive a mail by mistake.
5. **Culture and Excel.** The tool runs on fr-FR and de-DE machines, and its CSV files are opened and saved in Excel. Look for code that depends on the current culture: dates, numbers, separators, and booleans such as `VRAI` or `WAHR`.
6. **PowerShell pitfalls.** Array unrolling and the comma operator, `$null` in pipelines, `-contains` and `-in` with `$null`, errors that do not stop the code, `-like` wildcards, scope. The .NET file methods and `Path.GetFullPath` ignore `Set-Location`: resolve a path before it is given to .NET.
7. **Scale.** A tenant can have 260,000 sites. Flag code that holds every site, every line or every byte of a report in memory when it could stream them, and a loop that reads the tenant one site at a time without a progress or a way to resume.
8. **Tests.** Flag a test that passes for the wrong reason, a weak assertion, state shared between tests, or a culture that is not restored. Tests use the Pester syntax that Pester 5 and 6 share.

## Rules of the repository

- The module is offline by design. Only functions in `Private/Adapters/` may call PnP.PowerShell or Microsoft Graph (a test checks it, and lists the only command that changes a tenant).
- No customer, tenant or person data in code, tests or documentation. Fixtures use `contoso` and made-up GUIDs.
- Documentation is in English.

## Do not comment on

Style, naming, formatting, Markdown, the wording of documentation, the CI workflows, `CHANGELOG.md`, or anything you cannot back with a concrete input.
