`timescale 1ns/1ps

module mac (
    input logic clk,
    input logic rst,
    input logic en,
    input logic [7:0] a,
    input logic [7:0] b,
    output logic [31:0] acc
);

logic [15:0] product;

assign product = a * b;

always_ff @(posedge clk) begin
    if (rst)
        acc <= 32'd0;
    else if (en)
        acc <= acc + {16'b0, product};
end

endmodule
