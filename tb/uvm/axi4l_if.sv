`timescale 1ns / 1ps

// Plain AXI4-Lite signal bundle, no modports -- driver/monitor classes
// decide which signals they drive vs sample based on their own role
// (master agent driver drives *valid/*addr/*data/bready/rready and reads
// the *ready/b*/r* side; a slave-port monitor just samples everything).
// Keeping this modport-free avoids a class of Verilator interface-port
// connection issues for what's a small, single-purpose testbench.
interface axi4l_if (input logic clk, input logic rst);
    logic        awvalid;
    logic [31:0] awaddr;
    logic        awready;
    logic        wvalid;
    logic [31:0] wdata;
    logic [3:0]  wstrb;
    logic        wready;
    logic        bvalid;
    logic [1:0]  bresp;
    logic        bready;
    logic        arvalid;
    logic [31:0] araddr;
    logic        arready;
    logic        rvalid;
    logic [31:0] rdata;
    logic [1:0]  rresp;
    logic        rready;
endinterface
