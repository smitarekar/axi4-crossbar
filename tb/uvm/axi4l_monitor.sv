// Passive monitor for one AXI4-Lite port -- works unmodified on a master
// port (M0/M1, watching what a driver produces) or a slave port (S0/S1/S2,
// watching what the crossbar forwards), since it only ever samples, never
// drives. Write and read channels are watched by two independent forked
// processes, matching the DUT's own independent write/read arbitration
// (see docs/architecture.md) -- a write and a read can be in flight on
// the same port at once.
//
// Samples at negedge, not #1-after-posedge: a driver clears its own
// VALID with a non-blocking assignment right at the same posedge it just
// got accepted on (no settling delay before the clear), so a same-cycle
// grant (see the "same-cycle-completion trap" in docs/architecture.md)
// can be accepted and withdrawn entirely within one posedge's timestep --
// a monitor checking #1 after that posedge is already too late. Sampling
// at negedge instead lands mid-cycle, well after the driver's post-edge
// updates have settled and well before the next edge could change
// anything, so it reliably sees whatever was true for the whole cycle.
class axi4l_monitor extends uvm_monitor;
    `uvm_component_utils(axi4l_monitor)

    virtual axi4l_if vif;
    uvm_analysis_port #(axi4l_txn) ap;        // fires on completion (B/R fire)
    uvm_analysis_port #(axi4l_txn) ap_start;  // fires when AW/AR is accepted -- used
                                               // by the coverage collector to track how
                                               // many transactions are outstanding at once

    function new(string name, uvm_component parent);
        super.new(name, parent);
        ap = new("ap", this);
        ap_start = new("ap_start", this);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!uvm_config_db#(virtual axi4l_if)::get(this, "", "vif", vif))
            `uvm_fatal("NOVIF", "virtual interface not set for axi4l_monitor")
    endfunction

    task run_phase(uvm_phase phase);
        fork
            watch_write();
            watch_read();
        join
    endtask

    task watch_write();
        bit        aw_done, w_done;
        bit [31:0] awaddr_c, wdata_c;
        bit [3:0]  wstrb_c;
        forever begin
            @(negedge vif.clk);
            if (!aw_done && vif.awvalid && vif.awready) begin
                axi4l_txn start_txn = axi4l_txn::type_id::create("w_start_txn");
                aw_done = 1; awaddr_c = vif.awaddr;
                start_txn.kind = axi4l_txn::AXI_WRITE;
                start_txn.addr = awaddr_c;
                ap_start.write(start_txn);
            end
            if (!w_done && vif.wvalid && vif.wready) begin
                w_done = 1; wdata_c = vif.wdata; wstrb_c = vif.wstrb;
            end
            if (vif.bvalid && vif.bready) begin
                axi4l_txn txn = axi4l_txn::type_id::create("w_txn");
                txn.kind = axi4l_txn::AXI_WRITE;
                txn.addr = awaddr_c;
                txn.data = wdata_c;
                txn.strb = wstrb_c;
                txn.resp = vif.bresp;
                ap.write(txn);
                aw_done = 0; w_done = 0;
            end
        end
    endtask

    task watch_read();
        bit        ar_done;
        bit [31:0] araddr_c;
        forever begin
            @(negedge vif.clk);
            if (!ar_done && vif.arvalid && vif.arready) begin
                axi4l_txn start_txn = axi4l_txn::type_id::create("r_start_txn");
                ar_done = 1; araddr_c = vif.araddr;
                start_txn.kind = axi4l_txn::AXI_READ;
                start_txn.addr = araddr_c;
                ap_start.write(start_txn);
            end
            if (vif.rvalid && vif.rready) begin
                axi4l_txn txn = axi4l_txn::type_id::create("r_txn");
                txn.kind = axi4l_txn::AXI_READ;
                txn.addr = araddr_c;
                txn.data = vif.rdata;
                txn.resp = vif.rresp;
                ap.write(txn);
                ar_done = 0;
            end
        end
    endtask
endclass
