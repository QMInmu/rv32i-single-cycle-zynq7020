param(
    [string]$Port = 'COM9',
    [ValidateRange(6, 10000)]
    [int]$Samples = 512,
    [ValidateRange(0, 3600)]
    [int]$MinSeconds = 0
)
$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
$Rates = @(9600, 19200, 38400, 57600, 115200)
$Intervals = @(2.0, 1.0, 0.5, 0.25)
$Clock = [Diagnostics.Stopwatch]::StartNew()
$Report = Join-Path $Root 'build\reports\board_uart.csv'
$Summary = Join-Path $Root 'build\reports\board_summary.txt'
$Serial = $null

function Open-Port([int]$Rate) {
    $Connection = [IO.Ports.SerialPort]::new($Port, $Rate, 'None', 8, 'One')
    $Connection.ReadTimeout = 3500
    $Connection.WriteTimeout = 1000
    $Connection.NewLine = "`n"
    $Connection.Encoding = [Text.Encoding]::ASCII
    $Connection.Open()
    $Connection.DiscardInBuffer()
    $Connection
}

function Read-State([switch]$FindStart, [int]$SpeedCode = -1, [int]$BaudCode = -1) {
    $Deadline = $Clock.Elapsed.TotalSeconds + 8
    do {
        $RawLine = $Serial.ReadLine()
        $HasCarriageReturn = $RawLine.EndsWith("`r")
        $Line = if ($HasCarriageReturn) { $RawLine.Substring(0, $RawLine.Length - 1) } else { $RawLine }
        $Time = $Clock.Elapsed.TotalSeconds
        if ($HasCarriageReturn -and $Line -cmatch '^L([124]) F([0-3]) B([0-4]) N([0-9A-F]{8})$') {
            $State = [pscustomobject]@{
                Time = $Time
                Mask = [int]$Matches[1]
                Speed = [int]$Matches[2]
                Baud = [int]$Matches[3]
                Count = [Convert]::ToUInt32($Matches[4], 16)
                Text = $Line
            }
            if (($SpeedCode -lt 0 -or $State.Speed -eq $SpeedCode) -and
                ($BaudCode -lt 0 -or $State.Baud -eq $BaudCode)) {
                $Seconds = $Time.ToString('F6', [Globalization.CultureInfo]::InvariantCulture)
                Add-Content -LiteralPath $Report -Encoding ascii -Value "$Seconds,$($State.Mask),$($State.Speed),$($State.Baud),$($State.Count)"
                return $State
            }
        }
        if (!$FindStart) { throw "Unexpected UART line: [$Line]" }
    } while ($Clock.Elapsed.TotalSeconds -lt $Deadline)
    throw "Timed out waiting for speed code $SpeedCode and baud code $BaudCode"
}

function Check-Next($Previous, $Current) {
    $Expected = if ($Previous.Mask -eq 4) { 1 } else { 2 * $Previous.Mask }
    if ($Current.Mask -ne $Expected -or [uint64]$Current.Count -ne ([uint64]$Previous.Count + 1)) {
        throw "Incorrect LED/count sequence: [$($Previous.Text)] -> [$($Current.Text)]"
    }
}

function Write-Result([string]$Result) {
    Add-Content -LiteralPath $Summary -Encoding ascii -Value $Result
    Write-Host $Result
}

New-Item -ItemType Directory -Path (Split-Path -Parent $Report) -Force | Out-Null
'seconds,led_mask,speed_code,baud_code,count' | Set-Content -LiteralPath $Report -Encoding ascii
"UART $Port board validation" | Set-Content -LiteralPath $Summary -Encoding ascii
try {
    $Serial = Open-Port 115200
    $null = Read-State -FindStart -BaudCode 4
    foreach ($SpeedCode in 0,1,2,3) {
        $Serial.Write(([char](97 + $SpeedCode)).ToString())
        $First = Read-State -FindStart -SpeedCode $SpeedCode -BaudCode 4
        $State = $First
        for ($i = 0; $i -lt 3; $i++) {
            $Next = Read-State -SpeedCode $SpeedCode -BaudCode 4
            Check-Next $State $Next
            $State = $Next
        }
        $Measured = ($State.Time - $First.Time) / 3
        if ([Math]::Abs($Measured - $Intervals[$SpeedCode]) -gt (0.12 * $Intervals[$SpeedCode])) {
            throw "Speed $SpeedCode expected $($Intervals[$SpeedCode]) s, measured $Measured s"
        }
        Write-Result ('F{0}: {1:F3} Hz, three consecutive one-hot steps' -f $SpeedCode, (1 / $Measured))
    }

    foreach ($BaudCode in 0,1,2,3,4) {
        $Serial.Write("$BaudCode")
        Start-Sleep -Milliseconds 20
        $Serial.Dispose()
        $Serial = $null
        Start-Sleep -Milliseconds 90
        $Serial = Open-Port $Rates[$BaudCode]
        $State = Read-State -FindStart -SpeedCode 3 -BaudCode $BaudCode
        $Next = Read-State -SpeedCode 3 -BaudCode $BaudCode
        Check-Next $State $Next
        Write-Result ("B{0}: {1} baud, UART RX command and TX status verified" -f $BaudCode, $Rates[$BaudCode])
    }

    $Start = $Clock.Elapsed.TotalSeconds
    $Previous = $Next
    $MeasuredLines = 0
    do {
        $Current = Read-State -SpeedCode 3 -BaudCode 4
        Check-Next $Previous $Current
        $Previous = $Current
        $MeasuredLines++
        if ($MeasuredLines -eq $Samples -and ($Clock.Elapsed.TotalSeconds - $Start) -lt $MinSeconds) {
            Write-Result ("BOARD_UART_CHECKPOINT: {0} lines and {1} expected bytes verified" -f
                $MeasuredLines, ($MeasuredLines * 20))
        }
    } while ($MeasuredLines -lt $Samples -or ($Clock.Elapsed.TotalSeconds - $Start) -lt $MinSeconds)
    $TotalSeconds = $Clock.Elapsed.TotalSeconds - $Start
    Write-Result ("BOARD_UART_PASS: {0} lines, {1} expected bytes, {2:F1} s uninterrupted" -f
        $MeasuredLines, ($MeasuredLines * 20), $TotalSeconds)
}
finally {
    if ($null -ne $Serial) { $Serial.Dispose() }
}
