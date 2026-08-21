# Architecture

## Topology

2 AXI4-Lite masters (M0, M1), 3 AXI4-Lite slaves (S0, S1, S2), one crossbar
between them. 32-bit address, 32-bit data. AXI4-Lite has no ID signals (the
spec's own rationale: at most one outstanding transaction per master), so
the crossbar tracks "who owns this slave's in-flight write/read" with a
single register per slave per channel instead of an ID-indexed table.

Either master can reach any slave. Two masters targeting different slaves
in the same cycle both go through with no stalling -- the crossbar only
has to arbitrate when both masters target the *same* slave in the same
cycle. See "Arbitration" below.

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
-- `STATUS`/`TXDATA`/`RXDATA`/`BAUDDIV`. No point inventing a window size
when the real peripheral already defines one.

## Optional: S2 through a real APB peripheral

`rtl/axil_to_apb_bridge.v` turns S2's generic AXI4-Lite slave port into an
APB3 master, so S2 can drive `apb-uart`'s real `apb_uart_top` instead of a
behavioral RAM stand-in (`tb_axi4lite_crossbar.v` and the UVM environment
both still use the RAM model on S2 -- the bridge is a separate,
additional path, not a replacement). One shared APB engine (`PSEL`/
`PENABLE`/`PADDR` are single-ported) serializes AXI write and read
requests onto the bus; fixed write-over-read priority when both are
pending at once, since a single UART register file behind one bridge has
no real fairness requirement to speak of.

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

Not part of `sim`/`unit` -- this repo has to build standalone without
that dependency, so the bridge is its own `make bridge` target instead of
folded into the default build.

Any address that doesn't fall in S0, S1, or S2's range gets a `DECERR`
response on the B or R channel -- not X-propagation, not a hang. The
decoder has a defined answer for every address in the 32-bit space, not
just the mapped ones.

## Arbitration

Two independent arbiters per slave -- one for the write path (AW+W+B,
`axil_write_slave_port.v`), one for the read path (AR+R,
`axil_read_slave_port.v`) -- so a master's outstanding write and read can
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

The winner (`owner`, one register per slave per channel) is latched for
the whole transaction -- once granted, the crossbar ignores the other
master's requests to that slave until the owner's B (or R) response has
gone back to it. That's what makes "who does this response belong to"
answerable without an ID: at most one transaction per slave per channel
is ever in flight.

### The same-cycle-completion trap

A fresh grant, AW, and W (or AR) can all resolve within a single clock
edge: the arbiter's grant is valid combinationally before the state
register's *next* value exists, and if a master's AWVALID/WVALID are
already asserted and the slave is already ready, the whole handshake can
complete in the very cycle the grant is decided. The first version of
this arbiter didn't account for that: the FSM's `IDLE` branch only reads
`state`'s pre-edge value, so it can't see a same-cycle AW/W completion
that its own combinational forwarding just caused -- the transaction would
appear to hang forever, because the one cycle where the handshake was
true was never sampled by any clocked block, and by the next edge the
master (having correctly seen its request accepted) had already dropped
VALID.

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
that sets VALID with a blocking assignment immediately after
`@(posedge clk)` races the DUT's own same-edge clocked logic (undefined
relative order), and a driver that checks READY *after* consuming an edge
can miss a handshake that was only true *during* the cycle it straddles.
Every driver task in this repo's testbenches settles with `#1` before
touching stimulus, and checks READY/VALID before consuming the edge that
registers it, not after -- see the header comment in
`tb_axil_write_slave_port.v` for the full reasoning.

### Measured, not assumed

`tb_axil_write_slave_port.v` measures the actual back-to-back gap between
two uncontested M0 writes to the same slave (driver never inserts an idle
cycle) instead of asserting a hand-typed latency number:

```
INFO: back-to-back M0 write-to-write gap = 20 ns (measured, not assumed)
```

20ns at a 10ns clock period is 2 cycles: one for the B response to land,
one for the next AW/W grant+accept -- the minimum the FSM design allows,
confirmed by simulation rather than derived on paper and hoped for.
