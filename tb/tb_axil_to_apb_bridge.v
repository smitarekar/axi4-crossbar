`timescale 1ns / 1ps

// Bridge-level test against the real apb_uart_top from ../apb-uart (not a
// stub) -- confirms AXI4-Lite reads/writes actually reach apb-uart's real
// registers with the right addressing (STATUS/TXDATA/RXDATA/BAUDDIV at
// 0x0/0x4/0x8/0xC). Full UART transmit/receive behavior is already
// exhaustively covered by apb-uart-verification; this test only needs to
// prove the bridge's own protocol translation is correct, not re-verify
// the UART itself.
module tb_axil_to_apb_bridge;
    reg clk = 0;
    reg rst;
    always #5 clk = ~clk;

    reg         awvalid; reg [31:0] awaddr; wire awready;
    reg         wvalid;  reg [31:0] wdata;  reg [3:0] wstrb; wire wready;
    wire        bvalid;  wire [1:0] bresp;  reg bready;
    reg         arvalid; reg [31:0] araddr; wire arready;
    wire        rvalid;  wire [31:0] rdata; wire [1:0] rresp; reg rready;

    wire PSEL, PENABLE, PWRITE; wire [3:0] PADDR; wire [31:0] PWDATA;
    wire [31:0] PRDATA; wire PREADY;
    wire tx;

    axil_to_apb_bridge bridge (
        .clk(clk), .rst(rst),
        .awvalid(awvalid), .awaddr(awaddr), .awready(awready),
        .wvalid(wvalid), .wdata(wdata), .wstrb(wstrb), .wready(wready),
        .bvalid(bvalid), .bresp(bresp), .bready(bready),
        .arvalid(arvalid), .araddr(araddr), .arready(arready),
        .rvalid(rvalid), .rdata(rdata), .rresp(rresp), .rready(rready),
        .PSEL(PSEL), .PENABLE(PENABLE), .PWRITE(PWRITE), .PADDR(PADDR),
        .PWDATA(PWDATA), .PRDATA(PRDATA), .PREADY(PREADY)
    );

    apb_uart_top uart (
        .clk(clk), .rst(rst),
        .PSEL(PSEL), .PENABLE(PENABLE), .PWRITE(PWRITE), .PADDR(PADDR),
        .PWDATA(PWDATA), .PRDATA(PRDATA), .PREADY(PREADY),
        .tx(tx), .rx(1'b1)
    );

    integer checks = 0;
    integer errors = 0;
    task check(input cond, input [255:0] name);
        begin
            checks = checks + 1;
            if (!cond) begin errors = errors + 1; $display("FAIL %0s at %0t", name, $time); end
        end
    endtask

    task automatic do_write(input [31:0] addr, input [31:0] data, output [1:0] resp);
        reg aw_pending, w_pending, b_pending;
        begin
            #1;
            awvalid = 1; awaddr = addr;
            wvalid  = 1; wdata  = data; wstrb = 4'hF;
            bready  = 1;
            aw_pending = 1; w_pending = 1;
            while (aw_pending || w_pending) begin
                #1;
                if (aw_pending && awready) aw_pending = 0;
                if (w_pending  && wready)  w_pending  = 0;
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
            bready = 0;
        end
    endtask

    task automatic do_read(input [31:0] addr, output [31:0] data, output [1:0] resp);
        reg ar_pending, r_pending;
        begin
            #1;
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
                if (rvalid) begin r_pending = 0; data = rdata; resp = rresp; end
                @(posedge clk);
            end
            #1;
            rready = 0;
        end
    endtask

    reg [1:0]  resp;
    reg [31:0] data;

    initial begin
        rst = 1;
        awvalid = 0; wvalid = 0; bready = 0; arvalid = 0; rready = 0;
        @(posedge clk); @(posedge clk);
        rst = 0;
        @(posedge clk);

        // BAUDDIV (0xC): write then read back
        do_write(32'h0000_000C, 32'h0000_1234, resp);
        check(resp == 2'b00, "BAUDDIV write returns OKAY");
        do_read(32'h0000_000C, data, resp);
        check(data == 32'h0000_1234 && resp == 2'b00, "BAUDDIV read-back matches what was written");

        // STATUS (0x0): idle, nothing pending -- tx_busy/rx_valid/framing_err all 0
        do_read(32'h0000_0000, data, resp);
        check(data == 32'h0000_0000, "STATUS reads idle before any TX/RX activity");

        // TXDATA (0x4) write pulses tx_start -- tx_busy should go high
        do_write(32'h0000_0004, 32'h0000_0041, resp);
        check(resp == 2'b00, "TXDATA write returns OKAY");
        do_read(32'h0000_0000, data, resp);
        check(data[0] == 1'b1, "STATUS shows tx_busy after a TXDATA write");

        // back-to-back: two more BAUDDIV writes with no idle cycle
        do_write(32'h0000_000C, 32'h0000_0002, resp);
        do_write(32'h0000_000C, 32'h0000_0003, resp);
        do_read(32'h0000_000C, data, resp);
        check(data == 32'h0000_0003, "back-to-back BAUDDIV writes: last one wins, read-back correct");

        if (errors == 0)
            $display("APB_BRIDGE TB: PASS (%0d checks)", checks);
        else
            $display("APB_BRIDGE TB: FAIL (%0d/%0d checks failed)", errors, checks);
        $finish;
    end

    initial begin
        #100000;
        $display("APB_BRIDGE TB: FAIL (watchdog timeout -- deadlock)");
        $finish;
    end
endmodule
