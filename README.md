# IT Admin PowerShell Toolkit

PowerShell scripts that automate everyday service desk and system administration tasks in **Active Directory** and **Microsoft 365**: onboarding new starters, password resets, offboarding leavers, cleaning up inactive accounts and reclaiming unused licences.

These are the repetitive tasks I handled by hand as an ICT support intern. Each script follows the same checklist a service desk would, logs what it did, and supports `-WhatIf` so you can see the changes before making them.

## Scripts

| Script | What it does | Typical ticket |
|---|---|---|
| [`New-ADUsersFromCsv.ps1`](scripts/New-ADUsersFromCsv.ps1) | Creates AD accounts in bulk from a CSV, generates temporary passwords, adds group memberships, skips duplicates | "Three new starters on Monday" |
| [`Reset-ADUserPassword.ps1`](scripts/Reset-ADUserPassword.ps1) | Checks account status, resets the password, unlocks the account, forces a change at logon and logs the ticket number | "I'm locked out" |
| [`Invoke-UserOffboarding.ps1`](scripts/Invoke-UserOffboarding.ps1) | Records and removes group access, scrambles the password, disables the account and moves it to the leavers OU | "Staff member finishing Friday" |
| [`Disable-InactiveADUsers.ps1`](scripts/Disable-InactiveADUsers.ps1) | Reports accounts with no logon in 90+ days and optionally disables them | Monthly security review |
| [`Get-M365LicenseReport.ps1`](scripts/Get-M365LicenseReport.ps1) | Uses Microsoft Graph to summarise licence usage and list licences that can be reclaimed | "Do we need to buy more licences?" |

## Requirements

- Windows PowerShell 5.1 or PowerShell 7+
- AD scripts: the **ActiveDirectory** module (RSAT) and rights to manage users in the target OU
- Licence report: the **Microsoft.Graph** module (`Install-Module Microsoft.Graph -Scope CurrentUser`) and an account that can read users and licences

## Usage

Always run with `-WhatIf` first. It shows every change without making any.

```powershell
# Onboard new starters from a CSV
.\scripts\New-ADUsersFromCsv.ps1 -CsvPath .\samples\new-users.csv `
    -OU "OU=Staff,DC=contoso,DC=local" -Domain contoso.local -WhatIf

# Reset a locked-out user's password
.\scripts\Reset-ADUserPassword.ps1 -Identity akhan -TicketNumber INC10423

# Offboard a leaver
.\scripts\Invoke-UserOffboarding.ps1 -Identity tnguyen -TicketNumber REQ2051 `
    -LeaversOU "OU=Leavers,DC=contoso,DC=local"

# Report accounts inactive for 90+ days (report only)
.\scripts\Disable-InactiveADUsers.ps1 -Days 90 -SearchBase "OU=Staff,DC=contoso,DC=local"

# Microsoft 365 licence report
.\scripts\Get-M365LicenseReport.ps1 -InactiveDays 60
```

The CSV format for onboarding is in [`samples/new-users.csv`](samples/new-users.csv). Reports and logs are saved to an `output/` folder, which is excluded from Git.

## Design choices

- **Safe by default.** Every script that changes something supports `-WhatIf` and `-Confirm`. The inactive-accounts script only reports unless you add `-Disable`.
- **Audit trail.** Password resets and offboarding are logged with the ticket number, the date and the technician.
- **Reversible offboarding.** Group memberships are saved before removal so access can be restored if someone returns.
- **Security basics.** Temporary passwords are random and meet complexity rules, users must change them at first logon, and the scripts remind the technician never to send passwords by email.

## Testing

These scripts are written for a test domain (for example a Windows Server lab in VirtualBox). Try them in a lab before running them against a production directory.

## License

[MIT](LICENSE)
