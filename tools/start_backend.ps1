$ErrorActionPreference = 'Stop'
$backendRoot = Join-Path (Split-Path $PSScriptRoot -Parent) 'backend'
$pythonPath = Join-Path $backendRoot '.venv\Scripts\python.exe'

function Test-MediSuiviApi {
    try {
        $null = Invoke-WebRequest -Uri 'http://127.0.0.1:8000/api/v1/auth/me/' -UseBasicParsing -TimeoutSec 2
        return $false
    } catch {
        return $_.Exception.Response -and ([int]$_.Exception.Response.StatusCode -eq 401)
    }
}

if (-not (Test-Path -LiteralPath $pythonPath)) {
    throw 'Environnement Python absent. Voir backend/README.md.'
}
if (-not (Test-MediSuiviApi)) {
    $null = Start-Process -FilePath $pythonPath -ArgumentList '-u','tools/local_backend.py','serve' `
        -WorkingDirectory $backendRoot -WindowStyle Hidden -PassThru `
        -RedirectStandardOutput (Join-Path $backendRoot '.local\django.stdout.log') `
        -RedirectStandardError (Join-Path $backendRoot '.local\django.stderr.log')
    for ($attempt = 0; $attempt -lt 30; $attempt++) {
        if (Test-MediSuiviApi) { break }
        Start-Sleep -Seconds 1
    }
}
if (-not (Test-MediSuiviApi)) {
    throw 'API indisponible. Consultez backend/.local/django.stderr.log et le guide de connexion.'
}
Write-Output 'API MediSuivi disponible. Codes de verification locaux : backend/.local/django.stdout.log'
