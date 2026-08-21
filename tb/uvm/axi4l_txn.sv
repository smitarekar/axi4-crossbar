// One AXI4-Lite transaction: a write (AW+W+B) or a read (AR+R). Same
// class serves as both the sequence item a master agent drives and the
// record a monitor produces (write or read, master agent monitors and
// slave-port monitors alike) -- the scoreboard correlates them by kind +
// addr + data, not by type.
class axi4l_txn extends uvm_sequence_item;
    typedef enum { AXI_WRITE, AXI_READ } kind_e;

    rand kind_e     kind;
    rand bit [31:0] addr;
    rand bit [31:0] data;   // write: driven value. read: captured value.
    rand bit [3:0]  strb;
    bit [1:0]       resp;   // captured after completion (OKAY=00, DECERR=11)

    `uvm_object_utils_begin(axi4l_txn)
        `uvm_field_enum(kind_e, kind, UVM_ALL_ON)
        `uvm_field_int(addr, UVM_ALL_ON)
        `uvm_field_int(data, UVM_ALL_ON)
        `uvm_field_int(strb, UVM_ALL_ON)
        `uvm_field_int(resp, UVM_ALL_ON)
    `uvm_object_utils_end

    function new(string name = "axi4l_txn");
        super.new(name);
    endfunction
endclass
