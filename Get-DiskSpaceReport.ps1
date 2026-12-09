<#
.SYNOPSIS
    Reports free space on fixed local disks across one or more servers.

.DESCRIPTION
    Uses CIM over WinRM, so it works against remote servers without the ActiveDirectory module.
    Fixed local disks only: mount points and cluster shared volumes are not included.

.PARAMETER ComputerName
    One or more server names. Defaults to the local machine.

.PARAMETER WarnPercent
    Flag a drive as LOW when free space falls below this percentage. Default 15.

.PARAMETER Path
    Optional CSV path. If omitted the result is printed as a table.

.EXAMPLE
    .\Get-DiskSpaceReport.ps1 -ComputerName SRV01,SRV02 -WarnPercent 15 -Path C:\Reports\disks.csv
#>
[CmdletBinding()]
param(
    [string[]]$ComputerName = @($env:COMPUTERNAME),

    [ValidateRange(1, 99)]
    [int]$WarnPercent = 15,

    [string]$Path
)

$report = foreach ($computer in $ComputerName) {
    try {
        Get-CimInstance -ClassName Win32_LogicalDisk -ComputerName $computer -Filter 'DriveType = 3' -ErrorAction Stop |
            ForEach-Object {
                $freePercent = $null
                if ($_.Size -gt 0) {
                    $freePercent = [math]::Round(($_.FreeSpace / $_.Size) * 100, 1)
                }

                [PSCustomObject]@{
                    Computer    = $computer
                    Drive       = $_.DeviceID
                    Label       = $_.VolumeName
                    SizeGB      = [math]::Round($_.Size / 1GB, 1)
                    FreeGB      = [math]::Round($_.FreeSpace / 1GB, 1)
                    FreePercent = $freePercent
                    Status      = if ($null -ne $freePercent -and $freePercent -lt $WarnPercent) { 'LOW' } else { 'OK' }
                }
            }
    }
    catch {
        # Report the failure per server instead of stopping the whole run.
        [PSCustomObject]@{
            Computer    = $computer
            Drive       = ''
            Label       = ''
            SizeGB      = $null
            FreeGB      = $null
            FreePercent = $null
            Status      = "ERROR: $($_.Exception.Message)"
        }
    }
}

$report = $report | Sort-Object -Property Computer, Drive

if ($Path) {
    $report | Export-Csv -Path $Path -NoTypeInformation -Encoding UTF8
    Write-Host "Report for $($ComputerName.Count) server(s) written to $Path"
}
else {
    $report | Format-Table -AutoSize
}

$low = @($report | Where-Object { $_.Status -eq 'LOW' })
$errors = @($report | Where-Object { $_.Status -like 'ERROR*' })
Write-Host "$($low.Count) drive(s) below $WarnPercent percent free. $($errors.Count) server(s) could not be read."
