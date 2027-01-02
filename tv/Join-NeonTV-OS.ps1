$ErrorActionPreference = 'Stop'
$checksums = @(Get-ChildItem -LiteralPath $PSScriptRoot -File -Filter '*.iso.sha256' |
    Where-Object Name -Match '^(?:NeonTV-OS|Android-TV-Lenovo)-(?:v[0-9]{8}T[0-9]{6}Z|Verified)\.iso\.sha256$')
if ($checksums.Count -ne 1) { throw 'Keep one build and its checksum in this folder.' }
$name = $checksums[0].BaseName
$outputName = $name -replace '^(?:NeonTV-OS|Android-TV-Lenovo)-', 'NeonTV OS '
$destination = Join-Path $PSScriptRoot $outputName
$parts = @(Get-ChildItem -LiteralPath $PSScriptRoot -File -Filter "$name.part*" |
    Where-Object Name -Match '\.part[0-9]+$' | Sort-Object Name)
if ($parts.Count -lt 2) { throw 'Download all ISO parts before joining them.' }
$checksumFile = $checksums[0].FullName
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
