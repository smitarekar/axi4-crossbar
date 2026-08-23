import sys
sys.path.insert(0, str(__import__("pathlib").Path(__file__).resolve().parent))
from svgdiagram import Diagram

d = Diagram(1500, 630, "axi4-crossbar: one contended write to S0, cycle by cycle",
            "rr_arbiter2's same-cycle fast path -- grant, AW, and W can all resolve within one clock edge")

cols = ["cycle 0", "cycle 1", "cycle 2", "cycle 3"]
rows = [
    ("M0 AWVALID+WVALID (wants S0)", ["asserted", "-", "-", "-"], ["green", "white", "white", "white"]),
    ("M1 AWVALID+WVALID (wants S0)", ["asserted", "asserted", "asserted", "-"], ["green", "green", "green", "white"]),
    ("rr_arbiter2 grant (priority_m0 reset =1)", ["grant0 (M0)", "-", "grant1 (M1)", "-"], ["blue", "white", "blue", "white"]),
    ("S0 write FSM state", ["IDLE->RESP\n(same-cycle AW+W)", "RESP", "IDLE->RESP\n(same-cycle AW+W)", "RESP"], ["yellow", "yellow", "yellow", "yellow"]),
    ("S0 BVALID (to owner)", ["-", "-> M0", "-", "-> M1"], ["white", "purple", "white", "purple"]),
]

label_w = 340
col_w = 260
row_h = 70
x0, y0 = 40, 130

for j, c in enumerate(cols):
    d.text(x0 + label_w + j*col_w + col_w/2, y0 - 12, c, fontsize=12, bold=True, color="#333", anchor="middle")

for i, (label, vals, colors) in enumerate(rows):
    ry = y0 + i * row_h
    d.text(x0, ry + row_h/2 + 4, label, fontsize=11, color="#333")
    for j, (v, c) in enumerate(zip(vals, colors)):
        d.box(x0 + label_w + j*col_w, ry, col_w - 8, row_h - 8, v, c, fontsize=10)

d.wrapped_note(40, 100, 1420,
    "priority_m0 resets to 1, so M0 wins the first contested cycle; a grant flips priority_m0 to the loser "
    "regardless of who won, so the very next contested cycle goes the other way. Back-to-back gap between M0's "
    "grant (cycle 0) and M1's grant (cycle 2) is exactly the 2 cycles / 20ns tb_axil_write_slave_port.v measures.",
    fontsize=10, color="#666666")

legend_y = d.legend([
    ("green", "Request lines held asserted by a master until it wins"),
    ("blue", "Arbiter's combinational grant for that cycle"),
    ("yellow", "This slave's write-path FSM state"),
    ("purple", "B response landing at the granted master"),
], 40, y0 + len(rows)*row_h + 40, row_h=18)

d.write("sequence_diagram.svg")
