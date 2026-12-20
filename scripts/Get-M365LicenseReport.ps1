<#
.SYNOPSIS
    Reports Microsoft 365 licence usage and finds licences that could be reclaimed.

.DESCRIPTION
    Connects to Microsoft Graph (read-only) and produces two CSV reports:
      - licence-summary: each licence, how many are bought, assigned and free
      - licence-reclaim: licensed users whose account is disabled, or who have
        not signed in for N days (default 60), which are candidates to reclaim

    Requires the Microsoft.Graph module:  Install-Module Microsoft.Graph -Scope CurrentUser
    Sign-in activity needs an Entra ID P1/P2 licence; without it the report still
    lists disabled accounts.

.EXAMPLE
    .\Get-M365LicenseReport.ps1 -InactiveDays 60
#>
[CmdletBinding()]
param(
    [int]$InactiveDays = 60,
    [string]$OutputFolder = (Join-Path $PSScriptRoot '..\output')
)

Import-Module Microsoft.Graph.Users, Microsoft.Graph.Identity.DirectoryManagement -ErrorAction Stop
Connect-MgGraph -Scopes 'User.Read.All', 'Organization.Read.All', 'AuditLog.Read.All' -NoWelcome

New-Item -ItemType Directory -Path $OutputFolder -Force | Out-Null
$stamp = Get-Date -Format 'yyyyMMdd'

# Licence summary
$skus = Get-MgSubscribedSku -All
$skuNames = @{}
$summary = foreach ($sku in $skus) {
    $skuNames[$sku.SkuId] = $sku.SkuPartNumber
    [pscustomobject]@{
        Licence  = $sku.SkuPartNumber
        Purchased = $sku.PrepaidUnits.Enabled
        Assigned = $sku.ConsumedUnits
        Free     = $sku.PrepaidUnits.Enabled - $sku.ConsumedUnits
    }
}
$summary | Sort-Object Licence | Export-Csv (Join-Path $OutputFolder "licence-summary-$stamp.csv") -NoTypeInformation
$summary | Format-Table -AutoSize

# Licences that could be reclaimed
$cutoff = (Get-Date).AddDays(-$InactiveDays)
$users = Get-MgUser -All -Filter 'assignedLicenses/$count ne 0' -ConsistencyLevel eventual -CountVariable count `
    -Property DisplayName, UserPrincipalName, AccountEnabled, AssignedLicenses, SignInActivity

$reclaim = foreach ($u in $users) {
    $lastSignIn = $u.SignInActivity.LastSignInDateTime
    $reason = if (-not $u.AccountEnabled) { 'Account disabled' }
              elseif ($lastSignIn -and $lastSignIn -lt $cutoff) { "No sign-in for $InactiveDays+ days" }
    if ($reason) {
        [pscustomobject]@{
            User       = $u.DisplayName
            UPN        = $u.UserPrincipalName
            Reason     = $reason
            LastSignIn = $lastSignIn
            Licences   = ($u.AssignedLicenses | ForEach-Object { $skuNames[$_.SkuId] }) -join '; '
        }
    }
}
$reclaimPath = Join-Path $OutputFolder "licence-reclaim-$stamp.csv"
$reclaim | Export-Csv $reclaimPath -NoTypeInformation
Write-Host "$(@($reclaim).Count) licensed user(s) could have a licence reclaimed. See $reclaimPath"

Disconnect-MgGraph | Out-Null
