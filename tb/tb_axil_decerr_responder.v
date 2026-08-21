`timescale 1ns / 1ps

module tb_axil_decerr_responder;
    reg clk = 0;
    reg rst;
    always #5 clk = ~clk;

    reg         awvalid; reg [31:0] awaddr; wire awready;
    reg         wvalid;  reg [3:0] wstrb;   wire wready;
    wire        bvalid;  wire [1:0] bresp;  reg bready;
    reg         aw_decerr;

    reg         arvalid; reg [31:0] araddr; wire arready;
    wire        rvalid;  wire [31:0] rdata; wire [1:0] rresp; reg rready;
    reg         ar_decerr;

    axil_decerr_responder dut (
        .clk(clk), .rst(rst),
        .awvalid(awvalid), .awready(awready), .wvalid(wvalid), .wready(wready),
        .bvalid(bvalid), .bresp(bresp), .bready(bready), .aw_decerr(aw_decerr),
        .arvalid(arvalid), .arready(arready),
        .rvalid(rvalid), .rdata(rdata), .rresp(rresp), .rready(rready), .ar_decerr(ar_decerr)
    );

    integer checks = 0;
    integer errors = 0;
    task check(input cond, input [255:0] name);
        begin
            checks = checks + 1;
            if (!cond) begin errors = errors + 1; $display("FAIL %0s at %0t", name, $time); end
        end
    endtask

    task automatic do_decerr_write(input [31:0] addr, output [1:0] resp);
        reg aw_pending, b_pending;
        begin
            #1;
            aw_decerr = 1;
            awvalid = 1; awaddr = addr;
            wvalid  = 1; wstrb = 4'hF;
            bready  = 1;
            aw_pending = 1;
            while (aw_pending) begin
                #1;
                if (awready && wready) aw_pending = 0;
                @(posedge clk);
            end
            awvalid = 0; wvalid = 0;
            b_pending = 1;
            while (b_pending) begin
                #1;
                if (bvalid) begin b_pending = 0; resp = bresp; end
                @(posedge clk);
            end
            #1; // settle before clearing bready -- see tb_axil_write_slave_port.v header
            bready = 0; aw_decerr = 0;
        end
    endtask

    task automatic do_decerr_read(input [31:0] addr, output [1:0] resp);
        reg ar_pending, r_pending;
        begin
            #1;
            ar_decerr = 1;
            arvalid = 1; araddr = addr;
            rready  = 1;
            ar_pending = 1;
            while (ar_pending) begin
                #1;
                if (arready) ar_pending = 0;
                @(posedge clk);
            end
            arvalid = 0;
            r_pending = 1;
            while (r_pending) begin
                #1;
                if (rvalid) begin r_pending = 0; resp = rresp; end
                @(posedge clk);
            end
            #1;
            rready = 0; ar_decerr = 0;
        end
    endtask

    reg [1:0] got_resp;
    integer i;

    initial begin
        rst = 1;
        awvalid = 0; wvalid = 0; bready = 0; aw_decerr = 0;
        arvalid = 0; rready = 0; ar_decerr = 0;
        @(posedge clk); @(posedge clk);
        rst = 0;
        @(posedge clk);

        do_decerr_write(32'hDEAD_0000, got_resp);
        check(got_resp == 2'b11, "write to unmapped address returns DECERR");

        do_decerr_read(32'hDEAD_0004, got_resp);
        check(got_resp == 2'b11, "read from unmapped address returns DECERR");

        // back-to-back decerr transactions, no idle cycle inserted
        for (i = 0; i < 4; i = i + 1) begin
            do_decerr_write(32'hBEEF_0000 + i * 4, got_resp);
            check(got_resp == 2'b11, "repeated decerr write returns DECERR every time");
            do_decerr_read(32'hBEEF_1000 + i * 4, got_resp);
            check(got_resp == 2'b11, "repeated decerr read returns DECERR every time");
        end

        if (errors == 0)
            $display("DECERR_RESPONDER TB: PASS (%0d checks)", checks);
        else
            $display("DECERR_RESPONDER TB: FAIL (%0d/%0d checks failed)", errors, checks);
        $finish;
    end

    initial begin
        #100000;
        $display("DECERR_RESPONDER TB: FAIL (watchdog timeout -- deadlock)");
        $finish;
    end
endmodule
