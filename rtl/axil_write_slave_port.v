`timescale 1ns / 1ps

// Arbitrates one slave's write path (AW+W+B) between the crossbar's two
// masters. At most one master owns this slave's write path at a time --
// AXI4-Lite has no ID signals, so "who does this B response belong to" is
// tracked by an owner register, not a tag. `m{0,1}_want` comes from that
// master's address decode (asserted only while its AWADDR maps to this
// slave); the crossbar ORs this port's outputs together with the other two
// slaves' and the decerr responder's, which works because `want` and
// decerr are mutually exclusive by construction -- exactly one source
// drives a given master at a time.
module axil_write_slave_port (
    input         clk,
    input         rst,

    input         m0_awvalid,
    input  [31:0] m0_awaddr,
    output        m0_awready,
    input         m0_wvalid,
    input  [31:0] m0_wdata,
    input  [3:0]  m0_wstrb,
    output        m0_wready,
    output        m0_bvalid,
    output [1:0]  m0_bresp,
    input         m0_bready,
    input         m0_want,

    input         m1_awvalid,
    input  [31:0] m1_awaddr,
    output        m1_awready,
    input         m1_wvalid,
    input  [31:0] m1_wdata,
    input  [3:0]  m1_wstrb,
    output        m1_wready,
    output        m1_bvalid,
    output [1:0]  m1_bresp,
    input         m1_bready,
    input         m1_want,

    output        s_awvalid,
    output [31:0] s_awaddr,
    input         s_awready,
    output        s_wvalid,
    output [31:0] s_wdata,
    output [3:0]  s_wstrb,
    input         s_wready,
    input         s_bvalid,
    input  [1:0]  s_bresp,
    output        s_bready
);
    localparam IDLE = 2'd0, AW_W = 2'd1, RESP = 2'd2;
    reg [1:0] state;
    reg       owner;   // 0 = M0, 1 = M1; meaningful once state != IDLE
    reg       aw_done, w_done;

    // Arbitration only runs while idle -- once granted, `owner` is latched
    // and held for the whole transaction regardless of what the other
    // master's want/valid do in the meantime.
    wire req0 = m0_awvalid && m0_want && (state == IDLE);
    wire req1 = m1_awvalid && m1_want && (state == IDLE);
    wire grant0, grant1;

    rr_arbiter2 arb (
        .clk(clk), .rst(rst),
        .req0(req0), .req1(req1),
        .grant0(grant0), .grant1(grant1)
    );

    // `active`/`owner`/`aw_done`/`w_done` can't be defined as plain
    // (state==AW_W) / registered-owner reads: a fresh grant this very
    // cycle can complete AW and/or W in the same cycle it's decided (the
    // arbiter's grant, and thus a same-cycle handshake, are already valid
    // combinationally before the state register's next value exists). If
    // the "effective" signals below only ever looked at the *registered*
    // state/owner, that same-cycle completion would be invisible to the
    // sequential block below (whose case(state) reads state's pre-edge
    // value) and the FSM would sit forever waiting for an AW/W handshake
    // that already happened and whose requester already dropped valid.
    wire fresh_grant = grant0 || grant1;
    wire eff_owner   = (state == IDLE) ? grant1 : owner;
    wire eff_active  = (state == AW_W) || (state == IDLE && fresh_grant);
    wire eff_aw_done = (state == IDLE) ? 1'b0 : aw_done;
    wire eff_w_done  = (state == IDLE) ? 1'b0 : w_done;

    wire eff_owner_awvalid = eff_owner ? m1_awvalid : m0_awvalid;
    wire eff_owner_wvalid  = eff_owner ? m1_wvalid  : m0_wvalid;
    assign s_awvalid = eff_active && !eff_aw_done && eff_owner_awvalid;
    assign s_awaddr  = eff_owner ? m1_awaddr : m0_awaddr;
    assign s_wvalid  = eff_active && !eff_w_done && eff_owner_wvalid;
    assign s_wdata   = eff_owner ? m1_wdata  : m0_wdata;
    assign s_wstrb   = eff_owner ? m1_wstrb  : m0_wstrb;

    wire aw_fire = s_awvalid && s_awready;
    wire w_fire  = s_wvalid && s_wready;

    // AW and W can complete on different cycles (a master may present them
    // apart) -- aw_done/w_done track whichever one finished first so the
    // other can still be waited on.
    assign m0_awready = eff_active && !eff_owner && !eff_aw_done && s_awready;
    assign m1_awready = eff_active &&  eff_owner && !eff_aw_done && s_awready;
    assign m0_wready  = eff_active && !eff_owner && !eff_w_done  && s_wready;
    assign m1_wready  = eff_active &&  eff_owner && !eff_w_done  && s_wready;

    assign s_bready  = (state == RESP) && (owner ? m1_bready : m0_bready);
    assign m0_bvalid = (state == RESP) && !owner && s_bvalid;
    assign m1_bvalid = (state == RESP) &&  owner && s_bvalid;
    // Guarded on validity (not a bare pass-through) so the crossbar can
    // safely OR this port's bresp together with the other slave ports' --
    // an inactive port must drive 0, not whatever s_bresp happens to hold.
    assign m0_bresp  = m0_bvalid ? s_bresp : 2'b00;
    assign m1_bresp  = m1_bvalid ? s_bresp : 2'b00;

    wire b_fire = s_bvalid && s_bready;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            state <= IDLE; owner <= 1'b0; aw_done <= 1'b0; w_done <= 1'b0;
        end else begin
            case (state)
                IDLE: begin
                    if (fresh_grant) begin
                        owner   <= grant1;
                        aw_done <= aw_fire;
                        w_done  <= w_fire;
                        state   <= (aw_fire && w_fire) ? RESP : AW_W;
                    end
                end
                AW_W: begin
                    if (aw_fire) aw_done <= 1'b1;
                    if (w_fire)  w_done  <= 1'b1;
                    if ((aw_fire || aw_done) && (w_fire || w_done))
                        state <= RESP;
                end
                RESP: begin
                    if (b_fire) state <= IDLE;
                end
                default: state <= IDLE;
            endcase
        end
    end
endmodule
