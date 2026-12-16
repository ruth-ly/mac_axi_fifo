`timescale 1ns/1ps

module fifo_tb;

    localparam integer DEPTH = 8;
    // Operations are encoded as {wr_en, rd_en}.
    localparam [1:0] IDLE = 2'b00, READ = 2'b01, WRITE = 2'b10, BOTH = 2'b11;

    logic clk = 0;
    logic rst = 1;
    logic wr_en = 0;
    logic rd_en = 0;

    logic [31:0] wr_data = 0;
    logic [31:0] rd_data;

    logic full, empty;

    fifo dut (.*);

    always #5 clk = ~clk;

    logic [31:0] expected[$];
    logic [4*(DEPTH+1)-1:0] seen = 0;
    integer cycles = 0;
    integer reads = 0;
    integer writes = 0;
    integer flushed = 0;

    task automatic step(input logic [1:0] op,
                        input logic [31:0] data = 0,
                        input logic reset = 0);
        integer level;
        logic [31:0] word;
        begin
            // Drive at time zero or the falling edge, before the DUT samples.
            rst = reset;
            {wr_en, rd_en} = op;
            wr_data = data;
            @(posedge clk);
            cycles = cycles + 1;
            level = expected.size();
            if (reset) begin
                flushed = flushed + level;
                expected.delete();
            end else begin
                seen[4*level + op] = 1'b1;
                // Both decisions use the occupancy before this clock edge.
                // The FIFO presents the current head before rd_ptr advances.
                if (op[0] && level > 0) begin
                    word = expected.pop_front();
                    if (rd_data !== word)
                        $fatal(1, "Cycle %0d read expected %h, got %h", cycles, word, rd_data);
                    reads = reads + 1;
                end
                if (op[1] && level < DEPTH) begin
                    expected.push_back(data);
                    writes = writes + 1;
                end
            end

            // Check the updated outputs after nonblocking assignments settle.
            @(negedge clk);
            level = expected.size();
            if (empty !== (level == 0) || full !== (level == DEPTH))
                $fatal(1, "Cycle %0d level %0d, empty=%b full=%b", cycles, level, empty, full);
            if (dut.count !== level)
                $fatal(1, "Cycle %0d expected count %0d, got %0d", cycles, level, dut.count);
            if (reset && (dut.wr_ptr !== 0 || dut.rd_ptr !== 0))
                $fatal(1, "Cycle %0d reset failed to clear pointers", cycles);
            if (level > 0) begin
                if (rd_data !== expected[0])
                    $fatal(1, "Cycle %0d head expected %h, got %h", cycles, expected[0], rd_data);
            end
        end
    endtask

    initial begin
        $dumpfile("fifo_tb.vcd");
        $dumpvars(0, fifo_tb);
        $timeformat(-9, 0, " ns", 0);
    end

    initial begin : tests
        integer i;
        integer seed;
        logic [31:0] random_word;
        logic [1:0] random_op;

        $display("Reset, original MAC values and FIFO read order");
        step(IDLE, 0, 1);
        step(WRITE, 20);
        step(WRITE, 38);
        step(WRITE, 52);
        step(WRITE, 152);
        step(IDLE);
        repeat (4) step(READ);

        $display("Underflow, full capacity, overflow and recovery");
        repeat (3) step(READ);
        step(WRITE, 32'h0000_0000);
        step(WRITE, 32'hffff_ffff);
        step(WRITE, 32'haaaa_aaaa);
        step(WRITE, 32'h5555_5555);
        for (i = 4; i < DEPTH; i = i + 1) step(WRITE, i);
        repeat (3) step(WRITE, 32'hdead_beef);
        repeat (DEPTH) step(READ);

        $display("Idle and simultaneous requests at every occupancy");
        step(IDLE);
        step(BOTH, 100); // Empty accepts only the write.
        for (i = 1; i < DEPTH; i = i + 1) begin
            step(IDLE);
            step(BOTH, 100 + i);
            step(WRITE, 200 + i);
        end
        step(IDLE);
        step(BOTH, 32'hbad0_f00d); // Full accepts only the read.
        for (i = 0; i < 3*DEPTH; i = i + 1) step(BOTH, 300 + i);
        repeat (DEPTH-1) step(READ);
        if (!(&seen)) $fatal(1, "Missing occupancy/operation combinations, seen=%b", seen);

        $display("Reset while partially full and full, then reuse");
        repeat (3) step(WRITE, 32'h1234_5678);
        step(BOTH, 32'hdead_beef, 1);
        step(WRITE, 42, 1);
        for (i = 0; i < DEPTH; i = i + 1) step(WRITE, i);
        step(READ, 0, 1);
        step(WRITE, 32'h8000_0000);
        step(READ);

        $display("1000 repeatable random cycles and final drain");
        seed = 12345;
        random_word = $urandom(seed);
        repeat (1000) begin
            random_op = $urandom_range(3, 0);
            random_word = $urandom;
            step(random_op, random_word);
        end
        while (expected.size() > 0) step(READ);
        step(IDLE);
        $display("PASS FIFO: %0d cycles, %0d writes, %0d reads, %0d flushed by reset, all 36 combinations",
                 cycles, writes, reads, flushed);
        $finish;
    end

endmodule
