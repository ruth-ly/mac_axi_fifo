`timescale 1ns/1ps
module axi_master_tb;
  initial begin
    $dumpfile("axi_master_tb.vcd");
    $dumpvars(0, axi_master_tb);
  end
  logic clk=0, rst=1, en=0, tready=0;
  logic [7:0] a=0,b=0;
  wire [31:0] fifo_rd_data,tdata;
  wire fifo_empty, fifo_rd_en, full, ready, tvalid;
  mac_fifo_top producer(.clk(clk),.rst(rst),.en(en),.a(a),.b(b),.ready(ready),
     .rd_en(fifo_rd_en),.rd_data(fifo_rd_data),.empty(fifo_empty),.full(full));
  axi_master dut(.*);
  always #5 clk=~clk;
  logic [31:0] expected[$], acc=0, held, word;
  logic stalled=0, blocked=0, prev_xfer=0;
  integer cycles=0, xfers=0, stalls=0, flush=0, accepts=0, consecutive=0, fullstall=0;
  task automatic tick(input bit sink, input bit src, input logic [7:0] x,y, input bit reset=0);
    logic [2:0] ptr;
    logic fire;
    begin
      if (blocked && !reset && (!src || x!=a || y!=b)) $fatal(1,"driver violated input hold");
      rst=reset; tready=sink; en=src; a=x; b=y;
      @(posedge clk);
      cycles=cycles+1;
      ptr=producer.u_fifo.rd_ptr;
      if(tvalid !== (!rst && !fifo_empty) || fifo_rd_en !== (tvalid && tready))
        $fatal(1,"bad handshake cycle %0d",cycles);
      if(!rst && stalled && (tvalid!==1 || tdata!==held)) $fatal(1,"stall instability");
      if(tvalid && (tdata!==fifo_rd_data || expected.size()==0 || tdata!==expected[0]))
        $fatal(1,"bad data cycle %0d",cycles);
      fire=tvalid && tready;
      stalled=tvalid && !tready;
      held=tdata;
      blocked=!rst && en && !ready;
      if(stalled) stalls=stalls+1;
      if(stalled && full) fullstall=fullstall+1;
      if(rst) begin
        flush=flush+expected.size(); expected.delete(); acc=0;
      end else begin
        if (fire) begin
          word=expected.pop_front(); xfers=xfers+1;
          if(xfers<=4) $display("Transfer %0d: %0d",xfers,tdata);
          if(prev_xfer) consecutive=consecutive+1;
        end
        if (en && ready) begin
          acc=acc+a*b; expected.push_back(acc); accepts=accepts+1;
        end
      end
      prev_xfer=fire;
      @(negedge clk);
      if(reset) ptr=0;
      else if(fire) ptr=ptr+1'b1;
      if(producer.u_fifo.rd_ptr!==ptr) $fatal(1,"bad read pointer");
      if(expected.size() != producer.u_fifo.count + producer.result_valid) $fatal(1,"occupancy");
    end
  endtask
  integer i,seed;
  initial begin
    tick(1,0,0,0,1); tick(1,0,0,0);
    tick(0,1,5,4); tick(0,1,3,6); tick(0,1,2,7); tick(0,0,8,8); tick(0,1,10,10);
    repeat(4) tick(0,0,0,0);
    repeat(6) tick(1,0,0,0);
    if(xfers!=4 || !fifo_empty) $fatal(1,"original sequence");
    for(i=1;i<=9;i=i+1) tick(0,1,i,255);
    repeat(10) tick(0,0,0,0);
    repeat(12) tick(1,0,0,0);
    tick(0,1,2,2); tick(0,1,3,3); tick(0,0,0,0);
    tick(1,0,0,0,1); tick(1,0,0,0);
    seed=42; i=$urandom(seed);
    repeat(1000) begin
      if(blocked) tick($urandom_range(1,0),1,a,b);
      else tick($urandom_range(1,0),$urandom_range(1,0),$urandom,$urandom);
    end
    if(blocked) begin tick(1,1,a,b); if(blocked) tick(1,1,a,b); end
    repeat(12) tick(1,0,0,0);
    if(expected.size()!=0 || !fifo_empty || fullstall<1 || consecutive<1 || accepts!=xfers+flush || flush!=2)
      $fatal(1,"final counts");
    $display("PASS cycles=%0d accepted=%0d transfers=%0d flushed=%0d stalled=%0d fullstall=%0d consecutive=%0d",
      cycles,accepts,xfers,flush,stalls,fullstall,consecutive);
    $finish;
  end
endmodule
