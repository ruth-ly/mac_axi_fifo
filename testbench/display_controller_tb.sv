`timescale 1ns/1ps

module display_controller_tb;
    logic clk = 0, rst = 1, fifo_empty = 1;
    logic [31:0] fifo_data = 0;
    logic fifo_rd_en, display_update;
    logic [31:0] display_value;
    logic [7:0] seg, digit_en;
    logic read_high, update_high;
    logic [31:0] value_high;
    logic [7:0] seg_high;
    logic [9:0] digits_high;
    integer checks = 0;
    always #5 clk = ~clk;

    display_controller #(.HOLD_CYCLES(48), .SCAN_CYCLES(2)) dut (.*);
    display_controller #(
        .DIGITS(10), .HOLD_CYCLES(48), .SCAN_CYCLES(2),
        .SEG_ACTIVE_LOW(0), .DIGIT_ACTIVE_LOW(0)
    ) active_high (
        .clk(clk), .rst(rst), .fifo_data(fifo_data), .fifo_empty(fifo_empty),
        .fifo_rd_en(read_high), .seg(seg_high), .digit_en(digits_high),
        .display_value(value_high), .display_update(update_high)
    );

    // Reference glyphs in the order a,b,c,d,e,f,g, independent of pin polarity.
    function automatic [6:0] glyph(input integer number);
        case (number)
            0: glyph = 7'b1111110;
            1: glyph = 7'b0110000;
            2: glyph = 7'b1101101;
            3: glyph = 7'b1111001;
            4: glyph = 7'b0110011;
            5: glyph = 7'b1011011;
            6: glyph = 7'b1011111;
            7: glyph = 7'b1110000;
            8: glyph = 7'b1111111;
            9: glyph = 7'b1111011;
            default: glyph = 0;
        endcase
    endfunction

    task automatic check_pins(input logic [31:0] number, input integer index, width,
                              input logic [9:0] enabled, input logic [7:0] lit);
        logic [31:0] remaining;
        logic [9:0] mask;
        logic [6:0] pattern;
        logic dot;
        integer i;
        begin
            remaining = number;
            for (i = 0; i < index; i = i + 1) remaining = remaining / 10;
            mask = (index == 0 || remaining != 0) ? (10'b1 << index) : 0;
            pattern = mask ? glyph(remaining % 10) : 0;
            dot = index == width-1 && remaining >= 10;
            if (enabled !== mask || lit[7] !== dot ||
                {lit[0],lit[1],lit[2],lit[3],lit[4],lit[5],lit[6]} !== pattern)
                $fatal(1, "Pin mismatch value=%0d digit=%0d width=%0d mask=%b seg=%b",
                       number, index, width, enabled, lit);
            checks = checks + 1;
        end
    endtask

    task automatic show(input logic [31:0] number);
        integer i;
        begin
            fifo_data = number;
            fifo_empty = 0;
            @(posedge clk);
            if (!fifo_rd_en || !read_high) $fatal(1, "Expected FIFO read");
            @(negedge clk);
            fifo_empty = 1;
            fifo_data = 'x;
            repeat (32) @(negedge clk);
            if (display_update !== 1 || update_high !== 1 ||
                display_value !== number || value_high !== number)
                $fatal(1, "Conversion failed for %0d", number);
            // Observe at least one entire refresh on both displays.
            for (i = 0; i < 20; i = i + 1) begin
                check_pins(number, (i/2)%8, 8, {2'b00, ~digit_en}, ~seg);
                check_pins(number, i/2, 10, digits_high, seg_high);
                @(negedge clk);
                if (display_update || update_high || fifo_rd_en || read_high)
                    $fatal(1, "Unexpected activity while holding the last value");
            end
        end
    endtask

    initial begin
        $dumpfile("display_controller_tb.vcd");
        $dumpvars(0, display_controller_tb);
        @(negedge clk);
        if (seg !== '1 || digit_en !== '1 || seg_high !== 0 || digits_high !== 0)
            $fatal(1, "Display must be blank on reset");
        rst = 0;
        show(20);
        show(38);
        show(52);
        show(152);
        show(0);
        show(1005);
        show(12345678);
        show(99999999);
        show(100000000);
        show(32'hffff_ffff);
        $display("PASS display: %0d pin checks including zero, overflow and both polarities", checks);
        $finish;
    end
endmodule
