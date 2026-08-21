// Checks two things per docs/architecture.md's address map: (1) every
// transaction lands at the slave its address actually maps to (or gets
// DECERR if it maps to nothing), and (2) the response that comes back to
// the master matches what the slave actually sent -- not some other
// transaction's data. Independently predicts the expected slave via
// axi4l_addr_map (a plain function, not the DUT's own decoder) so a
// broken decoder in the DUT can't grade itself as correct.
//
// Per-slave FIFO matching: a master-side completion for a mapped address
// is queued; the matching slave-side completion (same slave, arrives in
// the same order since the crossbar serializes one write and one read in
// flight per slave at a time) pops it and compares. An unmapped address
// is checked immediately against DECERR and never queued, since it never
// reaches a slave.
`uvm_analysis_imp_decl(_m0)
`uvm_analysis_imp_decl(_m1)
`uvm_analysis_imp_decl(_s0)
`uvm_analysis_imp_decl(_s1)
`uvm_analysis_imp_decl(_s2)

class axi4l_scoreboard extends uvm_component;
    `uvm_component_utils(axi4l_scoreboard)

    uvm_analysis_imp_m0 #(axi4l_txn, axi4l_scoreboard) m0_imp;
    uvm_analysis_imp_m1 #(axi4l_txn, axi4l_scoreboard) m1_imp;
    uvm_analysis_imp_s0 #(axi4l_txn, axi4l_scoreboard) s0_imp;
    uvm_analysis_imp_s1 #(axi4l_txn, axi4l_scoreboard) s1_imp;
    uvm_analysis_imp_s2 #(axi4l_txn, axi4l_scoreboard) s2_imp;

    axi4l_txn pending_write[3][$];
    axi4l_txn pending_read[3][$];

    int unsigned checks_passed;
    int unsigned checks_failed;

    function new(string name, uvm_component parent);
        super.new(name, parent);
        m0_imp = new("m0_imp", this);
        m1_imp = new("m1_imp", this);
        s0_imp = new("s0_imp", this);
        s1_imp = new("s1_imp", this);
        s2_imp = new("s2_imp", this);
    endfunction

    function void write_m0(axi4l_txn t); handle_master(t); endfunction
    function void write_m1(axi4l_txn t); handle_master(t); endfunction
    function void write_s0(axi4l_txn t); handle_slave(0, t); endfunction
    function void write_s1(axi4l_txn t); handle_slave(1, t); endfunction
    function void write_s2(axi4l_txn t); handle_slave(2, t); endfunction

    function void handle_master(axi4l_txn t);
        axi4l_addr_map::slave_e sl = axi4l_addr_map::addr_to_slave(t.addr);
        if (sl == axi4l_addr_map::SLAVE_DECERR) begin
            if (t.resp !== 2'b11) begin
                `uvm_error("SB", $sformatf("unmapped addr 0x%0h did not return DECERR (resp=%0b)", t.addr, t.resp))
                checks_failed++;
            end else if (t.kind == axi4l_txn::AXI_READ && t.data !== 32'h0) begin
                `uvm_error("SB", $sformatf("unmapped read 0x%0h returned nonzero data 0x%0h", t.addr, t.data))
                checks_failed++;
            end else begin
                checks_passed++;
            end
        end else begin
            if (t.resp !== 2'b00) begin
                `uvm_error("SB", $sformatf("mapped addr 0x%0h returned non-OKAY resp %0b", t.addr, t.resp))
                checks_failed++;
            end
            if (t.kind == axi4l_txn::AXI_WRITE) pending_write[sl].push_back(t);
            else pending_read[sl].push_back(t);
        end
    endfunction

    function void handle_slave(int idx, axi4l_txn t);
        axi4l_txn exp;
        if (t.kind == axi4l_txn::AXI_WRITE) begin
            if (pending_write[idx].size() == 0) begin
                `uvm_error("SB", $sformatf("S%0d saw a write with no matching master request (addr=0x%0h)", idx, t.addr))
                checks_failed++;
                return;
            end
            exp = pending_write[idx].pop_front();
            if (exp.addr !== t.addr || exp.data !== t.data) begin
                `uvm_error("SB", $sformatf(
                    "S%0d write mismatch: master sent addr=0x%0h data=0x%0h, slave saw addr=0x%0h data=0x%0h",
                    idx, exp.addr, exp.data, t.addr, t.data))
                checks_failed++;
            end else begin
                checks_passed++;
            end
        end else begin
            if (pending_read[idx].size() == 0) begin
                `uvm_error("SB", $sformatf("S%0d saw a read with no matching master request (addr=0x%0h)", idx, t.addr))
                checks_failed++;
                return;
            end
            exp = pending_read[idx].pop_front();
            if (exp.addr !== t.addr || exp.data !== t.data) begin
                `uvm_error("SB", $sformatf(
                    "S%0d read mismatch: master got addr=0x%0h data=0x%0h, slave returned addr=0x%0h data=0x%0h",
                    idx, exp.addr, exp.data, t.addr, t.data))
                checks_failed++;
            end else begin
                checks_passed++;
            end
        end
    endfunction

    function void report_phase(uvm_phase phase);
        `uvm_info("SB", $sformatf("scoreboard: %0d passed, %0d failed", checks_passed, checks_failed), UVM_LOW)
        foreach (pending_write[i]) if (pending_write[i].size() != 0)
            `uvm_error("SB", $sformatf("S%0d has %0d unmatched pending writes at end of test", i, pending_write[i].size()))
        foreach (pending_read[i]) if (pending_read[i].size() != 0)
            `uvm_error("SB", $sformatf("S%0d has %0d unmatched pending reads at end of test", i, pending_read[i].size()))
    endfunction
endclass
