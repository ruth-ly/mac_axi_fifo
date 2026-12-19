`timescale 1ns/1ps

module mac_fifo_top (
    input  logic        clk,
    input  logic        rst,
    input  logic        en,
    input  logic [7:0]  a,
    input  logic [7:0]  b,
    input  logic        rd_en,
    output logic [31:0] rd_data,
    output logic        full,
    output logic        empty,
    output logic        ready
);

    logic [31:0] acc;
    logic mac_en, result_valid;

    // Hold en, a and b stable until an input is accepted (en && ready).
    // The accumulator can hold one pending result beyond the eight FIFO words.
    assign ready  = !rst && (!result_valid || !full);
    assign mac_en = en && ready;

    // The FIFO samples the previous result while the MAC computes the next.
    // If the FIFO blocks a pending write, hold both acc and result_valid.
    always_ff @(posedge clk) begin
        if (rst)
            result_valid <= 1'b0;
        else if (ready)
            result_valid <= en;
    end

    mac u_mac (
        .clk(clk),
        .rst(rst),
        .en(mac_en),
        .a(a),
        .b(b),
        .acc(acc)
    );

    fifo u_fifo (
        .clk(clk),
        .rst(rst),
        .wr_en(result_valid && !rst),
        .wr_data(acc),
        .rd_en(rd_en),
        .rd_data(rd_data),
        .full(full),
        .empty(empty)
    );

endmodule
