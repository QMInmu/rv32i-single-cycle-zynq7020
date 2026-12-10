# 领航者 Zynq-7020 单周期 RV32I CPU

工程面向 **Vivado 2025.2** 和 **`xc7z020clg400-2`**。CPU 在 PL 侧使用板载 50 MHz 时钟。取指、译码、运算、组合读访存和写回在同一拍内完成，寄存器和写存储器在时钟上升沿提交。指令 ROM 有 2 KiB，数据 RAM 有 1 KiB。课程演示把 `EBREAK`、`ECALL`、非法指令和地址未对齐处理为停机并记录原因。

## 验收结果

| 检查项 | 结果 |
| --- | --- |
| 三灯顺序 | `001 → 010 → 100 → 001`，单亮，无跳位 |
| 实板移灯频率 | 通过串口命令切换四档，实测 0.500、1.000、2.001、4.005 Hz |
| 实板 UART | 9600、19200、38400、57600、115200 baud 五档收发通过 |
| 连续运行 | 115200 baud 下运行 1800.2 秒，校验通过 7,201 行、144,020 字节 |
| 指令与程序仿真 | 两组 XSim 用例共 366 条指令与 Spike 逐条一致，CPI = 1.00 |
| 50 MHz 时序 | 布局布线后建立裕量 +3.979 ns，保持裕量 +0.121 ns |

验收采用 JTAG 临时下载。下载包包含 `navigator.bit`、实板测试摘要、UART CSV 和时序报告，QSPI 断电自启留作后续项。[验收下载包](https://github.com/QMInmu/rv32i-single-cycle-zynq7020/releases/tag/v1.0.0)

## 上板操作

两颗底板 PL 用户灯和一颗核心板 PL 用户灯依次执行 `001 → 010 → 100 → 001`。底板灯低电平点亮，核心板灯高电平点亮。

1. 将 `BOOT_CFG` 两位拨到 ON，连接 JTAG 并给开发板上电。
2. 在 Vivado Hardware Manager 连接 `xc7z020`，选择 **Program Device**，加载发布包中的 `navigator.bit`。
3. 用 Type-C 数据线连接板载 USB UART，将 P5 跳帽接至 PL 侧（3–5、4–6），打开对应 COM 口。

| 操作 | 结果 |
| --- | --- |
| 复位 | 以 2 Hz 移灯，串口为 115200，8N1 |
| 底板 PL KEY0 | 循环选择 0.5、1、2、4 Hz |
| 底板 PL KEY1 | 循环选择 9600、19200、38400、57600、115200 baud |
| 串口发送单字符 `a`、`b`、`c`、`d` | 分别选择 0.5、1、2、4 Hz |
| 串口发送单字符 `0` 至 `4` | 分别选择表中五档波特率，随后把电脑端切到新波特率 |

串口每次移灯输出一行，例如 `L2 F3 B4 N00000001` 表示 LED 掩码为 2、移灯频率为 4 Hz、波特率为 115200、十六进制移灯计数为 1。

## 构建与验证

```powershell
# Set the AMD installation path, WSL distribution with Spike, and the board COM port.
$AmdRoot = 'C:\AMD\2025.2'
$WslDistro = 'Ubuntu'
$Port = 'COM9'
.\scripts\build.ps1 -AmdRoot $AmdRoot
.\scripts\sim.ps1 -AmdRoot $AmdRoot -WslDistro $WslDistro
Push-Location .\build
& "$AmdRoot\Vivado\bin\vivado.bat" -mode batch -source '..\scripts\program.tcl' -log program.log -journal program.jou
Pop-Location
.\scripts\check-board.ps1 -Port $Port
```

`build.ps1` 需要 AMD 随附的 RISC-V GCC 和 Python。它生成固件、Vivado 工程、比特流、已布线检查点和时序报告。`sim.ps1` 需要 XSim 和一个安装了 Spike 且支持提交日志的 WSL 发行版。仿真比对 PC、指令、寄存器写回及访存效果，另检查异常停机、排序、递归、字符串处理和三灯按键调速。板卡脚本试四档移灯频率与五档波特率，最后验证连续 UART 状态行和 LED 掩码。需要持续 30 分钟时给该脚本传入 `-MinSeconds 1800`。


## 内存映射

| 地址 | 含义 |
| --- | --- |
| `0x0000_0000` 至 `0x0000_07FF` | 取指 ROM |
| `0x0000_1000` 至 `0x0000_13FF` | 数据 RAM，支持字节写使能 |
| `0x4000_0000` | 低 3 位控制三灯 |
| `0x4000_0004` | 按键事件，写 1 清除对应位 |
| `0x4000_0008` | 50 MHz 循环计数器 |
| `0x4000_000C` | UART 数据，读取消费一个 RX 字节，写入发送一个字节 |
| `0x4000_0010` | UART 状态，低三位依次为 TX 就绪、RX 有效、RX 空闲 |
| `0x4000_0014` | UART 每位时钟数，收发均空闲时可写 |

外设寄存器由固件使用 32 位 MMIO 访问。
