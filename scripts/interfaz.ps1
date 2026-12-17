# Inicia la interfaz web de TalentoMDD y la abre en el navegador.
# Uso: .\scripts\interfaz.ps1      (Ctrl+C para detenerla)
$ErrorActionPreference = "Stop"
$proyecto = Join-Path $PSScriptRoot "..\interfaz"
$url = "http://localhost:5080"

Write-Host "Iniciando la interfaz (la primera vez tarda más)..." -ForegroundColor Cyan
$servidor = Start-Process dotnet -ArgumentList "run", "--project", "`"$proyecto`"" -NoNewWindow -PassThru
try {
    $lista = $false
    while (-not $lista -and -not $servidor.HasExited) {
        Start-Sleep -Seconds 1
        try { Invoke-WebRequest $url -UseBasicParsing -TimeoutSec 2 | Out-Null; $lista = $true } catch { }
    }
    if ($lista) {
        Start-Process $url
        Write-Host "Lista en $url. Pulsa Ctrl+C para detenerla." -ForegroundColor Green
        Wait-Process -Id $servidor.Id
    }
    else { Write-Host "No se pudo iniciar. Revisa el mensaje de arriba." -ForegroundColor Red }
}
finally {
    if (-not $servidor.HasExited) { taskkill /PID $servidor.Id /T /F | Out-Null }
}
