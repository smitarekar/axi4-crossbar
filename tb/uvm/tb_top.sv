`timescale 1ns / 1ps

// UVM top: instantiates the real crossbar RTL plus behavioral RAM slaves
// on S0/S1/S2 (same models as tb/tb_axi4lite_crossbar.v -- the UVM env
// re-covers the same DUT with randomized/constrained traffic and
// coverage, not a different one), wires an axi4l_if per port, and hands
// the env their virtual interfaces via config_db before run_test starts.
module tb_top;
    import uvm_pkg::*;
    import crossbar_pkg::*;

    logic clk = 0;
    logic rst;
    always #5 clk = ~clk;

    axi4l_if vif_m0(.clk(clk), .rst(rst));
    axi4l_if vif_m1(.clk(clk), .rst(rst));
    axi4l_if vif_s0(.clk(clk), .rst(rst));
    axi4l_if vif_s1(.clk(clk), .rst(rst));
    axi4l_if vif_s2(.clk(clk), .rst(rst));

    axi4lite_crossbar dut (
        .clk(clk), .rst(rst),
        .m0_awvalid(vif_m0.awvalid), .m0_awaddr(vif_m0.awaddr), .m0_awready(vif_m0.awready),
        .m0_wvalid(vif_m0.wvalid), .m0_wdata(vif_m0.wdata), .m0_wstrb(vif_m0.wstrb), .m0_wready(vif_m0.wready),
        .m0_bvalid(vif_m0.bvalid), .m0_bresp(vif_m0.bresp), .m0_bready(vif_m0.bready),
        .m0_arvalid(vif_m0.arvalid), .m0_araddr(vif_m0.araddr), .m0_arready(vif_m0.arready),
        .m0_rvalid(vif_m0.rvalid), .m0_rdata(vif_m0.rdata), .m0_rresp(vif_m0.rresp), .m0_rready(vif_m0.rready),

        .m1_awvalid(vif_m1.awvalid), .m1_awaddr(vif_m1.awaddr), .m1_awready(vif_m1.awready),
        .m1_wvalid(vif_m1.wvalid), .m1_wdata(vif_m1.wdata), .m1_wstrb(vif_m1.wstrb), .m1_wready(vif_m1.wready),
        .m1_bvalid(vif_m1.bvalid), .m1_bresp(vif_m1.bresp), .m1_bready(vif_m1.bready),
        .m1_arvalid(vif_m1.arvalid), .m1_araddr(vif_m1.araddr), .m1_arready(vif_m1.arready),
        .m1_rvalid(vif_m1.rvalid), .m1_rdata(vif_m1.rdata), .m1_rresp(vif_m1.rresp), .m1_rready(vif_m1.rready),

        .s0_awvalid(vif_s0.awvalid), .s0_awaddr(vif_s0.awaddr), .s0_awready(vif_s0.awready),
        .s0_wvalid(vif_s0.wvalid), .s0_wdata(vif_s0.wdata), .s0_wstrb(vif_s0.wstrb), .s0_wready(vif_s0.wready),
        .s0_bvalid(vif_s0.bvalid), .s0_bresp(vif_s0.bresp), .s0_bready(vif_s0.bready),
        .s0_arvalid(vif_s0.arvalid), .s0_araddr(vif_s0.araddr), .s0_arready(vif_s0.arready),
        .s0_rvalid(vif_s0.rvalid), .s0_rdata(vif_s0.rdata), .s0_rresp(vif_s0.rresp), .s0_rready(vif_s0.rready),

        .s1_awvalid(vif_s1.awvalid), .s1_awaddr(vif_s1.awaddr), .s1_awready(vif_s1.awready),
        .s1_wvalid(vif_s1.wvalid), .s1_wdata(vif_s1.wdata), .s1_wstrb(vif_s1.wstrb), .s1_wready(vif_s1.wready),
        .s1_bvalid(vif_s1.bvalid), .s1_bresp(vif_s1.bresp), .s1_bready(vif_s1.bready),
        .s1_arvalid(vif_s1.arvalid), .s1_araddr(vif_s1.araddr), .s1_arready(vif_s1.arready),
        .s1_rvalid(vif_s1.rvalid), .s1_rdata(vif_s1.rdata), .s1_rresp(vif_s1.rresp), .s1_rready(vif_s1.rready),

        .s2_awvalid(vif_s2.awvalid), .s2_awaddr(vif_s2.awaddr), .s2_awready(vif_s2.awready),
        .s2_wvalid(vif_s2.wvalid), .s2_wdata(vif_s2.wdata), .s2_wstrb(vif_s2.wstrb), .s2_wready(vif_s2.wready),
        .s2_bvalid(vif_s2.bvalid), .s2_bresp(vif_s2.bresp), .s2_bready(vif_s2.bready),
        .s2_arvalid(vif_s2.arvalid), .s2_araddr(vif_s2.araddr), .s2_arready(vif_s2.arready),
        .s2_rvalid(vif_s2.rvalid), .s2_rdata(vif_s2.rdata), .s2_rresp(vif_s2.rresp), .s2_rready(vif_s2.rready)
    );

    axil_ram_slave #(.WORD_ADDR_BITS(10)) ram0 (
        .clk(clk), .rst(rst),
        .awvalid(vif_s0.awvalid), .awaddr(vif_s0.awaddr), .awready(vif_s0.awready),
        .wvalid(vif_s0.wvalid), .wdata(vif_s0.wdata), .wstrb(vif_s0.wstrb), .wready(vif_s0.wready),
        .bvalid(vif_s0.bvalid), .bresp(vif_s0.bresp), .bready(vif_s0.bready),
        .arvalid(vif_s0.arvalid), .araddr(vif_s0.araddr), .arready(vif_s0.arready),
        .rvalid(vif_s0.rvalid), .rdata(vif_s0.rdata), .rresp(vif_s0.rresp), .rready(vif_s0.rready)
    );

    axil_ram_slave #(.WORD_ADDR_BITS(10)) ram1 (
        .clk(clk), .rst(rst),
        .awvalid(vif_s1.awvalid), .awaddr(vif_s1.awaddr), .awready(vif_s1.awready),
        .wvalid(vif_s1.wvalid), .wdata(vif_s1.wdata), .wstrb(vif_s1.wstrb), .wready(vif_s1.wready),
        .bvalid(vif_s1.bvalid), .bresp(vif_s1.bresp), .bready(vif_s1.bready),
        .arvalid(vif_s1.arvalid), .araddr(vif_s1.araddr), .arready(vif_s1.arready),
        .rvalid(vif_s1.rvalid), .rdata(vif_s1.rdata), .rresp(vif_s1.rresp), .rready(vif_s1.rready)
    );

    // S2's real window is 16 bytes -- see docs/architecture.md.
    axil_ram_slave #(.WORD_ADDR_BITS(2)) ram2 (
        .clk(clk), .rst(rst),
        .awvalid(vif_s2.awvalid), .awaddr(vif_s2.awaddr), .awready(vif_s2.awready),
        .wvalid(vif_s2.wvalid), .wdata(vif_s2.wdata), .wstrb(vif_s2.wstrb), .wready(vif_s2.wready),
        .bvalid(vif_s2.bvalid), .bresp(vif_s2.bresp), .bready(vif_s2.bready),
        .arvalid(vif_s2.arvalid), .araddr(vif_s2.araddr), .arready(vif_s2.arready),
        .rvalid(vif_s2.rvalid), .rdata(vif_s2.rdata), .rresp(vif_s2.rresp), .rready(vif_s2.rready)
    );

    initial begin
        rst = 1;
        #20 rst = 0;
    end

    initial begin
        #2_000_000;
        $display("TB_TOP: WATCHDOG TIMEOUT -- simulation did not finish");
        $finish;
    end

    initial begin
        uvm_config_db#(virtual axi4l_if)::set(null, "uvm_test_top.env", "vif_m0", vif_m0);
        uvm_config_db#(virtual axi4l_if)::set(null, "uvm_test_top.env", "vif_m1", vif_m1);
        uvm_config_db#(virtual axi4l_if)::set(null, "uvm_test_top.env", "vif_s0", vif_s0);
        uvm_config_db#(virtual axi4l_if)::set(null, "uvm_test_top.env", "vif_s1", vif_s1);
        uvm_config_db#(virtual axi4l_if)::set(null, "uvm_test_top.env", "vif_s2", vif_s2);
        run_test();
    end
endmodule
