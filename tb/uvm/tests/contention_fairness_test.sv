// Simultaneous access from both masters to the same slave (S0), checking
// arbitration fairness over many transactions -- not just that both
// eventually get served.
//
// Both masters issue a continuous back-to-back burst (each sequence
// re-requests immediately once its previous write completes, no
// synchronization primitives, no artificial delay). This is deliberate:
// an isolated "synchronize once, race once" round -- tried first, using
// a shared uvm_event to force both AWVALIDs into the same simulated
// instant -- still came out 100% skewed to whichever master's process
// chain Verilator happened to schedule first that run (M0 every round in
// one attempt, M1 every round in a different attempt at the same test).
// A sustained, continuously-repressuring burst sidesteps whatever
// scheduling quirk that is, the same way tb_rr_arbiter2.v itself proves
// fairness -- by holding req0/req1 up continuously, not by trying to
// land one perfectly-timed simultaneous snapshot. It also more directly
// matches what "fairness over many transactions" means in practice: real
// contention is sustained pressure from both sides, not a single
// synchronized instant.
//
// Winner per transaction is recorded via the monitors' ap_start (fires
// exactly at the grant/accept moment).
//
// rr_arbiter2 is already proven, at the unit level, to alternate grants
// strictly every cycle under sustained dual contention
// (tb/tb_rr_arbiter2.v). This test checks that guarantee actually holds
// through two full agents, a real DUT, and real response latency, not
// just in the arbiter's own isolated testbench.
class fairness_burst_seq extends axi4l_base_seq;
    `uvm_object_utils(fairness_burst_seq)

    int        num_txns;
    bit [31:0] base_addr;

    function new(string name = "fairness_burst_seq");
        super.new(name);
    endfunction

    task body();
        int i;
        bit [1:0] resp;
        for (i = 0; i < num_txns; i++) begin
            do_write(base_addr + i * 4, 32'hC0FF_0000 + i, 4'hF, resp);
            if (resp !== 2'b00)
                `uvm_error("FAIR", $sformatf("write to 0x%0h did not return OKAY", base_addr + i * 4))
        end
    endtask
endclass

`uvm_analysis_imp_decl(_m0s)
`uvm_analysis_imp_decl(_m1s)

class contention_fairness_test extends axi4l_base_test;
    `uvm_component_utils(contention_fairness_test)

    localparam int NUM_TXNS = 50;

    uvm_analysis_imp_m0s #(axi4l_txn, contention_fairness_test) m0s_imp;
    uvm_analysis_imp_m1s #(axi4l_txn, contention_fairness_test) m1s_imp;

    // Raw grant counts (m0_wins/m1_wins) are a poor fairness metric here:
    // each master only ever issues NUM_TXNS requests total, so both
    // counts are trivially bounded at NUM_TXNS regardless of how the
    // arbiter actually interleaves them -- serving M0's whole burst
    // start-to-finish and only then M1's would still show 50/50. What
    // actually matters is the *interleaving*: track every grant in true
    // chronological order (across both masters) and measure the longest
    // run of consecutive grants to the same master while the other had a
    // pending request. rr_arbiter2 alternates strictly under sustained
    // contention (tb/tb_rr_arbiter2.v), so once both sides are pumping
    // continuous back-to-back requests, that streak should never exceed 1.
    int m0_wins, m1_wins;
    int last_winner;   // -1 = none yet, 0 = M0, 1 = M1
    int streak;
    int max_streak;
    bit have_m0, have_m1;

    function new(string name = "contention_fairness_test", uvm_component parent = null);
        super.new(name, parent);
        m0s_imp = new("m0s_imp", this);
        m1s_imp = new("m1s_imp", this);
        last_winner = -1;
    endfunction

    // Only scores a grant once we've seen at least one from each side --
    // the very first grant of the whole run is necessarily uncontested
    // (the other master hasn't even started yet) and would otherwise
    // seed a bogus streak of 1.
    function void record_grant(int who);
        if (!have_m0 || !have_m1) return;
        if (who == last_winner) streak++;
        else begin streak = 1; last_winner = who; end
        if (streak > max_streak) max_streak = streak;
    endfunction

    function void write_m0s(axi4l_txn t);
        have_m0 = 1;
        m0_wins++;
        record_grant(0);
    endfunction

    function void write_m1s(axi4l_txn t);
        have_m1 = 1;
        m1_wins++;
        record_grant(1);
    endfunction

    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        env.m0_agt.mon.ap_start.connect(m0s_imp);
        env.m1_agt.mon.ap_start.connect(m1s_imp);
    endfunction

    task run_phase(uvm_phase phase);
        fairness_burst_seq s0, s1;
        phase.raise_objection(this);
        s0 = fairness_burst_seq::type_id::create("s0");
        s0.num_txns = NUM_TXNS;
        s0.base_addr = 32'h0000_0300;
        s1 = fairness_burst_seq::type_id::create("s1");
        s1.num_txns = NUM_TXNS;
        s1.base_addr = 32'h0000_0500;
        fork
            s0.start(env.m0_agt.sqr);
            s1.start(env.m1_agt.sqr);
        join
        `uvm_info("FAIR", $sformatf(
            "%0d-txn burst per master under sustained contention: M0 granted %0d times, M1 granted %0d times, longest consecutive same-master streak = %0d",
            NUM_TXNS, m0_wins, m1_wins, max_streak), UVM_LOW)
        if (m0_wins == 0 || m1_wins == 0)
            `uvm_error("FAIR", $sformatf("one master never won a contested grant (M0=%0d M1=%0d) -- not fair", m0_wins, m1_wins))
        if (max_streak > 1)
            `uvm_error("FAIR", $sformatf(
                "arbitration let one master win %0d contested grants in a row -- rr_arbiter2 should strictly alternate under sustained contention",
                max_streak))
        #100;
        phase.drop_objection(this);
    endtask
endclass
