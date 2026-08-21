// Standard active agent: sequencer + driver + monitor, for one master
// port. Slave ports don't need an agent (nothing drives them from the
// testbench side) -- they get a bare axi4l_monitor instantiated directly
// in the env.
class axi4l_agent extends uvm_agent;
    `uvm_component_utils(axi4l_agent)

    uvm_sequencer #(axi4l_txn) sqr;
    axi4l_driver               drv;
    axi4l_monitor               mon;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        sqr = uvm_sequencer#(axi4l_txn)::type_id::create("sqr", this);
        drv = axi4l_driver::type_id::create("drv", this);
        mon = axi4l_monitor::type_id::create("mon", this);
    endfunction

    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        drv.seq_item_port.connect(sqr.seq_item_export);
    endfunction
endclass
