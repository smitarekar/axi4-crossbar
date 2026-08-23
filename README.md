# axi4-crossbar

![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)
![HDL: Verilog](https://img.shields.io/badge/HDL-Verilog-blue.svg)

A 2-master, 3-slave AXI4-Lite crossbar in Verilog: address decode
routes each transaction to the right slave, one round-robin arbiter
per slave per channel resolves contention when two masters want the
same slave in the same cycle, and every unmapped address gets a
defined `DECERR` response instead of a hang. Verified two ways: a
plain-Verilog self-checking testbench suite, and a real SystemVerilog
UVM environment (Accellera `uvm-core`, not `pyuvm`) on Verilator.

| | |
|---|---|
| Tests | 316 plain-Verilog checks + 5 UVM scenarios, all passing |
| Topology | 2 masters, 3 slaves (AXI4-Lite), optional APB-UART bridge |
| Arbitration | round-robin; longest same-master streak under sustained contention = 1 (measured) |
| Back-to-back latency | 20ns / 2 cycles @ 10ns clock (measured, not assumed) |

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

## Architecture

![axi4-crossbar topology](diagrams/block_diagram.svg)

Each master's AWADDR/ARADDR is decoded once (`axil_addr_decode`) into
a one-hot slave select or a `decerr` flag. Each slave gets its own
write-path and read-path arbiter (`axil_write_slave_port` /
`axil_read_slave_port`) that owns exactly one master's transaction at
a time; each master also gets its own `axil_decerr_responder` for
addresses that map to nothing. A master's final ready/response signals
are just the OR of all four sources (3 slave ports + 1 decerr
responder) -- safe specifically because `want`/`decerr` are mutually
exclusive by construction, so exactly one source ever drives a given
master.

AXI4-Lite has no ID signals (at most one outstanding transaction per
master, per the spec's own rationale), so the crossbar tracks "who
owns this slave's in-flight write/read" with a single `owner` register
per slave per channel instead of an ID-indexed table. Two masters
targeting different slaves in the same cycle both go through with no
stalling -- arbitration only triggers when both masters target the
*same* slave on the *same* channel in the same cycle.

## Address map

| Slave | Base | Size | Range | What's there |
|-------|------|------|-------|--------------|
| S0 | `0x0000_0000` | 4 KB | `0x0000_0000`-`0x0000_0FFF` | generic register/memory block (`axil_ram_slave`) |
| S1 | `0x0001_0000` | 4 KB | `0x0001_0000`-`0x0001_0FFF` | generic register/memory block (`axil_ram_slave`) |
| S2 | `0x0002_0000` | 16 B | `0x0002_0000`-`0x0002_000F` | `axil_ram_slave` by default, or [apb-uart](https://github.com/smitarekar/apb-uart) through the optional bridge |
| -- | anything else | -- | -- | `DECERR` |

S2's window is 16 bytes, not a round number, because it's sized to
match `apb-uart`'s real register map: `apb_uart_top` decodes on
`PADDR[3:2]`, 4 word registers -- `STATUS`/`TXDATA`/`RXDATA`/`BAUDDIV`
at `0x0`/`0x4`/`0x8`/`0xC`.

### Optional: S2 through a real APB peripheral

`rtl/axil_to_apb_bridge.v` turns S2's generic AXI4-Lite slave port into
an APB3 master, so S2 can drive `apb-uart`'s real `apb_uart_top`
instead of the behavioral `axil_ram_slave` stand-in (the RAM model is
still what `tb_axi4lite_crossbar.v` and the UVM environment use --
the bridge is a separate, additional path). One shared APB engine
(`PSEL`/`PENABLE`/`PADDR` are single-ported) serializes AXI write and
read requests onto the bus, with fixed write-over-read priority when
both are pending -- a single UART register file behind one bridge has
no real fairness requirement to speak of. `apb_uart_top` has no PSTRB
input, so every AXI write to S2 through the bridge is a full 32-bit
write regardless of WSTRB.

Needs `apb-uart` cloned as a sibling of this repo:

```
cd ~/Developer/vlsi-portfolio   # or wherever both repos live
git clone https://github.com/smitarekar/apb-uart.git
cd axi4-crossbar/sim
make bridge
```

Not part of `sim`/`unit` -- this repo has to build standalone without
that dependency, so the bridge is its own `make bridge` target.

## Arbitration

Two independent arbiters per slave -- one for the write path (AW+W+B),
one for the read path (AR+R) -- so a master's outstanding write and
read can target different slaves (or the same slave) without one
blocking the other. Each arbiter is `rr_arbiter2.v`: a rotating
priority bit that flips to whoever *didn't* just win, so sustained
simultaneous contention alternates grants 1-0-1-0-... every contested
cycle. The winner (`owner`) is latched for the whole transaction --
once granted, the crossbar ignores the other master's requests to that
slave until the owner's B (or R) response has gone back.

![One contended write to S0, cycle by cycle](diagrams/sequence_diagram.svg)

### A real RTL bug: same-cycle completion

A fresh grant, AW, and W (or AR) can all resolve within a single clock
edge -- the arbiter's grant is valid combinationally before the state
register's *next* value exists, and if a master's AWVALID/WVALID are
already asserted and the slave is already ready, the whole handshake
completes in the very cycle the grant is decided. The first version of
this arbiter didn't account for that: the FSM's `IDLE` branch only
read `state`'s pre-edge value, so it couldn't see a same-cycle AW/W
completion its own combinational forwarding just caused -- the
transaction would appear to hang forever, because the one cycle where
the handshake was true was never sampled by any clocked block.

Fixed by deriving the "is something happening right now" signals
(`eff_active`, `eff_owner`, `eff_aw_done`/`eff_w_done`) from the
arbiter's `grant0`/`grant1` directly instead of from the state
register, with the `IDLE` branch itself capturing `aw_fire`/`w_fire`
when true. All three modules that do their own arbitration or
accept-then-respond sequencing (`axil_write_slave_port.v`,
`axil_read_slave_port.v`, `axil_decerr_responder.v`) needed this fix;
their testbenches exercise the fast (uncontested, immediately-ready)
path specifically because it's what triggers this.

Finding it took a second, related testbench bug seriously: a driver
task that sets VALID with a blocking assignment immediately after
`@(posedge clk)` races the DUT's own same-edge clocked logic
(undefined relative order), and a driver that checks READY *after*
consuming an edge can miss a handshake that was only true *during* the
cycle it straddles. Every driver task in this repo's testbenches
settles with `#1` before touching stimulus, and checks READY/VALID
before consuming the edge that registers it.

### Measured, not assumed

`tb_axil_write_slave_port.v` measures the actual back-to-back gap
between two uncontested M0 writes to the same slave, instead of
asserting a hand-typed latency number:

```
INFO: back-to-back M0 write-to-write gap = 20 ns (measured, not assumed)
```

20ns at a 10ns clock period is 2 cycles: one for the B response to
land, one for the next AW/W grant+accept -- the minimum the FSM design
allows, confirmed by simulation rather than derived on paper.

## Module interface

| Module | Interface | What it does |
|---|---|---|
| `axil_addr_decode.v` | `addr -> sel[2:0], decerr`, comb | One-hot slave select from a 32-bit address; shared decode logic for AW and AR |
| `rr_arbiter2.v` | `req0,req1 -> grant0,grant1`, comb grant + registered priority | 2-requester round-robin; priority flips to the loser on every grant |
| `axil_write_slave_port.v` | 2x AXI4-Lite write slave in, 1x AXI4-Lite write master out, + `m{0,1}_want` | Arbitrates one slave's AW+W+B path between M0/M1 |
| `axil_read_slave_port.v` | 2x AXI4-Lite read slave in, 1x AXI4-Lite read master out, + `m{0,1}_want` | Arbitrates one slave's AR+R path between M0/M1 |
| `axil_decerr_responder.v` | 1x AXI4-Lite slave in, `aw_decerr`/`ar_decerr` | Per-master DECERR response for unmapped addresses |
| `axil_ram_slave.v` | AXI4-Lite slave, parameter `WORD_ADDR_BITS` | Word-addressed, WSTRB-respecting RAM; 1-cycle response latency (deliberately not zero-wait-state) |
| `axil_to_apb_bridge.v` | AXI4-Lite slave in, APB3 master out | Serializes AXI writes/reads onto a single-ported APB bus for S2's optional real-peripheral path |
| `axi4lite_crossbar.v` | 2x AXI4-Lite master port, 3x AXI4-Lite slave port | Top-level: wires decode, per-slave ports, and decerr responders together |

## UVM environment

Real SystemVerilog UVM (Accellera's `uvm-core`, class-based), built
against Verilator (5.x, `--timing`) -- see `tb/uvm_setup/` for the
three patches that takes. One agent per master (M0/M1: sequencer +
driver + monitor), a passive `axi4l_monitor` on each slave port
(S0/S1/S2), a scoreboard that independently predicts the expected
slave from address (`axi4l_addr_map`, a plain function -- it doesn't
trust the DUT's own decoder to grade itself) and checks both routing
and data integrity, and a coverage collector.

### Two real bugs the UVM environment found that the plain-Verilog testbenches never hit

- **Reset gating.** `rr_arbiter2`'s `grant0`/`grant1` and
  `axil_decerr_responder`'s fresh-start signals were combinational
  functions of req/state alone, not gated on `rst`. Since `IDLE` is
  both the reset state and a normal operating state, a requester
  asserted during reset could get a combinational grant despite `rst`
  being held -- the registered state that depends on it gets wiped by
  the next reset-holding edge, but a master that already saw READY go
  high has no way to know that and waits forever. The plain-Verilog
  testbenches always drove stimulus a few cycles after deasserting
  reset; the UVM driver starts at time 0, exposing it immediately.
  Fixed by gating both at the source (`&& !rst`).
- **Monitor sampling edge.** A passive monitor watching `#1` after
  `posedge clk` is one step behind a driver that clears its own VALID
  with a non-blocking assignment right at the edge it just got
  accepted on -- the same-cycle-completion fast path above means
  accept-and-withdraw can happen entirely within one posedge's
  timestep, and `#1`-after-that-same-posedge is already too late to
  see it. Fixed by sampling at `negedge clk` instead
  (`axi4l_monitor.sv`).

Also: Verilator doesn't support class-member covergroups (silently
elides them rather than erroring), so `axi4l_coverage.sv`'s functional
coverage is tracked with plain bins, not a SystemVerilog `covergroup`.

And a testbench-methodology lesson, not an RTL bug: the first attempt
at `contention_fairness_test`'s fairness check synchronized one write
from each master per round and came out 100% skewed to one master
every round -- a UVM/Verilator process-scheduling artifact that didn't
reflect the RTL (confirmed by directly instrumenting `rr_arbiter2`,
which showed perfect alternation the whole time). Switched to
sustained back-to-back bursts from both masters instead, and measured
the longest run of consecutive same-master grants rather than a raw
win count (a poor metric here, since each master's count is trivially
bounded by how many requests it made). That streak comes out to
exactly 1, matching the arbiter's unit-level guarantee.

## Layout

```
rtl/          address decode, round-robin arbiter, per-slave write/read
              arbitration, DECERR responder, RAM slave models, the
              top-level crossbar, and the optional AXI4-Lite-to-APB bridge
tb/           plain-Verilog self-checking testbenches (no Python/SV needed)
tb/uvm/       real SystemVerilog UVM environment (Accellera uvm-core, not
              pyuvm) -- agents, monitors, scoreboard, coverage, tests
tb/uvm_setup/ patches uvm-core needs to link against Verilator
sim/          Makefile for both the plain-Verilog suite and the UVM build
diagrams/     block diagram + arbitration timing diagram (SVG + generators)
```

## Building and simulating

Three independent build paths, depending on what you want to run:

```mermaid
flowchart TD
    A[cd sim] --> B{make target}
    B -->|make sim| C[Icarus Verilog only]
    B -->|make bridge| D[needs apb-uart cloned as a sibling repo]
    B -->|make uvm TEST=...| E[needs Verilator 5.x + a C++ toolchain]
    E --> F[first run: clones + patches Accellera uvm-core automatically]
```

The plain-Verilog suite needs only [Icarus Verilog](https://steveicarus.github.io/iverilog/):

```
cd sim
make sim
```

The UVM environment needs [Verilator](https://www.veripool.org/verilator/)
(5.x, built with `--timing`) and a C++ toolchain; `make uvm` clones and
patches Accellera's `uvm-core` automatically the first time (see
[`tb/uvm_setup/`](tb/uvm_setup/) for what those patches are and why):

```
cd sim
make uvm TEST=smoke_test
make uvm TEST=single_master_test
make uvm TEST=contention_fairness_test
make uvm TEST=back_to_back_test
make uvm TEST=decerr_test
```

## Verification approach

Two independent layers, deliberately not sharing infrastructure: the
plain-Verilog suite (`tb/*.v`, 316 checks across per-module
testbenches plus a full crossbar integration test) is fast, needs only
Icarus Verilog, and is what caught the same-cycle-completion bug
above. The UVM environment (`tb/uvm/`, 5 scenarios) is slower to build
but structurally independent -- its scoreboard predicts expected
routing from address decode logic re-implemented in `axi4l_addr_map`,
not by trusting the DUT -- and it caught two real bugs (reset gating,
monitor sampling edge) that the plain-Verilog suite's later-stimulus,
`#1`-settled testbenches structurally couldn't have hit.

## Limitations / next steps

- AXI4-Lite only -- no burst support (full AXI4's AW/AR would carry
  `LEN`/`SIZE`/`BURST`), consistent with AXI4-Lite's one-transfer-per-request
  scope.
- 2 masters, 3 slaves is fixed, not parameterized -- extending the
  topology means adding more per-slave port instances and OR-reduce
  terms by hand in `axi4lite_crossbar.v`, not changing a parameter.
- `axil_to_apb_bridge.v`'s fixed write-over-read priority is fine for
  one UART register file behind one bridge; it would need real
  fairness if that bridge ever sat in front of something contention-heavy.

## References

- [AMBA AXI Protocol Specification](https://developer.arm.com/documentation/ihi0022/latest/)
- [AMBA APB Protocol Specification](https://developer.arm.com/documentation/ihi0024/latest/)
- [IEEE 1800.2-2020: IEEE Standard for Universal Verification Methodology Language Reference Manual](https://standards.ieee.org/ieee/1800.2/7567/)
- [Accellera uvm-core](https://github.com/accellera-official/uvm-core)
- [Verilator](https://www.veripool.org/verilator/)
- [Icarus Verilog](https://steveicarus.github.io/iverilog/)

## License

MIT -- see [LICENSE](LICENSE).
