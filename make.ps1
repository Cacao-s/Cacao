# Cacao - the Windows counterpart of the Makefile: same targets, same commands.
#
#   .\make.ps1 setup                    check for the JDK and the Android SDK
#   .\make.ps1 test                     run the unit tests
#   .\make.ps1 check                    everything CI gates on; run before push or tag
#   .\make.ps1 release -Version x.y.z   signed AAB for Google Play
#
# JAVA_HOME and ANDROID_HOME win when set; otherwise both come from -AndroidTools,
# like tools/scripts/e2e.ps1. Written for Windows PowerShell 5.1.

param(
    [Parameter(Position = 0)][string]$Target = 'help',
    [string]$Version = '',
    [string]$AndroidTools = 'D:\git\Android'
)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

if (-not $env:JAVA_HOME) { $env:JAVA_HOME = Join-Path $AndroidTools 'jdk17' }
if (-not $env:ANDROID_HOME) { $env:ANDROID_HOME = Join-Path $AndroidTools 'sdk' }

$Targets = [ordered]@{
    help     = 'Show this help'
    setup    = 'Check for the JDK and the Android SDK'
    generate = 'Regenerate Kotlin tokens and strings.xml from shared/'
    build    = 'Debug APK'
    run      = 'Install the debug build on the connected device and launch it'
    test     = 'Unit tests'
    check    = 'Everything CI gates on (codegen up to date, unit tests, debug build)'
    clean    = 'Remove build output'
    release  = 'Signed AAB for Google Play; needs -Version x.y.z'
}

# Native commands do not throw on failure; stop on the first non-zero exit like make.
function Step {
    $exe, $rest = $args
    & $exe @rest
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

function Fail([string]$Message, [int]$Code) {
    [Console]::Error.WriteLine($Message)
    exit $Code
}

function Gradle {
    Push-Location (Join-Path $PSScriptRoot 'android')
    try { Step (Join-Path $PSScriptRoot 'android\gradlew.bat') '--console=plain' @args } finally { Pop-Location }
}

function Do-Check {
    Step python tools/codegen/tokens.py --check
    Step python tools/codegen/i18n.py --check
    Gradle testDebugUnitTest assembleDebug
}

switch ($Target) {
    'help' {
        foreach ($k in $Targets.Keys) { Write-Host ('  {0,-12} {1}' -f $k, $Targets[$k]) }
    }
    'setup' {
        if (-not (Test-Path (Join-Path $env:JAVA_HOME 'bin\java.exe'))) { Fail "No JDK at $env:JAVA_HOME; set JAVA_HOME" 1 }
        if (-not (Test-Path (Join-Path $env:ANDROID_HOME 'platform-tools'))) { Fail "No Android SDK at $env:ANDROID_HOME; set ANDROID_HOME" 1 }
    }
    'generate' {
        Step python tools/codegen/tokens.py
        Step python tools/codegen/i18n.py
    }
    'build' { Gradle assembleDebug }
    'run' {
        Gradle installDebug
        Step (Join-Path $env:ANDROID_HOME 'platform-tools\adb.exe') shell am start -W -n com.ruru.cacao/.MainActivity
    }
    'test'  { Gradle testDebugUnitTest }
    'check' { Do-Check }
    'clean' { Gradle clean }
    'release' {
        if (-not $Version) { Fail 'Version is required: .\make.ps1 release -Version x.y.z' 2 }
        $app = (Select-String -Path 'android\app\build.gradle.kts' -Pattern '^\s*versionName = "(.*)"').Matches[0].Groups[1].Value
        if ($app -ne $Version) { Fail "versionName is $app, not $Version" 1 }
        if (-not (Test-Path 'android\keystore.properties')) { Fail 'android\keystore.properties is missing; the AAB would be debug-signed' 1 }
        Do-Check
        Gradle lintRelease bundleRelease
        Write-Host 'Built android\app\build\outputs\bundle\release\app-release.aab'
    }
    default { Fail "Unknown target '$Target'. Run .\make.ps1 help" 2 }
}
