# Rebuild the enhanced boot icons without replacing the selected wallpaper.
$ErrorActionPreference = 'Stop'
node (Join-Path $PSScriptRoot 'render-icons.cjs') $PSScriptRoot
if ($LASTEXITCODE -ne 0) { throw 'GRUB icon rendering failed' }
