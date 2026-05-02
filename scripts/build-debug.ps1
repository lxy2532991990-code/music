$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $PSScriptRoot
$env:JAVA_HOME = Join-Path $root ".tools\jdk-17.0.19+10"
$env:ANDROID_HOME = Join-Path $root ".android-sdk"
$env:ANDROID_SDK_ROOT = $env:ANDROID_HOME
$env:GRADLE_USER_HOME = Join-Path $env:TEMP "music-gradle-home"

$localGradle = Join-Path $root ".tools\gradle-8.9\bin\gradle.bat"
$gradleCommand = if (Test-Path $localGradle) { $localGradle } else { Join-Path $root "gradlew.bat" }

Push-Location $root
try {
    & $gradleCommand --no-daemon --no-parallel assembleDebug
} finally {
    Pop-Location
}
