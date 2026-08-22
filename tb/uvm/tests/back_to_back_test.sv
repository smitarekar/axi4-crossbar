// Back-to-back transactions with no idle cycles: M0 issues a run of
// writes across all three slaves, then a run of read-backs, with no gap
// between them -- a UVM sequence naturally does this (the next
// start_item fires the instant the previous finish_item returns), unlike
// a hand-written testbench where it's easy to accidentally leave a
// settling delay between transactions.
class back_to_back_seq extends axi4l_base_seq;
    `uvm_object_utils(back_to_back_seq)

    function new(string name = "back_to_back_seq");
        super.new(name);
    endfunction

    task body();
        bit [31:0] addrs[8] = '{
            32'h0000_0200, 32'h0000_0204, 32'h0001_0200, 32'h0001_0204,
            32'h0002_0000, 32'h0002_0004, 32'h0002_0008, 32'h0002_000C
        };
        bit [31:0] vals[8] = '{
            32'h1111_0000, 32'h1111_0001, 32'h2222_0000, 32'h2222_0001,
            32'h3333_0000, 32'h3333_0001, 32'h3333_0002, 32'h3333_0003
        };
        int i;
        bit [1:0]  resp;
        bit [31:0] data;
        time t_start, t_end;

        t_start = $time;
        for (i = 0; i < 8; i++) begin
            do_write(addrs[i], vals[i], 4'hF, resp);
            if (resp !== 2'b00)
                `uvm_error("B2B", $sformatf("write to 0x%0h did not return OKAY", addrs[i]))
        end
        for (i = 0; i < 8; i++) begin
            do_read(addrs[i], data, resp);
            if (data !== vals[i] || resp !== 2'b00)
                `uvm_error("B2B", $sformatf("read-back at 0x%0h mismatch: got 0x%0h resp=%0b, expected 0x%0h",
                           addrs[i], data, resp, vals[i]))
        end
        t_end = $time;
        `uvm_info("B2B", $sformatf("16 back-to-back transactions (8 write + 8 read) took %0d ns", t_end - t_start), UVM_LOW)
    endtask
endclass

class back_to_back_test extends axi4l_base_test;
    `uvm_component_utils(back_to_back_test)

    function new(string name = "back_to_back_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    task run_phase(uvm_phase phase);
        back_to_back_seq seq;
        phase.raise_objection(this);
        seq = back_to_back_seq::type_id::create("seq");
        seq.start(env.m0_agt.sqr);
        #100;
        phase.drop_objection(this);
    endtask
endclass
