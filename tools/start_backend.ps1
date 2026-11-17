param([switch]$ReuseRunning)
$ErrorActionPreference = 'Stop'
$backendRoot = Join-Path (Split-Path $PSScriptRoot -Parent) 'backend'
$pythonPath = Join-Path $backendRoot '.venv\Scripts\python.exe'
if (-not (Test-Path -LiteralPath $pythonPath)) {
    throw 'Environnement Python absent. Voir backend/README.md.'
}

# Reload code after migrations: --noreload processes otherwise retain old models.
# Only stop the exact server launched from this project's virtual environment.
if (-not $ReuseRunning) {
    $listeners = @(Get-NetTCPConnection -LocalAddress '127.0.0.1' -LocalPort 8000 -State Listen -ErrorAction SilentlyContinue)
    foreach ($serverProcessId in @($listeners.OwningProcess | Sort-Object -Unique)) {
        $serverProcess = Get-CimInstance Win32_Process -Filter "ProcessId = $serverProcessId"
        $expectedCommand = '^\s*"?' + [regex]::Escape($pythonPath) + '"?\s+(?:-u\s+)?manage\.py\s+runserver\s+127\.0\.0\.1:8000\s+--noreload\s*$'
        if (-not [regex]::IsMatch($serverProcess.CommandLine, $expectedCommand, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)) {
            throw 'Le port 8000 appartient à un autre processus. Aucun processus externe au projet ne sera arrêté.'
        }
        Stop-Process -Id $serverProcessId -ErrorAction Stop
        Write-Output 'Ancien processus MediSuivi arrêté : rechargement du code et des modèles.'
    }
}

Push-Location -LiteralPath $backendRoot
try {
    & $pythonPath 'tools/local_backend.py' 'up'
    if ($LASTEXITCODE -ne 0) { throw 'Démarrage du backend impossible. Consultez les journaux locaux.' }
} finally { Pop-Location }
Write-Output 'API MediSuivi disponible. Codes de verification locaux : backend/.local/django.stdout.log'
