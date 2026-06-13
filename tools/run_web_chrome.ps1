param(
  [int]$Port = 55555,
  [ValidateSet('auto', 'html', 'canvaskit')]
  [string]$Renderer = 'auto'
)

$ErrorActionPreference = 'Stop'

$repo = Resolve-Path (Join-Path $PSScriptRoot '..')
Set-Location $repo

$env:APPDATA = (Resolve-Path .\.appdata).Path
$env:FLUTTER_SUPPRESS_ANALYTICS = 'true'

$args = @('run', '-d', 'chrome', '--web-port', "$Port")
if ($Renderer -ne 'auto') {
  $args += @('--web-renderer', $Renderer)
}

Write-Host "Running: flutter $($args -join ' ')" -ForegroundColor Cyan
flutter @args
