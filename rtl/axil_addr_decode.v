`timescale 1ns / 1ps

// Combinational address decode: one 32-bit address in, one-hot slave select
// out. Shared by the AW and AR paths in the crossbar -- same address map,
// same decode, called twice per outstanding transaction pair. See
// docs/architecture.md for the address map this implements.
module axil_addr_decode (
    input  [31:0] addr,
    output [2:0]  sel,     // one-hot: sel[0]=S0, sel[1]=S1, sel[2]=S2
    output        decerr   // 1 if addr matched no slave
);
    localparam S0_BASE = 32'h0000_0000, S0_LAST = 32'h0000_0FFF;
    localparam S1_BASE = 32'h0001_0000, S1_LAST = 32'h0001_0FFF;
    localparam S2_BASE = 32'h0002_0000, S2_LAST = 32'h0002_000F;

    wire hit_s0 = (addr >= S0_BASE) && (addr <= S0_LAST);
    wire hit_s1 = (addr >= S1_BASE) && (addr <= S1_LAST);
    wire hit_s2 = (addr >= S2_BASE) && (addr <= S2_LAST);

    assign sel    = {hit_s2, hit_s1, hit_s0};
    assign decerr = !(hit_s0 || hit_s1 || hit_s2);
endmodule
