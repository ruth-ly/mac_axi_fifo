`timescale 1ns/1ps

// One shared clock. Digit 0 is the units digit, seg[7:0] = {dp,g,f,e,d,c,b,a}.
module display_controller #(
    parameter integer DIGITS = 8,
    parameter integer HOLD_CYCLES = 100_000_000,
    parameter integer SCAN_CYCLES = 62_500,
    parameter bit SEG_ACTIVE_LOW = 1,
    parameter bit DIGIT_ACTIVE_LOW = 1
) (
    input  logic clk, rst,
    input  logic [31:0] fifo_data,
    input  logic fifo_empty,
    output logic fifo_rd_en,
    output logic [7:0] seg,
    output logic [DIGITS-1:0] digit_en,
    output logic [31:0] display_value,
    output logic display_update
);
    localparam integer HOLD_W = HOLD_CYCLES > 1 ? $clog2(HOLD_CYCLES) : 1;
    localparam integer SCAN_W = SCAN_CYCLES > 1 ? $clog2(SCAN_CYCLES) : 1;
    localparam integer INDEX_W = DIGITS > 1 ? $clog2(DIGITS) : 1;

`ifndef SYNTHESIS
    initial begin
        if (DIGITS < 1 || DIGITS > 10 || HOLD_CYCLES < 1 || SCAN_CYCLES < 1)
            $fatal(1, "Use 1 to 10 digits and positive hold and scan intervals");
    end
`endif

    logic [HOLD_W-1:0] hold_count;
    logic [SCAN_W-1:0] scan_count;
    logic [INDEX_W-1:0] digit;
    logic [31:0] pending;
    logic [5:0] bits_left;
    logic [39:0] work_bcd, display_bcd;
    logic visible;

    // Double dabble converts one binary bit per clock, most significant first.
    function automatic [39:0] bcd_step(input [39:0] previous, input next_bit);
        integer i;
        reg [39:0] adjusted;
        begin
            adjusted = previous;
            for (i = 0; i < 10; i = i + 1)
                if (previous[4*i +: 4] >= 5)
                    adjusted[4*i +: 4] = previous[4*i +: 4] + 4'd3;
            bcd_step = {adjusted[38:0], next_bit};
        end
    endfunction

    // At the first bit, 32 - 1 wraps to 31 in five bits.
    wire [4:0] bit_index = bits_left[4:0] - 1'b1;
    wire [39:0] next_bcd = bcd_step(work_bcd, pending[bit_index]);
    assign fifo_rd_en = !rst && !fifo_empty && bits_left == 0 && hold_count == 0;

    // Sample the FIFO head before the pointer advances. Keep displaying the
    // previous value until all ten decimal digits of the new value are ready.
    always_ff @(posedge clk) begin
        if (rst) begin
            hold_count <= 0;
            pending <= 0;
            bits_left <= 0;
            work_bcd <= 0;
            display_bcd <= 0;
            display_value <= 0;
            visible <= 0;
            display_update <= 0;
        end else begin
            display_update <= 0;
            if (fifo_rd_en) begin
                pending <= fifo_data;
                bits_left <= 32;
                work_bcd <= 0;
                hold_count <= HOLD_CYCLES - 1;
            end else begin
                if (hold_count != 0) hold_count <= hold_count - 1'b1;
                if (bits_left != 0) begin
                    work_bcd <= next_bcd;
                    bits_left <= bits_left - 1'b1;
                    if (bits_left == 1) begin
                        display_bcd <= next_bcd;
                        display_value <= pending;
                        visible <= 1;
                        display_update <= 1;
                    end
                end
            end
        end
    end

    always_ff @(posedge clk) begin
        if (rst || bits_left == 1) begin
            digit <= 0;
            scan_count <= 0;
        end else if (scan_count == SCAN_CYCLES - 1) begin
            scan_count <= 0;
            digit <= (digit == DIGITS - 1) ? 0 : digit + 1'b1;
        end else begin
            scan_count <= scan_count + 1'b1;
        end
    end

    function automatic [6:0] segments(input [3:0] number);
        case (number)
            0: segments = 7'h3f;
            1: segments = 7'h06;
            2: segments = 7'h5b;
            3: segments = 7'h4f;
            4: segments = 7'h66;
            5: segments = 7'h6d;
            6: segments = 7'h7d;
            7: segments = 7'h07;
            8: segments = 7'h7f;
            9: segments = 7'h6f;
            default: segments = 0;
        endcase
    endfunction

    // Suppress leading zeros. A dot on the leftmost digit indicates truncation.
    wire [39:0] remaining = display_bcd >> (4 * digit);
    wire show_digit = visible && (digit == 0 || remaining != 0);
    wire overflow = (display_bcd >> (4 * DIGITS)) != 0;
    wire [7:0] lit = show_digit ? {overflow && digit == DIGITS-1, segments(remaining[3:0])} : 8'b0;
    wire [DIGITS-1:0] selected = show_digit ? (1'b1 << digit) : 0;
    assign seg = SEG_ACTIVE_LOW ? ~lit : lit;
    assign digit_en = DIGIT_ACTIVE_LOW ? ~selected : selected;
endmodule
