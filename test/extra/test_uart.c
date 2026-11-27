// Based on Angelo Jacobo's RISC-V project, with local changes in this repository.
// Thank you to Angelo for the original UART example.
#include <stdint.h>
#include <rv32i.h>

int main() {
    uart_print("Hi from UART");
    return 0;
}

