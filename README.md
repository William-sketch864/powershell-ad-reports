# powershell-ad-reports

Small PowerShell scripts for the Windows Server and Active Directory checks I run most often. Each one does a read-only report, prints a table, and can write a CSV if you give it a path.

They need the ActiveDirectory module (RSAT) for the two AD scripts. `Get-DiskSpaceReport.ps1` uses CIM, so it works against remote servers over WinRM without RSAT.

## Scripts

| Script | What it does |
| --- | --- |
| `Get-StaleADComputer.ps1` | Lists enabled computer accounts that have not logged on in N days |
| `Get-ADUserPasswordAge.ps1` | Lists enabled users whose password is old or about to expire |
| `Get-DiskSpaceReport.ps1` | Free space per fixed drive on one or more servers, flagged below a threshold |

## Examples

```powershell
# Computer accounts silent for 90 days, written to CSV
.\Get-StaleADComputer.ps1 -Days 90 -Path C:\Reports\stale-computers.csv

# Only one OU
.\Get-StaleADComputer.ps1 -Days 180 -SearchBase 'OU=Workstations,DC=contoso,DC=local'

# Users whose password expires within 14 days
.\Get-ADUserPasswordAge.ps1 -WarnDays 14

# Disk space across a list of servers
.\Get-DiskSpaceReport.ps1 -ComputerName SRV01,SRV02,SRV03 -WarnPercent 15 -Path C:\Reports\disks.csv
```

## Notes

- `Get-StaleADComputer.ps1` reads `LastLogonTimestamp`, which replicates between domain controllers but is only updated roughly every 14 days. Treat it as approximate: a machine showing 100 days idle may have been used 90 days ago. Do not disable accounts on this number alone.
- `Get-ADUserPasswordAge.ps1` uses `msDS-UserPasswordExpiryTimeComputed`, which is the value the domain calculates, rather than working the age out by hand against a fine-grained password policy.
- `Get-DiskSpaceReport.ps1` reads fixed local disks only. Mount points and cluster shared volumes are not included.

## Before you run these in production

Read them first. They are read-only, but the first run against a large domain can be slow: `Get-ADComputer` with a property list pulls every enabled machine. Add `-SearchBase` to narrow it while you get a feel for the output.
