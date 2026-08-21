`timescale 1ns / 1ps

// 2-requester round-robin arbiter. Combinational grant from a rotating
// priority bit: whichever requester didn't win last time gets priority on
// the next contested cycle. A grant (to either side, contested or not)
// flips the priority bit -- that's what makes sustained dual-request
// traffic alternate 0,1,0,1,... instead of one side winning every tie.
//
// One instance arbitrates ownership of one slave's write path (or read
// path) in the crossbar -- see axi4lite_crossbar.v.
module rr_arbiter2 (
    input  clk,
    input  rst,
    input  req0,
    input  req1,
    output grant0,
    output grant1
);
    reg priority_m0;

    // Gated on !rst: without this, a requester asserted during reset (state
    // is IDLE during reset too, same as after it) can get a combinational
    // grant despite rst being held -- the registered state that consumes it
    // gets wiped by the very next reset-holding edge, but a driver that
    // already saw the resulting *ready go high has no way to know that,
    // and ends up waiting forever for a response that was never going to
    // come. Found by a UVM driver that starts stimulating at time 0 instead
    // of waiting out reset first, unlike this repo's plain-Verilog
    // testbenches -- see docs/architecture.md.
    assign grant0 = req0 && (!req1 || priority_m0) && !rst;
    assign grant1 = req1 && (!req0 || !priority_m0) && !rst;

    always @(posedge clk or posedge rst) begin
        if (rst)
            priority_m0 <= 1'b1;
        else if (grant0 || grant1)
            priority_m0 <= grant1;
    end
endmodule
