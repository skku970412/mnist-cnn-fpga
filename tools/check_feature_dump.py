from __future__ import annotations

from pathlib import Path
import csv

from gen_demo_model import MEM, conv1_pool
from verify_mem_model import read_mem


ROOT = Path(__file__).resolve().parents[1]
DUMP = ROOT / "results" / "debug_rtl_p1.csv"


def main() -> None:
    image = read_mem(MEM / "image.mem", 8, signed=False)
    w1 = read_mem(MEM / "w1.mem", 8, signed=True)
    b1 = read_mem(MEM / "b1.mem", 32, signed=True)
    expected = conv1_pool(image, w1, b1)

    rows = list(csv.DictReader(DUMP.open(encoding="ascii")))
    if len(rows) != 196:
        raise SystemExit(f"expected 196 p1 rows, got {len(rows)}")

    diffs: list[tuple[int, int, int, int]] = []
    for idx, row in enumerate(rows):
        for ch in range(8):
            got = int(row[f"ch{ch}"])
            exp = expected[(idx * 8) + ch]
            if got != exp:
                diffs.append((idx, ch, exp, got))

    if diffs:
        raise SystemExit(f"FEATURE_DUMP_FAIL first_diffs={diffs[:8]}")

    print(f"FEATURE_DUMP_PASS p1_diff_count=0 p1_sum={sum(expected)} rows={len(rows)}")


if __name__ == "__main__":
    main()
