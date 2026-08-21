// Base sequence with directed send helpers (do_write/do_read) used by
// every scenario-specific sequence in tb/uvm/tests/ -- keeps "build an
// item, send it, capture the response" in one place instead of repeated
// in every test.
class axi4l_base_seq extends uvm_sequence #(axi4l_txn);
    `uvm_object_utils(axi4l_base_seq)

    function new(string name = "axi4l_base_seq");
        super.new(name);
    endfunction

    task do_write(bit [31:0] addr, bit [31:0] data, bit [3:0] strb = 4'hF, output bit [1:0] resp);
        axi4l_txn txn;
        txn = axi4l_txn::type_id::create("txn");
        start_item(txn);
        txn.kind = axi4l_txn::AXI_WRITE;
        txn.addr = addr;
        txn.data = data;
        txn.strb = strb;
        finish_item(txn);
        resp = txn.resp;
    endtask

    task do_read(bit [31:0] addr, output bit [31:0] data, output bit [1:0] resp);
        axi4l_txn txn;
        txn = axi4l_txn::type_id::create("txn");
        start_item(txn);
        txn.kind = axi4l_txn::AXI_READ;
        txn.addr = addr;
        finish_item(txn);
        data = txn.data;
        resp = txn.resp;
    endtask

    task body();
        // overridden by scenario-specific sequences
    endtask
endclass
