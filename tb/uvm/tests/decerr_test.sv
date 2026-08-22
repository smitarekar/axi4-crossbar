// Addresses outside every mapped range must get a well-defined DECERR
// response, not X-propagation or a hang. Includes a boundary case
// (0x0000_1000, exactly one past S0's last valid address) specifically
// because off-by-one bugs in a decoder tend to live right at a boundary,
// not in the middle of an unmapped region. The scoreboard's exact
// (!==-based) comparisons already catch X-propagation on their own: X
// !== 0 is true, so a read that came back X instead of a clean 0 fails
// the check same as a wrong value would.
class decerr_seq extends axi4l_base_seq;
    `uvm_object_utils(decerr_seq)

    function new(string name = "decerr_seq");
        super.new(name);
    endfunction

    task body();
        bit [31:0] bad_addrs[4];
        int i;
        bit [1:0]  resp;
        bit [31:0] data;
        bad_addrs[0] = 32'hFFFF_0000;
        bad_addrs[1] = 32'h0003_0000;
        bad_addrs[2] = 32'h0000_1000;
        bad_addrs[3] = 32'h1234_5678;
        for (i = 0; i < 4; i++) begin
            do_write(bad_addrs[i], 32'hDEAD_BEEF, 4'hF, resp);
            if (resp !== 2'b11)
                `uvm_error("DECERR", $sformatf("write to 0x%0h did not return DECERR (resp=%0b)", bad_addrs[i], resp))
            do_read(bad_addrs[i], data, resp);
            if (resp !== 2'b11)
                `uvm_error("DECERR", $sformatf("read from 0x%0h did not return DECERR (resp=%0b)", bad_addrs[i], resp))
            if (data !== 32'h0)
                `uvm_error("DECERR", $sformatf("read from 0x%0h returned nonzero data 0x%0h instead of a clean 0", bad_addrs[i], data))
        end
    endtask
endclass

class decerr_test extends axi4l_base_test;
    `uvm_component_utils(decerr_test)

    function new(string name = "decerr_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    task run_phase(uvm_phase phase);
        decerr_seq m0_seq, m1_seq;
        phase.raise_objection(this);
        m0_seq = decerr_seq::type_id::create("m0_seq");
        m0_seq.start(env.m0_agt.sqr);
        m1_seq = decerr_seq::type_id::create("m1_seq");
        m1_seq.start(env.m1_agt.sqr);
        #100;
        phase.drop_objection(this);
    endtask
endclass
