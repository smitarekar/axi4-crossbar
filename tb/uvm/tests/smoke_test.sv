// Minimal pipeline check: one write and one read-back through M0 to S0.
// Not a real coverage scenario -- just proves the sequencer/driver/
// monitor/scoreboard wiring actually works before building out
// tb/uvm/tests/*_test.sv for the real step-7 scenarios.
class smoke_seq extends axi4l_base_seq;
    `uvm_object_utils(smoke_seq)

    function new(string name = "smoke_seq");
        super.new(name);
    endfunction

    task body();
        bit [1:0]  resp;
        bit [31:0] data;
        do_write(32'h0000_0004, 32'hCAFE_0001, 4'hF, resp);
        if (resp !== 2'b00) `uvm_error("SMOKE", "write did not return OKAY")
        do_read(32'h0000_0004, data, resp);
        if (data !== 32'hCAFE_0001 || resp !== 2'b00)
            `uvm_error("SMOKE", $sformatf("read-back mismatch: data=0x%0h resp=%0b", data, resp))
    endtask
endclass

class smoke_test extends axi4l_base_test;
    `uvm_component_utils(smoke_test)

    function new(string name = "smoke_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    task run_phase(uvm_phase phase);
        smoke_seq seq;
        phase.raise_objection(this);
        seq = smoke_seq::type_id::create("seq");
        seq.start(env.m0_agt.sqr);
        #100;
        phase.drop_objection(this);
    endtask
endclass
