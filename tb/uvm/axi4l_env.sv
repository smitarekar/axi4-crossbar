// Top-level UVM env: one active agent per master (M0/M1), one passive
// monitor per slave port (S0/S1/S2), a scoreboard correlating them, and a
// coverage collector. Virtual interfaces are looked up from config_db
// under fixed keys ("vif_m0", "vif_m1", "vif_s0", "vif_s1", "vif_s2") --
// tb_top.sv sets them before run_test() starts.
class axi4l_env extends uvm_env;
    `uvm_component_utils(axi4l_env)

    axi4l_agent      m0_agt;
    axi4l_agent      m1_agt;
    axi4l_monitor    s0_mon;
    axi4l_monitor    s1_mon;
    axi4l_monitor    s2_mon;
    axi4l_scoreboard sb;
    axi4l_coverage   cov;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        virtual axi4l_if vif;
        super.build_phase(phase);

        m0_agt = axi4l_agent::type_id::create("m0_agt", this);
        m1_agt = axi4l_agent::type_id::create("m1_agt", this);
        s0_mon = axi4l_monitor::type_id::create("s0_mon", this);
        s1_mon = axi4l_monitor::type_id::create("s1_mon", this);
        s2_mon = axi4l_monitor::type_id::create("s2_mon", this);
        sb     = axi4l_scoreboard::type_id::create("sb", this);
        cov    = axi4l_coverage::type_id::create("cov", this);

        if (!uvm_config_db#(virtual axi4l_if)::get(this, "", "vif_m0", vif))
            `uvm_fatal("NOVIF", "vif_m0 not set")
        uvm_config_db#(virtual axi4l_if)::set(this, "m0_agt.*", "vif", vif);

        if (!uvm_config_db#(virtual axi4l_if)::get(this, "", "vif_m1", vif))
            `uvm_fatal("NOVIF", "vif_m1 not set")
        uvm_config_db#(virtual axi4l_if)::set(this, "m1_agt.*", "vif", vif);

        if (!uvm_config_db#(virtual axi4l_if)::get(this, "", "vif_s0", vif))
            `uvm_fatal("NOVIF", "vif_s0 not set")
        uvm_config_db#(virtual axi4l_if)::set(this, "s0_mon", "vif", vif);

        if (!uvm_config_db#(virtual axi4l_if)::get(this, "", "vif_s1", vif))
            `uvm_fatal("NOVIF", "vif_s1 not set")
        uvm_config_db#(virtual axi4l_if)::set(this, "s1_mon", "vif", vif);

        if (!uvm_config_db#(virtual axi4l_if)::get(this, "", "vif_s2", vif))
            `uvm_fatal("NOVIF", "vif_s2 not set")
        uvm_config_db#(virtual axi4l_if)::set(this, "s2_mon", "vif", vif);
    endfunction

    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        m0_agt.mon.ap.connect(sb.m0_imp);
        m1_agt.mon.ap.connect(sb.m1_imp);
        s0_mon.ap.connect(sb.s0_imp);
        s1_mon.ap.connect(sb.s1_imp);
        s2_mon.ap.connect(sb.s2_imp);

        m0_agt.mon.ap_start.connect(cov.m0start_imp);
        m0_agt.mon.ap.connect(cov.m0done_imp);
        m1_agt.mon.ap_start.connect(cov.m1start_imp);
        m1_agt.mon.ap.connect(cov.m1done_imp);
    endfunction
endclass
