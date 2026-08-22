# axi4-crossbar

A 2-master, 3-slave AXI4-Lite crossbar in Verilog: address decode routes
each transaction to the right slave, one round-robin arbiter per slave
per channel (write, read) resolves same-cycle contention, and every
address outside the mapped ranges gets a `DECERR` response instead of a
hang. See [`docs/architecture.md`](docs/architecture.md) for the
topology, the full address map, the arbitration policy, and the bugs
that turned up building it.

```
$ cd sim && make sim
...
ADDR_DECODE TB: PASS (12 checks)
RR_ARBITER2 TB: PASS (130 checks)
WRITE_SLAVE_PORT TB: PASS (17 checks)
READ_SLAVE_PORT TB: PASS (16 checks)
DECERR_RESPONDER TB: PASS (10 checks)
CROSSBAR TB: PASS (131 checks)
```

```
$ cd sim && make uvm TEST=contention_fairness_test
...
UVM_INFO ... [FAIR] 50-txn burst per master under sustained contention:
  M0 granted 51 times, M1 granted 50 times, longest consecutive
  same-master streak = 1
UVM_INFO ... [SB] scoreboard: 101 passed, 0 failed
```

## Layout

```
rtl/       address decode, round-robin arbiter, per-slave write/read
           arbitration, DECERR responder, RAM slave models, the
           top-level crossbar, and the optional AXI4-Lite-to-APB bridge
tb/        plain-Verilog self-checking testbenches (no Python/SV needed)
tb/uvm/    real SystemVerilog UVM environment (Accellera uvm-core, not
           pyuvm) -- agents, monitors, scoreboard, coverage, tests
tb/uvm_setup/  patches uvm-core needs to link against Verilator
sim/       Makefile for both the plain-Verilog suite and the UVM build
docs/      architecture notes, address map, block + timing diagrams
```

## Building it

The plain-Verilog suite needs only [Icarus Verilog](http://iverilog.icarus.com/):

```
cd sim
make sim
```

The optional AXI4-Lite-to-APB bridge (step 5 -- S2 driving a real UART
peripheral instead of a behavioral stand-in) needs
[`apb-uart`](https://github.com/smitarekar/apb-uart) cloned as a sibling
of this repo:

```
cd ~/Developer/vlsi-portfolio   # or wherever both repos live
git clone https://github.com/smitarekar/apb-uart.git
cd axi4-crossbar/sim
make bridge
```

The UVM environment needs [Verilator](https://www.veripool.org/verilator/)
(5.x, built with `--timing`) and a C++ toolchain; `make uvm` clones and
patches Accellera's `uvm-core` automatically the first time (see
[`tb/uvm_setup/`](tb/uvm_setup/) and
[`docs/architecture.md`](docs/architecture.md) for what those patches
are and why Verilator needs them):

```
cd sim
make uvm TEST=smoke_test
make uvm TEST=single_master_test
make uvm TEST=contention_fairness_test
make uvm TEST=back_to_back_test
make uvm TEST=decerr_test
```

## License

MIT -- see [LICENSE](LICENSE).
