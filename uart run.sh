#!/bin/bash
# Usage: ./run.sh   (needs Icarus Verilog; view waves with: gtkwave uart_loopback.vcd)
iverilog -g2012 -o sim.out uart_tx.v uart_rx.v tb_uart_loopback.v && vvp sim.out
