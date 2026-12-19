`timescale 1ns/1ps

module fifo (
    input logic clk,
    input logic rst,
    input logic wr_en,
    input logic rd_en,
    input logic [31:0] wr_data,
    output logic [31:0] rd_data,
    output logic full,
    output logic empty
);

// 1. Declare memory array
logic [31:0] mem [0:7];

// 2. Declare read and write pointers
logic [2:0] wr_ptr, rd_ptr;

// 3. Declare occupancy counter
logic [3:0] count;
logic wr_valid, rd_valid;

// 4. Generate full and empty flags
assign full = (count==4'd8);
assign empty = (count==4'd0);


// 5. Generate wr_valid and rd_valid
assign wr_valid = wr_en && !full;
assign rd_valid = rd_en && !empty;

// 6. Connect rd_data to memory
assign rd_data = mem[rd_ptr];

always_ff @(posedge clk) begin

    if (rst) begin

        // Reset pointers and counter
        wr_ptr <= 0;
        rd_ptr <= 0;
        count <= 0;
    end

    else begin

        // 7. Write operation
        if (wr_valid) begin
            mem[wr_ptr] <= wr_data;
            wr_ptr <= wr_ptr + 1'b1;
        end

        // 8. Read operation
        if (rd_valid) begin
            rd_ptr <= rd_ptr + 1'b1;
        end

        // 9. Update occupancy counter
        case({wr_valid, rd_valid})
            2'b10 : count <= count + 1'b1 ;
            2'b01 : count <= count - 1'b1 ;
            default : count <= count ;

        endcase

    end

end

endmodule
