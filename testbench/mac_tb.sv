`timescale 1ns/1ps

module mac_tb;

    logic clk = 0;
    logic rst = 0;
    logic en  = 0;
    logic [7:0] a, b;
    logic [31:0] acc;

    mac dut (.*);

    always #5 clk = ~clk;

    initial begin

        // Initial reset
        rst = 1;
        a = 0;
        b = 0;
        en = 0;

        // Test 1
        @(negedge clk);
        rst = 0;
        en = 1;
        a = 5;
        b = 4;

        // Test 2
        @(negedge clk);
        a = 3;
        b = 6;

        // Test 3
        @(negedge clk);
        a = 2;
        b = 7;

        // Test 4: Disable MAC
        @(negedge clk);
        en = 0;
        a = 8;
        b = 8;

        // Test 5: Enable again
        @(negedge clk);
        en = 1;
        a = 10;
        b = 10;

        // Test 6: Reset
        @(negedge clk);
        rst = 1;
        en = 0;

        @(negedge clk);
        rst = 0;

        #10;
        $finish;

    end

    initial begin
        $dumpfile("mac_tb.vcd");
        $dumpvars(0, mac_tb);

        $timeformat(-9, 0, " ns", 0);

        $monitor("Time=%0t clk=%b rst=%b en=%b a=%d b=%d acc=%d",
                 $time, clk, rst, en, a, b, acc);
    end

endmodule