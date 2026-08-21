`timescale 1ns / 1ps

// Exercises axil_write_slave_port against a real slave (axil_ram_slave,
// not a same-cycle stub) so the arbitration/handshake logic gets tested
// against genuine multi-cycle response latency, not an idealized always-
// ready backend. Verified end-to-end: drive M0/M1, check the write
// actually landed at the right address in RAM (read back via a
// hierarchical reference into the DUT's own memory array).
module tb_axil_write_slave_port;
    reg clk = 0;
    reg rst;
    always #5 clk = ~clk;

    reg         m0_awvalid; reg [31:0] m0_awaddr; wire m0_awready;
    reg         m0_wvalid;  reg [31:0] m0_wdata;  reg [3:0] m0_wstrb; wire m0_wready;
    wire        m0_bvalid;  wire [1:0] m0_bresp;  reg  m0_bready;
    reg         m0_want;

    reg         m1_awvalid; reg [31:0] m1_awaddr; wire m1_awready;
    reg         m1_wvalid;  reg [31:0] m1_wdata;  reg [3:0] m1_wstrb; wire m1_wready;
    wire        m1_bvalid;  wire [1:0] m1_bresp;  reg  m1_bready;
    reg         m1_want;

    wire        s_awvalid; wire [31:0] s_awaddr; wire s_awready;
    wire        s_wvalid;  wire [31:0] s_wdata;  wire [3:0] s_wstrb; wire s_wready;
    wire        s_bvalid;  wire [1:0]  s_bresp;  wire s_bready;

    axil_write_slave_port dut (
        .clk(clk), .rst(rst),
        .m0_awvalid(m0_awvalid), .m0_awaddr(m0_awaddr), .m0_awready(m0_awready),
        .m0_wvalid(m0_wvalid), .m0_wdata(m0_wdata), .m0_wstrb(m0_wstrb), .m0_wready(m0_wready),
        .m0_bvalid(m0_bvalid), .m0_bresp(m0_bresp), .m0_bready(m0_bready), .m0_want(m0_want),
        .m1_awvalid(m1_awvalid), .m1_awaddr(m1_awaddr), .m1_awready(m1_awready),
        .m1_wvalid(m1_wvalid), .m1_wdata(m1_wdata), .m1_wstrb(m1_wstrb), .m1_wready(m1_wready),
        .m1_bvalid(m1_bvalid), .m1_bresp(m1_bresp), .m1_bready(m1_bready), .m1_want(m1_want),
        .s_awvalid(s_awvalid), .s_awaddr(s_awaddr), .s_awready(s_awready),
        .s_wvalid(s_wvalid), .s_wdata(s_wdata), .s_wstrb(s_wstrb), .s_wready(s_wready),
        .s_bvalid(s_bvalid), .s_bresp(s_bresp), .s_bready(s_bready)
    );

    axil_ram_slave #(.WORD_ADDR_BITS(10)) ram (
        .clk(clk), .rst(rst),
        .awvalid(s_awvalid), .awaddr(s_awaddr), .awready(s_awready),
        .wvalid(s_wvalid), .wdata(s_wdata), .wstrb(s_wstrb), .wready(s_wready),
        .bvalid(s_bvalid), .bresp(s_bresp), .bready(s_bready),
        .arvalid(1'b0), .araddr(32'b0), .arready(), .rvalid(), .rdata(), .rresp(), .rready(1'b0)
    );

    integer checks = 0;
    integer errors = 0;
    task check(input cond, input [255:0] name);
        begin
            checks = checks + 1;
            if (!cond) begin errors = errors + 1; $display("FAIL %0s at %0t", name, $time); end
        end
    endtask

    // The crossbar can let a fresh grant, AW, W, and even the B response
    // all resolve within a single cycle (see axil_write_slave_port.v's
    // "eff_" fast path). That means a handshake can be true only *during*
    // a cycle and already superseded by the time a naive "wait for an
    // edge, then check" loop looks at it. So every wait below checks the
    // condition first (settled via #1, before consuming any edge) and
    // only then consumes the edge that actually registers it in the DUT
    // -- checking after the edge can observe a signal that already came
    // and went. The same reasoning applies in reverse when a task is done
    // with a signal the DUT still needs at the edge just consumed (e.g.
    // BREADY, still needed by the RESP->IDLE transition that edge
    // triggers): clearing it with a bare blocking assignment immediately
    // after @(posedge clk) races the DUT's own same-edge evaluation
    // (unspecified relative order), so every such clear settles with #1
    // first too.
    task automatic do_write0(input [31:0] addr, input [31:0] data);
        reg aw_pending, w_pending, b_pending;
        begin
            #1;
            m0_want = 1;
            m0_awvalid = 1; m0_awaddr = addr;
            m0_wvalid  = 1; m0_wdata  = data; m0_wstrb = 4'hF;
            m0_bready  = 1;
            aw_pending = 1; w_pending = 1;
            while (aw_pending || w_pending) begin
                #1;
                if (aw_pending && m0_awready) aw_pending = 0;
                if (w_pending  && m0_wready)  w_pending  = 0;
                @(posedge clk);
            end
            m0_awvalid = 0; m0_wvalid = 0;
            b_pending = 1;
            while (b_pending) begin
                #1;
                if (m0_bvalid) b_pending = 0;
                @(posedge clk);
            end
            #1; // settle before clearing bready -- see file header
            m0_bready = 0; m0_want = 0;
        end
    endtask

    task automatic do_write1(input [31:0] addr, input [31:0] data);
        reg aw_pending, w_pending, b_pending;
        begin
            #1;
            m1_want = 1;
            m1_awvalid = 1; m1_awaddr = addr;
            m1_wvalid  = 1; m1_wdata  = data; m1_wstrb = 4'hF;
            m1_bready  = 1;
            aw_pending = 1; w_pending = 1;
            while (aw_pending || w_pending) begin
                #1;
                if (aw_pending && m1_awready) aw_pending = 0;
                if (w_pending  && m1_wready)  w_pending  = 0;
                @(posedge clk);
            end
            m1_awvalid = 0; m1_wvalid = 0;
            b_pending = 1;
            while (b_pending) begin
                #1;
                if (m1_bvalid) b_pending = 0;
                @(posedge clk);
            end
            #1;
            m1_bready = 0; m1_want = 0;
        end
    endtask

    // AW asserted several cycles before W -- exercises the aw_done/w_done
    // independent-completion tracking, not just the common same-cycle case.
    task automatic do_write0_delayed_w(input [31:0] addr, input [31:0] data, input integer delay_cycles);
        integer i;
        reg aw_pending, w_pending, b_pending;
        begin
            #1;
            m0_want = 1;
            m0_awvalid = 1; m0_awaddr = addr;
            m0_bready  = 1;
            aw_pending = 1;
            while (aw_pending) begin
                #1;
                if (m0_awready) aw_pending = 0;
                @(posedge clk);
            end
            m0_awvalid = 0;
            for (i = 0; i < delay_cycles; i = i + 1) @(posedge clk);
            #1;
            m0_wvalid = 1; m0_wdata = data; m0_wstrb = 4'hF;
            w_pending = 1;
            while (w_pending) begin
                #1;
                if (m0_wready) w_pending = 0;
                @(posedge clk);
            end
            m0_wvalid = 0;
            b_pending = 1;
            while (b_pending) begin
                #1;
                if (m0_bvalid) b_pending = 0;
                @(posedge clk);
            end
            #1; // settle before clearing bready -- see file header
            m0_bready = 0; m0_want = 0;
        end
    endtask

    integer i;
    integer b0_time, b1_time;

    initial begin
        #100000;
        $display("WRITE_SLAVE_PORT TB: FAIL (watchdog timeout -- deadlock)");
        $finish;
    end

    initial begin
        rst = 1;
        m0_awvalid = 0; m0_wvalid = 0; m0_bready = 0; m0_want = 0;
        m1_awvalid = 0; m1_wvalid = 0; m1_bready = 0; m1_want = 0;
        @(posedge clk); @(posedge clk);
        rst = 0;
        @(posedge clk);

        // solo M0 write, verify it landed in RAM
        do_write0(32'h0000_0100, 32'hAAAA_0001);
        check(ram.mem[32'h0000_0100 >> 2] == 32'hAAAA_0001, "solo M0 write lands at correct address");

        // solo M1 write, verify it landed in RAM
        do_write1(32'h0000_0200, 32'hBBBB_0002);
        check(ram.mem[32'h0000_0200 >> 2] == 32'hBBBB_0002, "solo M1 write lands at correct address");

        // AW/W arriving on different cycles
        do_write0_delayed_w(32'h0000_0300, 32'hCCCC_0003, 4);
        check(ram.mem[32'h0000_0300 >> 2] == 32'hCCCC_0003, "AW-then-delayed-W write lands correctly");

        // simultaneous contention, several rounds: both masters hit the
        // same address window at the same time, each with distinct data;
        // both transactions must complete and both must land correctly at
        // their own addresses (no misrouted data, no dropped transaction).
        for (i = 0; i < 6; i = i + 1) begin
            fork
                do_write0(32'h0000_0400 + i * 4, 32'hD0D0_0000 + i);
                do_write1(32'h0000_0500 + i * 4, 32'hE1E1_0000 + i);
            join
            check(ram.mem[(32'h0000_0400 + i * 4) >> 2] == 32'hD0D0_0000 + i,
                  "contested round: M0's write landed correctly");
            check(ram.mem[(32'h0000_0500 + i * 4) >> 2] == 32'hE1E1_0000 + i,
                  "contested round: M1's write landed correctly");
        end

        // back-to-back, no idle cycle inserted by the driver: issue a
        // second M0 write immediately after the first's B completes, and
        // report the actual measured gap instead of assuming one.
        do_write0(32'h0000_0600, 32'hF0F0_0001);
        b0_time = $time;
        do_write0(32'h0000_0604, 32'hF0F0_0002);
        b1_time = $time;
        check(ram.mem[32'h0000_0600 >> 2] == 32'hF0F0_0001, "back-to-back: first write correct");
        check(ram.mem[32'h0000_0604 >> 2] == 32'hF0F0_0002, "back-to-back: second write correct");
        $display("INFO: back-to-back M0 write-to-write gap = %0d ns (measured, not assumed)", b1_time - b0_time);

        if (errors == 0)
            $display("WRITE_SLAVE_PORT TB: PASS (%0d checks)", checks);
        else
            $display("WRITE_SLAVE_PORT TB: FAIL (%0d/%0d checks failed)", errors, checks);
        $finish;
    end
endmodule
