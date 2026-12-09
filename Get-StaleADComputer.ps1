#Requires -Modules ActiveDirectory
<#
.SYNOPSIS
    Lists enabled Active Directory computer accounts that have not logged on for a number of days.

.DESCRIPTION
    Reads LastLogonTimestamp, which is replicated between domain controllers but only updated
    roughly every 14 days. Treat the result as approximate: a machine showing 100 days idle may
    have been used 90 days ago. Do not disable accounts on this number alone.

.PARAMETER Days
    Number of days without a logon before a computer is reported. Default 90.

.PARAMETER SearchBase
    Optional distinguished name to limit the search, for example one OU.

.PARAMETER Path
    Optional CSV path. If omitted the result is printed as a table.

.EXAMPLE
    .\Get-StaleADComputer.ps1 -Days 90 -Path C:\Reports\stale-computers.csv

.EXAMPLE
    .\Get-StaleADComputer.ps1 -Days 180 -SearchBase 'OU=Workstations,DC=contoso,DC=local'
#>
[CmdletBinding()]
param(
    [ValidateRange(1, 3650)]
    [int]$Days = 90,

    [string]$SearchBase,

    [string]$Path
)

Import-Module ActiveDirectory -ErrorAction Stop

$cutoff = (Get-Date).AddDays(-$Days)

$getParams = @{
    Filter     = 'Enabled -eq $true'
    Properties = 'LastLogonTimestamp', 'OperatingSystem', 'Description'
}
if ($SearchBase) { $getParams['SearchBase'] = $SearchBase }

$stale = Get-ADComputer @getParams | ForEach-Object {
    $lastLogon = $null
    if ($_.LastLogonTimestamp) {
        $lastLogon = [DateTime]::FromFileTime([Int64]$_.LastLogonTimestamp)
    }

    if (-not $lastLogon -or $lastLogon -lt $cutoff) {
        [PSCustomObject]@{
            Name              = $_.Name
            LastLogon         = $lastLogon
            DaysInactive      = if ($lastLogon) { [int]((Get-Date) - $lastLogon).TotalDays } else { $null }
            OperatingSystem   = $_.OperatingSystem
            Description       = $_.Description
            DistinguishedName = $_.DistinguishedName
        }
    }
} | Sort-Object -Property DaysInactive -Descending

if (-not $stale) {
    Write-Host "No enabled computer accounts idle for more than $Days days."
    return
}

if ($Path) {
    $stale | Export-Csv -Path $Path -NoTypeInformation -Encoding UTF8
    Write-Host "$($stale.Count) computer account(s) written to $Path"
}
else {
    $stale | Format-Table -AutoSize -Property Name, LastLogon, DaysInactive, OperatingSystem, Description
    Write-Host "$($stale.Count) enabled computer account(s) idle for more than $Days days."
}
