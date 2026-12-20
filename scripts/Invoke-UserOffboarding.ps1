<#
.SYNOPSIS
    Offboards a leaver: disables the account, removes group access and records what was removed.

.DESCRIPTION
    Follows a standard offboarding checklist so nothing is missed:
      1. Records the user's group memberships to a file (so access can be restored if needed)
      2. Removes the user from all groups except Domain Users
      3. Resets the password to a random value
      4. Disables the account, stamps the description, and hides it from the address list
      5. Moves it to the leavers OU

.EXAMPLE
    .\Invoke-UserOffboarding.ps1 -Identity jsmith -TicketNumber REQ2051 -LeaversOU "OU=Leavers,DC=contoso,DC=local" -WhatIf
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][string]$Identity,
    [Parameter(Mandatory)][string]$TicketNumber,
    [Parameter(Mandatory)][string]$LeaversOU,
    [string]$OutputFolder = (Join-Path $PSScriptRoot '..\output')
)

Import-Module ActiveDirectory -ErrorAction Stop

$user = Get-ADUser -Identity $Identity -Properties MemberOf, Manager -ErrorAction Stop
$groups = $user.MemberOf | ForEach-Object { Get-ADGroup -Identity $_ }

New-Item -ItemType Directory -Path $OutputFolder -Force | Out-Null
$record = Join-Path $OutputFolder ("offboarding-{0}-{1:yyyyMMdd}.txt" -f $user.SamAccountName, (Get-Date))
@(
    "Offboarding record for $($user.Name) ($($user.SamAccountName))"
    "Ticket: $TicketNumber"
    "Date: $(Get-Date -Format 'yyyy-MM-dd HH:mm')"
    "Performed by: $env:USERNAME"
    ''
    'Groups removed:'
    ($groups | ForEach-Object { "  - $($_.Name)" })
) | Set-Content -Path $record

if ($PSCmdlet.ShouldProcess($user.SamAccountName, 'Offboard user')) {
    foreach ($g in $groups) {
        Remove-ADGroupMember -Identity $g -Members $user -Confirm:$false
    }

    $random = -join ((33..126) | Get-Random -Count 24 | ForEach-Object { [char]$_ })
    Set-ADAccountPassword -Identity $user -Reset -NewPassword (ConvertTo-SecureString $random -AsPlainText -Force)

    Disable-ADAccount -Identity $user
    Set-ADUser -Identity $user `
        -Description ("Leaver {0:yyyy-MM-dd} ({1})" -f (Get-Date), $TicketNumber) `
        -Replace @{ msExchHideFromAddressLists = $true } -ErrorAction SilentlyContinue
    Move-ADObject -Identity $user.DistinguishedName -TargetPath $LeaversOU

    Write-Host "Offboarded $($user.SamAccountName). Record saved to $record" -ForegroundColor Green
    Write-Host 'Remember: recover the laptop and phone, and remove any Microsoft 365 licence (see Get-M365LicenseReport.ps1).'
}
