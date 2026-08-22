// Functional coverage on address-range x master x outstanding-transaction
// -count, per step 8's spec. "Outstanding count" is 1 or 2: each master
// can only have one transaction in flight at a time (AXI4-Lite has no ID
// to track more), so the only real question is whether the *other*
// master's transaction was also in flight when this one completed --
// count=2 means it genuinely overlapped with contention, count=1 means
// it didn't. Sampled on every completion using the start events the
// monitor's ap_start emits, not guessed from the test's own intent.
//
// Plain bins, not a SystemVerilog covergroup: Verilator silently elides
// a class-member covergroup ("Unsupported: covergroup coverpoint
// referencing enclosing class member") instead of erroring, so a real
// `covergroup` here would report 0% forever without ever telling you
// why. See docs/architecture.md.
`uvm_analysis_imp_decl(_m0start)
`uvm_analysis_imp_decl(_m0done)
`uvm_analysis_imp_decl(_m1start)
`uvm_analysis_imp_decl(_m1done)

class axi4l_coverage extends uvm_component;
    `uvm_component_utils(axi4l_coverage)

    uvm_analysis_imp_m0start #(axi4l_txn, axi4l_coverage) m0start_imp;
    uvm_analysis_imp_m0done  #(axi4l_txn, axi4l_coverage) m0done_imp;
    uvm_analysis_imp_m1start #(axi4l_txn, axi4l_coverage) m1start_imp;
    uvm_analysis_imp_m1done  #(axi4l_txn, axi4l_coverage) m1done_imp;

    bit m0_outstanding;
    bit m1_outstanding;

    // [slave][master][outstanding_count-1] -- slave: axi4l_addr_map::slave_e
    // (S0/S1/S2/DECERR), master: 0/1, outstanding_count: 1 or 2.
    int unsigned hits[4][2][2];
    int unsigned total_samples;

    function new(string name, uvm_component parent);
        super.new(name, parent);
        m0start_imp = new("m0start_imp", this);
        m0done_imp  = new("m0done_imp", this);
        m1start_imp = new("m1start_imp", this);
        m1done_imp  = new("m1done_imp", this);
    endfunction

    function void write_m0start(axi4l_txn t); m0_outstanding = 1; endfunction
    function void write_m1start(axi4l_txn t); m1_outstanding = 1; endfunction

    function void sample(int master_id, axi4l_txn t, int outstanding_count);
        axi4l_addr_map::slave_e sl = axi4l_addr_map::addr_to_slave(t.addr);
        hits[sl][master_id][outstanding_count - 1]++;
        total_samples++;
    endfunction

    function void write_m0done(axi4l_txn t);
        sample(0, t, (m0_outstanding ? 1 : 0) + (m1_outstanding ? 1 : 0));
        m0_outstanding = 0;
    endfunction

    function void write_m1done(axi4l_txn t);
        sample(1, t, (m0_outstanding ? 1 : 0) + (m1_outstanding ? 1 : 0));
        m1_outstanding = 0;
    endfunction

    function void report_phase(uvm_phase phase);
        int unsigned bins_hit;
        int unsigned bins_total;
        int sl, m, oc;
        string slave_name[4] = '{"S0", "S1", "S2", "DECERR"};
        string missed = "";
        for (sl = 0; sl < 4; sl++) begin
            for (m = 0; m < 2; m++) begin
                for (oc = 0; oc < 2; oc++) begin
                    bins_total++;
                    if (hits[sl][m][oc] > 0) bins_hit++;
                    else missed = {missed, $sformatf(" %0s/M%0d/outstanding=%0d", slave_name[sl], m, oc + 1)};
                end
            end
        end
        `uvm_info("COV", $sformatf(
            "functional coverage (address-range x master x outstanding-count): %0d/%0d bins hit (%0.1f%%) over %0d sampled transactions",
            bins_hit, bins_total, 100.0 * bins_hit / bins_total, total_samples), UVM_LOW)
        if (bins_hit < bins_total)
            `uvm_info("COV", $sformatf("bins never hit:%0s", missed), UVM_LOW)
    endfunction
endclass
