param(
    [ValidateSet('Firmware', 'FPGA', 'All')]
    [string]$Stage = 'All',
    [string]$AmdRoot = 'R:\Apps\AMD\2025.2'
)
$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
$Build = Join-Path $Root 'build'
$Firmware = Join-Path $Build 'firmware'
New-Item -ItemType Directory -Path $Build,$Firmware -Force | Out-Null

function Invoke-Checked {
    param([string]$Executable, [string[]]$Arguments)
    & $Executable @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Executable exited with code $LASTEXITCODE" }
}

Push-Location -LiteralPath $Build
try {
    if ($Stage -in 'Firmware','All') {
        $Gnu = Join-Path $AmdRoot 'gnu\riscv\nt\bin\riscv64-unknown-elf-'
        Push-Location -LiteralPath $Firmware
        try {
            Invoke-Checked "${Gnu}gcc.exe" @(
                '-march=rv32i', '-mabi=ilp32', '-Os', '-ffreestanding', '-fno-jump-tables',
                '-fno-asynchronous-unwind-tables', '-msmall-data-limit=0',
                '-Wall', '-Wextra', '-Werror', '-nostdlib', '-nostartfiles',
                '-Wl,--no-relax,--build-id=none,-Map,demo.map', '-T', "$Root\firmware\demo.ld",
                '-o', 'demo.elf', "$Root\firmware\start.S", "$Root\firmware\demo.c"
            )
            Invoke-Checked "${Gnu}objcopy.exe" @('-O', 'binary', 'demo.elf', 'demo.bin')
            Invoke-Checked 'py' @('-3', "$PSScriptRoot\words.py", 'demo.bin', 'demo.mem', '--depth', '512')
            Invoke-Checked "${Gnu}size.exe" @('demo.elf')
        } finally { Pop-Location }
    }
    if ($Stage -in 'FPGA','All') {
        if (-not (Test-Path -LiteralPath (Join-Path $Firmware 'demo.mem'))) { throw 'Build the firmware image first.' }
        Invoke-Checked "$AmdRoot\Vivado\bin\vivado.bat" @(
            '-mode', 'batch', '-source', "$PSScriptRoot\fpga.tcl", '-log', 'fpga.log', '-journal', 'fpga.jou'
        )
    }
}
finally { Pop-Location }
