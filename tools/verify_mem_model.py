from __future__ import annotations

from pathlib import Path

from gen_demo_model import MEM, conv1_pool, conv2_pool, fc_logits


def twos_to_int(value: int, width: int) -> int:
    sign_bit = 1 << (width - 1)
    mask = (1 << width) - 1
    value &= mask
    return value - (1 << width) if value & sign_bit else value


def read_mem(path: Path, width: int, signed: bool) -> list[int]:
    values: list[int] = []
    for line in path.read_text(encoding="ascii").splitlines():
        line = line.strip()
        if not line:
            continue
        raw = int(line, 16)
        values.append(twos_to_int(raw, width) if signed else raw)
    return values


def read_reference_logits(path: Path) -> tuple[list[int], int]:
    logits = [0 for _ in range(10)]
    predicted = -1
    for line in path.read_text(encoding="ascii").splitlines():
        line = line.strip()
        if not line:
            continue
        if line.startswith("predicted:"):
            predicted = int(line.split(":", 1)[1].strip())
        elif line.startswith("label:"):
            continue
        else:
            cls_text, value_text = line.split(":", 1)
            logits[int(cls_text)] = int(value_text.strip())
    return logits, predicted


def require_len(name: str, values: list[int], expected: int) -> None:
    if len(values) != expected:
        raise ValueError(f"{name}: expected {expected} values, got {len(values)}")


def main() -> None:
    image = read_mem(MEM / "image.mem", 8, signed=False)
    w1 = read_mem(MEM / "w1.mem", 8, signed=True)
    b1 = read_mem(MEM / "b1.mem", 32, signed=True)
    w2 = read_mem(MEM / "w2.mem", 8, signed=True)
    b2 = read_mem(MEM / "b2.mem", 32, signed=True)
    wfc = read_mem(MEM / "wfc.mem", 8, signed=True)
    bfc = read_mem(MEM / "bfc.mem", 32, signed=True)
    expected_digit = read_mem(MEM / "expected_digit.mem", 8, signed=False)[0]

    require_len("image.mem", image, 28 * 28)
    require_len("w1.mem", w1, 8 * 3 * 3)
    require_len("b1.mem", b1, 8)
    require_len("w2.mem", w2, 16 * 8 * 3 * 3)
    require_len("b2.mem", b2, 16)
    require_len("wfc.mem", wfc, 10 * 7 * 7 * 16)
    require_len("bfc.mem", bfc, 10)

    p1 = conv1_pool(image, w1, b1)
    p2 = conv2_pool(p1, w2, b2)
    logits = fc_logits(p2, wfc, bfc)
    predicted = max(range(10), key=lambda i: logits[i])

    ref_logits, ref_predicted = read_reference_logits(MEM / "reference_logits.txt")
    if logits != ref_logits:
        raise SystemExit(f"logit mismatch: computed={logits} reference={ref_logits}")
    if predicted != ref_predicted:
        raise SystemExit(f"reference prediction mismatch: computed={predicted} reference={ref_predicted}")
    if predicted != expected_digit:
        raise SystemExit(f"expected_digit.mem mismatch: computed={predicted} expected={expected_digit}")

    print(f"VERIFY_MEM_MODEL_PASS predicted={predicted}")


if __name__ == "__main__":
    main()
