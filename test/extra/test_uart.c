// Based on Angelo Jacobo's RISC-V project, with local changes in this repository.
// Thank you to Angelo; his original UART credit is preserved below.
#include <stdint.h>
#include <rv32i.h>

int main() {
    uart_print("Angelo Jacobo");
    return 0;
}

