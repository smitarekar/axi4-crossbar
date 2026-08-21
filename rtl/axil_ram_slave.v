`timescale 1ns / 1ps

// Simple AXI4-Lite RAM slave used as S0/S1 in the crossbar testbenches (and
// for the port-level unit tests below, standing in for "a real slave").
// Word-addressed, WSTRB-respecting, 1-cycle response latency after AW+W
// (or AR) are both accepted -- deliberately not zero-wait-state, so the
// port arbitration logic gets exercised against a slave with real
// processing latency instead of a same-cycle pass-through.
module axil_ram_slave #(
    parameter WORD_ADDR_BITS = 10   // 2^10 words x 4B = 4KB
) (
    input         clk,
    input         rst,

    input         awvalid,
    input  [31:0] awaddr,
    output        awready,
    input         wvalid,
    input  [31:0] wdata,
    input  [3:0]  wstrb,
    output        wready,
    output        bvalid,
    output [1:0]  bresp,
    input         bready,

    input         arvalid,
    input  [31:0] araddr,
    output        arready,
    output        rvalid,
    output [31:0] rdata,
    output [1:0]  rresp,
    input         rready
);
    reg [31:0] mem [0:(1<<WORD_ADDR_BITS)-1];

    // Write side
    localparam WIDLE = 2'd0, WCOLLECT = 2'd1, WRESP = 2'd2;
    reg [1:0]  wstate;
    reg        aw_done, w_done;
    reg [31:0] awaddr_r, wdata_r;
    reg [3:0]  wstrb_r;

    wire w_collecting = (wstate == WIDLE) || (wstate == WCOLLECT);
    assign awready = w_collecting && !aw_done;
    assign wready  = w_collecting && !w_done;
    wire aw_fire = awvalid && awready;
    wire w_fire  = wvalid && wready;

    wire [31:0] eff_awaddr = aw_fire ? awaddr : awaddr_r;
    wire [31:0] eff_wdata  = w_fire  ? wdata  : wdata_r;
    wire [3:0]  eff_wstrb  = w_fire  ? wstrb  : wstrb_r;
    wire [WORD_ADDR_BITS-1:0] eff_windex = eff_awaddr[WORD_ADDR_BITS+1:2];

    assign bvalid = (wstate == WRESP);
    assign bresp  = 2'b00; // OKAY
    wire b_fire = bvalid && bready;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            wstate <= WIDLE; aw_done <= 1'b0; w_done <= 1'b0;
            awaddr_r <= 32'b0; wdata_r <= 32'b0; wstrb_r <= 4'b0;
        end else begin
            case (wstate)
                WIDLE, WCOLLECT: begin
                    if (aw_fire) begin aw_done <= 1'b1; awaddr_r <= awaddr; end
                    if (w_fire)  begin w_done  <= 1'b1; wdata_r  <= wdata; wstrb_r <= wstrb; end
                    if ((aw_fire || aw_done) && (w_fire || w_done)) begin
                        wstate <= WRESP;
                        if (eff_wstrb[0]) mem[eff_windex][7:0]   <= eff_wdata[7:0];
                        if (eff_wstrb[1]) mem[eff_windex][15:8]  <= eff_wdata[15:8];
                        if (eff_wstrb[2]) mem[eff_windex][23:16] <= eff_wdata[23:16];
                        if (eff_wstrb[3]) mem[eff_windex][31:24] <= eff_wdata[31:24];
                    end else if (wstate == WIDLE && (aw_fire || w_fire)) begin
                        wstate <= WCOLLECT;
                    end
                end
                WRESP: if (b_fire) begin
                    aw_done <= 1'b0; w_done <= 1'b0; wstate <= WIDLE;
                end
                default: wstate <= WIDLE;
            endcase
        end
    end

    // Read side
    localparam RIDLE = 1'd0, RRESP_ST = 1'd1;
    reg        rstate;
    reg [31:0] rdata_r;

    assign arready = (rstate == RIDLE);
    wire ar_fire = arvalid && arready;

    assign rvalid = (rstate == RRESP_ST);
    assign rdata  = rdata_r;
    assign rresp  = 2'b00; // OKAY
    wire r_fire = rvalid && rready;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            rstate <= RIDLE; rdata_r <= 32'b0;
        end else begin
            case (rstate)
                RIDLE: if (ar_fire) begin
                    rdata_r <= mem[araddr[WORD_ADDR_BITS+1:2]];
                    rstate  <= RRESP_ST;
                end
                RRESP_ST: if (r_fire) rstate <= RIDLE;
                default: rstate <= RIDLE;
            endcase
        end
    end
endmodule
