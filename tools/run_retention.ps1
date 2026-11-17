param([switch]$Execute)
$ErrorActionPreference = 'Stop'
$backendRoot = Join-Path (Split-Path $PSScriptRoot -Parent) 'backend'
$pythonPath = Join-Path $backendRoot '.venv\Scripts\python.exe'
if (-not (Test-Path -LiteralPath $pythonPath)) { throw 'Environnement Python absent. Voir backend/README.md.' }
$retentionArguments = @('manage.py', 'purge_expired_accounts')
if ($Execute) { $retentionArguments += '--execute' }
Push-Location -LiteralPath $backendRoot
try {
    & $pythonPath @retentionArguments
    if ($LASTEXITCODE -ne 0) { throw 'La purge a échoué. Vérifiez les journaux et relancez pour reprendre les fichiers en attente.' }
} finally { Pop-Location }
