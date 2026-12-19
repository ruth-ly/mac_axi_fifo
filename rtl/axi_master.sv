`timescale 1ns/1ps

module axi_master (
    input logic clk,
    input logic rst,

    // FIFO interface
    input logic [31:0] fifo_rd_data,
    input logic fifo_empty,
    output logic fifo_rd_en,

    // AXI Stream interface
    output logic [31:0] tdata,
    output logic tvalid,
    input logic tready
);

    // 1. Forward FIFO data
    assign tdata = fifo_rd_data;

    // 2. Generate TVALID
    assign tvalid = !fifo_empty && !rst;

    // 3. Generate read enable
    assign fifo_rd_en = tvalid && tready;

endmodule
