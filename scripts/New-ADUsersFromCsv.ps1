<#
.SYNOPSIS
    Creates Active Directory user accounts in bulk from a CSV file.

.DESCRIPTION
    Reads new starters from a CSV, builds a username (first initial + surname),
    creates each account in the given OU with a random temporary password,
    forces a password change at first logon, and adds the user to any groups
    listed in the CSV. Existing usernames are skipped, not overwritten.

    Results (including the temporary passwords) are written to a CSV in the
    output folder so the service desk can hand them over securely.

.PARAMETER CsvPath
    Path to the input CSV. Columns: FirstName, LastName, Department, Title, Groups
    (Groups is a semicolon-separated list and may be empty).

.PARAMETER OU
    Distinguished name of the OU to create the users in.

.PARAMETER Domain
    UPN suffix, for example contoso.local.

.EXAMPLE
    .\New-ADUsersFromCsv.ps1 -CsvPath ..\samples\new-users.csv -OU "OU=Staff,DC=contoso,DC=local" -Domain contoso.local -WhatIf

    Shows what would be created without changing anything.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][ValidateScript({ Test-Path $_ })][string]$CsvPath,
    [Parameter(Mandatory)][string]$OU,
    [Parameter(Mandatory)][string]$Domain,
    [string]$OutputFolder = (Join-Path $PSScriptRoot '..\output')
)

Import-Module ActiveDirectory -ErrorAction Stop

function New-TempPassword {
    # 14 characters with upper, lower, digit and symbol so it meets default complexity rules
    $upper = 'ABCDEFGHJKLMNPQRSTUVWXYZ'.ToCharArray()
    $lower = 'abcdefghijkmnopqrstuvwxyz'.ToCharArray()
    $digit = '23456789'.ToCharArray()
    $symbol = '!@#$%*?'.ToCharArray()
    $all = $upper + $lower + $digit + $symbol
    $chars = @(
        ($upper | Get-Random), ($lower | Get-Random),
        ($digit | Get-Random), ($symbol | Get-Random)
    ) + (1..10 | ForEach-Object { $all | Get-Random })
    -join ($chars | Sort-Object { Get-Random })
}

New-Item -ItemType Directory -Path $OutputFolder -Force | Out-Null
$results = foreach ($row in Import-Csv -Path $CsvPath) {
    $first = $row.FirstName.Trim()
    $last  = $row.LastName.Trim()
    $sam   = (($first.Substring(0, 1) + $last) -replace '[^a-zA-Z0-9]', '').ToLower()
    if ($sam.Length -gt 20) { $sam = $sam.Substring(0, 20) }

    if (Get-ADUser -Filter "SamAccountName -eq '$sam'" -ErrorAction SilentlyContinue) {
        Write-Warning "Skipped ${first} ${last}: username '$sam' already exists."
        [pscustomobject]@{ Name = "$first $last"; Username = $sam; Status = 'Skipped - exists'; TempPassword = '' }
        continue
    }

    $password = New-TempPassword
    $params = @{
        Name                  = "$first $last"
        GivenName             = $first
        Surname               = $last
        DisplayName           = "$first $last"
        SamAccountName        = $sam
        UserPrincipalName     = "$sam@$Domain"
        Department            = $row.Department
        Title                 = $row.Title
        Path                  = $OU
        AccountPassword       = (ConvertTo-SecureString $password -AsPlainText -Force)
        ChangePasswordAtLogon = $true
        Enabled               = $true
    }

    if ($PSCmdlet.ShouldProcess("$first $last ($sam)", 'Create AD user')) {
        try {
            New-ADUser @params -ErrorAction Stop
            foreach ($group in ($row.Groups -split ';' | Where-Object { $_.Trim() })) {
                Add-ADGroupMember -Identity $group.Trim() -Members $sam -ErrorAction Stop
            }
            Write-Host "Created $sam" -ForegroundColor Green
            [pscustomobject]@{ Name = "$first $last"; Username = $sam; Status = 'Created'; TempPassword = $password }
        }
        catch {
            Write-Warning "Failed to create ${sam}: $($_.Exception.Message)"
            [pscustomobject]@{ Name = "$first $last"; Username = $sam; Status = "Failed - $($_.Exception.Message)"; TempPassword = '' }
        }
    }
}

$report = Join-Path $OutputFolder ("new-users-{0:yyyyMMdd-HHmm}.csv" -f (Get-Date))
$results | Export-Csv -Path $report -NoTypeInformation
Write-Host "Report saved to $report. It contains temporary passwords: store it securely and delete it after handover." -ForegroundColor Yellow
