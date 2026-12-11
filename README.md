# PS-WorkstationHealth

Production Windows PowerShell 5.1 / 7+ workstation diagnostics, critical service monitor, and safe temporary file cleanup utility.

## Prerequisites & Permissions
- **OS & PowerShell:** Windows 10 / 11 or Windows Server 2016+ with PowerShell 5.1 or 7+.
- **Permissions:** Standard user permissions read hardware/OS telemetry; **Local Administrator** is recommended to clean `$env:SystemRoot\Temp` and read all servicing registry keys.

## Usage

    # Preview temp file cleanup without deleting files or exporting CSVs:
    .\Invoke-WorkstationHealthCheck.ps1 -CleanTempFiles -WhatIf

    # Run full diagnostics + safe cleanup and export timestamped CSV report:
    .\Invoke-WorkstationHealthCheck.ps1 -CleanTempFiles

## Sample Output (`Reports\HealthCheck_*.csv`)

<img width="1912" height="852" alt="Workstation health" src="https://github.com/user-attachments/assets/5d87cf19-7021-4a9e-8ffa-d0f2fbfce0e1" />



    ComputerName    : 6IXTECH
    OSVersion       : Microsoft Windows 11 Pro
    UptimeDays      : 2.4
    CPULoadPct      : 11.2
    FreeRAM_GB      : 48.6
    FreeDiskC_GB    : 612.4
    PendingReboot   : False
    StoppedServices : None
    HealthStatus    : HEALTHY
