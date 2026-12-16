# Crea la base TalentoMDD desde cero y ejecuta todos los scripts de sql/ en orden.
# Uso: .\scripts\ejecutar.ps1 [-Servidor "localhost"] [-SinPruebas]
param(
    [string]$Servidor = "localhost",
    [switch]$SinPruebas
)

$ErrorActionPreference = "Stop"
$carpeta = Join-Path $PSScriptRoot "..\sql"
$archivos = Get-ChildItem $carpeta -Filter "*.sql" | Sort-Object Name

if ($SinPruebas) { $archivos = $archivos | Where-Object { $_.Name -notlike "08_*" } }

foreach ($a in $archivos) {
    Write-Host "==> $($a.Name)" -ForegroundColor Cyan
    # -b: se detiene ante un error · -I: QUOTED_IDENTIFIER ON (índices filtrados) · -f 65001: lee el archivo como UTF-8 · -C: confía en el certificado local
    & sqlcmd -S $Servidor -E -C -b -I -f 65001 -i $a.FullName
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Falló $($a.Name)" -ForegroundColor Red
        exit $LASTEXITCODE
    }
}
Write-Host "Listo: base TalentoMDD creada en $Servidor" -ForegroundColor Green
