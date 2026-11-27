#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "$0")"

mode="${1:-verilator}"
if [[ "$mode" != firmware && "$mode" != verilator ]]; then
    echo "Usage: bash run_uart.sh [firmware|verilator]" >&2
    exit 2
fi

mkdir -p build_uart
riscv64-unknown-elf-gcc -march=rv32i_zicsr -mabi=ilp32 -mno-relax \
    -ffunction-sections -fdata-sections -nostdlib -Ilib \
    -Wl,--gc-sections -Wl,-Map,build_uart/uart.map \
    -T rv32i_linkerscript.ld entry.s lib/uart.c extra/test_uart.c \
    -o build_uart/uart.elf
riscv64-unknown-elf-objcopy -O binary --gap-fill=0 --pad-to=81920 \
    build_uart/uart.elf build_uart/uart.bin
if [[ "$(stat -c %s build_uart/uart.bin)" != 81920 ]]; then
    echo "Firmware image must fit the 81920-byte SoC memory" >&2
    exit 1
fi
# Linux/WSL is little-endian; one 32-bit word per line for $readmemh.
od -An -v -w4 -tx4 build_uart/uart.bin > build_uart/memory.mem
echo "Firmware ready: build_uart/memory.mem"

if [[ "$mode" == verilator ]]; then
    verilator --binary --timing --trace --top-module rv32i_uart_TB \
        -DICARUS -I../rtl -Wno-fatal --Mdir build_uart/obj_dir \
        ../rtl/*.v rv32i_soc.v rv32i_uart_TB.sv \
        > build_uart/verilator_build.log 2>&1 || {
            cat build_uart/verilator_build.log >&2
            exit 1
        }
    build_uart/obj_dir/Vrv32i_uart_TB +TRACE | tee build_uart/verilator_uart.log
    grep -q "UART PASS: received all 12 bytes: Hi from UART" build_uart/verilator_uart.log
fi
