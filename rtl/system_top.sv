`timescale 1ns/1ps

// Accept one unsigned operand pair on each rising edge with en && ready.
// While stalled, the source holds en, a and b until the pair is accepted.
module system_top #(
    parameter integer CLK_HZ = 100_000_000,
    parameter integer DIGITS = 8,
    parameter integer HOLD_CYCLES = CLK_HZ,
    parameter integer SCAN_CYCLES = (CLK_HZ >= 200*DIGITS) ? CLK_HZ/(200*DIGITS) : 1,
    parameter bit SEG_ACTIVE_LOW = 1,
    parameter bit DIGIT_ACTIVE_LOW = 1
) (
    input  logic clk, rst, en,
    input  logic [7:0] a, b,
    output logic ready,
    output logic [7:0] seg,
    output logic [DIGITS-1:0] digit_en
);
    logic [31:0] fifo1_data, tdata, fifo2_wr_data, fifo2_rd_data;
    logic fifo1_empty, fifo1_full, fifo1_rd_en;
    logic tvalid, tready;
    logic fifo2_empty, fifo2_full, fifo2_wr_en, fifo2_rd_en;
    logic [31:0] display_value;
    logic display_update;

    mac_fifo_top u_source (
        .clk(clk), .rst(rst), .en(en), .a(a), .b(b), .ready(ready),
        .rd_en(fifo1_rd_en), .rd_data(fifo1_data),
        .full(fifo1_full), .empty(fifo1_empty)
    );

    axi_master u_master (
        .clk(clk), .rst(rst),
        .fifo_rd_data(fifo1_data), .fifo_empty(fifo1_empty), .fifo_rd_en(fifo1_rd_en),
        .tdata(tdata), .tvalid(tvalid), .tready(tready)
    );

    axi_slave u_slave (
        .clk(clk), .rst(rst),
        .tdata(tdata), .tvalid(tvalid), .tready(tready),
        .fifo_wr_data(fifo2_wr_data), .fifo_full(fifo2_full), .fifo_wr_en(fifo2_wr_en)
    );

    fifo u_fifo2 (
        .clk(clk), .rst(rst),
        .wr_en(fifo2_wr_en), .wr_data(fifo2_wr_data),
        .rd_en(fifo2_rd_en), .rd_data(fifo2_rd_data),
        .full(fifo2_full), .empty(fifo2_empty)
    );

    display_controller #(
        .DIGITS(DIGITS), .HOLD_CYCLES(HOLD_CYCLES), .SCAN_CYCLES(SCAN_CYCLES),
        .SEG_ACTIVE_LOW(SEG_ACTIVE_LOW), .DIGIT_ACTIVE_LOW(DIGIT_ACTIVE_LOW)
    ) u_display (
        .clk(clk), .rst(rst),
        .fifo_data(fifo2_rd_data), .fifo_empty(fifo2_empty), .fifo_rd_en(fifo2_rd_en),
        .seg(seg), .digit_en(digit_en),
        .display_value(display_value), .display_update(display_update)
    );
endmodule
