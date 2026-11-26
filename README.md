![axi4-crossbar](diagrams/banner.svg)

![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)
![HDL: Verilog](https://img.shields.io/badge/HDL-Verilog-blue.svg)
![UVM: Accellera](https://img.shields.io/badge/UVM-Accellera%202020.3.1-6f42c1.svg)
![Sim: Icarus + Verilator](https://img.shields.io/badge/sim-Icarus%20%2B%20Verilator-555.svg)

# axi4-crossbar

A 2-master, 3-slave AXI4-Lite crossbar in Verilog. Address decode routes each
transaction to the right slave, one round-robin arbiter per slave per channel
resolves contention when both masters want the same slave in the same cycle, and
every unmapped address gets a defined `DECERR` response rather than a hang.

Verified two independent ways: a plain-Verilog self-checking suite, and a real
SystemVerilog UVM environment on Verilator using Accellera's `uvm-core` rather than
pyuvm. Between them they found three bugs, two in the RTL and one in the testbench
monitor, and the two layers found different ones, which is the point.

## At a glance

| | |
|---|---|
| Tests | 316 plain-Verilog checks across 6 testbenches, plus 5 UVM scenarios |
| Methodology | directed Verilog, plus class-based SystemVerilog UVM |
| Checking | UVM scoreboard predicting routing from an independent address map |
| Reference | `tb/uvm/axi4l_addr_map.sv`, re-implemented rather than reusing the DUT decoder |
| Bugs found | 3: 2 in RTL, 1 in the testbench monitor, plus 2 testbench-methodology faults worth reading |
| Functional coverage | 16 procedural bins, reported per test; no suite-wide union |
| Formal | AXI4-Lite handshake rules on all 10 interfaces the crossbar drives, plus no response without a request, proved unbounded with SymbiYosys (ABC PDR); 4/4 planted bugs make the proof fail |
| Arbitration | round-robin; longest same-master streak under sustained contention is 1, measured |
| Back-to-back latency | 20 ns, 2 cycles at a 10 ns clock, measured |
| Toolchain | Icarus Verilog 13.0, Verilator 5.050, Accellera uvm-core 2020.3.1 |

```
$ make -C sim sim
...
ADDR_DECODE TB: PASS (12 checks)
RR_ARBITER2 TB: PASS (130 checks)
WRITE_SLAVE_PORT TB: PASS (17 checks)
READ_SLAVE_PORT TB: PASS (16 checks)
DECERR_RESPONDER TB: PASS (10 checks)
CROSSBAR TB: PASS (131 checks)
```

```
$ make -C sim uvm TEST=contention_fairness_test
...
UVM_INFO ... [FAIR] 50-txn burst per master under sustained contention:
  M0 granted 51 times, M1 granted 50 times, longest consecutive
  same-master streak = 1
UVM_INFO ... [SB] scoreboard: 101 passed, 0 failed
```

## Why this is hard

An interconnect has no interesting arithmetic. Every bug in it is a timing or
ownership bug, and both classes share an unpleasant property: the failure is a
transaction that never completes, on a bus where nothing times out.

Three things have to hold simultaneously. Exactly one source must drive each
master's response signals, or the bus is corrupt. Ownership of a slave must persist
for a whole transaction, or two masters interleave into one. And a handshake that
completes in the same cycle it was granted must still be observed, because AXI
handshakes are single-cycle and nothing repeats them.

That last one is the trap. A grant is combinational, so a fresh grant, an AW and a W
can all resolve within one clock edge. If the logic that records "a transfer
happened" only looks at registered state, the one cycle where the handshake was true
is never sampled, and the transaction hangs forever with every signal looking
reasonable.

## How it works

```mermaid
flowchart LR
  m0["M0<br/>AXI4-Lite master"] --> dec0["axil_addr_decode<br/>one-hot sel or decerr"]
  m1["M1<br/>AXI4-Lite master"] --> dec1["axil_addr_decode"]
  dec0 --> wp["axil_write_slave_port<br/>per slave, AW+W+B"]
  dec1 --> wp
  dec0 --> rp["axil_read_slave_port<br/>per slave, AR+R"]
  dec1 --> rp
  wp --> s["axil_ram_slave x3<br/>or the APB bridge on S2"]
  rp --> s
  dec0 --> de["axil_decerr_responder<br/>per master"]
  dec1 --> de

  classDef external fill:#fde68a,stroke:#64748b,stroke-width:1px,color:#1a1a1a
  classDef input fill:#bfdbfe,stroke:#64748b,stroke-width:1px,color:#1a1a1a
  classDef process fill:#c7d2fe,stroke:#64748b,stroke-width:1px,color:#1a1a1a
  classDef storage fill:#99f6e4,stroke:#64748b,stroke-width:1px,color:#1a1a1a
  classDef risk fill:#fecaca,stroke:#64748b,stroke-width:1px,color:#1a1a1a

  class m0,m1 external
  class dec0,dec1 input
  class wp,rp process
  class s storage
  class de risk
```

![axi4-crossbar topology](diagrams/block_diagram.svg)

Each master's `AWADDR` and `ARADDR` are decoded once into a one-hot slave select or
a `decerr` flag. Each slave gets its own write-path and read-path arbiter, each
owning exactly one master's transaction at a time, and each master gets its own
`axil_decerr_responder` for addresses that map to nothing.

A master's final ready and response signals are the OR of all four sources, three
slave ports and one decerr responder. That is safe specifically because `want` and
`decerr` are mutually exclusive by construction, so exactly one source ever drives a
given master.

AXI4-Lite has no ID signals, since the spec's own rationale allows at most one
outstanding transaction per master. So the crossbar tracks who owns a slave's
in-flight transaction with a single `owner` register per slave per channel rather
than an ID-indexed table. Two masters targeting different slaves in the same cycle
both proceed with no stalling; arbitration only triggers when both target the same
slave on the same channel in the same cycle.

## Address map

```text
 0x0000_0000  +--------------------------------+
              |  S0   axil_ram_slave     4 KB  |
 0x0000_1000  +--------------------------------+
              |         unmapped -> DECERR     |
 0x0001_0000  +--------------------------------+
              |  S1   axil_ram_slave     4 KB  |
 0x0001_1000  +--------------------------------+
              |         unmapped -> DECERR     |
 0x0002_0000  +--------------------------------+
              |  S2   RAM, or apb-uart   16 B  |
 0x0002_0010  +--------------------------------+
              |         unmapped -> DECERR     |
 0xFFFF_FFFF  +--------------------------------+
```

| Slave | Base | Size | What is there |
|---|---|---|---|
| S0 | `0x0000_0000` | 4 KB | generic register or memory block, `axil_ram_slave` |
| S1 | `0x0001_0000` | 4 KB | generic register or memory block, `axil_ram_slave` |
| S2 | `0x0002_0000` | 16 B | `axil_ram_slave` by default, or [apb-uart](https://github.com/smitarekar/apb-uart) through the optional bridge |
| -- | anything else | -- | `DECERR` |

S2's window is 16 bytes rather than a round number because it is sized to match
`apb-uart`'s real register map: `apb_uart_top` decodes on `PADDR[3:2]`, four word
registers at `0x0`, `0x4`, `0x8` and `0xC`.

### Optional: S2 through a real APB peripheral

`rtl/axil_to_apb_bridge.v` turns S2's generic AXI4-Lite slave port into an APB3
master, so S2 can drive `apb_uart_top` instead of the behavioural `axil_ram_slave`
stand-in. The RAM model is still what the integration testbench and the UVM
environment use; the bridge is a separate, additional path.

One shared APB engine serialises AXI write and read requests onto the bus, since
`PSEL`, `PENABLE` and `PADDR` are single-ported, with fixed write-over-read priority
when both are pending. `apb_uart_top` has no `PSTRB` input, so every AXI write to S2
through the bridge is a full 32-bit write regardless of `WSTRB`.

```sh
cd ~/Developer/vlsi-portfolio
git clone https://github.com/smitarekar/apb-uart.git
make -C axi4-crossbar/sim bridge
```

It is deliberately not part of `make sim`: this repo has to build standalone without
that dependency.

## Arbitration

Two independent arbiters per slave, one for the write path and one for the read
path, so a master's outstanding write and read can target different slaves without
one blocking the other.

Each is `rr_arbiter2.v`: a rotating priority bit that flips to whoever did not just
win, so sustained contention alternates grants every contested cycle. The winner is
latched as `owner` for the whole transaction, and the crossbar ignores the other
master's requests to that slave until the owner's B or R response has returned.

![One contended write to S0, cycle by cycle](diagrams/sequence_diagram.svg)

### Measured, not assumed

`tb_axil_write_slave_port.v` measures the real back-to-back gap between two
uncontested M0 writes rather than asserting a hand-typed number:

```
INFO: back-to-back M0 write-to-write gap = 20 ns (measured, not assumed)
```

20 ns at a 10 ns clock is 2 cycles: one for the B response to land, one for the next
AW and W grant and accept. That is the minimum the FSM design allows, confirmed by
simulation rather than derived on paper.

## Verification

```mermaid
flowchart LR
  vlog["6 plain-Verilog testbenches<br/>316 checks, Icarus"] --> bug1["found: same-cycle completion"]
  uvm["UVM environment<br/>2 agents, 3 monitors, scoreboard"] --> bug2["found: reset gating"]
  uvm --> bug3["found: monitor sampling edge"]
  map["axi4l_addr_map.sv<br/>independent route predictor"] --> sb["scoreboard"]
  uvm --> sb

  classDef input fill:#bfdbfe,stroke:#64748b,stroke-width:1px,color:#1a1a1a
  classDef process fill:#c7d2fe,stroke:#64748b,stroke-width:1px,color:#1a1a1a
  classDef risk fill:#fecaca,stroke:#64748b,stroke-width:1px,color:#1a1a1a

  class vlog,map input
  class uvm process
  class bug1,bug2,bug3,sb risk
```

Two layers that deliberately do not share infrastructure.

**The plain-Verilog suite** is six self-checking testbenches, 316 checks, needing
only Icarus Verilog. Fast, and it is what caught the same-cycle-completion bug.

**The UVM environment** is real class-based SystemVerilog UVM against Accellera's
`uvm-core`, built with Verilator 5.x and `--timing`. One agent per master with
sequencer, driver and monitor; a passive monitor on each of the three slave ports; a
scoreboard; and a coverage collector. `tb/uvm_setup/` holds the three patches
`uvm-core` needs to link against Verilator.

The scoreboard predicts the expected slave from `axi4l_addr_map.sv`, a plain
function re-implementing the address decode. It does not ask the DUT's own decoder
to grade itself, which is the only reason a routing check means anything.

### Three bugs (two RTL, one testbench), and which layer found each

**Same-cycle completion**, found by the plain-Verilog suite. A fresh grant, AW and W
can all resolve within one clock edge: the arbiter's grant is valid combinationally
before the state register's next value exists, so if a master's `AWVALID` and
`WVALID` are already asserted and the slave is already ready, the whole handshake
completes in the cycle the grant is decided.

The first arbiter did not account for it. The FSM's `IDLE` branch read only
`state`'s pre-edge value, so it could not see a same-cycle completion its own
combinational forwarding had just caused. The transaction appeared to hang forever,
because the one cycle in which the handshake was true was never sampled by any
clocked block.

Fixed by deriving `eff_active`, `eff_owner`, `eff_aw_done` and `eff_w_done` from the
arbiter's `grant0` and `grant1` directly rather than from the state register, with
the `IDLE` branch capturing `aw_fire` and `w_fire` when true. All three modules that
arbitrate or sequence accept-then-respond needed the same fix.

**Reset gating**, found by UVM. `rr_arbiter2`'s grants and
`axil_decerr_responder`'s fresh-start signals were combinational functions of
request and state alone, not gated on `rst`. Since `IDLE` is both the reset state
and a normal operating state, a requester asserting during reset could receive a
combinational grant despite reset being held. The registered state gets wiped by the
next reset-holding edge, but a master that already saw `READY` go high has no way to
know and waits forever.

The plain-Verilog testbenches always drove stimulus a few cycles after deasserting
reset. The UVM driver starts at time zero, which exposed it immediately. Fixed by
gating both at the source with `&& !rst`.

**Monitor sampling edge**, a testbench bug rather than an RTL one, found by UVM. A passive monitor sampling `#1` after
`posedge clk` is one step behind a driver that clears its own `VALID` with a
nonblocking assignment at the edge it was accepted on. The same-cycle-completion
path above means accept-and-withdraw can happen entirely within one posedge's
timestep, and `#1` after that posedge is already too late. Fixed by sampling at
`negedge clk` in `axi4l_monitor.sv`.

That the two layers found different bugs is the argument for having both. Neither
was capable of finding the other's.

### Two testbench faults worth the same attention

**Driver races.** A driver task setting `VALID` with a blocking assignment
immediately after `@(posedge clk)` races the DUT's own same-edge clocked logic, with
undefined relative order. A driver that checks `READY` *after* consuming an edge can
miss a handshake that was only true during the cycle it straddles. Every driver task
in this repo now settles with `#1` before touching stimulus, and checks `READY` and
`VALID` before consuming the edge that registers them.

**A fairness metric that measured the testbench.** The first
`contention_fairness_test` synchronised one write from each master per round and came
out 100% skewed to one master every round. That was a UVM and Verilator
process-scheduling artifact, not RTL behaviour, confirmed by instrumenting
`rr_arbiter2` directly and seeing perfect alternation throughout.

Rewritten to use sustained back-to-back bursts from both masters, and to measure the
longest run of consecutive same-master grants rather than a raw win count -- a poor
metric here, since each master's count is trivially bounded by how many requests it
made. The streak comes out to exactly 1, matching the arbiter's unit-level
guarantee.

### Coverage, and what it is not

`tb/uvm/axi4l_coverage.sv` tracks functional coverage in **16 plain procedural
bins, not a SystemVerilog covergroup**. That is deliberate and documented in the
file: Verilator silently elides class-member covergroups rather than erroring, so a
`covergroup` there would report 0% forever without ever saying why.

Two consequences worth stating rather than glossing:

- **There are no covergroups and no coverpoints in this repository.** Protocol
  legality is checked in simulation by the drivers and the scoreboard, and proved
  formally in `formal/` (see [Formal proof](#formal-proof)).
- **Coverage is per test, with no union across the suite.** Each UVM test runs as a
  separate process, so the harness reports 1, 6, 2, 3 and 2 bins hit for the five
  tests respectively. There is no merged total, and none is claimed.

Every UVM run also emits a warning that the 8,176 KiB process stack may be too
small. All five tests complete with zero UVM warnings, errors or fatals in the
report summary after it.

## Design decisions

**One `owner` register per slave per channel, not an ID table.** AXI4-Lite permits
at most one outstanding transaction per master, so an ID-indexed table would be
modelling a capability the protocol does not have. Rejected alternative: full AXI4
with IDs, which is a different and much larger design.

**Separate write and read arbiters per slave.** Rejected alternative: one arbiter
per slave covering both channels, which is smaller and makes a master's outstanding
read block its outstanding write for no protocol reason.

**OR-reducing four response sources per master.** Safe only because `want` and
`decerr` are mutually exclusive by construction. Rejected alternative: an explicit
mux, which needs a select signal that is exactly the mutual exclusion already
guaranteed, and hides the invariant instead of relying on it.

**A scoreboard that re-implements address decode.** Rejected alternative: importing
the DUT's decoder into the scoreboard, which produces a check that agrees with the
design by construction.

**Two verification layers that share nothing.** Expensive and duplicative, and it is
the reason three bugs were found rather than one. Rejected alternative: a single
environment, which would have had exactly one set of structural blind spots.

**Procedural coverage bins over covergroups.** Forced by the simulator, documented
in the source, and reported honestly rather than dressed up.

## Interface reference

| Module | Interface | What it does |
|---|---|---|
| `axil_addr_decode.v` | `addr -> sel[2:0], decerr`, comb | One-hot slave select from a 32-bit address, shared by AW and AR |
| `rr_arbiter2.v` | `req0, req1 -> grant0, grant1` | 2-requester round-robin; priority flips to the loser on every grant |
| `axil_write_slave_port.v` | 2x write slave in, 1x write master out, `m{0,1}_want` | Arbitrates one slave's AW, W and B path |
| `axil_read_slave_port.v` | 2x read slave in, 1x read master out, `m{0,1}_want` | Arbitrates one slave's AR and R path |
| `axil_decerr_responder.v` | 1x slave in, `aw_decerr`, `ar_decerr` | Per-master DECERR for unmapped addresses |
| `axil_ram_slave.v` | AXI4-Lite slave, parameter `WORD_ADDR_BITS` | Word-addressed, WSTRB-respecting RAM, 1-cycle response, deliberately not zero-wait |
| `axil_to_apb_bridge.v` | AXI4-Lite slave in, APB3 master out | Serialises AXI onto a single-ported APB bus for S2 |
| `axi4lite_crossbar.v` | 2x master port, 3x slave port | Top level, wiring decode, per-slave ports and decerr responders |

## Formal proof

`formal/crossbar_formal.sv` wraps the crossbar with both managers and all three
subordinates as free inputs. They are assumed to follow AXI4-Lite (VALID held until
READY, payload stable while waiting, one transaction outstanding per channel,
responses only to accepted requests). Under those assumptions SymbiYosys with ABC's
PDR engine proves, for every reachable state:

1. on the six subordinate-side request channels and the four manager-side response
   channels, VALID stays high and the payload stays stable until READY
2. a manager never sees `BVALID` without an accepted AW and W, or `RVALID` without an
   accepted AR

The proof takes about 75 seconds. To show it is not vacuous, `formal/mutants.py`
plants four bugs one at a time and each one makes it fail:

| Planted bug | Proof |
|---|---|
| B response routed to the wrong manager | fails |
| AW address taken from the other manager | fails |
| AWVALID dropped once the W beat is done | fails |
| R valid not gated on the owner | fails |

```sh
cd formal && sby -f crossbar.sby       # needs yosys, yosys-abc and sby
python3 formal/mutants.py              # from the repo root
```

## Build and run

Three independent paths.

```mermaid
flowchart TD
  a["cd sim"] --> b{"make target"}
  b -->|"make sim"| c["Icarus Verilog only"]
  b -->|"make bridge"| d["needs apb-uart cloned as a sibling"]
  b -->|"make uvm TEST=..."| e["needs Verilator 5.x and a C++ toolchain"]
  e --> f["first run clones and patches uvm-core"]

  classDef input fill:#bfdbfe,stroke:#64748b,stroke-width:1px,color:#1a1a1a
  classDef process fill:#c7d2fe,stroke:#64748b,stroke-width:1px,color:#1a1a1a
  classDef neutral fill:#e2e8f0,stroke:#64748b,stroke-width:1px,color:#1a1a1a

  class a,b input
  class c,d,e process
  class f neutral
```

```sh
make -C sim sim                              # Icarus only

make -C sim uvm TEST=smoke_test              # Verilator + uvm-core
make -C sim uvm TEST=single_master_test
make -C sim uvm TEST=contention_fairness_test
make -C sim uvm TEST=back_to_back_test
make -C sim uvm TEST=decerr_test
```

`make uvm` clones and patches Accellera's `uvm-core` automatically the first time.
See [`tb/uvm_setup/`](tb/uvm_setup/) for what those patches are and why.

## Repository layout

```text
.
|-- rtl/           decode, arbiter, slave ports, DECERR, RAM, bridge, top
|-- tb/            plain-Verilog self-checking testbenches
|-- tb/uvm/        SystemVerilog UVM: agents, monitors, scoreboard
|-- tb/uvm_setup/  patches uvm-core needs to link against Verilator
|-- sim/           Makefile for both the Verilog suite and the UVM build
|-- diagrams/      banner, block diagram, sequence diagram, and generators
|-- LICENSE
'-- README.md
```

## Limitations and next steps

- **Formal covers handshakes and response routing, not data.** `formal/` proves VALID
  is held until READY with stable payload on every interface the crossbar drives,
  and that no manager gets a response it has no request outstanding for. It does
  not prove write data reaches the right subordinate; a data-tracking property is
  the next step. Verilator 5.052 and later also support class-member covergroups,
  which would remove the reason for the procedural bins.
- **No covergroups, and no suite-wide coverage union.** Forced by Verilator for the
  first, and by per-test processes for the second. Merging coverage across runs
  would need a database the current flow does not write.
- AXI4-Lite only. No bursts, consistent with the protocol's one-transfer-per-request
  scope.
- 2 masters and 3 slaves is fixed, not parameterised. Extending the topology means
  adding port instances and OR-reduce terms by hand.
- `axil_to_apb_bridge.v`'s fixed write-over-read priority is fine for one UART
  register file, and would need real fairness in front of anything contention-heavy.
- Every UVM run warns about an 8,176 KiB process stack. Harmless so far, and worth
  resolving rather than tolerating.

## References

- [AMBA AXI Protocol Specification](https://developer.arm.com/documentation/ihi0022/latest/)
- [AMBA APB Protocol Specification](https://developer.arm.com/documentation/ihi0024/latest/)
- [IEEE 1800.2-2020, Universal Verification Methodology Language Reference Manual](https://standards.ieee.org/ieee/1800.2/7567/)
- [Accellera uvm-core](https://github.com/accellera-official/uvm-core)
- [Verilator](https://www.veripool.org/verilator/)
- [Icarus Verilog](https://steveicarus.github.io/iverilog/)
- [apb-uart](https://github.com/smitarekar/apb-uart) -- the real peripheral behind S2's optional bridge path

## License

MIT -- see [LICENSE](LICENSE).
