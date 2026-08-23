import sys
sys.path.insert(0, str(__import__("pathlib").Path(__file__).resolve().parent))
from svgdiagram import Diagram

d = Diagram(1720, 950, "axi4-crossbar: 2-master, 3-slave AXI4-Lite topology",
            "one address decode per master per channel; one independent arbiter per slave per channel")

m0 = d.box(40, 160, 140, 100, "M0", "blue", fontsize=13, bold=True)
m1 = d.box(40, 590, 140, 100, "M1", "blue", fontsize=13, bold=True)

decerr0 = d.box(250, 90, 190, 70, "axil_decerr_responder\n(M0, unmapped addr)", "red", fontsize=9)
dec0 = d.box(250, 200, 190, 80, "axil_addr_decode\nx2 (AW addr, AR addr)", "purple", fontsize=10)

dec1 = d.box(250, 560, 190, 80, "axil_addr_decode\nx2 (AW addr, AR addr)", "purple", fontsize=10)
decerr1 = d.box(250, 680, 190, 70, "axil_decerr_responder\n(M1, unmapped addr)", "red", fontsize=9)

xbar = d.container(510, 60, 480, 690, "PER-SLAVE ARBITRATION (one rr_arbiter2 per box)")
s0port = d.box(540, 90, 420, 100, "S0 write port + S0 read port\naxil_write_slave_port / axil_read_slave_port", "yellow", fontsize=10)
s1port = d.box(540, 220, 420, 100, "S1 write port + S1 read port", "yellow", fontsize=10)
s2port = d.box(540, 350, 420, 100, "S2 write port + S2 read port", "yellow", fontsize=10)

s0 = d.box(1080, 90, 220, 100, "S0\nRAM slave model\n0x0000_0000, 4KB", "green", fontsize=10)
s1 = d.box(1080, 220, 220, 100, "S1\nRAM slave model\n0x0001_0000, 4KB", "green", fontsize=10)
s2 = d.box(1080, 350, 220, 100, "S2\naxil_ram_slave (default)\n0x0002_0000, 16B", "green", fontsize=9)
bridge = d.box(1080, 480, 220, 90, "optional: axil_to_apb_bridge\n-> apb_uart_top (make bridge)", "yellow", fontsize=9)

e = d.edge
e([(180, 220), dec0["w"]], label="AWADDR / ARADDR")
e([(180, 190), (215, 190), (215, 125), decerr0["w"]], label="AWVALID / ARVALID")
e([(180, 630), dec1["w"]], label="AWADDR / ARADDR")
e([(180, 660), (215, 660), (215, 715), decerr1["w"]], label="AWVALID / ARVALID")

e([dec0["e"], (480, 240), (540, 140)], label="sel[2:0] / decerr -> want, per port")
e([dec1["e"], (480, 600), (540, 400)], label="sel[2:0] / decerr -> want, per port")

e([s0port["e"], s0["w"]], label="AW/W/B, AR/R")
e([s1port["e"], s1["w"]], label="AW/W/B, AR/R")
e([s2port["e"], s2["w"]], label="AW/W/B, AR/R (default)")
e([s2port["e"], (1020, 440), (1020, 525), bridge["w"]], label="(optional path)", dashed=True, color="#666")

d.wrapped_note(40, 775, 1600,
    "Not drawn to avoid clutter: each master's full AW/W/AR channel (AWVALID, AWADDR, WDATA, ...) actually "
    "fans out to all three per-slave ports, not just the one it currently wants -- decode's per-port `want` "
    "signal (derived from sel[2:0]) is what gates only the addressed port into actually driving the slave and "
    "asserting ready back to that master; the other two ports stay silent for that request.")

legend_y = d.legend([
    ("blue", "Masters -- M0, M1"),
    ("purple", "Address decode -- one-hot slave select, per master per channel"),
    ("yellow", "Per-slave arbitration -- owns exactly one master's transaction at a time"),
    ("green", "Slaves -- S0/S1 generic RAM models, S2 default RAM or the optional APB bridge"),
    ("red", "DECERR responders -- one per master, for addresses that map to nothing"),
], 40, 820, row_h=18)

d.write("block_diagram.svg")
