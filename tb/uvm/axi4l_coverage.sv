// Functional coverage on address-range x master x outstanding-transaction
// -count, per step 8's spec. "Outstanding count" is 1 or 2: each master
// can only have one transaction in flight at a time (AXI4-Lite has no ID
// to track more), so the only real question is whether the *other*
// master's transaction was also in flight when this one completed --
// count=2 means it genuinely overlapped with contention, count=1 means
// it didn't. Sampled on every completion using the start events the
// monitor's ap_start emits, not guessed from the test's own intent.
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

    int                      master_id;
    axi4l_addr_map::slave_e  slave_hit;
    axi4l_txn::kind_e        kind_hit;
    int                      outstanding_count;

    covergroup cg;
        option.per_instance = 1;
        cp_slave: coverpoint slave_hit;
        cp_master: coverpoint master_id { bins m0 = {0}; bins m1 = {1}; }
        cp_outstanding: coverpoint outstanding_count { bins one = {1}; bins two = {2}; }
        cp_kind: coverpoint kind_hit;
        cross_slave_master_outstanding: cross cp_slave, cp_master, cp_outstanding;
    endgroup

    function new(string name, uvm_component parent);
        super.new(name, parent);
        m0start_imp = new("m0start_imp", this);
        m0done_imp  = new("m0done_imp", this);
        m1start_imp = new("m1start_imp", this);
        m1done_imp  = new("m1done_imp", this);
        cg = new();
    endfunction

    function void write_m0start(axi4l_txn t); m0_outstanding = 1; endfunction
    function void write_m1start(axi4l_txn t); m1_outstanding = 1; endfunction

    function void write_m0done(axi4l_txn t);
        outstanding_count = (m0_outstanding ? 1 : 0) + (m1_outstanding ? 1 : 0);
        master_id = 0;
        slave_hit = axi4l_addr_map::addr_to_slave(t.addr);
        kind_hit  = t.kind;
        cg.sample();
        m0_outstanding = 0;
    endfunction

    function void write_m1done(axi4l_txn t);
        outstanding_count = (m0_outstanding ? 1 : 0) + (m1_outstanding ? 1 : 0);
        master_id = 1;
        slave_hit = axi4l_addr_map::addr_to_slave(t.addr);
        kind_hit  = t.kind;
        cg.sample();
        m1_outstanding = 0;
    endfunction

    function void report_phase(uvm_phase phase);
        `uvm_info("COV", $sformatf("functional coverage: %0.1f%%", cg.get_coverage()), UVM_LOW)
    endfunction
endclass
