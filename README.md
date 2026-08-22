# axi4-crossbar

![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)
![HDL: Verilog](https://img.shields.io/badge/HDL-Verilog-blue.svg)

A 2-master, 3-slave AXI4-Lite crossbar written in Verilog (a hardware
description language — code describing a digital circuit, not a
program that runs on a CPU). In plain terms: this is a circuit that
sits between two things that issue commands (masters) and three
things that respond to them (slaves), and lets any master reach any
slave over ARM's AXI4-Lite bus protocol, without every master needing
its own direct wire to every slave. Address decode routes each
transaction to the right slave, one round-robin arbiter per slave per
channel resolves what happens when two masters want the same slave in
the same clock cycle, and every address outside the mapped ranges gets
a defined `DECERR` (decode error) response instead of the bus hanging
forever. Every term above gets its own definition below before it's
used again.

<details>
<summary>For readers new to this</summary>

- **AXI4 / AXI4-Lite** — one of ARM's standard on-chip bus protocols
  (part of the same AMBA family as APB, used elsewhere in this
  portfolio, but built for much higher throughput). Full AXI4 supports
  bursts (many data transfers per request); AXI4-Lite is the
  simplified subset this repo implements — one transfer per request,
  still split into independent channels (below) for address, data,
  and response.
- **Master / Slave** — bus roles. A *master* initiates transactions
  (reads and writes); a *slave* responds to them. This repo has 2
  masters and 3 slaves, connected through the crossbar.
- **Crossbar** — what this repo actually builds: a circuit that
  connects several masters to several slaves so any master can reach
  any slave, without wiring every master directly to every slave. Its
  job is routing each transaction to the right slave, and deciding
  what happens when two masters want the same slave at once
  (arbitration, below).
- **Channel (AW / W / B / AR / R)** — AXI4 splits one transaction into
  independent channels, each with its own handshake: write address
  (AW), write data (W), write response (B), read address (AR), read
  response (R). Splitting them lets a master's address and data move
  independently and lets multiple transactions overlap in flight.
- **VALID/READY handshake** — the transfer mechanism on every channel:
  the sender asserts VALID when it has something to transfer, the
  receiver asserts READY when it can accept, and the transfer happens
  on whichever clock edge both are high at once.
- **Arbiter / arbitration / round-robin** — when two masters want the
  same slave in the same cycle, an *arbiter* decides who goes first.
  *Round-robin* is a fairness policy: whoever won last time loses
  priority next time, so no master can be starved by always losing to
  the same rival.
- **DECERR** — AXI4's standard "decode error" response: a defined way
  to tell a master "that address doesn't map to anything here"
  instead of leaving the bus hanging or returning garbage.
- **FSM (Finite State Machine)** — a circuit that's always in exactly
  one of a fixed set of named "states," moving between them on clock
  edges based on its inputs. Used throughout this design to track
  things like "who currently owns this slave."

This repo also has a real SystemVerilog UVM environment (a
standardized, automated way of testing a hardware design — see
[apb-uart-verification](https://github.com/smitarekar/apb-uart-verification)'s
README for a full UVM primer if that's new territory too).

</details>

| | |
|---|---|
| Tests | 316 plain-Verilog checks + 5 UVM scenarios, all passing |
| Topology | 2 masters, 3 slaves (AXI4-Lite), optional APB-UART bridge |
| Arbitration | round-robin; longest same-master streak under sustained contention = 1 (measured) |
| Back-to-back latency | 20ns / 2 cycles @ 10ns clock (measured, not assumed) |

## Contents

- [Architecture](#architecture)
- [Topology](#topology)
- [Address map](#address-map)
- [Optional: S2 through a real APB peripheral](#optional-s2-through-a-real-apb-peripheral)
- [Arbitration](#arbitration)
- [UVM environment](#uvm-environment)
- [Layout](#layout)
- [Building it](#building-it)
- [References](#references)
- [License](#license)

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

The big picture first, no channel names — what this circuit actually
does:

![The big picture: what the crossbar does](docs/diagrams/concept.svg)

Either master can reach any slave. The crossbar's whole job is making
that work without wiring every master directly to every slave: it
decides which slave each request is for, and when two masters want the
same slave at the same moment, it decides who goes first.

The detailed view below shows the real pieces (glossary above covers
every term used in it):

![Block diagram: 2 masters, the crossbar's internal per-slave arbitration, 3 slaves, optional APB-UART bridge](docs/diagrams/block_diagram.svg)

## Topology

2 AXI4-Lite masters (M0, M1), 3 AXI4-Lite slaves (S0, S1, S2), one crossbar
between them. 32-bit address, 32-bit data. AXI4-Lite has no ID signals (the
spec's own rationale: at most one outstanding transaction per master), so
the crossbar tracks "who owns this slave's in-flight write/read" with a
single register per slave per channel instead of an ID-indexed table.

Either master can reach any slave. Two masters targeting different slaves
in the same cycle both go through with no stalling — the crossbar only
has to arbitrate when both masters target the *same* slave in the same
cycle. See [Arbitration](#arbitration) below.

## Address map

| Slave | Base         | Size  | Range                       | What's there |
|-------|--------------|-------|------------------------------|---------------|
| S0    | `0x0000_0000` | 4 KB  | `0x0000_0000`-`0x0000_0FFF` | generic register/memory block |
| S1    | `0x0001_0000` | 4 KB  | `0x0001_0000`-`0x0001_0FFF` | generic register/memory block |
| S2    | `0x0002_0000` | 16 B  | `0x0002_0000`-`0x0002_000F` | APB-UART bridge (optional, see below) |
| --    | anything else | --    | --                            | DECERR |

S2's window is 16 bytes, not a round number, because it's sized to match
[`apb-uart`](https://github.com/smitarekar/apb-uart)'s real register map:
`apb_uart_top` decodes on `PADDR[3:2]`, 4 word registers, `0x0`/`0x4`/`0x8`/`0xC`
— `STATUS`/`TXDATA`/`RXDATA`/`BAUDDIV`. No point inventing a window size
when the real peripheral already defines one.

Any address that doesn't fall in S0, S1, or S2's range gets a `DECERR`
response on the B or R channel — not X-propagation (an "unknown" logic
value that can silently propagate through a design instead of
producing a defined answer), not a hang. The decoder has a defined
answer for every address in the 32-bit space, not just the mapped
ones.

## Optional: S2 through a real APB peripheral

`rtl/axil_to_apb_bridge.v` turns S2's generic AXI4-Lite slave port into an
APB3 master (APB, defined above, is a *different*, simpler ARM bus protocol
— this module translates between the two), so S2 can drive `apb-uart`'s
real `apb_uart_top` instead of a behavioral RAM stand-in
(`tb_axi4lite_crossbar.v` and the UVM environment both still use the RAM
model on S2 — the bridge is a separate, additional path, not a
replacement). One shared APB engine (`PSEL`/`PENABLE`/`PADDR` are
single-ported) serializes AXI write and read requests onto the bus; fixed
write-over-read priority when both are pending at once, since a single
UART register file behind one bridge has no real fairness requirement to
speak of.

Needs `apb-uart` cloned as a sibling of this repo:

```
cd ~/Developer/vlsi-portfolio   # or wherever both repos live
git clone https://github.com/smitarekar/apb-uart.git
cd axi4-crossbar/sim
make bridge
```

```
$ make bridge
...
APB_BRIDGE TB: PASS (6 checks)
```

Not part of `sim`/`unit` — this repo has to build standalone without
that dependency, so the bridge is its own `make bridge` target instead of
folded into the default build.

## Arbitration

Two independent arbiters per slave — one for the write path (AW+W+B,
`axil_write_slave_port.v`), one for the read path (AR+R,
`axil_read_slave_port.v`) — so a master's outstanding write and read can
target different slaves (or the same slave) without one blocking the
other. Only triggers when both masters target the *same* slave on the
*same* channel in the same cycle; traffic to different slaves never waits
on each other.

Each arbiter is `rr_arbiter2.v`: a rotating-priority bit that flips to
whoever *didn't* just win, so sustained simultaneous contention alternates
grants 1-0-1-0-... every single contested cycle rather than favoring one
side. `tb_rr_arbiter2.v` drives 40 straight cycles of dual contention and
checks the win sequence alternates exactly, not just that both eventually
get served.

The winner (`owner`, one register per slave per channel) is latched
(held steady in a register, not recomputed every cycle) for the whole
transaction — once granted, the crossbar ignores the other master's
requests to that slave until the owner's B (or R) response has gone
back to it. That's what makes "who does this response belong to"
answerable without an ID: at most one transaction per slave per
channel is ever in flight.

![Sequence/timing diagram: one contended write to S0, from both masters' request through arbitration to the slave response](docs/diagrams/sequence_diagram.svg)

<details>
<summary>The same-cycle-completion trap (a real RTL bug found and fixed)</summary>

A fresh grant, AW, and W (or AR) can all resolve within a single clock
edge: the arbiter's grant is valid combinationally (computed instantly
from current inputs, with no clock delay — as opposed to a *registered*
signal, which only updates on a clock edge and holds its value in
between) before the state register's *next* value exists, and if a
master's AWVALID/WVALID are already asserted and the slave is already
ready, the whole handshake can complete in the very cycle the grant is
decided. The first version of this arbiter didn't account for that:
the FSM's `IDLE` branch only reads `state`'s pre-edge value, so it
can't see a same-cycle AW/W completion that its own combinational
forwarding just caused — the transaction would appear to hang forever,
because the one cycle where the handshake was true was never sampled
by any clocked block, and by the next edge the master (having
correctly seen its request accepted) had already dropped VALID.

Fixed by deriving the "is something happening right now" signals
(`eff_active`, `eff_owner`, `eff_aw_done`/`eff_w_done` in
`axil_write_slave_port.v`; the mirror set in `axil_read_slave_port.v` and
`axil_decerr_responder.v`) from the arbiter's `grant0`/`grant1` directly
instead of from the state register, and having the `IDLE` branch itself
capture `aw_fire`/`w_fire` when they're true. All three modules that do
their own arbitration or accept-then-respond sequencing
(`axil_write_slave_port.v`, `axil_read_slave_port.v`,
`axil_decerr_responder.v`) needed this fix; `tb_axil_write_slave_port.v`,
`tb_axil_read_slave_port.v`, and `tb_axil_decerr_responder.v` all exercise
the fast (uncontested, immediately-ready) path specifically because it's
what triggers this.

Finding it took a second, related testbench bug seriously: a driver task
that sets VALID with a blocking assignment (Verilog's `=`, which takes
effect immediately, as opposed to a non-blocking assignment, `<=`,
which takes effect at the end of the current simulation time step)
immediately after `@(posedge clk)` races the DUT's own same-edge
clocked logic (undefined relative order), and a driver that checks
READY *after* consuming an edge
can miss a handshake that was only true *during* the cycle it straddles.
Every driver task in this repo's testbenches settles with `#1` before
touching stimulus, and checks READY/VALID before consuming the edge that
registers it, not after — see the header comment in
`tb_axil_write_slave_port.v` for the full reasoning.

</details>

### Measured, not assumed

`tb_axil_write_slave_port.v` measures the actual back-to-back gap between
two uncontested M0 writes to the same slave (driver never inserts an idle
cycle) instead of asserting a hand-typed latency number:

```
INFO: back-to-back M0 write-to-write gap = 20 ns (measured, not assumed)
```

20ns at a 10ns clock period is 2 cycles: one for the B response to land,
one for the next AW/W grant+accept — the minimum the FSM design allows,
confirmed by simulation rather than derived on paper and hoped for.

## UVM environment

Real SystemVerilog UVM (Accellera's `uvm-core`, class-based, not
`pyuvm` — see
[apb-uart-verification](https://github.com/smitarekar/apb-uart-verification)
for what UVM means if that's new), built against Verilator (a fast
open-source Verilog/SystemVerilog simulator, different from the Icarus
Verilog used for the plain-Verilog suite above) — see `tb/uvm_setup/`
for the three patches that takes. Agent per master (M0/M1: sequencer +
driver + monitor, the UVM roles defined in the glossary above), a
passive `axi4l_monitor` on each slave port (S0/S1/S2), a scoreboard
that independently predicts the expected slave from address
(`axi4l_addr_map`, a plain function — it doesn't trust the DUT's own
decoder to grade itself) and checks both routing and data integrity, and
a coverage collector (tracks which interesting scenarios were actually
exercised, not just which lines of code ran).

<details>
<summary>Two real bugs the UVM environment found that the plain-Verilog testbenches never hit</summary>

- **Reset gating.** `rr_arbiter2`'s `grant0`/`grant1` and
  `axil_decerr_responder`'s fresh-start signals were combinational
  functions of req/state alone, not gated on `rst`. Since `IDLE` is both
  the reset state and a normal operating state, a requester asserted
  during reset could get a combinational grant despite `rst` being held
  — the registered state that depends on it gets wiped by the next
  reset-holding edge, but a master that already saw the resulting READY
  go high has no way to know that and waits forever for a response that
  was never coming. The `tb/*.v` testbenches always drove stimulus a few
  cycles after deasserting reset; the UVM driver starts stimulating at
  time 0, exposing it immediately. Fixed by gating both at the source
  (`&& !rst`).
- **Monitor sampling edge.** A passive monitor watching `#1` after
  `posedge clk` is watching one step behind a driver that clears its own
  VALID with a non-blocking assignment right at the very edge it just
  got accepted on (no settling delay before the clear) — the crossbar's
  same-cycle-completion fast path (above) means accept-and-withdraw can
  happen entirely within one posedge's timestep, and `#1`-after-that-same-
  posedge is already too late to see it. Fixed by sampling at `negedge
  clk` instead (`axi4l_monitor.sv`) — mid-cycle, well after the driver's
  post-edge updates have settled and well before the next edge could
  change anything.

Also: Verilator doesn't support class-member covergroups (a
SystemVerilog construct for tracking functional coverage —
`` `uvm_analysis_imp_decl``-fed `covergroup`s get silently elided —
"Unsupported: covergroup coverpoint referencing enclosing class member"
— rather than erroring), so `axi4l_coverage.sv`'s functional coverage
is tracked with plain bins, not a SystemVerilog `covergroup`.

And a testbench-methodology lesson, not an RTL bug: the first attempt at
`contention_fairness_test`'s fairness check synchronized one write from
each master per round (first via bare `fork`, then via a shared
`uvm_event` to force both AWVALIDs into the same simulated instant) and
came out 100% skewed to one master every round, in a UVM/Verilator
process-scheduling way that didn't actually reflect the RTL (confirmed
by directly instrumenting `rr_arbiter2`, which showed perfect
alternation the whole time). Switched to sustained back-to-back bursts
from both masters instead — same technique `tb_rr_arbiter2.v` itself
uses — and measured the longest run of consecutive same-master grants
instead of a raw win count (which is a poor metric here: each master's
count is trivially bounded by how many requests it made, independent of
fairness). That streak comes out to exactly 1, matching the arbiter's
unit-level guarantee.

</details>

## Layout

```
rtl/       address decode, round-robin arbiter, per-slave write/read
           arbitration, DECERR responder, RAM slave models, the
           top-level crossbar, and the optional AXI4-Lite-to-APB bridge
tb/        plain-Verilog self-checking testbenches (no Python/SV needed)
tb/uvm/    real SystemVerilog UVM environment (Accellera uvm-core, not
           pyuvm) — agents, monitors, scoreboard, coverage, tests
tb/uvm_setup/  patches uvm-core needs to link against Verilator
sim/       Makefile for both the plain-Verilog suite and the UVM build
docs/      architecture diagrams
```

## Building it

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
[`tb/uvm_setup/`](tb/uvm_setup/) for what those patches are and why
Verilator needs them):

```
cd sim
make uvm TEST=smoke_test
make uvm TEST=single_master_test
make uvm TEST=contention_fairness_test
make uvm TEST=back_to_back_test
make uvm TEST=decerr_test
```

## References

Every link below was checked at the time this was written.

- [AMBA AXI Protocol Specification](https://developer.arm.com/documentation/ihi0022/latest/) —
  ARM's official specification for AXI4/AXI4-Lite, the protocol this
  crossbar implements.
- [AMBA APB Protocol Specification](https://developer.arm.com/documentation/ihi0024/latest/) —
  the protocol on the other side of the optional S2 bridge.
- [IEEE 1800.2-2020: IEEE Standard for Universal Verification Methodology Language Reference Manual](https://standards.ieee.org/ieee/1800.2/7567/) —
  the formal specification the UVM environment's structure follows.
- [Accellera uvm-core](https://github.com/accellera-official/uvm-core) —
  the reference UVM class library `tb/uvm_setup/` patches to build
  against Verilator.
- [Verilator](https://www.veripool.org/verilator/) — the simulator the
  UVM environment runs on.
- [Icarus Verilog](https://steveicarus.github.io/iverilog/) — the
  simulator the plain-Verilog testbenches run on.

## License

MIT — see [LICENSE](LICENSE).
