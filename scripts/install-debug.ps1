param(
    [string]$Serial = ""
)

$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $PSScriptRoot
$adb = Join-Path $root ".android-sdk\platform-tools\adb.exe"
$apk = Join-Path $root "app\build\outputs\apk\debug\app-debug.apk"

& (Join-Path $PSScriptRoot "build-debug.ps1")

& $adb start-server | Out-Null

$deviceRows = & $adb devices | Where-Object { $_ -match "^\S+\s+\S+$" }
$devices = @(
    $deviceRows | ForEach-Object {
        $parts = $_ -split "\s+"
        [pscustomobject]@{
            Serial = $parts[0]
            State = $parts[1]
        }
    }
)

$unauthorized = @($devices | Where-Object { $_.State -eq "unauthorized" })
if ($unauthorized.Count -gt 0) {
    $serials = ($unauthorized | ForEach-Object { $_.Serial }) -join ", "
    throw "Android device is connected but not authorized: $serials. Unlock the phone and accept the USB debugging prompt."
}

$offline = @($devices | Where-Object { $_.State -eq "offline" })
if ($offline.Count -gt 0) {
    $serials = ($offline | ForEach-Object { $_.Serial }) -join ", "
    throw "Android device is offline: $serials. Replug the USB cable or toggle USB debugging."
}

$readyDevices = @($devices | Where-Object { $_.State -eq "device" })
if ($Serial) {
    $target = $readyDevices | Where-Object { $_.Serial -eq $Serial } | Select-Object -First 1
    if (-not $target) {
        throw "No ready Android device with serial '$Serial'. Run '.\.android-sdk\platform-tools\adb.exe devices -l' to see available devices."
    }
} elseif ($readyDevices.Count -eq 1) {
    $target = $readyDevices[0]
} elseif ($readyDevices.Count -gt 1) {
    $serials = ($readyDevices | ForEach-Object { $_.Serial }) -join ", "
    throw "Multiple Android devices are connected: $serials. Run '.\scripts\install-debug.ps1 -Serial <serial>'."
} else {
    throw "No Android device is connected. Enable Developer options and USB debugging, connect the phone, then run this script again."
}

Write-Host "Installing $apk to $($target.Serial)..."
& $adb -s $target.Serial install -r $apk
