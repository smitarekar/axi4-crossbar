`timescale 1ns / 1ps

// Read-side mirror of axil_write_slave_port.v: arbitrates one slave's
// AR+R path between the two masters. Same owner-latch reasoning applies,
// just one request channel (AR) instead of two (AW+W), so it's a 3-state
// machine instead of a 3-state-with-two-things-to-wait-for one.
module axil_read_slave_port (
    input         clk,
    input         rst,

    input         m0_arvalid,
    input  [31:0] m0_araddr,
    output        m0_arready,
    output        m0_rvalid,
    output [31:0] m0_rdata,
    output [1:0]  m0_rresp,
    input         m0_rready,
    input         m0_want,

    input         m1_arvalid,
    input  [31:0] m1_araddr,
    output        m1_arready,
    output        m1_rvalid,
    output [31:0] m1_rdata,
    output [1:0]  m1_rresp,
    input         m1_rready,
    input         m1_want,

    output        s_arvalid,
    output [31:0] s_araddr,
    input         s_arready,
    input         s_rvalid,
    input  [31:0] s_rdata,
    input  [1:0]  s_rresp,
    output        s_rready
);
    localparam IDLE = 2'd0, AR = 2'd1, RESP = 2'd2;
    reg [1:0] state;
    reg       owner;   // 0 = M0, 1 = M1; meaningful once state != IDLE

    wire req0 = m0_arvalid && m0_want && (state == IDLE);
    wire req1 = m1_arvalid && m1_want && (state == IDLE);
    wire grant0, grant1;

    rr_arbiter2 arb (
        .clk(clk), .rst(rst),
        .req0(req0), .req1(req1),
        .grant0(grant0), .grant1(grant1)
    );

    // Same reasoning as axil_write_slave_port.v's eff_ signals: a fresh
    // grant can complete AR in the very same cycle it's decided (the
    // arbiter's grant is already valid combinationally before state's
    // next value exists), and if that possibility isn't captured by the
    // IDLE branch below -- which only ever sees state's pre-edge value --
    // the completed handshake is invisible to this always block and the
    // FSM waits forever for something that already happened.
    wire fresh_grant = grant0 || grant1;
    wire eff_owner   = (state == IDLE) ? grant1 : owner;
    wire eff_active  = (state == AR) || (state == IDLE && fresh_grant);

    wire eff_owner_arvalid = eff_owner ? m1_arvalid : m0_arvalid;
    assign s_arvalid = eff_active && eff_owner_arvalid;
    assign s_araddr  = eff_owner ? m1_araddr : m0_araddr;

    wire ar_fire = s_arvalid && s_arready;

    assign m0_arready = eff_active && !eff_owner && s_arready;
    assign m1_arready = eff_active &&  eff_owner && s_arready;

    assign s_rready  = (state == RESP) && (owner ? m1_rready : m0_rready);
    assign m0_rvalid = (state == RESP) && !owner && s_rvalid;
    assign m1_rvalid = (state == RESP) &&  owner && s_rvalid;
    assign m0_rdata  = m0_rvalid ? s_rdata : 32'b0;
    assign m1_rdata  = m1_rvalid ? s_rdata : 32'b0;
    assign m0_rresp  = m0_rvalid ? s_rresp : 2'b00;
    assign m1_rresp  = m1_rvalid ? s_rresp : 2'b00;

    wire r_fire = s_rvalid && s_rready;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            state <= IDLE; owner <= 1'b0;
        end else begin
            case (state)
                IDLE: if (fresh_grant) begin
                    owner <= grant1;
                    state <= ar_fire ? RESP : AR;
                end
                AR: if (ar_fire) state <= RESP;
                RESP: if (r_fire) state <= IDLE;
                default: state <= IDLE;
            endcase
        end
    end
endmodule
