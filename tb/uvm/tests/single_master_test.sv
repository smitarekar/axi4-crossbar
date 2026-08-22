// Single-master traffic to each slave: M0, then M1 (sequential, not
// forked -- contention is a separate, dedicated scenario in
// contention_fairness_test.sv, no reason to blur the two), each writes
// then reads back a handful of addresses in every slave's window. S2's
// addresses cover its entire 16-byte range (0x0/0x4/0x8/0xC) since
// there's nothing else to pick from.
class single_master_seq extends axi4l_base_seq;
    `uvm_object_utils(single_master_seq)

    int master_id; // 0 or 1, just varies the written pattern for clearer debug output

    function new(string name = "single_master_seq");
        super.new(name);
    endfunction

    task body();
        bit [31:0] addrs[12] = '{
            32'h0000_0100, 32'h0000_0104, 32'h0000_0108, 32'h0000_010C, // S0
            32'h0001_0100, 32'h0001_0104, 32'h0001_0108, 32'h0001_010C, // S1
            32'h0002_0000, 32'h0002_0004, 32'h0002_0008, 32'h0002_000C  // S2 (its whole window)
        };
        int i;
        bit [1:0]  resp;
        bit [31:0] data;
        for (i = 0; i < 12; i++) begin
            bit [31:0] val = 32'hA000_0000 + (master_id * 32'h0100_0000) + i;
            do_write(addrs[i], val, 4'hF, resp);
            if (resp !== 2'b00)
                `uvm_error("SINGLE", $sformatf("M%0d: write to 0x%0h did not return OKAY", master_id, addrs[i]))
            do_read(addrs[i], data, resp);
            if (data !== val || resp !== 2'b00)
                `uvm_error("SINGLE", $sformatf("M%0d: read-back at 0x%0h mismatch: got 0x%0h resp=%0b, expected 0x%0h",
                           master_id, addrs[i], data, resp, val))
        end
    endtask
endclass

class single_master_test extends axi4l_base_test;
    `uvm_component_utils(single_master_test)

    function new(string name = "single_master_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    task run_phase(uvm_phase phase);
        single_master_seq m0_seq, m1_seq;
        phase.raise_objection(this);
        m0_seq = single_master_seq::type_id::create("m0_seq");
        m0_seq.master_id = 0;
        m0_seq.start(env.m0_agt.sqr);
        m1_seq = single_master_seq::type_id::create("m1_seq");
        m1_seq.master_id = 1;
        m1_seq.start(env.m1_agt.sqr);
        #100;
        phase.drop_objection(this);
    endtask
endclass
