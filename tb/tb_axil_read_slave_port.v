`timescale 1ns / 1ps

// Read-side mirror of tb_axil_write_slave_port.v. RAM contents are
// preloaded directly via a hierarchical reference (this test is only
// exercising the read arbitration path, not the write path) -- see that
// file's header comment for why every wait below checks-then-consumes an
// edge instead of the other way around.
module tb_axil_read_slave_port;
    reg clk = 0;
    reg rst;
    always #5 clk = ~clk;

    reg         m0_arvalid; reg [31:0] m0_araddr; wire m0_arready;
    wire        m0_rvalid;  wire [31:0] m0_rdata; wire [1:0] m0_rresp; reg m0_rready;
    reg         m0_want;

    reg         m1_arvalid; reg [31:0] m1_araddr; wire m1_arready;
    wire        m1_rvalid;  wire [31:0] m1_rdata; wire [1:0] m1_rresp; reg m1_rready;
    reg         m1_want;

    wire        s_arvalid; wire [31:0] s_araddr; wire s_arready;
    wire        s_rvalid;  wire [31:0] s_rdata;  wire [1:0] s_rresp;  wire s_rready;

    axil_read_slave_port dut (
        .clk(clk), .rst(rst),
        .m0_arvalid(m0_arvalid), .m0_araddr(m0_araddr), .m0_arready(m0_arready),
        .m0_rvalid(m0_rvalid), .m0_rdata(m0_rdata), .m0_rresp(m0_rresp), .m0_rready(m0_rready), .m0_want(m0_want),
        .m1_arvalid(m1_arvalid), .m1_araddr(m1_araddr), .m1_arready(m1_arready),
        .m1_rvalid(m1_rvalid), .m1_rdata(m1_rdata), .m1_rresp(m1_rresp), .m1_rready(m1_rready), .m1_want(m1_want),
        .s_arvalid(s_arvalid), .s_araddr(s_araddr), .s_arready(s_arready),
        .s_rvalid(s_rvalid), .s_rdata(s_rdata), .s_rresp(s_rresp), .s_rready(s_rready)
    );

    axil_ram_slave #(.WORD_ADDR_BITS(10)) ram (
        .clk(clk), .rst(rst),
        .awvalid(1'b0), .awaddr(32'b0), .awready(),
        .wvalid(1'b0), .wdata(32'b0), .wstrb(4'b0), .wready(),
        .bvalid(), .bresp(), .bready(1'b0),
        .arvalid(s_arvalid), .araddr(s_araddr), .arready(s_arready),
        .rvalid(s_rvalid), .rdata(s_rdata), .rresp(s_rresp), .rready(s_rready)
    );

    integer checks = 0;
    integer errors = 0;
    task check(input cond, input [255:0] name);
        begin
            checks = checks + 1;
            if (!cond) begin errors = errors + 1; $display("FAIL %0s at %0t", name, $time); end
        end
    endtask

    reg [31:0] got_data0, got_data1;

    task automatic do_read0(input [31:0] addr, output [31:0] data);
        reg ar_pending, r_pending;
        begin
            #1;
            m0_want = 1;
            m0_arvalid = 1; m0_araddr = addr;
            m0_rready  = 1;
            ar_pending = 1;
            while (ar_pending) begin
                #1;
                if (m0_arready) ar_pending = 0;
                @(posedge clk);
            end
            m0_arvalid = 0;
            r_pending = 1;
            while (r_pending) begin
                #1;
                if (m0_rvalid) begin r_pending = 0; data = m0_rdata; end
                @(posedge clk);
            end
            #1; // settle before clearing rready -- see tb_axil_write_slave_port.v header
            m0_rready = 0; m0_want = 0;
        end
    endtask

    task automatic do_read1(input [31:0] addr, output [31:0] data);
        reg ar_pending, r_pending;
        begin
            #1;
            m1_want = 1;
            m1_arvalid = 1; m1_araddr = addr;
            m1_rready  = 1;
            ar_pending = 1;
            while (ar_pending) begin
                #1;
                if (m1_arready) ar_pending = 0;
                @(posedge clk);
            end
            m1_arvalid = 0;
            r_pending = 1;
            while (r_pending) begin
                #1;
                if (m1_rvalid) begin r_pending = 0; data = m1_rdata; end
                @(posedge clk);
            end
            #1;
            m1_rready = 0; m1_want = 0;
        end
    endtask

    integer i;

    initial begin
        rst = 1;
        m0_arvalid = 0; m0_rready = 0; m0_want = 0;
        m1_arvalid = 0; m1_rready = 0; m1_want = 0;
        @(posedge clk); @(posedge clk);
        rst = 0;
        @(posedge clk);

        // preload RAM directly -- this test only exercises the read path
        ram.mem[32'h0000_0100 >> 2] = 32'h1111_AAAA;
        ram.mem[32'h0000_0200 >> 2] = 32'h2222_BBBB;
        for (i = 0; i < 6; i = i + 1) begin
            ram.mem[(32'h0000_0400 + i * 4) >> 2] = 32'hD0D0_0000 + i;
            ram.mem[(32'h0000_0500 + i * 4) >> 2] = 32'hE1E1_0000 + i;
        end
        ram.mem[32'h0000_0600 >> 2] = 32'hF0F0_0001;
        ram.mem[32'h0000_0604 >> 2] = 32'hF0F0_0002;

        // solo M0 read
        do_read0(32'h0000_0100, got_data0);
        check(got_data0 == 32'h1111_AAAA, "solo M0 read returns correct data");

        // solo M1 read
        do_read1(32'h0000_0200, got_data1);
        check(got_data1 == 32'h2222_BBBB, "solo M1 read returns correct data");

        // simultaneous contention, several rounds: both masters read the
        // same slave at once, each from a distinct address; both must
        // return their own correct data (no misrouted response).
        for (i = 0; i < 6; i = i + 1) begin
            fork
                do_read0(32'h0000_0400 + i * 4, got_data0);
                do_read1(32'h0000_0500 + i * 4, got_data1);
            join
            check(got_data0 == 32'hD0D0_0000 + i, "contested round: M0 got its own data");
            check(got_data1 == 32'hE1E1_0000 + i, "contested round: M1 got its own data");
        end

        // back-to-back, no idle cycle inserted by the driver
        do_read0(32'h0000_0600, got_data0);
        check(got_data0 == 32'hF0F0_0001, "back-to-back: first read correct");
        do_read0(32'h0000_0604, got_data1);
        check(got_data1 == 32'hF0F0_0002, "back-to-back: second read correct");

        if (errors == 0)
            $display("READ_SLAVE_PORT TB: PASS (%0d checks)", checks);
        else
            $display("READ_SLAVE_PORT TB: FAIL (%0d/%0d checks failed)", errors, checks);
        $finish;
    end

    initial begin
        #100000;
        $display("READ_SLAVE_PORT TB: FAIL (watchdog timeout -- deadlock)");
        $finish;
    end
endmodule
