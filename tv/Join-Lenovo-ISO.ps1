$ErrorActionPreference = 'Stop'
$name = 'Android-TV-Intel-Installer.iso'
$destination = Join-Path $PSScriptRoot $name
$parts = @(Get-ChildItem -LiteralPath $PSScriptRoot -File -Filter "$name.part*" |
    Where-Object Name -Match '\.part[0-9]+$' | Sort-Object Name)
if ($parts.Count -lt 2) { throw 'Download all ISO parts before joining them.' }
$checksumFile = Join-Path $PSScriptRoot "$name.sha256"
$expected = ((Get-Content -LiteralPath $checksumFile -TotalCount 1) -split '\s+')[0]
if ($expected -notmatch '^[a-fA-F0-9]{64}$') { throw 'The ISO checksum file is invalid.' }
if (Test-Path -LiteralPath $destination) { throw 'An ISO with this name already exists.' }
$temporary = "$destination.partial"
$output = [IO.File]::Open($temporary, [IO.FileMode]::CreateNew)
try {
    foreach ($part in $parts) {
        $inputStream = $part.OpenRead()
        try { $inputStream.CopyTo($output) } finally { $inputStream.Dispose() }
    }
} finally { $output.Dispose() }
if ((Get-FileHash -LiteralPath $temporary).Hash -ne $expected) {
    Remove-Item -LiteralPath $temporary
    throw 'ISO checksum mismatch. Check that every part finished downloading.'
}
Move-Item -LiteralPath $temporary -Destination $destination
Write-Output "Verified ISO: $destination"
