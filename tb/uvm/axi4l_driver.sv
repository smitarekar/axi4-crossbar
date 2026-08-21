// Drives one master port. Every wait here checks the condition *before*
// consuming a clock edge, and settles with #1 before touching or
// checking a signal right after an edge -- the crossbar can complete a
// grant+AW+W+B all within one cycle (see docs/architecture.md's
// "same-cycle-completion trap"), so a naive "wait for an edge, then
// check" driver can observe a handshake that already came and went, or
// race the DUT's own same-edge evaluation of a signal this driver just
// set. This is the exact same driver discipline established the hard way
// in tb/tb_axil_write_slave_port.v; see that file's header for the full
// story.
class axi4l_driver extends uvm_driver #(axi4l_txn);
    `uvm_component_utils(axi4l_driver)

    virtual axi4l_if vif;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!uvm_config_db#(virtual axi4l_if)::get(this, "", "vif", vif))
            `uvm_fatal("NOVIF", "virtual interface not set for axi4l_driver")
    endfunction

    task run_phase(uvm_phase phase);
        vif.awvalid <= 0; vif.awaddr <= 0;
        vif.wvalid  <= 0; vif.wdata  <= 0; vif.wstrb <= 0;
        vif.bready  <= 0;
        vif.arvalid <= 0; vif.araddr <= 0;
        vif.rready  <= 0;
        forever begin
            axi4l_txn txn;
            seq_item_port.get_next_item(txn);
            if (txn.kind == axi4l_txn::AXI_WRITE) do_write(txn);
            else do_read(txn);
            seq_item_port.item_done();
        end
    endtask

    task do_write(axi4l_txn txn);
        bit aw_pending, w_pending, b_pending;
        #1;
        vif.awvalid <= 1; vif.awaddr <= txn.addr;
        vif.wvalid  <= 1; vif.wdata  <= txn.data; vif.wstrb <= txn.strb;
        vif.bready  <= 1;
        aw_pending = 1; w_pending = 1;
        while (aw_pending || w_pending) begin
            #1;
            if (aw_pending && vif.awready) aw_pending = 0;
            if (w_pending  && vif.wready)  w_pending  = 0;
            @(posedge vif.clk);
        end
        vif.awvalid <= 0; vif.wvalid <= 0;
        b_pending = 1;
        while (b_pending) begin
            #1;
            if (vif.bvalid) begin b_pending = 0; txn.resp = vif.bresp; end
            @(posedge vif.clk);
        end
        #1;
        vif.bready <= 0;
    endtask

    task do_read(axi4l_txn txn);
        bit ar_pending, r_pending;
        #1;
        vif.arvalid <= 1; vif.araddr <= txn.addr;
        vif.rready  <= 1;
        ar_pending = 1;
        while (ar_pending) begin
            #1;
            if (vif.arready) ar_pending = 0;
            @(posedge vif.clk);
        end
        vif.arvalid <= 0;
        r_pending = 1;
        while (r_pending) begin
            #1;
            if (vif.rvalid) begin r_pending = 0; txn.data = vif.rdata; txn.resp = vif.rresp; end
            @(posedge vif.clk);
        end
        #1;
        vif.rready <= 0;
    endtask
endclass
