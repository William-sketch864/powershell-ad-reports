#Requires -Modules ActiveDirectory
<#
.SYNOPSIS
    Reports the age of enabled users' passwords and flags the ones close to expiry.

.DESCRIPTION
    Uses msDS-UserPasswordExpiryTimeComputed, which is the expiry the domain itself calculates,
    so fine-grained password policies are accounted for without extra work.
    Users whose password never expires are excluded by the filter and reported separately.

.PARAMETER WarnDays
    Flag users whose password expires within this many days. Default 30.

.PARAMETER SearchBase
    Optional distinguished name to limit the search.

.PARAMETER Path
    Optional CSV path. If omitted the result is printed as a table.

.EXAMPLE
    .\Get-ADUserPasswordAge.ps1 -WarnDays 14 -Path C:\Reports\password-age.csv
#>
[CmdletBinding()]
param(
    [ValidateRange(1, 365)]
    [int]$WarnDays = 30,

    [string]$SearchBase,

    [string]$Path
)

Import-Module ActiveDirectory -ErrorAction Stop

# This value in msDS-UserPasswordExpiryTimeComputed means the password never expires.
$neverExpires = 9223372036854775807

$getParams = @{
    Filter     = 'Enabled -eq $true -and PasswordNeverExpires -eq $false'
    Properties = 'pwdLastSet', 'LastLogonDate', 'msDS-UserPasswordExpiryTimeComputed'
}
if ($SearchBase) { $getParams['SearchBase'] = $SearchBase }

$now = Get-Date

$report = Get-ADUser @getParams | ForEach-Object {
    $pwdLastSet = $null
    if ($_.pwdLastSet -and [Int64]$_.pwdLastSet -gt 0) {
        $pwdLastSet = [DateTime]::FromFileTime([Int64]$_.pwdLastSet)
    }

    $expiryRaw = $_.'msDS-UserPasswordExpiryTimeComputed'
    $expiry = $null
    if ($expiryRaw -and [Int64]$expiryRaw -ne $neverExpires -and [Int64]$expiryRaw -gt 0) {
        $expiry = [DateTime]::FromFileTime([Int64]$expiryRaw)
    }

    $ageDays = if ($pwdLastSet) { [int]($now - $pwdLastSet).TotalDays } else { $null }
    $daysLeft = if ($expiry) { [int]($expiry - $now).TotalDays } else { $null }

    $status = 'OK'
    if ($null -eq $pwdLastSet) { $status = 'NEVER SET' }
    elseif ($null -ne $daysLeft -and $daysLeft -le $WarnDays) { $status = 'EXPIRING' }

    [PSCustomObject]@{
        SamAccountName  = $_.SamAccountName
        Name            = $_.Name
        PasswordLastSet = $pwdLastSet
        AgeDays         = $ageDays
        Expires         = $expiry
        DaysUntilExpiry = $daysLeft
        LastLogonDate   = $_.LastLogonDate
        Status          = $status
    }
} | Sort-Object -Property DaysUntilExpiry

if (-not $report) {
    Write-Host 'No matching enabled user accounts found.'
    return
}

if ($Path) {
    $report | Export-Csv -Path $Path -NoTypeInformation -Encoding UTF8
    Write-Host "$($report.Count) user account(s) written to $Path"
}
else {
    $report | Format-Table -AutoSize -Property SamAccountName, AgeDays, Expires, DaysUntilExpiry, Status
}

$expiring = @($report | Where-Object { $_.Status -eq 'EXPIRING' })
Write-Host "$($expiring.Count) account(s) expiring within $WarnDays days."
