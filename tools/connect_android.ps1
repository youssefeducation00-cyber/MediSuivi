param([string]$DeviceId)
$ErrorActionPreference = 'Stop'
$adb = (Get-Command adb.exe -ErrorAction SilentlyContinue).Source
if (-not $adb) {
    foreach ($sdk in @($env:ANDROID_HOME, $env:ANDROID_SDK_ROOT, "$env:LOCALAPPDATA\Android\Sdk")) {
        if ($sdk -and (Test-Path -LiteralPath "$sdk\platform-tools\adb.exe")) {
            $adb = "$sdk\platform-tools\adb.exe"
            break
        }
    }
}
if (-not $adb) { throw 'Installez Android SDK Platform-Tools.' }
$target = if ($DeviceId) { @('-s', $DeviceId) } else { @('-d') }
$target = @($target)
& $adb @target get-state
if ($LASTEXITCODE) { throw 'Verifiez le debogage USB ou precisez -DeviceId.' }
& "$PSScriptRoot\start_backend.ps1" -ReuseRunning
& $adb @target reverse tcp:8000 tcp:8000
if ($LASTEXITCODE) { throw 'Impossible de connecter le telephone au port 8000.' }
$status = & $adb @target shell "(printf 'GET /health/ready/ HTTP/1.0\r\nHost: 127.0.0.1:8000\r\n\r\n'; sleep 1) | toybox nc -w 4 127.0.0.1 8000 | head -1"
if ($status -notmatch '^HTTP/1\.[01] 200 ') { throw 'API non verifiee depuis Android. Controlez Django et toybox nc.' }
Write-Output 'API MediSuivi accessible depuis Android par USB.'
