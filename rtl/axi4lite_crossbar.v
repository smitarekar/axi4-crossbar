`timescale 1ns / 1ps

// Top-level 2-master, 3-slave AXI4-Lite crossbar. See docs/architecture.md
// for the topology, address map, and arbitration policy this implements.
//
// Structure: each master's AWADDR/ARADDR is decoded once (axil_addr_decode)
// into a one-hot slave select or a decerr flag. Each slave gets its own
// write-path and read-path arbiter (axil_write_slave_port /
// axil_read_slave_port) that owns exactly one master's transaction at a
// time. Each master also gets its own axil_decerr_responder for addresses
// that map to nothing. A master's final ready/response signals are just
// the OR of all four sources (3 slave ports + 1 decerr responder) --
// that's safe specifically because `want`/decerr are mutually exclusive by
// construction, so exactly one source ever drives a given master.
module axi4lite_crossbar (
    input         clk,
    input         rst,

    // Master 0
    input         m0_awvalid, input  [31:0] m0_awaddr,  output m0_awready,
    input         m0_wvalid,  input  [31:0] m0_wdata,   input  [3:0] m0_wstrb, output m0_wready,
    output        m0_bvalid,  output [1:0]  m0_bresp,   input  m0_bready,
    input         m0_arvalid, input  [31:0] m0_araddr,  output m0_arready,
    output        m0_rvalid,  output [31:0] m0_rdata,   output [1:0] m0_rresp, input m0_rready,

    // Master 1
    input         m1_awvalid, input  [31:0] m1_awaddr,  output m1_awready,
    input         m1_wvalid,  input  [31:0] m1_wdata,   input  [3:0] m1_wstrb, output m1_wready,
    output        m1_bvalid,  output [1:0]  m1_bresp,   input  m1_bready,
    input         m1_arvalid, input  [31:0] m1_araddr,  output m1_arready,
    output        m1_rvalid,  output [31:0] m1_rdata,   output [1:0] m1_rresp, input m1_rready,

    // Slave 0
    output        s0_awvalid, output [31:0] s0_awaddr,  input  s0_awready,
    output        s0_wvalid,  output [31:0] s0_wdata,   output [3:0] s0_wstrb, input s0_wready,
    input         s0_bvalid,  input  [1:0]  s0_bresp,   output s0_bready,
    output        s0_arvalid, output [31:0] s0_araddr,  input  s0_arready,
    input         s0_rvalid,  input  [31:0] s0_rdata,   input  [1:0] s0_rresp, output s0_rready,

    // Slave 1
    output        s1_awvalid, output [31:0] s1_awaddr,  input  s1_awready,
    output        s1_wvalid,  output [31:0] s1_wdata,   output [3:0] s1_wstrb, input s1_wready,
    input         s1_bvalid,  input  [1:0]  s1_bresp,   output s1_bready,
    output        s1_arvalid, output [31:0] s1_araddr,  input  s1_arready,
    input         s1_rvalid,  input  [31:0] s1_rdata,   input  [1:0] s1_rresp, output s1_rready,

    // Slave 2
    output        s2_awvalid, output [31:0] s2_awaddr,  input  s2_awready,
    output        s2_wvalid,  output [31:0] s2_wdata,   output [3:0] s2_wstrb, input s2_wready,
    input         s2_bvalid,  input  [1:0]  s2_bresp,   output s2_bready,
    output        s2_arvalid, output [31:0] s2_araddr,  input  s2_arready,
    input         s2_rvalid,  input  [31:0] s2_rdata,   input  [1:0] s2_rresp, output s2_rready
);
    // Address decode, one per master per channel (AW/AR use independent
    // addresses -- a master's outstanding write and read can target
    // different slaves at once).
    wire [2:0] m0_aw_sel; wire m0_aw_decerr;
    wire [2:0] m0_ar_sel; wire m0_ar_decerr;
    wire [2:0] m1_aw_sel; wire m1_aw_decerr;
    wire [2:0] m1_ar_sel; wire m1_ar_decerr;

    axil_addr_decode m0_aw_dec (.addr(m0_awaddr), .sel(m0_aw_sel), .decerr(m0_aw_decerr));
    axil_addr_decode m0_ar_dec (.addr(m0_araddr), .sel(m0_ar_sel), .decerr(m0_ar_decerr));
    axil_addr_decode m1_aw_dec (.addr(m1_awaddr), .sel(m1_aw_sel), .decerr(m1_aw_decerr));
    axil_addr_decode m1_ar_dec (.addr(m1_araddr), .sel(m1_ar_sel), .decerr(m1_ar_decerr));

    // Per-slave write ports
    wire s0w_m0_awready, s0w_m0_wready, s0w_m0_bvalid; wire [1:0] s0w_m0_bresp;
    wire s0w_m1_awready, s0w_m1_wready, s0w_m1_bvalid; wire [1:0] s0w_m1_bresp;
    axil_write_slave_port s0_wport (
        .clk(clk), .rst(rst),
        .m0_awvalid(m0_awvalid), .m0_awaddr(m0_awaddr), .m0_awready(s0w_m0_awready),
        .m0_wvalid(m0_wvalid), .m0_wdata(m0_wdata), .m0_wstrb(m0_wstrb), .m0_wready(s0w_m0_wready),
        .m0_bvalid(s0w_m0_bvalid), .m0_bresp(s0w_m0_bresp), .m0_bready(m0_bready), .m0_want(m0_aw_sel[0]),
        .m1_awvalid(m1_awvalid), .m1_awaddr(m1_awaddr), .m1_awready(s0w_m1_awready),
        .m1_wvalid(m1_wvalid), .m1_wdata(m1_wdata), .m1_wstrb(m1_wstrb), .m1_wready(s0w_m1_wready),
        .m1_bvalid(s0w_m1_bvalid), .m1_bresp(s0w_m1_bresp), .m1_bready(m1_bready), .m1_want(m1_aw_sel[0]),
        .s_awvalid(s0_awvalid), .s_awaddr(s0_awaddr), .s_awready(s0_awready),
        .s_wvalid(s0_wvalid), .s_wdata(s0_wdata), .s_wstrb(s0_wstrb), .s_wready(s0_wready),
        .s_bvalid(s0_bvalid), .s_bresp(s0_bresp), .s_bready(s0_bready)
    );

    wire s1w_m0_awready, s1w_m0_wready, s1w_m0_bvalid; wire [1:0] s1w_m0_bresp;
    wire s1w_m1_awready, s1w_m1_wready, s1w_m1_bvalid; wire [1:0] s1w_m1_bresp;
    axil_write_slave_port s1_wport (
        .clk(clk), .rst(rst),
        .m0_awvalid(m0_awvalid), .m0_awaddr(m0_awaddr), .m0_awready(s1w_m0_awready),
        .m0_wvalid(m0_wvalid), .m0_wdata(m0_wdata), .m0_wstrb(m0_wstrb), .m0_wready(s1w_m0_wready),
        .m0_bvalid(s1w_m0_bvalid), .m0_bresp(s1w_m0_bresp), .m0_bready(m0_bready), .m0_want(m0_aw_sel[1]),
        .m1_awvalid(m1_awvalid), .m1_awaddr(m1_awaddr), .m1_awready(s1w_m1_awready),
        .m1_wvalid(m1_wvalid), .m1_wdata(m1_wdata), .m1_wstrb(m1_wstrb), .m1_wready(s1w_m1_wready),
        .m1_bvalid(s1w_m1_bvalid), .m1_bresp(s1w_m1_bresp), .m1_bready(m1_bready), .m1_want(m1_aw_sel[1]),
        .s_awvalid(s1_awvalid), .s_awaddr(s1_awaddr), .s_awready(s1_awready),
        .s_wvalid(s1_wvalid), .s_wdata(s1_wdata), .s_wstrb(s1_wstrb), .s_wready(s1_wready),
        .s_bvalid(s1_bvalid), .s_bresp(s1_bresp), .s_bready(s1_bready)
    );

    wire s2w_m0_awready, s2w_m0_wready, s2w_m0_bvalid; wire [1:0] s2w_m0_bresp;
    wire s2w_m1_awready, s2w_m1_wready, s2w_m1_bvalid; wire [1:0] s2w_m1_bresp;
    axil_write_slave_port s2_wport (
        .clk(clk), .rst(rst),
        .m0_awvalid(m0_awvalid), .m0_awaddr(m0_awaddr), .m0_awready(s2w_m0_awready),
        .m0_wvalid(m0_wvalid), .m0_wdata(m0_wdata), .m0_wstrb(m0_wstrb), .m0_wready(s2w_m0_wready),
        .m0_bvalid(s2w_m0_bvalid), .m0_bresp(s2w_m0_bresp), .m0_bready(m0_bready), .m0_want(m0_aw_sel[2]),
        .m1_awvalid(m1_awvalid), .m1_awaddr(m1_awaddr), .m1_awready(s2w_m1_awready),
        .m1_wvalid(m1_wvalid), .m1_wdata(m1_wdata), .m1_wstrb(m1_wstrb), .m1_wready(s2w_m1_wready),
        .m1_bvalid(s2w_m1_bvalid), .m1_bresp(s2w_m1_bresp), .m1_bready(m1_bready), .m1_want(m1_aw_sel[2]),
        .s_awvalid(s2_awvalid), .s_awaddr(s2_awaddr), .s_awready(s2_awready),
        .s_wvalid(s2_wvalid), .s_wdata(s2_wdata), .s_wstrb(s2_wstrb), .s_wready(s2_wready),
        .s_bvalid(s2_bvalid), .s_bresp(s2_bresp), .s_bready(s2_bready)
    );

    // Per-slave read ports
    wire s0r_m0_arready, s0r_m0_rvalid; wire [31:0] s0r_m0_rdata; wire [1:0] s0r_m0_rresp;
    wire s0r_m1_arready, s0r_m1_rvalid; wire [31:0] s0r_m1_rdata; wire [1:0] s0r_m1_rresp;
    axil_read_slave_port s0_rport (
        .clk(clk), .rst(rst),
        .m0_arvalid(m0_arvalid), .m0_araddr(m0_araddr), .m0_arready(s0r_m0_arready),
        .m0_rvalid(s0r_m0_rvalid), .m0_rdata(s0r_m0_rdata), .m0_rresp(s0r_m0_rresp), .m0_rready(m0_rready), .m0_want(m0_ar_sel[0]),
        .m1_arvalid(m1_arvalid), .m1_araddr(m1_araddr), .m1_arready(s0r_m1_arready),
        .m1_rvalid(s0r_m1_rvalid), .m1_rdata(s0r_m1_rdata), .m1_rresp(s0r_m1_rresp), .m1_rready(m1_rready), .m1_want(m1_ar_sel[0]),
        .s_arvalid(s0_arvalid), .s_araddr(s0_araddr), .s_arready(s0_arready),
        .s_rvalid(s0_rvalid), .s_rdata(s0_rdata), .s_rresp(s0_rresp), .s_rready(s0_rready)
    );

    wire s1r_m0_arready, s1r_m0_rvalid; wire [31:0] s1r_m0_rdata; wire [1:0] s1r_m0_rresp;
    wire s1r_m1_arready, s1r_m1_rvalid; wire [31:0] s1r_m1_rdata; wire [1:0] s1r_m1_rresp;
    axil_read_slave_port s1_rport (
        .clk(clk), .rst(rst),
        .m0_arvalid(m0_arvalid), .m0_araddr(m0_araddr), .m0_arready(s1r_m0_arready),
        .m0_rvalid(s1r_m0_rvalid), .m0_rdata(s1r_m0_rdata), .m0_rresp(s1r_m0_rresp), .m0_rready(m0_rready), .m0_want(m0_ar_sel[1]),
        .m1_arvalid(m1_arvalid), .m1_araddr(m1_araddr), .m1_arready(s1r_m1_arready),
        .m1_rvalid(s1r_m1_rvalid), .m1_rdata(s1r_m1_rdata), .m1_rresp(s1r_m1_rresp), .m1_rready(m1_rready), .m1_want(m1_ar_sel[1]),
        .s_arvalid(s1_arvalid), .s_araddr(s1_araddr), .s_arready(s1_arready),
        .s_rvalid(s1_rvalid), .s_rdata(s1_rdata), .s_rresp(s1_rresp), .s_rready(s1_rready)
    );

    wire s2r_m0_arready, s2r_m0_rvalid; wire [31:0] s2r_m0_rdata; wire [1:0] s2r_m0_rresp;
    wire s2r_m1_arready, s2r_m1_rvalid; wire [31:0] s2r_m1_rdata; wire [1:0] s2r_m1_rresp;
    axil_read_slave_port s2_rport (
        .clk(clk), .rst(rst),
        .m0_arvalid(m0_arvalid), .m0_araddr(m0_araddr), .m0_arready(s2r_m0_arready),
        .m0_rvalid(s2r_m0_rvalid), .m0_rdata(s2r_m0_rdata), .m0_rresp(s2r_m0_rresp), .m0_rready(m0_rready), .m0_want(m0_ar_sel[2]),
        .m1_arvalid(m1_arvalid), .m1_araddr(m1_araddr), .m1_arready(s2r_m1_arready),
        .m1_rvalid(s2r_m1_rvalid), .m1_rdata(s2r_m1_rdata), .m1_rresp(s2r_m1_rresp), .m1_rready(m1_rready), .m1_want(m1_ar_sel[2]),
        .s_arvalid(s2_arvalid), .s_araddr(s2_araddr), .s_arready(s2_arready),
        .s_rvalid(s2_rvalid), .s_rdata(s2_rdata), .s_rresp(s2_rresp), .s_rready(s2_rready)
    );

    // Per-master decerr responders
    wire m0dec_awready, m0dec_wready, m0dec_bvalid; wire [1:0] m0dec_bresp;
    wire m0dec_arready, m0dec_rvalid; wire [31:0] m0dec_rdata; wire [1:0] m0dec_rresp;
    axil_decerr_responder m0_decerr (
        .clk(clk), .rst(rst),
        .awvalid(m0_awvalid), .awready(m0dec_awready), .wvalid(m0_wvalid), .wready(m0dec_wready),
        .bvalid(m0dec_bvalid), .bresp(m0dec_bresp), .bready(m0_bready), .aw_decerr(m0_aw_decerr),
        .arvalid(m0_arvalid), .arready(m0dec_arready),
        .rvalid(m0dec_rvalid), .rdata(m0dec_rdata), .rresp(m0dec_rresp), .rready(m0_rready), .ar_decerr(m0_ar_decerr)
    );

    wire m1dec_awready, m1dec_wready, m1dec_bvalid; wire [1:0] m1dec_bresp;
    wire m1dec_arready, m1dec_rvalid; wire [31:0] m1dec_rdata; wire [1:0] m1dec_rresp;
    axil_decerr_responder m1_decerr (
        .clk(clk), .rst(rst),
        .awvalid(m1_awvalid), .awready(m1dec_awready), .wvalid(m1_wvalid), .wready(m1dec_wready),
        .bvalid(m1dec_bvalid), .bresp(m1dec_bresp), .bready(m1_bready), .aw_decerr(m1_aw_decerr),
        .arvalid(m1_arvalid), .arready(m1dec_arready),
        .rvalid(m1dec_rvalid), .rdata(m1dec_rdata), .rresp(m1dec_rresp), .rready(m1_rready), .ar_decerr(m1_ar_decerr)
    );

    // OR-reduce back to each master. Safe because `want` (per slave port)
    // and decerr (per decerr responder) are mutually exclusive by
    // construction -- exactly one of the four write sources (three slave
    // ports + decerr responder) ever drives a real value for a given
    // master at a time, same for the four read sources.
    assign m0_awready = s0w_m0_awready | s1w_m0_awready | s2w_m0_awready | m0dec_awready;
    assign m0_wready  = s0w_m0_wready  | s1w_m0_wready  | s2w_m0_wready  | m0dec_wready;
    assign m0_bvalid  = s0w_m0_bvalid  | s1w_m0_bvalid  | s2w_m0_bvalid  | m0dec_bvalid;
    assign m0_bresp   = s0w_m0_bresp   | s1w_m0_bresp   | s2w_m0_bresp   | m0dec_bresp;
    assign m0_arready = s0r_m0_arready | s1r_m0_arready | s2r_m0_arready | m0dec_arready;
    assign m0_rvalid  = s0r_m0_rvalid  | s1r_m0_rvalid  | s2r_m0_rvalid  | m0dec_rvalid;
    assign m0_rdata   = s0r_m0_rdata   | s1r_m0_rdata   | s2r_m0_rdata   | m0dec_rdata;
    assign m0_rresp   = s0r_m0_rresp   | s1r_m0_rresp   | s2r_m0_rresp   | m0dec_rresp;

    assign m1_awready = s0w_m1_awready | s1w_m1_awready | s2w_m1_awready | m1dec_awready;
    assign m1_wready  = s0w_m1_wready  | s1w_m1_wready  | s2w_m1_wready  | m1dec_wready;
    assign m1_bvalid  = s0w_m1_bvalid  | s1w_m1_bvalid  | s2w_m1_bvalid  | m1dec_bvalid;
    assign m1_bresp   = s0w_m1_bresp   | s1w_m1_bresp   | s2w_m1_bresp   | m1dec_bresp;
    assign m1_arready = s0r_m1_arready | s1r_m1_arready | s2r_m1_arready | m1dec_arready;
    assign m1_rvalid  = s0r_m1_rvalid  | s1r_m1_rvalid  | s2r_m1_rvalid  | m1dec_rvalid;
    assign m1_rdata   = s0r_m1_rdata   | s1r_m1_rdata   | s2r_m1_rdata   | m1dec_rdata;
    assign m1_rresp   = s0r_m1_rresp   | s1r_m1_rresp   | s2r_m1_rresp   | m1dec_rresp;
endmodule
