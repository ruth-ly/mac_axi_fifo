`timescale 1ns/1ps

module mac_fifo_top_tb;
    localparam integer DEPTH = 8;
    logic clk = 0;
    logic rst, en, rd_en;
    logic [7:0] a, b;
    logic [31:0] rd_data;
    logic full, empty, ready;

    mac_fifo_top dut (.*);
    always #5 clk = ~clk;

    // The queue includes every unread MAC result. Only the first 'level'
    // results have reached the FIFO. One more can be waiting in the MAC.
    logic [31:0] expected[$];
    logic [31:0] expected_acc = 0;
    integer level = 0;
    integer writes = 0, reads = 0, flushed = 0;
    logic trace_first_case = 1;

    task automatic step(input logic enable,
                        input logic [7:0] x, y,
                        input logic read_req = 0,
                        input logic reset = 0);
        logic accept, push, pop;
        logic [31:0] write_word, read_word;
        logic [2:0] write_addr;
        begin
            // Drive at time zero or a falling edge.
            rst = reset;
            en = enable;
            a = x;
            b = y;
            rd_en = read_req;
            @(posedge clk);

            if (ready !== (!reset && expected.size() < DEPTH + 1))
                $fatal(1, "%0t unexpected ready=%b with %0d outstanding", $time, ready, expected.size());
            accept = enable && ready;
            push = !reset && expected.size() > level && level < DEPTH;
            pop = !reset && read_req && level > 0;

            if (reset) begin
                flushed = flushed + level;
                expected_acc = 0;
                expected.delete();
                level = 0;
            end else begin
                // Capture the pending word before adding this cycle's result.
                if (push) begin
                    write_word = expected[level];
                    write_addr = dut.u_fifo.wr_ptr;
                end
                if (accept) begin
                    expected_acc = expected_acc + x * y;
                    expected.push_back(expected_acc);
                end
                // rd_data is the head BEFORE the rising edge advances rd_ptr.
                if (pop) begin
                    read_word = expected.pop_front();
                    if (rd_data !== read_word)
                        $fatal(1, "%0t read expected %0d, got %0d", $time, read_word, rd_data);
                    reads = reads + 1;
                    if (trace_first_case) $display("%0t FIFO read %0d", $time, rd_data);
                end
                level = level + push - pop;
            end

            // Check the MAC first, then the FIFO storage after the updates settle.
            @(negedge clk);
            if (dut.acc !== expected_acc)
                $fatal(1, "%0t MAC expected %0d, got %0d", $time, expected_acc, dut.acc);
            if (trace_first_case && accept)
                $display("%0t MAC %0d x %0d -> acc %0d", $time, x, y, dut.acc);
            if (push) begin
                if (dut.u_fifo.mem[write_addr] !== write_word)
                    $fatal(1, "%0t FIFO[%0d] expected %0d, got %0d",
                           $time, write_addr, write_word, dut.u_fifo.mem[write_addr]);
                writes = writes + 1;
                if (trace_first_case) $display("%0t FIFO[%0d] stored %0d", $time, write_addr, write_word);
            end
            if (dut.u_fifo.count !== level || empty !== (level == 0) || full !== (level == DEPTH))
                $fatal(1, "%0t expected level %0d, got count=%0d empty=%b full=%b",
                       $time, level, dut.u_fifo.count, empty, full);
            if (dut.result_valid !== (expected.size() > level))
                $fatal(1, "%0t incorrect pending result flag", $time);
        end
    endtask

    initial begin : tests
        integer i;
        $dumpfile("mac_fifo_top_tb.vcd");
        $dumpvars(0, mac_fifo_top_tb);
        $timeformat(-9, 0, " ns", 0);

        $display("Original MAC cases, then FIFO readback");
        step(0, 0, 0, 0, 1);
        step(1, 5, 4);    // 20
        step(1, 3, 6);    // 38
        step(1, 2, 7);    // 52
        step(0, 8, 8);    // Disabled, hold 52
        step(1, 10, 10);  // 152
        step(0, 0, 0);    // Allow the final result to enter the FIFO.
        if (writes != 4 || dut.acc !== 32'd152) $fatal(1, "Incorrect MAC sequence");
        repeat (4) step(0, 0, 0, 1);
        if (reads != 4 || !empty) $fatal(1, "Incomplete readback");
        trace_first_case = 0;

        $display("Full FIFO, pending result and stalled input");
        step(0, 0, 0, 1); // Empty read
        for (i = 1; i <= DEPTH; i = i + 1) step(1, i, 255);
        step(0, 0, 0);    // FIFO full, accumulator free for one more result.
        step(1, 9, 255);  // This result must wait until a FIFO slot opens.
        repeat (3) step(1, 255, 255); // Hold the same request while stalled.
        step(1, 255, 255, 1); // Free a slot. The FIFO started this cycle full.
        step(1, 255, 255, 1); // Accept the held request exactly once.

        $display("Simultaneous reads and writes across pointer wraparound");
        for (i = 0; i < 3*DEPTH; i = i + 1) step(1, i, i + 1, 1);
        repeat (DEPTH + 1) step(0, 0, 0, 1);
        if (writes != reads || expected.size() != 0) $fatal(1, "Lost or duplicated results");

        $display("Reset with both stored and pending results, then reuse");
        step(1, 7, 8);
        step(1, 9, 10);
        step(1, 1, 1, 1, 1);
        step(1, 0, 255);
        step(1, 255, 255);
        step(0, 0, 0);
        repeat (2) step(0, 0, 0, 1);
        step(0, 0, 0);
        if (expected.size() != 0 || !empty) $fatal(1, "FIFO did not drain");
        if (writes != reads + flushed) $fatal(1, "Unaccounted FIFO writes");
        $display("PASS MAC + FIFO: %0d writes checked, %0d reads, %0d cleared by reset",
                 writes, reads, flushed);
        $finish;
    end
endmodule
