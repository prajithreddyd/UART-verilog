# UART TX/RX in Verilog with Self-Checking Loopback Testbench

A parameterized 8N1 UART transmitter and receiver written in synthesizable Verilog, verified in simulation with a self-checking loopback testbench (Icarus Verilog / EDA Playground).

**Live demo (EDA Playground):** `<paste your saved EDA Playground link here>`

## Features
- 8N1 frame format: 1 start bit, 8 data bits (LSB first), no parity, 1 stop bit
- Parameterized baud rate through `CLKS_PER_BIT = clk_freq / baud_rate`
- Receiver with 2-flop input synchronizer and mid-bit sampling
- Glitch rejection: a short low pulse is not accepted as a start bit
- Framing error detection (stop bit must be 1), with resync after an error
- Self-checking testbench with a scoreboard, printing PASS/FAIL

## Block diagram

```
                 +-----------------+                      +-------------------+
 tx_data[7:0] -->|                 |                      |                   |--> rx_data[7:0]
 tx_start ------>|     uart_tx     |--- tx --(serial)---->|      uart_rx      |--> rx_valid
 clk, rst_n ---->|  (FSM + counter |                      | (sync + FSM +     |--> frame_err
                 |   + shift reg)  |                      |  counter + shreg) |
                 |                 |--> tx_busy           |                   |
                 |                 |--> tx_done           +-------------------+
                 +-----------------+
```

In the testbench the TX output is wired to the RX input (loopback). A mux lets the testbench drive the RX line directly for error injection.

### State machines

| Module | States |
|---|---|
| `uart_tx` | IDLE -> START -> DATA (x8) -> STOP -> IDLE |
| `uart_rx` | IDLE -> START (half-bit check) -> DATA (x8) -> STOP -> IDLE, or WAIT_HIGH after a framing error |

### Frame timing

```
line:  idle | START | D0 | D1 | D2 | D3 | D4 | D5 | D6 | D7 | STOP | idle
level:   1  |   0   |  data bits, LSB first                  |  1   |  1
```

Each bit lasts `CLKS_PER_BIT` clock cycles. The receiver samples each bit near its middle.

## Files

| File | Description |
|---|---|
| `uart_tx.v` | UART transmitter |
| `uart_rx.v` | UART receiver |
| `tb_uart_loopback.v` | Self-checking loopback testbench |
| `run.sh` | Compile and run script |

## Interface

**uart_tx**

| Port | Dir | Description |
|---|---|---|
| `clk`, `rst_n` | in | Clock and active-low async reset |
| `tx_start` | in | One-cycle pulse to start sending `tx_data` |
| `tx_data[7:0]` | in | Byte to send |
| `tx` | out | Serial output (idle high) |
| `tx_busy` | out | High while a frame is being sent |
| `tx_done` | out | One-cycle pulse when the stop bit finishes |

**uart_rx**

| Port | Dir | Description |
|---|---|---|
| `clk`, `rst_n` | in | Clock and active-low async reset |
| `rx` | in | Serial input |
| `rx_data[7:0]` | out | Received byte |
| `rx_valid` | out | One-cycle pulse when `rx_data` is valid |
| `frame_err` | out | One-cycle pulse (with `rx_valid`) if the stop bit was 0 |

## Parameters

| Parameter | Default | Meaning |
|---|---|---|
| `CLKS_PER_BIT` | 16 | Clock cycles per bit. Use 868 for 100 MHz clock at 115200 baud |

## How to run

**Local (Icarus Verilog + GTKWave):**
```
iverilog -g2012 -o sim.out uart_tx.v uart_rx.v tb_uart_loopback.v
vvp sim.out
gtkwave uart_loopback.vcd
```

**Online (EDA Playground):**
1. Paste `tb_uart_loopback.v` into `testbench.sv`.
2. Paste `uart_tx.v` and `uart_rx.v` into `design.sv`.
3. Select Icarus Verilog, add `-g2012` to compile options, and tick "Open EPWave after run".
4. In the testbench, change `$dumpfile("uart_loopback.vcd")` to `$dumpfile("dump.vcd")` so EPWave picks it up.

## Verification

The testbench sends data through TX, receives it through RX, and compares every byte against an expected-data scoreboard.

| Test | Description |
|---|---|
| 1 | Directed corner patterns: 00, FF, 55, AA, A5, 01, 80 |
| 2 | All 256 byte values, sent back-to-back with no idle gap |
| 3 | 300 random bytes with random idle gaps |
| 4 | Framing error injection (stop bit = 0), then check the receiver recovers |
| 5 | Glitch rejection: a short pulse on the line must not start a frame |

### Results

```
Bytes sent     : 565
Bytes matched  : 565
Mismatches     : 0
Framing errors : 1 (expected 1)
RESULT: PASS
```

### Waveforms

<img width="1848" height="731" alt="Screenshot 2026-12-12 230129" src="https://github.com/user-attachments/assets/4fe6a226-c00e-4c8f-8d9f-54d9042ebcaf" />

<img width="1887" height="787" alt="Screenshot 2026-12-12 231852" src="https://github.com/user-attachments/assets/dc141e2b-03e7-435b-acb9-d49ccb5c762b" />




## Design notes
- The RX input goes through a 2-flop synchronizer because the serial line is asynchronous to the receiver clock.
- The receiver confirms the start bit at half a bit period, then samples every full bit period, so each sample lands near the middle of a bit.
- After a framing error the receiver waits for the line to return high, so a stuck-low line is not misread as a new start bit.
- The testbench is plain Verilog-2001 style plus `$urandom_range`, so it runs on Icarus Verilog without UVM or a commercial simulator.

## Possible extensions
- Parity (none / even / odd) and configurable data width
- TX/RX FIFOs for buffered traffic
- Baud-rate mismatch tolerance test
- Synthesis with Yosys for area and timing; RTL-to-GDSII with OpenLane
- SystemVerilog or cocotb testbench with functional coverage

## Tools
Icarus Verilog 12, GTKWave / EPWave, EDA Playground

## Author
`<D.Prajith Kumar Reddy>`, `<RUAS / 4th>`
