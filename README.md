# PS-WorkstationHealth

Production PowerShell 5.1 / 7+ workstation diagnostics and safe temporary file cleanup utility.

## Features
- **Hardware & OS Telemetry:** Captures CPU load, free RAM, `C:` drive capacity, OS build, and uptime via CIM.
- **Pending Reboot Detection:** Inspects Windows Update, Component-Based Servicing, and Session Manager registry flags.
- **Critical Service Monitoring:** Warns when core Windows services (`wuauserv`, `BITS`, `Winmgmt`, `EventLog`, `Dnscache`, `mpssvc`) are stopped.
- **Safe Temp Cleanup:** Uses `-LiteralPath`, skips NTFS junctions/reparse points, and supports `-WhatIf` dry runs.

## Usage

    # Preview temp file cleanup without deleting anything or writing files:
    .\Invoke-WorkstationHealthCheck.ps1 -CleanTempFiles -WhatIf

    # Run health check + safe cleanup and save timestamped CSV report:
    .\Invoke-WorkstationHealthCheck.ps1 -CleanTempFiles
