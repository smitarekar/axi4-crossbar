`timescale 1ns / 1ps

// AXI4-Lite slave -> APB3 master bridge. Sits behind S2, turning
// axi4lite_crossbar's generic slave port into a real APB bus so S2 can
// drive apb-uart's apb_uart_top (see README.md for how to build with it).
//
// One shared APB engine serialize AXI write and read requests onto the
// single PSEL/PENABLE/PADDR bus -- axi4lite_crossbar arbitrates AXI
// write and read ownership of S2 independently, so both could be pending
// at once. Fixed write-over-read priority when that happens; documented
// here rather than hidden, since it's the one place this bridge doesn't
// try to be fair (a stretch-goal peripheral bridge behind a single
// register file has no real fairness requirement -- one UART, one
// register bank, contention is rare and short).
//
// apb_uart_top has no PSTRB input (its own limitation, not this bridge's):
// every AXI write to S2 is treated as a full 32-bit write regardless of
// WSTRB.
module axil_to_apb_bridge (
    input         clk,
    input         rst,

    // AXI4-Lite slave (from the crossbar's S2 port)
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
    input         rready,

    // APB3 master (to apb_uart_top)
    output        PSEL,
    output        PENABLE,
    output        PWRITE,
    output [3:0]  PADDR,
    output [31:0] PWDATA,
    input  [31:0] PRDATA,
    input         PREADY
);
    localparam IDLE = 3'd0, SETUP = 3'd1, ACCESS = 3'd2, BRESP = 3'd3, RRESP = 3'd4;
    reg [2:0]  state;
    reg        is_write;
    reg [3:0]  captured_addr;
    reg [31:0] captured_wdata;
    reg [31:0] captured_rdata;

    wire start_write = (state == IDLE) && awvalid && wvalid;
    wire start_read  = (state == IDLE) && arvalid && !(awvalid && wvalid);

    assign awready = start_write;
    assign wready  = start_write;
    assign arready = start_read;

    assign PSEL    = (state == SETUP) || (state == ACCESS);
    assign PENABLE = (state == ACCESS);
    assign PWRITE  = is_write;
    assign PADDR   = captured_addr;
    assign PWDATA  = captured_wdata;

    assign bvalid = (state == BRESP);
    assign bresp  = 2'b00; // apb_uart_top has no error signaling; always OKAY
    assign rvalid = (state == RRESP);
    assign rdata  = captured_rdata;
    assign rresp  = 2'b00;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            state <= IDLE; is_write <= 1'b0;
            captured_addr <= 4'b0; captured_wdata <= 32'b0; captured_rdata <= 32'b0;
        end else begin
            case (state)
                IDLE: begin
                    if (start_write) begin
                        is_write <= 1'b1;
                        captured_addr  <= awaddr[3:0];
                        captured_wdata <= wdata;
                        state <= SETUP;
                    end else if (start_read) begin
                        is_write <= 1'b0;
                        captured_addr <= araddr[3:0];
                        state <= SETUP;
                    end
                end
                SETUP: state <= ACCESS;
                ACCESS: if (PREADY) begin
                    if (is_write) begin
                        state <= BRESP;
                    end else begin
                        captured_rdata <= PRDATA;
                        state <= RRESP;
                    end
                end
                BRESP: if (bready) state <= IDLE;
                RRESP: if (rready) state <= IDLE;
                default: state <= IDLE;
            endcase
        end
    end
endmodule
