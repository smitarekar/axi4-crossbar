`timescale 1ns / 1ps

// Per-master fake slave for addresses that decode to nothing. One instance
// per master (not shared), so there's no arbitration to do -- just accept
// AW+W (or AR), then answer with BRESP/RRESP = DECERR (2'b11) instead of
// silently dropping the transaction or letting signals go to X. Keeps the
// crossbar's decode fully total: every address in the 32-bit space gets a
// defined response.
module axil_decerr_responder (
    input         clk,
    input         rst,

    input         awvalid,
    output        awready,
    input         wvalid,
    output        wready,
    output        bvalid,
    output [1:0]  bresp,
    input         bready,
    input         aw_decerr,

    input         arvalid,
    output        arready,
    output        rvalid,
    output [31:0] rdata,
    output [1:0]  rresp,
    input         rready,
    input         ar_decerr
);
    localparam [1:0] DECERR = 2'b11;

    // Write side
    localparam WIDLE = 2'd0, WACTIVE = 2'd1, WRESP = 2'd2;
    reg [1:0] wstate;
    reg       aw_done, w_done;

    // Same "fresh grant can complete within the same cycle" reasoning as
    // axil_write_slave_port.v's eff_ signals: entering WACTIVE from WIDLE
    // is decided combinationally (awvalid && aw_decerr), so AW/W can both
    // fire in that very cycle. If the WIDLE branch below didn't account
    // for that, aw_fire/w_fire would be invisible to it (it only reads
    // wstate's pre-edge value) and the transaction would stall forever.
    // Gated on !rst -- see rr_arbiter2.v's grant0/grant1 comment for why.
    wire fresh_start = (wstate == WIDLE) && awvalid && aw_decerr && !rst;
    wire w_eff_active = (wstate == WACTIVE) || fresh_start;
    wire eff_aw_done  = (wstate == WIDLE) ? 1'b0 : aw_done;
    wire eff_w_done   = (wstate == WIDLE) ? 1'b0 : w_done;
    assign awready = w_eff_active && !eff_aw_done;
    assign wready  = w_eff_active && !eff_w_done;
    wire aw_fire = awvalid && awready;
    wire w_fire  = wvalid && wready;

    assign bvalid = (wstate == WRESP);
    assign bresp  = bvalid ? DECERR : 2'b00;
    wire b_fire = bvalid && bready;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            wstate <= WIDLE; aw_done <= 1'b0; w_done <= 1'b0;
        end else begin
            case (wstate)
                WIDLE: if (fresh_start) begin
                    aw_done <= aw_fire;
                    w_done  <= w_fire;
                    wstate  <= (aw_fire && w_fire) ? WRESP : WACTIVE;
                end
                WACTIVE: begin
                    if (aw_fire) aw_done <= 1'b1;
                    if (w_fire)  w_done  <= 1'b1;
                    if ((aw_fire || aw_done) && (w_fire || w_done))
                        wstate <= WRESP;
                end
                WRESP: if (b_fire) wstate <= WIDLE;
                default: wstate <= WIDLE;
            endcase
        end
    end

    // Read side
    localparam RIDLE = 2'd0, RACTIVE = 2'd1, RRESP_ST = 2'd2;
    reg [1:0] rstate;

    wire r_fresh_start = (rstate == RIDLE) && arvalid && ar_decerr && !rst;
    wire r_eff_active  = (rstate == RACTIVE) || r_fresh_start;
    assign arready = r_eff_active;
    wire ar_fire = arvalid && arready;

    assign rvalid = (rstate == RRESP_ST);
    assign rdata  = 32'b0;
    assign rresp  = rvalid ? DECERR : 2'b00;
    wire r_fire = rvalid && rready;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            rstate <= RIDLE;
        end else begin
            case (rstate)
                RIDLE: if (r_fresh_start) rstate <= ar_fire ? RRESP_ST : RACTIVE;
                RACTIVE: if (ar_fire) rstate <= RRESP_ST;
                RRESP_ST: if (r_fire) rstate <= RIDLE;
                default: rstate <= RIDLE;
            endcase
        end
    end
endmodule
