param(
    [Parameter(Mandatory)]
    [string]$Fsbl,
    [string]$AmdRoot = 'R:\Apps\AMD\2025.2'
)
$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
$FsblPath = (Resolve-Path -LiteralPath $Fsbl).ProviderPath
$Image = Join-Path $Root 'build\navigator.bit'
if (-not (Test-Path -LiteralPath $Image -PathType Leaf)) { throw 'Build navigator.bit first.' }
$Boot = Join-Path $Root 'build\boot'
New-Item -ItemType Directory -Path $Boot -Force | Out-Null
Copy-Item -LiteralPath $FsblPath -Destination (Join-Path $Boot 'zynq_fsbl.elf')
Copy-Item -LiteralPath $Image -Destination (Join-Path $Boot 'navigator.bit')
Push-Location -LiteralPath $Boot
try {
    @'
the_ROM_image:
{
    [bootloader] zynq_fsbl.elf
    navigator.bit
}
'@ | Set-Content -LiteralPath 'boot.bif' -Encoding ascii
    $Bootgen = Join-Path $AmdRoot 'Vivado\bin\bootgen.bat'
    & $Bootgen -arch zynq -image boot.bif -o BOOT.bin -w on
    if ($LASTEXITCODE -ne 0) { throw 'Bootgen failed.' }
    Get-Item -LiteralPath 'BOOT.bin'
}
finally { Pop-Location }
