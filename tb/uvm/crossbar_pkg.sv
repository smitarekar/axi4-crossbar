`timescale 1ns / 1ps

// One package bundling every UVM class for the crossbar testbench.
// axi4l_addr_map (a plain function package, no UVM dependency) is
// compiled separately, before this one -- see sim/Makefile.
package crossbar_pkg;
    import uvm_pkg::*;
    `include "uvm_macros.svh"

    `include "axi4l_txn.sv"
    `include "axi4l_driver.sv"
    `include "axi4l_monitor.sv"
    `include "axi4l_agent.sv"
    `include "axi4l_seq.sv"
    `include "axi4l_scoreboard.sv"
    `include "axi4l_coverage.sv"
    `include "axi4l_env.sv"
    `include "axi4l_base_test.sv"
    `include "tests/smoke_test.sv"
endpackage
