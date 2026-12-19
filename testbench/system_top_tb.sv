`timescale 1ns/1ps

module system_top_tb;
    localparam integer HOLD = 48;
    logic clk = 0;
    logic rst, en, ready;
    logic [7:0] a, b, seg, digit_en;
    always #5 clk = ~clk;

    // Accelerate the display for simulation. All modules still use one clock.
    system_top #(.HOLD_CYCLES(HOLD), .SCAN_CYCLES(2)) dut (.*);

    logic [31:0] acc = 0;
    logic [31:0] to_stream[$], to_display[$];
    logic [31:0] converting, last_display = 0, held_data;
    logic stalled = 0, blocked = 0;
    integer cycle = 0, due = 0, next_read = 0;
    integer accepted = 0, transfers = 0, displayed = 0, flushed = 0;
    integer stream_stalls = 0, input_stalls = 0;

    task automatic step(input bit valid, input logic [7:0] x, y, input bit reset = 0);
        logic [31:0] word;
        logic transfer, take_word;
        begin
            if (blocked && !reset && (!valid || x !== a || y !== b))
                $fatal(1, "Driver changed a stalled MAC request");
            rst = reset;
            en = valid;
            a = x;
            b = y;
            @(posedge clk);
            cycle = cycle + 1;
            if (cycle > 10000) $fatal(1, "Timeout waiting for the pipeline to drain");

            transfer = !rst && dut.tvalid && dut.tready;
            take_word = !rst && to_display.size() > 0 && cycle >= next_read;
            if (dut.fifo1_rd_en !== transfer || dut.fifo2_wr_en !== transfer)
                $fatal(1, "Cycle %0d AXI handshake did not match both FIFO enables", cycle);
            if (dut.fifo2_rd_en !== take_word)
                $fatal(1, "Cycle %0d unexpected display read timing", cycle);
            if (ready !== (!rst && to_stream.size() < 9))
                $fatal(1, "Cycle %0d incorrect MAC ready", cycle);
            if (!rst && stalled && (dut.tvalid !== 1 || dut.tdata !== held_data))
                $fatal(1, "Cycle %0d AXI output changed during a stall", cycle);
            stalled = !rst && dut.tvalid && !dut.tready;
            blocked = !rst && en && !ready;
            held_data = dut.tdata;
            if (stalled) stream_stalls = stream_stalls + 1;
            if (blocked) input_stalls = input_stalls + 1;

            if (rst) begin
                flushed = flushed + to_stream.size() + to_display.size() + (due != 0);
                to_stream.delete();
                to_display.delete();
                due = 0;
                next_read = 0;
                acc = 0;
                last_display = 0;
            end else begin
                // Check each stage against the original accepted operands.
                // Read old heads before appending words from this same edge.
                if (take_word) begin
                    converting = to_display.pop_front();
                    if (dut.fifo2_rd_data !== converting)
                        $fatal(1, "Cycle %0d FIFO 2 data mismatch", cycle);
                    due = cycle + 32;
                    next_read = cycle + HOLD;
                end
                if (transfer) begin
                    if (to_stream.size() == 0) $fatal(1, "Unexpected AXI transfer");
                    word = to_stream.pop_front();
                    if (dut.tdata !== word || dut.fifo2_wr_data !== word)
                        $fatal(1, "Cycle %0d expected AXI word %0d, got %0d", cycle, word, dut.tdata);
                    to_display.push_back(word);
                    transfers = transfers + 1;
                end
                if (en && ready) begin
                    acc = acc + a * b;
                    to_stream.push_back(acc);
                    accepted = accepted + 1;
                end
            end

            @(negedge clk);
            if (dut.display_update !== (due == cycle))
                $fatal(1, "Cycle %0d unexpected display update timing", cycle);
            if (cycle == due) begin
                last_display = converting;
                displayed = displayed + 1;
                due = 0;
                // The first scan slot shows the units digit. Check the top pins too.
                if (digit_en !== 8'hfe) $fatal(1, "Units digit did not start the scan");
                case (displayed)
                    1: if (seg !== 8'hc0) $fatal(1, "Expected 0 in 20");
                    2: if (seg !== 8'h80) $fatal(1, "Expected 8 in 38");
                    3, 4: if (seg !== 8'ha4) $fatal(1, "Expected 2 in 52 or 152");
                endcase
                if (displayed <= 4) $display("Display %0d = %0d", displayed, last_display);
            end
            if (dut.display_value !== last_display)
                $fatal(1, "Cycle %0d display expected %0d, got %0d", cycle, last_display, dut.display_value);
            if (dut.u_fifo2.count !== to_display.size() ||
                dut.u_source.u_fifo.count + dut.u_source.result_valid !== to_stream.size())
                $fatal(1, "Cycle %0d pipeline occupancy mismatch", cycle);
        end
    endtask

    task automatic drain;
        begin
            while (to_stream.size() || to_display.size() || due) step(0, 0, 0);
            repeat (HOLD) step(0, 0, 0);
            if (!dut.fifo1_empty || !dut.fifo2_empty || dut.tvalid)
                $fatal(1, "Pipeline did not drain");
        end
    endtask

    // +flow runs a short, annotated sequence using the same end-to-end checks.
    // Each change of test_id starts a new region in the waveform.
    logic [3:0] test_id;
    task automatic flow_demo;
        begin
            test_id = 1; // Reset and idle
            repeat (8) step(0, 0, 0, 1);
            repeat (8) step(0, 0, 0);

            test_id = 2; // One input, then two consecutive inputs
            step(1, 5, 4);
            repeat (9) step(0, 5, 4);
            step(1, 3, 6);
            step(1, 2, 7);
            repeat (4) step(0, 2, 7); // Let the final word cross AXI.

            test_id = 3; // Disabled MAC, but earlier results can still advance
            repeat (16) step(0, 8, 8);
            if (accepted != 3 || transfers != 3 || dut.u_source.acc !== 52)
                $fatal(1, "Disabled input must not create another result");

            test_id = 4; // Re-enable and observe the four display updates
            step(1, 10, 10);
            repeat (167) step(0, 0, 0);
            if (displayed != 4 || last_display != 152 || !dut.fifo2_empty)
                $fatal(1, "Display order or drain failed");

            test_id = 5; // Fill both FIFOs plus the two in-flight words
            repeat (18) step(1, 1, 1);
            if (!dut.fifo1_full || !dut.fifo2_full || ready)
                $fatal(1, "Expected both FIFOs full");

            test_id = 6; // Hold a single input across backpressure
            repeat (33) step(1, 7, 6);
            if (!blocked || !stalled || accepted != 22)
                $fatal(1, "Expected a held AXI word and blocked MAC input");

            test_id = 7; // One display read releases one slot at each stage
            repeat (3) step(1, 7, 6);
            repeat (14) step(0, 0, 0);
            if (accepted != 23 || dut.u_source.acc !== 212)
                $fatal(1, "Held input was not accepted exactly once");

            test_id = 8; // Reset while full, including the active conversion
            repeat (8) step(0, 0, 0, 1);
            repeat (8) step(0, 0, 0);
            if (flushed != 18 || seg !== 8'hff || digit_en !== 8'hff)
                $fatal(1, "Reset did not clear the pipeline and display");

            test_id = 9; // Maximum unsigned operands after reset
            step(1, 255, 255);
            repeat (51) step(0, 0, 0);
            if (last_display != 65025 || displayed != 6 || accepted != displayed + flushed)
                $fatal(1, "Restart failed");
            $display("PASS flow: 9 tests, %0d accepted, %0d displayed, %0d cleared by reset",
                     accepted, displayed, flushed);
        end
    endtask

    initial begin : tests
        integer i;
        if ($test$plusargs("flow")) begin
            $dumpfile("flow.vcd");
            $dumpvars(0, system_top_tb);
            flow_demo();
            $finish;
        end
        $dumpfile("system_top_tb.vcd");
        $dumpvars(0, system_top_tb);
        step(0, 0, 0, 1);
        step(1, 5, 4);
        step(1, 3, 6);
        step(1, 2, 7);
        step(0, 8, 8);
        step(1, 10, 10);
        drain();
        if (displayed != 4 || last_display != 152) $fatal(1, "Original sequence failed");

        // A slow display fills both FIFOs. Hold each pair until ready returns.
        for (i = 1; i <= 48; i = i + 1) begin
            step(1, i, 255 - i);
            while (blocked) step(1, i, 255 - i);
        end
        drain();
        if (!input_stalls || !stream_stalls || accepted != transfers || transfers != displayed)
            $fatal(1, "Backpressure or end-to-end delivery failed");

        // Reset with one conversion active, both FIFOs full and a pending MAC.
        repeat (19) step(1, 255, 255);
        if (!dut.fifo1_full || !dut.fifo2_full || !blocked || !due)
            $fatal(1, "Reset conditions were not reached");
        step(1, 255, 255, 1);
        if (seg !== 8'hff || digit_en !== 8'hff) $fatal(1, "Reset must blank display");
        step(1, 0, 255);
        step(1, 255, 255);
        drain();
        if (last_display != 65025 || accepted != displayed + flushed || flushed != 18)
            $fatal(1, "Reset recovery or data accounting failed");
        $display("PASS system: %0d accepted, %0d displayed, %0d reset, %0d AXI stall cycles",
                 accepted, displayed, flushed, stream_stalls);
        $finish;
    end
endmodule
