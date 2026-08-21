// Common base for every test: builds the env. Individual scenario tests
// (tb/uvm/tests/*.sv) extend this and only need to implement run_phase.
class axi4l_base_test extends uvm_test;
    `uvm_component_utils(axi4l_base_test)

    axi4l_env env;

    function new(string name = "axi4l_base_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        env = axi4l_env::type_id::create("env", this);
    endfunction
endclass
