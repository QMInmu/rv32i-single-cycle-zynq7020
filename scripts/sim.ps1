param(
    [ValidateSet('Core', 'Program', 'Board', 'All')]
    [string]$Stage = 'All',
    [string]$AmdRoot = 'R:\Apps\AMD\2025.2',
    [string]$WslDistro = 'RV32-Spike'
)
$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
$Sim = Join-Path $Root 'build\sim'
$Vivado = Join-Path $AmdRoot 'Vivado\bin'
$Gnu = Join-Path $AmdRoot 'gnu\riscv\nt\bin\riscv64-unknown-elf-'
New-Item -ItemType Directory -Path $Sim -Force | Out-Null

function Invoke-Checked {
    param([string]$Executable, [string[]]$Arguments)
    & $Executable @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Executable exited with code $LASTEXITCODE" }
}

function Invoke-XSim {
    param([string]$Top, [string[]]$Files, [string[]]$PassMarkers)
    Invoke-Checked "$Vivado\xvlog.bat" (@('-sv') + $Files)
    Invoke-Checked "$Vivado\xelab.bat" @('--mt', '4', $Top, '-s', $Top)
    Invoke-Checked "$Vivado\xsim.bat" @($Top, '-runall', '-log', "$Top.log")
    foreach ($Marker in $PassMarkers) {
        if (-not (Select-String -LiteralPath "$Top.log" -SimpleMatch $Marker -Quiet)) {
            throw "$Top did not report $Marker"
        }
    }
}

function Invoke-Differential {
    param([string]$Name, [string[]]$Sources)
    $Case = Join-Path $Sim $Name
    New-Item -ItemType Directory -Path $Case -Force | Out-Null
    Push-Location -LiteralPath $Case
    try {
        Invoke-Checked "${Gnu}gcc.exe" (@(
            '-march=rv32i', '-mabi=ilp32', '-Os', '-ffreestanding', '-fno-optimize-sibling-calls',
            '-fno-asynchronous-unwind-tables', '-nostdlib', '-nostartfiles',
            '-Wl,--no-relax,--build-id=none', '-T', "$Root\tests\rv32i.ld", '-o', 'rv32i.elf'
        ) + $Sources)
        Invoke-Checked "${Gnu}objcopy.exe" @('-O', 'binary', '-j', '.text', 'rv32i.elf', 'rv32i.bin')
        Invoke-Checked 'py' @('-3', "$PSScriptRoot\words.py", 'rv32i.bin', 'rv32i.mem', '--depth', '256')
        Invoke-XSim 'core_tb' @("$Root\rtl\rv32i_core.sv", "$Root\tests\core_tb.sv") @('CORE_CPI_PASS', 'CORE_TRAPS_PASS')
        $LinuxDirectory = & wsl.exe -d $WslDistro --exec wslpath -a $Case | Select-Object -Last 1
        if ($LASTEXITCODE -ne 0 -or -not $LinuxDirectory) { throw 'Could not locate the simulation directory in WSL' }
        Invoke-Checked 'wsl.exe' @('-d', $WslDistro, '--cd', $LinuxDirectory.Trim(), '--exec', 'timeout', '20s',
            'spike', '--isa=rv32i', '-m1', '-l', '--log-commits', '--log=spike.log', 'rv32i.elf')
        Invoke-Checked 'py' @('-3', "$PSScriptRoot\compare_trace.py", 'core_tb.log', 'spike.log')
    } finally { Pop-Location }
}

Push-Location -LiteralPath $Sim
try {
    if ($Stage -in 'Core','All') {
        Invoke-Differential 'instructions' @("$Root\tests\rv32i.S")
    }
    if ($Stage -in 'Program','All') {
        Invoke-Differential 'program' @("$Root\tests\program_start.S", "$Root\tests\program.c")
    }
    if ($Stage -in 'Board','All') {
        Copy-Item -LiteralPath "$Root\build\firmware\demo.mem" -Destination 'demo.mem'
        Invoke-XSim 'board_tb' @("$Root\rtl\rv32i_core.sv", "$Root\rtl\uart.sv",
            "$Root\rtl\navigator_top.sv", "$Root\tests\board_tb.sv") @(
            'BOARD_LED_ORDER_AND_KEY_PASS', 'BOARD_UART_WAVEFORM_PASS')
    }
}
finally { Pop-Location }
