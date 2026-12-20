<#
.SYNOPSIS
    Resets a user's Active Directory password and unlocks the account.

.DESCRIPTION
    The everyday service desk password reset: confirms the account exists,
    shows whether it is locked or disabled, sets a random temporary password,
    unlocks it, and forces a change at next logon. Each reset is logged with
    the ticket number for audit purposes.

.PARAMETER Identity
    Username (SamAccountName) of the user.

.PARAMETER TicketNumber
    The helpdesk ticket this reset relates to. Recorded in the log.

.EXAMPLE
    .\Reset-ADUserPassword.ps1 -Identity jsmith -TicketNumber INC10423
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][string]$Identity,
    [Parameter(Mandatory)][string]$TicketNumber,
    [string]$LogPath = (Join-Path $PSScriptRoot '..\output\password-resets.log')
)

Import-Module ActiveDirectory -ErrorAction Stop

try {
    $user = Get-ADUser -Identity $Identity -Properties LockedOut, Enabled, PasswordLastSet, LastLogonDate -ErrorAction Stop
}
catch {
    Write-Error "No AD account found for '$Identity'. Check the spelling with the user."
    return
}

Write-Host "User:             $($user.Name) ($($user.SamAccountName))"
Write-Host "Enabled:          $($user.Enabled)"
Write-Host "Locked out:       $($user.LockedOut)"
Write-Host "Password last set: $($user.PasswordLastSet)"
Write-Host "Last logon:       $($user.LastLogonDate)"

if (-not $user.Enabled) {
    Write-Warning 'This account is disabled. Check with the user''s manager before re-enabling it. Password not reset.'
    return
}

$chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789!@#$%*?'.ToCharArray()
do {
    $temp = -join (1..12 | ForEach-Object { $chars | Get-Random })
} until ($temp -cmatch '[A-Z]' -and $temp -cmatch '[a-z]' -and $temp -match '\d' -and $temp -match '[!@#$%*?]')

if ($PSCmdlet.ShouldProcess($user.SamAccountName, 'Reset password and unlock')) {
    Set-ADAccountPassword -Identity $user -Reset -NewPassword (ConvertTo-SecureString $temp -AsPlainText -Force)
    Set-ADUser -Identity $user -ChangePasswordAtLogon $true
    if ($user.LockedOut) { Unlock-ADAccount -Identity $user }

    New-Item -ItemType Directory -Path (Split-Path $LogPath) -Force | Out-Null
    "{0:yyyy-MM-dd HH:mm:ss}`t{1}`t{2}`treset by {3}" -f (Get-Date), $TicketNumber, $user.SamAccountName, $env:USERNAME |
        Add-Content -Path $LogPath

    Write-Host "`nTemporary password: $temp" -ForegroundColor Yellow
    Write-Host 'Give this to the user by phone or in person (never by email). They must change it at next logon.'
}
