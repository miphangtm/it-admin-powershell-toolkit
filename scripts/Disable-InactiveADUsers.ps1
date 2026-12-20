<#
.SYNOPSIS
    Finds and optionally disables user accounts that have not logged on recently.

.DESCRIPTION
    Inactive accounts are a common security risk. This script lists enabled
    accounts with no logon in the last N days (default 90), exports a report,
    and, only when -Disable is used, disables them and moves them to a
    "Disabled Users" OU with a description noting the date.

    Run it without -Disable first and review the report with the team.

.EXAMPLE
    .\Disable-InactiveADUsers.ps1 -Days 90 -SearchBase "OU=Staff,DC=contoso,DC=local"

    Report only.

.EXAMPLE
    .\Disable-InactiveADUsers.ps1 -Days 90 -SearchBase "OU=Staff,DC=contoso,DC=local" -Disable -DisabledOU "OU=Disabled Users,DC=contoso,DC=local" -WhatIf
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [ValidateRange(30, 3650)][int]$Days = 90,
    [Parameter(Mandatory)][string]$SearchBase,
    [switch]$Disable,
    [string]$DisabledOU,
    [string[]]$ExcludeUsers = @('Administrator', 'krbtgt'),
    [string]$OutputFolder = (Join-Path $PSScriptRoot '..\output')
)

Import-Module ActiveDirectory -ErrorAction Stop

if ($Disable -and -not $DisabledOU) {
    throw 'Use -DisabledOU together with -Disable so disabled accounts are moved somewhere obvious.'
}

$cutoff = (Get-Date).AddDays(-$Days)
$inactive = Get-ADUser -SearchBase $SearchBase -Filter 'Enabled -eq $true' -Properties LastLogonDate, WhenCreated, Department, Manager |
    Where-Object {
        $_.SamAccountName -notin $ExcludeUsers -and
        $_.WhenCreated -lt $cutoff -and                       # ignore brand-new starters who have not logged on yet
        ($null -eq $_.LastLogonDate -or $_.LastLogonDate -lt $cutoff)
    } |
    Select-Object Name, SamAccountName, Department, LastLogonDate, WhenCreated, DistinguishedName

New-Item -ItemType Directory -Path $OutputFolder -Force | Out-Null
$report = Join-Path $OutputFolder ("inactive-users-{0:yyyyMMdd}.csv" -f (Get-Date))
$inactive | Export-Csv -Path $report -NoTypeInformation
Write-Host "$(@($inactive).Count) account(s) inactive for more than $Days days. Report: $report"

if ($Disable) {
    foreach ($u in $inactive) {
        if ($PSCmdlet.ShouldProcess($u.SamAccountName, "Disable and move to $DisabledOU")) {
            Disable-ADAccount -Identity $u.SamAccountName
            Set-ADUser -Identity $u.SamAccountName -Description ("Disabled {0:yyyy-MM-dd}: inactive {1}+ days" -f (Get-Date), $Days)
            Move-ADObject -Identity $u.DistinguishedName -TargetPath $DisabledOU
            Write-Host "Disabled $($u.SamAccountName)"
        }
    }
}
