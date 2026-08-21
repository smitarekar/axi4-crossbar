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

    assign grant0 = req0 && (!req1 || priority_m0);
    assign grant1 = req1 && (!req0 || !priority_m0);

    always @(posedge clk or posedge rst) begin
        if (rst)
            priority_m0 <= 1'b1;
        else if (grant0 || grant1)
            priority_m0 <= grant1;
    end
endmodule
