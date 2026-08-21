// Software mirror of rtl/axil_addr_decode.v's address ranges, so the
// scoreboard and coverage collector can independently predict which
// slave an address should land at instead of trusting the DUT's own
// decode to grade itself. Keep this in sync with docs/architecture.md's
// address map table (and axil_addr_decode.v) if either ever changes.
package axi4l_addr_map;
    typedef enum { SLAVE_S0, SLAVE_S1, SLAVE_S2, SLAVE_DECERR } slave_e;

    function automatic slave_e addr_to_slave(bit [31:0] addr);
        if (addr >= 32'h0000_0000 && addr <= 32'h0000_0FFF) return SLAVE_S0;
        if (addr >= 32'h0001_0000 && addr <= 32'h0001_0FFF) return SLAVE_S1;
        if (addr >= 32'h0002_0000 && addr <= 32'h0002_000F) return SLAVE_S2;
        return SLAVE_DECERR;
    endfunction
endpackage
