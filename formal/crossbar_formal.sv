// Formal harness for axi4lite_crossbar (SymbiYosys).
//
// Assumptions: both managers and all three subordinates follow AXI4-Lite
// handshake rules (VALID held until READY, payload stable while waiting) and
// keep at most one transaction outstanding per channel, which is what the
// crossbar is designed for. Responses come only for requests the subordinate
// accepted.
//
// Assertions: the crossbar itself follows the same handshake rules on all 10
// interfaces it drives, and never hands a manager a response it has no request
// outstanding for. Run with: sby -f crossbar.sby
`default_nettype none
module crossbar_formal (input wire clk);
  reg rst = 1'b1;
  reg [1:0] rcnt = 0;
  always @(posedge clk) begin
    if (rcnt != 2'd3) rcnt <= rcnt + 1'b1;
    rst <= (rcnt < 2'd2);
  end
  reg f_past = 1'b0;
  always @(posedge clk) f_past <= 1'b1;

  (* anyseq *) reg m0_awvalid, m0_wvalid, m0_bready, m0_arvalid, m0_rready;
  (* anyseq *) reg [31:0] m0_awaddr, m0_wdata, m0_araddr; (* anyseq *) reg [3:0] m0_wstrb;
  wire m0_awready, m0_wready, m0_bvalid, m0_arready, m0_rvalid; wire [1:0] m0_bresp, m0_rresp; wire [31:0] m0_rdata;
  (* anyseq *) reg m1_awvalid, m1_wvalid, m1_bready, m1_arvalid, m1_rready;
  (* anyseq *) reg [31:0] m1_awaddr, m1_wdata, m1_araddr; (* anyseq *) reg [3:0] m1_wstrb;
  wire m1_awready, m1_wready, m1_bvalid, m1_arready, m1_rvalid; wire [1:0] m1_bresp, m1_rresp; wire [31:0] m1_rdata;
  (* anyseq *) reg s0_awready, s0_wready, s0_bvalid, s0_arready, s0_rvalid;
  (* anyseq *) reg [1:0] s0_bresp, s0_rresp; (* anyseq *) reg [31:0] s0_rdata;
  wire s0_awvalid, s0_wvalid, s0_bready, s0_arvalid, s0_rready; wire [31:0] s0_awaddr, s0_wdata, s0_araddr; wire [3:0] s0_wstrb;
  (* anyseq *) reg s1_awready, s1_wready, s1_bvalid, s1_arready, s1_rvalid;
  (* anyseq *) reg [1:0] s1_bresp, s1_rresp; (* anyseq *) reg [31:0] s1_rdata;
  wire s1_awvalid, s1_wvalid, s1_bready, s1_arvalid, s1_rready; wire [31:0] s1_awaddr, s1_wdata, s1_araddr; wire [3:0] s1_wstrb;
  (* anyseq *) reg s2_awready, s2_wready, s2_bvalid, s2_arready, s2_rvalid;
  (* anyseq *) reg [1:0] s2_bresp, s2_rresp; (* anyseq *) reg [31:0] s2_rdata;
  wire s2_awvalid, s2_wvalid, s2_bready, s2_arvalid, s2_rready; wire [31:0] s2_awaddr, s2_wdata, s2_araddr; wire [3:0] s2_wstrb;
  axi4lite_crossbar dut (.clk(clk), .rst(rst),
    .m0_awvalid(m0_awvalid),
    .m0_awaddr(m0_awaddr),
    .m0_awready(m0_awready),
    .m0_wvalid(m0_wvalid),
    .m0_wdata(m0_wdata),
    .m0_wstrb(m0_wstrb),
    .m0_wready(m0_wready),
    .m0_bvalid(m0_bvalid),
    .m0_bresp(m0_bresp),
    .m0_bready(m0_bready),
    .m0_arvalid(m0_arvalid),
    .m0_araddr(m0_araddr),
    .m0_arready(m0_arready),
    .m0_rvalid(m0_rvalid),
    .m0_rdata(m0_rdata),
    .m0_rresp(m0_rresp),
    .m0_rready(m0_rready),
    .m1_awvalid(m1_awvalid),
    .m1_awaddr(m1_awaddr),
    .m1_awready(m1_awready),
    .m1_wvalid(m1_wvalid),
    .m1_wdata(m1_wdata),
    .m1_wstrb(m1_wstrb),
    .m1_wready(m1_wready),
    .m1_bvalid(m1_bvalid),
    .m1_bresp(m1_bresp),
    .m1_bready(m1_bready),
    .m1_arvalid(m1_arvalid),
    .m1_araddr(m1_araddr),
    .m1_arready(m1_arready),
    .m1_rvalid(m1_rvalid),
    .m1_rdata(m1_rdata),
    .m1_rresp(m1_rresp),
    .m1_rready(m1_rready),
    .s0_awvalid(s0_awvalid),
    .s0_awaddr(s0_awaddr),
    .s0_awready(s0_awready),
    .s0_wvalid(s0_wvalid),
    .s0_wdata(s0_wdata),
    .s0_wstrb(s0_wstrb),
    .s0_wready(s0_wready),
    .s0_bvalid(s0_bvalid),
    .s0_bresp(s0_bresp),
    .s0_bready(s0_bready),
    .s0_arvalid(s0_arvalid),
    .s0_araddr(s0_araddr),
    .s0_arready(s0_arready),
    .s0_rvalid(s0_rvalid),
    .s0_rdata(s0_rdata),
    .s0_rresp(s0_rresp),
    .s0_rready(s0_rready),
    .s1_awvalid(s1_awvalid),
    .s1_awaddr(s1_awaddr),
    .s1_awready(s1_awready),
    .s1_wvalid(s1_wvalid),
    .s1_wdata(s1_wdata),
    .s1_wstrb(s1_wstrb),
    .s1_wready(s1_wready),
    .s1_bvalid(s1_bvalid),
    .s1_bresp(s1_bresp),
    .s1_bready(s1_bready),
    .s1_arvalid(s1_arvalid),
    .s1_araddr(s1_araddr),
    .s1_arready(s1_arready),
    .s1_rvalid(s1_rvalid),
    .s1_rdata(s1_rdata),
    .s1_rresp(s1_rresp),
    .s1_rready(s1_rready),
    .s2_awvalid(s2_awvalid),
    .s2_awaddr(s2_awaddr),
    .s2_awready(s2_awready),
    .s2_wvalid(s2_wvalid),
    .s2_wdata(s2_wdata),
    .s2_wstrb(s2_wstrb),
    .s2_wready(s2_wready),
    .s2_bvalid(s2_bvalid),
    .s2_bresp(s2_bresp),
    .s2_bready(s2_bready),
    .s2_arvalid(s2_arvalid),
    .s2_araddr(s2_araddr),
    .s2_arready(s2_arready),
    .s2_rvalid(s2_rvalid),
    .s2_rdata(s2_rdata),
    .s2_rresp(s2_rresp),
    .s2_rready(s2_rready));

  always @(posedge clk) if (f_past && !rst) begin
    if ($past(!rst) && $past(m0_awvalid) && $past(!m0_awready)) assume (m0_awvalid && $stable(m0_awaddr));
    if ($past(!rst) && $past(m0_wvalid) && $past(!m0_wready)) assume (m0_wvalid && $stable(m0_wdata) && $stable(m0_wstrb));
    if ($past(!rst) && $past(m0_arvalid) && $past(!m0_arready)) assume (m0_arvalid && $stable(m0_araddr));
    if ($past(!rst) && $past(m0_bvalid) && $past(!m0_bready)) assert (m0_bvalid && $stable(m0_bresp));
    if ($past(!rst) && $past(m0_rvalid) && $past(!m0_rready)) assert (m0_rvalid && $stable(m0_rdata) && $stable(m0_rresp));
    if ($past(!rst) && $past(m1_awvalid) && $past(!m1_awready)) assume (m1_awvalid && $stable(m1_awaddr));
    if ($past(!rst) && $past(m1_wvalid) && $past(!m1_wready)) assume (m1_wvalid && $stable(m1_wdata) && $stable(m1_wstrb));
    if ($past(!rst) && $past(m1_arvalid) && $past(!m1_arready)) assume (m1_arvalid && $stable(m1_araddr));
    if ($past(!rst) && $past(m1_bvalid) && $past(!m1_bready)) assert (m1_bvalid && $stable(m1_bresp));
    if ($past(!rst) && $past(m1_rvalid) && $past(!m1_rready)) assert (m1_rvalid && $stable(m1_rdata) && $stable(m1_rresp));
    if ($past(!rst) && $past(s0_awvalid) && $past(!s0_awready)) assert (s0_awvalid && $stable(s0_awaddr));
    if ($past(!rst) && $past(s0_wvalid) && $past(!s0_wready)) assert (s0_wvalid && $stable(s0_wdata) && $stable(s0_wstrb));
    if ($past(!rst) && $past(s0_arvalid) && $past(!s0_arready)) assert (s0_arvalid && $stable(s0_araddr));
    if ($past(!rst) && $past(s0_bvalid) && $past(!s0_bready)) assume (s0_bvalid && $stable(s0_bresp));
    if ($past(!rst) && $past(s0_rvalid) && $past(!s0_rready)) assume (s0_rvalid && $stable(s0_rdata) && $stable(s0_rresp));
    if ($past(!rst) && $past(s1_awvalid) && $past(!s1_awready)) assert (s1_awvalid && $stable(s1_awaddr));
    if ($past(!rst) && $past(s1_wvalid) && $past(!s1_wready)) assert (s1_wvalid && $stable(s1_wdata) && $stable(s1_wstrb));
    if ($past(!rst) && $past(s1_arvalid) && $past(!s1_arready)) assert (s1_arvalid && $stable(s1_araddr));
    if ($past(!rst) && $past(s1_bvalid) && $past(!s1_bready)) assume (s1_bvalid && $stable(s1_bresp));
    if ($past(!rst) && $past(s1_rvalid) && $past(!s1_rready)) assume (s1_rvalid && $stable(s1_rdata) && $stable(s1_rresp));
    if ($past(!rst) && $past(s2_awvalid) && $past(!s2_awready)) assert (s2_awvalid && $stable(s2_awaddr));
    if ($past(!rst) && $past(s2_wvalid) && $past(!s2_wready)) assert (s2_wvalid && $stable(s2_wdata) && $stable(s2_wstrb));
    if ($past(!rst) && $past(s2_arvalid) && $past(!s2_arready)) assert (s2_arvalid && $stable(s2_araddr));
    if ($past(!rst) && $past(s2_bvalid) && $past(!s2_bready)) assume (s2_bvalid && $stable(s2_bresp));
    if ($past(!rst) && $past(s2_rvalid) && $past(!s2_rready)) assume (s2_rvalid && $stable(s2_rdata) && $stable(s2_rresp));
  end

  // m0: one write and one read outstanding at most
  reg m0_aw_done = 0, m0_w_done = 0, m0_ar_done = 0;
  always @(posedge clk) if (rst) begin m0_aw_done <= 0; m0_w_done <= 0; m0_ar_done <= 0; end else begin
    if (m0_awvalid && m0_awready) m0_aw_done <= 1'b1;
    if (m0_wvalid && m0_wready) m0_w_done <= 1'b1;
    if (m0_bvalid && m0_bready) begin m0_aw_done <= 1'b0; m0_w_done <= 1'b0; end
    if (m0_arvalid && m0_arready) m0_ar_done <= 1'b1;
    if (m0_rvalid && m0_rready) m0_ar_done <= 1'b0;
  end
  always @(*) if (!rst) begin
    if (m0_aw_done) assume (!m0_awvalid);
    if (m0_w_done) assume (!m0_wvalid);
    if (m0_ar_done) assume (!m0_arvalid);
    if (m0_bvalid) assert (m0_aw_done && m0_w_done);   // no response without a request
    if (m0_rvalid) assert (m0_ar_done);
  end
  // m1: one write and one read outstanding at most
  reg m1_aw_done = 0, m1_w_done = 0, m1_ar_done = 0;
  always @(posedge clk) if (rst) begin m1_aw_done <= 0; m1_w_done <= 0; m1_ar_done <= 0; end else begin
    if (m1_awvalid && m1_awready) m1_aw_done <= 1'b1;
    if (m1_wvalid && m1_wready) m1_w_done <= 1'b1;
    if (m1_bvalid && m1_bready) begin m1_aw_done <= 1'b0; m1_w_done <= 1'b0; end
    if (m1_arvalid && m1_arready) m1_ar_done <= 1'b1;
    if (m1_rvalid && m1_rready) m1_ar_done <= 1'b0;
  end
  always @(*) if (!rst) begin
    if (m1_aw_done) assume (!m1_awvalid);
    if (m1_w_done) assume (!m1_wvalid);
    if (m1_ar_done) assume (!m1_arvalid);
    if (m1_bvalid) assert (m1_aw_done && m1_w_done);   // no response without a request
    if (m1_rvalid) assert (m1_ar_done);
  end
  // s0: responds only to what it accepted, one at a time
  reg s0_aw_done = 0, s0_w_done = 0, s0_ar_done = 0;
  always @(posedge clk) if (rst) begin s0_aw_done <= 0; s0_w_done <= 0; s0_ar_done <= 0; end else begin
    if (s0_awvalid && s0_awready) s0_aw_done <= 1'b1;
    if (s0_wvalid && s0_wready) s0_w_done <= 1'b1;
    if (s0_bvalid && s0_bready) begin s0_aw_done <= 1'b0; s0_w_done <= 1'b0; end
    if (s0_arvalid && s0_arready) s0_ar_done <= 1'b1;
    if (s0_rvalid && s0_rready) s0_ar_done <= 1'b0;
  end
  always @(*) begin
    if (rst || !(s0_aw_done && s0_w_done)) assume (!s0_bvalid);
    if (rst || !s0_ar_done) assume (!s0_rvalid);
    if (s0_aw_done) assume (!s0_awready);
    if (s0_w_done) assume (!s0_wready);
    if (s0_ar_done) assume (!s0_arready);
    if (rst) assume (!s0_awready && !s0_wready && !s0_arready);
  end
  // s1: responds only to what it accepted, one at a time
  reg s1_aw_done = 0, s1_w_done = 0, s1_ar_done = 0;
  always @(posedge clk) if (rst) begin s1_aw_done <= 0; s1_w_done <= 0; s1_ar_done <= 0; end else begin
    if (s1_awvalid && s1_awready) s1_aw_done <= 1'b1;
    if (s1_wvalid && s1_wready) s1_w_done <= 1'b1;
    if (s1_bvalid && s1_bready) begin s1_aw_done <= 1'b0; s1_w_done <= 1'b0; end
    if (s1_arvalid && s1_arready) s1_ar_done <= 1'b1;
    if (s1_rvalid && s1_rready) s1_ar_done <= 1'b0;
  end
  always @(*) begin
    if (rst || !(s1_aw_done && s1_w_done)) assume (!s1_bvalid);
    if (rst || !s1_ar_done) assume (!s1_rvalid);
    if (s1_aw_done) assume (!s1_awready);
    if (s1_w_done) assume (!s1_wready);
    if (s1_ar_done) assume (!s1_arready);
    if (rst) assume (!s1_awready && !s1_wready && !s1_arready);
  end
  // s2: responds only to what it accepted, one at a time
  reg s2_aw_done = 0, s2_w_done = 0, s2_ar_done = 0;
  always @(posedge clk) if (rst) begin s2_aw_done <= 0; s2_w_done <= 0; s2_ar_done <= 0; end else begin
    if (s2_awvalid && s2_awready) s2_aw_done <= 1'b1;
    if (s2_wvalid && s2_wready) s2_w_done <= 1'b1;
    if (s2_bvalid && s2_bready) begin s2_aw_done <= 1'b0; s2_w_done <= 1'b0; end
    if (s2_arvalid && s2_arready) s2_ar_done <= 1'b1;
    if (s2_rvalid && s2_rready) s2_ar_done <= 1'b0;
  end
  always @(*) begin
    if (rst || !(s2_aw_done && s2_w_done)) assume (!s2_bvalid);
    if (rst || !s2_ar_done) assume (!s2_rvalid);
    if (s2_aw_done) assume (!s2_awready);
    if (s2_w_done) assume (!s2_wready);
    if (s2_ar_done) assume (!s2_arready);
    if (rst) assume (!s2_awready && !s2_wready && !s2_arready);
  end
  always @(*) if (rst) begin
    assume (!m0_awvalid && !m0_wvalid && !m0_arvalid && !m1_awvalid && !m1_wvalid && !m1_arvalid);
  end

endmodule
