<#
.SYNOPSIS
    Audits Windows workstation health, critical services, pending reboots, and safely cleans temp files.
.DESCRIPTION
    Collects CPU, RAM, disk, uptime, pending reboot registry flags, and critical Windows service states.
    Supports -WhatIf dry runs and exports a timestamped CSV report.
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [switch]$CleanTempFiles,
    [string]$OutputDirectory,
    [string[]]$CriticalServices = @('wuauserv', 'BITS', 'Winmgmt', 'EventLog', 'Dnscache', 'mpssvc')
)

$ErrorActionPreference = 'Stop'

if ([string]::IsNullOrWhiteSpace($OutputDirectory)) {
    $scriptDir = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path $MyInvocation.MyCommand.Path -Parent }
    $OutputDirectory = Join-Path $scriptDir "Reports"
}

function Test-PendingReboot {
    $rebootKeys = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending',
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'
    )
    foreach ($key in $rebootKeys) {
        if (Test-Path -LiteralPath $key) { return $true }
    }
    $smKey = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager'
    $pendingRename = (Get-ItemProperty -LiteralPath $smKey -Name 'PendingFileRenameOperations' -ErrorAction SilentlyContinue).PendingFileRenameOperations
    return ($null -ne $pendingRename -and $pendingRename.Count -gt 0)
}

function Remove-TempFilesSafely {
    param([string[]]$TargetFolders)

    $bytesReclaimed = 0L
    $filesRemoved = 0
    $skippedLocked = 0

    foreach ($folder in $TargetFolders) {
        if ([string]::IsNullOrWhiteSpace($folder) -or -not (Test-Path -LiteralPath $folder)) { continue }

        $rootItem = Get-Item -LiteralPath $folder -Force -ErrorAction SilentlyContinue
        if ($null -eq $rootItem -or ($rootItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint)) {
            continue
        }

        $queue = [System.Collections.Generic.Queue[string]]::new()
        $queue.Enqueue($rootItem.FullName)

        while ($queue.Count -gt 0) {
            $currentDir = $queue.Dequeue()
            $children = Get-ChildItem -LiteralPath $currentDir -Force -ErrorAction SilentlyContinue

            foreach ($item in $children) {
                if ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
                    Write-Verbose "Skipping reparse point / link: $($item.FullName)"
                    continue
                }

                if ($item.PSIsContainer) {
                    $queue.Enqueue($item.FullName)
                }
                else {
                    $size = $item.Length
                    if ($PSCmdlet.ShouldProcess($item.FullName, "Remove temporary file")) {
                        try {
                            Remove-Item -LiteralPath $item.FullName -Force -ErrorAction Stop
                            $bytesReclaimed += $size
                            $filesRemoved++
                        }
                        catch {
                            $skippedLocked++
                        }
                    }
                }
            }
        }
    }

    return [PSCustomObject]@{
        FilesRemoved  = $filesRemoved
        MBReclaimed   = [math]::Round(($bytesReclaimed / 1MB), 2)
        SkippedLocked = $skippedLocked
    }
}

Write-Host "Collecting workstation telemetry for $env:COMPUTERNAME..." -ForegroundColor Cyan

$os   = Get-CimInstance -ClassName Win32_OperatingSystem
$cpu  = Get-CimInstance -ClassName Win32_Processor | Measure-Object -Property LoadPercentage -Average
$disk = Get-CimInstance -ClassName Win32_LogicalDisk -Filter "DeviceID='C:'"

$totalRamGB = [math]::Round(($os.TotalVisibleMemorySize / 1MB), 2)
$freeRamGB  = [math]::Round(($os.FreePhysicalMemory / 1MB), 2)
$freeDiskGB = [math]::Round(($disk.FreeSpace / 1GB), 2)
$totalDiskGB = [math]::Round(($disk.Size / 1GB), 2)
$uptimeDays = [math]::Round(((Get-Date) - $os.LastBootUpTime).TotalDays, 1)
$pendingReboot = Test-PendingReboot

$stoppedServices = @()
foreach ($svcName in $CriticalServices) {
    $svc = Get-Service -Name $svcName -ErrorAction SilentlyContinue
    if ($null -eq $svc) {
        $stoppedServices += "$svcName (NotFound)"
        Write-Warning "Critical service not found: $svcName"
    }
    elseif ($svc.Status -ne 'Running') {
        $stoppedServices += "$($svc.Name) ($($svc.Status))"
        Write-Warning "Critical service stopped: $($svc.Name) [$($svc.DisplayName)] is $($svc.Status)"
    }
}

$cleanupStats = [PSCustomObject]@{ FilesRemoved = 0; MBReclaimed = 0; SkippedLocked = 0 }
if ($CleanTempFiles) {
    Write-Host "Scanning temporary directories for safe cleanup..." -ForegroundColor Yellow
    $cleanupStats = Remove-TempFilesSafely -TargetFolders @($env:TEMP, "$env:SystemRoot\Temp")
}

$healthStatus = 'HEALTHY'
if ($stoppedServices.Count -gt 0 -or $pendingReboot -or $freeDiskGB -lt 15) {
    $healthStatus = 'WARNING'
}

$result = [PSCustomObject]@{
    Timestamp        = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss')
    ComputerName     = $env:COMPUTERNAME
    OSVersion        = $os.Caption
    OSBuild          = $os.BuildNumber
    UptimeDays       = $uptimeDays
    CPULoadPct       = [math]::Round($cpu.Average, 1)
    FreeRAM_GB       = $freeRamGB
    TotalRAM_GB      = $totalRamGB
    FreeDiskC_GB     = $freeDiskGB
    TotalDiskC_GB    = $totalDiskGB
    PendingReboot    = $pendingReboot
    StoppedServices  = if ($stoppedServices.Count -gt 0) { $stoppedServices -join '; ' } else { 'None' }
    TempFilesRemoved = $cleanupStats.FilesRemoved
    TempMBReclaimed  = $cleanupStats.MBReclaimed
    HealthStatus     = $healthStatus
}

$result | Format-List

$timestamp  = Get-Date -Format 'yyyyMMdd_HHmmss'
$reportPath = Join-Path $OutputDirectory "HealthCheck_$($env:COMPUTERNAME)_$timestamp.csv"

if ($PSCmdlet.ShouldProcess($reportPath, "Export workstation health CSV report")) {
    if (-not (Test-Path -LiteralPath $OutputDirectory)) {
        New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null
    }
    $result | Export-Csv -LiteralPath $reportPath -NoTypeInformation -Encoding UTF8
    Write-Host "Report saved to: $reportPath" -ForegroundColor Green
}
