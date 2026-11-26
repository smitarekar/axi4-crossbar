#!/usr/bin/env python3
"""Non-vacuity check for formal/crossbar.sby: plant bugs one at a time and
confirm the proof fails for each. Usage (repo root): python3 formal/mutants.py"""
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MUTANTS = [
    ("B response routed to the wrong manager", "axi4lite_crossbar.v",
     "assign m0_bvalid  = s0w_m0_bvalid  | s1w_m0_bvalid  | s2w_m0_bvalid  | m0dec_bvalid;",
     "assign m0_bvalid  = s0w_m0_bvalid  | s1w_m0_bvalid  | s2w_m1_bvalid  | m0dec_bvalid;"),
    ("AW address taken from the other manager", "axil_write_slave_port.v",
     "assign s_awaddr  = eff_owner ? m1_awaddr : m0_awaddr;",
     "assign s_awaddr  = eff_owner ? m0_awaddr : m1_awaddr;"),
    ("AWVALID dropped once the W beat is done", "axil_write_slave_port.v",
     "assign s_awvalid = eff_active && !eff_aw_done && eff_owner_awvalid;",
     "assign s_awvalid = eff_active && !eff_aw_done && !eff_w_done && eff_owner_awvalid;"),
    ("R valid not gated on owner", "axil_read_slave_port.v",
     "assign m0_rvalid = (state == RESP) && !owner && s_rvalid;",
     "assign m0_rvalid = (state == RESP) && s_rvalid;"),
]


def main():
    caught = 0
    for name, f, old, new in MUTANTS:
        src = (ROOT / "rtl" / f).read_text()
        assert src.count(old) == 1, name
        with tempfile.TemporaryDirectory() as d:
            shutil.copytree(ROOT / "rtl", Path(d) / "rtl")
            shutil.copytree(ROOT / "formal", Path(d) / "formal", ignore=shutil.ignore_patterns("crossbar", "*.py"))
            (Path(d) / "rtl" / f).write_text(src.replace(old, new))
            r = subprocess.run(["sby", "-f", "crossbar.sby"], cwd=Path(d) / "formal",
                               capture_output=True, text=True, timeout=1800)
            hit = "DONE (PASS" not in r.stdout
        caught += hit
        print(f"| {name} | {'caught' if hit else 'MISSED'} |", flush=True)
    print(f"{caught}/{len(MUTANTS)} caught")
    raise SystemExit(0 if caught == len(MUTANTS) else 1)


if __name__ == "__main__":
    main()
