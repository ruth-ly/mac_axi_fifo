`timescale 1ns/1ps

module axi_slave_tb;
    localparam integer DEPTH = 8;
    logic clk = 0;
    logic rst, tvalid, tready, rd_en;
    logic [31:0] tdata, fifo_wr_data, rd_data;
    logic fifo_wr_en, fifo_full, fifo_empty;

    axi_slave dut (.*);
    fifo fifo2 (
        .clk(clk), .rst(rst),
        .wr_en(fifo_wr_en), .wr_data(fifo_wr_data),
        .rd_en(rd_en), .rd_data(rd_data),
        .full(fifo_full), .empty(fifo_empty)
    );
    always #5 clk = ~clk;

    logic [31:0] expected[$];
    logic stalled = 0;
    integer transfers = 0, reads = 0, flushed = 0, stalls = 0;

    task automatic step(input bit valid, input logic [31:0] data,
                        input bit read_req = 0, input bit reset = 0);
        bit space, push;
        logic [31:0] word;
        begin
            // The source must keep the pending word until the handshake.
            if (stalled && !reset && (!valid || data !== tdata))
                $fatal(1, "%0t test driver changed stalled input", $time);
            rst = reset;
            tvalid = valid;
            tdata = data;
            rd_en = read_req;
            @(posedge clk);

            // Use the reference queue's occupancy BEFORE the active edge.
            space = !reset && expected.size() < DEPTH;
            push = valid && space;
            if (tready !== space || fifo_wr_en !== push)
                $fatal(1, "%0t level=%0d valid=%b reset=%b ready=%b wr_en=%b",
                       $time, expected.size(), valid, reset, tready, fifo_wr_en);
            if (push && fifo_wr_data !== data)
                $fatal(1, "%0t expected write %h, got %h", $time, data, fifo_wr_data);
            stalled = !reset && valid && !space;
            if (stalled) stalls = stalls + 1;

            if (reset) begin
                flushed = flushed + expected.size();
                expected.delete();
            end else begin
                if (read_req && expected.size() > 0) begin
                    word = expected.pop_front();
                    if (rd_data !== word)
                        $fatal(1, "%0t expected read %h, got %h", $time, word, rd_data);
                    reads = reads + 1;
                end
                if (push) begin
                    expected.push_back(data);
                    transfers = transfers + 1;
                end
            end
            @(negedge clk);
            if (fifo2.count !== expected.size() || fifo_empty !== (expected.size() == 0)
                || fifo_full !== (expected.size() == DEPTH))
                $fatal(1, "%0t FIFO 2 occupancy mismatch, expected %0d", $time, expected.size());
        end
    endtask

    initial begin : tests
        integer i, seed;
        logic [31:0] data;
        $timeformat(-9, 0, " ns", 0);
        $dumpfile("axi_slave_tb.vcd");
        $dumpvars(0, axi_slave_tb);

        $display("Reset, idle and four consecutive MAC results");
        step(0, 0, 0, 1);
        step(0, 32'hdead_beef);
        step(1, 20);
        step(1, 38);
        step(1, 52);
        step(1, 152);
        repeat (4) step(0, 0, 1);

        $display("Fill FIFO 2, stall the ninth word, then accept it once");
        for (i = 0; i < DEPTH; i = i + 1) step(1, i);
        step(0, 0);
        repeat (3) step(1, 32'hffff_ffff);
        step(1, 32'hffff_ffff, 1); // Full at this edge, only the read succeeds.
        step(1, 32'hffff_ffff);    // Now ready, accept the held word.
        repeat (DEPTH) step(0, 0, 1);

        $display("Simultaneous reads and writes, pointer wraparound");
        step(1, 32'h8000_0000, 1); // Empty at this edge, only the write succeeds.
        for (i = 0; i < 3*DEPTH; i = i + 1) step(1, 32'haaaa_0000 + i, 1);
        step(0, 0, 1);

        $display("Reset during a stall and check recovery");
        for (i = 0; i < DEPTH; i = i + 1) step(1, i);
        step(1, 99);
        step(0, 0, 0, 1);
        step(1, 99, 0, 1); // Deliberately assert valid to test reset priority.
        step(1, 42);
        step(0, 0, 1);

        $display("1000 randomized cycles and final drain");
        seed = 42;
        data = $urandom(seed);
        repeat (1000) begin
            if (stalled) step(1, tdata, $urandom_range(1, 0));
            else begin
                data = $urandom;
                step($urandom_range(1, 0), data, $urandom_range(1, 0));
            end
        end
        while (stalled) step(1, tdata, 1);
        while (expected.size() > 0) step(0, 0, 1);
        if (transfers != reads + flushed || !fifo_empty)
            $fatal(1, "Unaccounted FIFO data");
        $display("PASS AXI slave: %0d transfers, %0d reads, %0d cleared by reset, %0d stalled cycles",
                 transfers, reads, flushed, stalls);
        $finish;
    end
endmodule
