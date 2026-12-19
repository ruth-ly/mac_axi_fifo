`timescale 1ns/1ps

module axi_slave (
    input logic clk,
    input logic rst,

    // AXI Stream interface
    input logic [31:0] tdata,
    input logic tvalid,
    output logic tready,

    // FIFO 2 interface
    output logic [31:0] fifo_wr_data,
    output logic fifo_wr_en,
    input logic fifo_full
);

    // 1. Forward AXI data to FIFO 2
    assign fifo_wr_data = tdata;

    // 2. Accept data only when FIFO 2 has space and reset is inactive.
    assign tready = !fifo_full && !rst;

    // 3. Write exactly once for each completed handshake.
    assign fifo_wr_en = tvalid && tready;
endmodule
