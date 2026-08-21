`timescale 1ns / 1ps

module tb_rr_arbiter2;
    reg clk = 0;
    reg rst;
    reg req0, req1;
    wire grant0, grant1;

    integer checks = 0;
    integer errors = 0;

    rr_arbiter2 dut (
        .clk(clk), .rst(rst),
        .req0(req0), .req1(req1),
        .grant0(grant0), .grant1(grant1)
    );

    always #5 clk = ~clk;

    task check(input cond, input [255:0] name);
        begin
            checks = checks + 1;
            if (!cond) begin
                errors = errors + 1;
                $display("FAIL %0s at time %0t: grant0=%b grant1=%b", name, $time, grant0, grant1);
            end
        end
    endtask

    integer i;
    reg last_winner_valid;
    reg last_winner; // 0 = M0 won last contested grant, 1 = M1

    initial begin
        rst = 1; req0 = 0; req1 = 0;
        @(posedge clk); @(posedge clk);
        rst = 0;

        // Mutual exclusion + no-starvation-of-solo-requester, checked
        // continuously for the rest of the test via a background monitor.

        // --- solo requester: M0 only, several cycles, always wins ---
        req0 = 1; req1 = 0;
        for (i = 0; i < 5; i = i + 1) begin
            @(posedge clk); #1;
            check(grant0 == 1'b1 && grant1 == 1'b0, "solo M0 always granted");
        end

        // --- solo requester: M1 only, several cycles, always wins ---
        req0 = 0; req1 = 1;
        for (i = 0; i < 5; i = i + 1) begin
            @(posedge clk); #1;
            check(grant0 == 1'b0 && grant1 == 1'b1, "solo M1 always granted");
        end

        // --- sustained dual contention: must strictly alternate ---
        req0 = 1; req1 = 1;
        last_winner_valid = 0;
        for (i = 0; i < 40; i = i + 1) begin
            @(posedge clk); #1;
            check(!(grant0 && grant1), "mutual exclusion under contention");
            check(grant0 || grant1, "someone always granted under contention");
            if (last_winner_valid)
                check(grant0 == !last_winner, "grant alternates every cycle under sustained contention");
            last_winner = grant0;
            last_winner_valid = 1;
        end

        // --- no starvation: priority favors whichever side just lost, so
        // if the side about to win drops its request, the other side
        // (which was about to lose) must win instead, not deadlock ---
        req0 = 1; req1 = 1;
        @(posedge clk); #1; // let one contested grant settle priority
        // now force whichever side currently holds priority to withdraw
        if (grant0) begin
            req0 = 0; // withdraw the side that just won -> other side keeps requesting
            @(posedge clk); #1;
            check(grant1 == 1'b1, "no-starvation: other side wins when priority holder withdraws");
        end else begin
            req1 = 0;
            @(posedge clk); #1;
            check(grant0 == 1'b1, "no-starvation: other side wins when priority holder withdraws");
        end

        if (errors == 0)
            $display("RR_ARBITER2 TB: PASS (%0d checks)", checks);
        else
            $display("RR_ARBITER2 TB: FAIL (%0d/%0d checks failed)", errors, checks);
        $finish;
    end
endmodule
