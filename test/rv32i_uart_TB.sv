`timescale 1ns / 1ns
`default_nettype none
`include "rv32i_header.vh"

module rv32i_uart_TB;
    parameter MEMORY = "build_uart/memory.mem";
    localparam integer CLOCK_MHZ = 100;
    localparam integer BAUD = 2_000_000;
    // Match the integer divider in rv32i_soc's ICARUS simulation mode.
    localparam integer BIT_NS = 16 * (CLOCK_MHZ * 1_000_000 / (16 * BAUD)) * 10;
    localparam integer EXPECTED_BYTES = 12;
    localparam logic [EXPECTED_BYTES*8-1:0] EXPECTED = "Hi from UART";

    reg clk = 0;
    reg rst = 1;
    wire tx;
    wire scl, sda;
    wire [11:0] gpio;
    reg [7:0] received;
    integer count = 0;
    integer bit_index;
    integer memory_file;
    reg firmware_done = 0;
    reg exit_valid = 0;

    rv32i_soc #(.CLK_FREQ_MHZ(CLOCK_MHZ)) uut (
        .i_clk(clk), .i_rst(rst),
        .uart_rx(1'b1), .uart_tx(tx),
        .i2c_scl(scl), .i2c_sda(sda), .gpio_pins(gpio)
    );

    always #5 clk = !clk;

    initial begin
        memory_file = $fopen(MEMORY, "r");
        if (memory_file == 0)
            $fatal(1, "Cannot open firmware image: %s", MEMORY);
        $fclose(memory_file);
        $readmemh(MEMORY, uut.m1.memory_regfile);
        if ($test$plusargs("TRACE")) begin
            $dumpfile("build_uart/uart.vcd");
            $dumpvars(0, rv32i_uart_TB);
        end
        #100;
        @(negedge clk);
        rst = 0;
    end

    initial begin
        wait (!rst);
        // Reset drives TX low; wait for idle before accepting a start bit.
        wait (tx === 1'b1);
        forever begin
            @(negedge tx);
            #(BIT_NS / 2);
            if (tx !== 1'b0)
                $fatal(1, "UART start bit is not low");
            for (bit_index = 0; bit_index < 8; bit_index = bit_index + 1) begin
                #(BIT_NS);
                received[bit_index] = tx;
            end
            #(BIT_NS);
            if (tx !== 1'b1)
                $fatal(1, "UART stop bit is not high");
            if (count >= EXPECTED_BYTES)
                $fatal(1, "Unexpected extra UART byte: %02h", received);
            if (received !== EXPECTED[(EXPECTED_BYTES-count)*8-1 -: 8])
                $fatal(1, "UART byte %0d mismatch: got %02h", count, received);
            $display("UART[%0d]: %02h '%c'", count, received, received);
            count = count + 1;
        end
    end

    always @(negedge clk) begin
        if (!rst && uut.m0.alu_exception[`EBREAK])
            firmware_done = 1;
        if (firmware_done && uut.m0.m0.base_regfile[17] === 32'h5d &&
            uut.m0.m0.base_regfile[10] === 0)
            exit_valid = 1;
    end

    initial begin
        wait (firmware_done);
        // main returns before the last serial frame finishes.
        wait (uut.uart.uart_busy == 0);
        #(2 * BIT_NS);
        if (!exit_valid)
            $fatal(1, "Firmware exit registers do not indicate completion");
        if (count != EXPECTED_BYTES)
            $fatal(1, "UART length mismatch: got %0d, expected %0d", count, EXPECTED_BYTES);
        $display("UART PASS: received all %0d bytes: %s", EXPECTED_BYTES, EXPECTED);
        $finish;
    end

    initial begin
        #1_000_000;
        $fatal(1, "UART timeout: received %0d of %0d bytes", count, EXPECTED_BYTES);
    end
endmodule
