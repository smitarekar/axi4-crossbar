`timescale 1ns / 1ps

module tb_axil_addr_decode;
    reg  [31:0] addr;
    wire [2:0]  sel;
    wire        decerr;

    integer checks = 0;
    integer errors = 0;

    axil_addr_decode dut (
        .addr   (addr),
        .sel    (sel),
        .decerr (decerr)
    );

    task check(input [31:0] a, input [2:0] exp_sel, input exp_decerr, input [255:0] name);
        begin
            addr = a;
            #1;
            checks = checks + 1;
            if (sel !== exp_sel || decerr !== exp_decerr) begin
                errors = errors + 1;
                $display("FAIL %0s: addr=%h sel=%b (exp %b) decerr=%b (exp %b)",
                          name, a, sel, exp_sel, decerr, exp_decerr);
            end
        end
    endtask

    initial begin
        // S0: 0x0000_0000 - 0x0000_0FFF
        check(32'h0000_0000, 3'b001, 1'b0, "S0 base");
        check(32'h0000_0FFF, 3'b001, 1'b0, "S0 last");
        check(32'h0000_1000, 3'b000, 1'b1, "S0 one-past-last -> decerr");

        // S1: 0x0001_0000 - 0x0001_0FFF
        check(32'h0000_FFFF, 3'b000, 1'b1, "S1 one-before-base -> decerr");
        check(32'h0001_0000, 3'b010, 1'b0, "S1 base");
        check(32'h0001_0FFF, 3'b010, 1'b0, "S1 last");
        check(32'h0001_1000, 3'b000, 1'b1, "S1 one-past-last -> decerr");

        // S2: 0x0002_0000 - 0x0002_000F (matches apb-uart's real 16-byte,
        // PADDR[3:0] register map -- see docs/architecture.md)
        check(32'h0002_0000, 3'b100, 1'b0, "S2 base");
        check(32'h0002_000F, 3'b100, 1'b0, "S2 last");
        check(32'h0002_0010, 3'b000, 1'b1, "S2 one-past-last -> decerr");

        // unmapped, arbitrary
        check(32'hFFFF_FFFF, 3'b000, 1'b1, "top of address space -> decerr");
        check(32'h1234_5678, 3'b000, 1'b1, "arbitrary unmapped -> decerr");

        if (errors == 0)
            $display("ADDR_DECODE TB: PASS (%0d checks)", checks);
        else
            $display("ADDR_DECODE TB: FAIL (%0d/%0d checks failed)", errors, checks);
        $finish;
    end
endmodule
