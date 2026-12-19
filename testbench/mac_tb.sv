`timescale 1ns/1ps

module mac_tb;
    logic clk = 0;
    logic rst, en;
    logic [7:0] a, b;
    logic [31:0] acc;
    integer checks = 0;

    mac dut (.*);
    always #5 clk = ~clk;

    // Drive before the rising edge and check after the register has updated.
    task automatic check_mac(input bit reset, enable,
                             input logic [7:0] x, y,
                             input logic [31:0] expected);
        begin
            rst = reset;
            en = enable;
            a = x;
            b = y;
            @(negedge clk);
            if (acc !== expected)
                $fatal(1, "%0t rst=%b en=%b a=%0d b=%0d expected=%0d got=%0d",
                       $time, rst, en, a, b, expected, acc);
            checks = checks + 1;
        end
    endtask

    initial begin : tests
        integer i;
        logic [63:0] total;
        $dumpfile("mac_tb.vcd");
        $dumpvars(0, mac_tb);
        $timeformat(-9, 0, " ns", 0);

        check_mac(1, 0,  0,  0,   0);
        check_mac(0, 1,  5,  4,  20);
        check_mac(0, 1,  3,  6,  38);
        check_mac(0, 1,  2,  7,  52);
        check_mac(0, 0,  8,  8,  52);
        check_mac(0, 1, 10, 10, 152);
        check_mac(0, 1,  0, 255, 152);
        check_mac(1, 1, 255, 255, 0);
        check_mac(0, 0, 255, 255, 0);

        // Cross the 32-bit boundary using a wider reference sum.
        total = 0;
        for (i = 0; i < 66052; i = i + 1) begin
            total = total + 65025;
            check_mac(0, 1, 255, 255, total[31:0]);
        end
        if (acc !== 32'd64004) $fatal(1, "Incorrect 32-bit wraparound");
        check_mac(1, 0, 0, 0, 0);
        $display("PASS MAC: %0d checks including disable, reset and wraparound", checks);
        $finish;
    end
endmodule
