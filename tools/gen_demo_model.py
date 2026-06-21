from __future__ import annotations

from pathlib import Path
import random


ROOT = Path(__file__).resolve().parents[1]
MEM = ROOT / "mem"

IMG_W = 28
P1_W = 14
P2_W = 7
CONV1_SHIFT = 7
CONV2_SHIFT = 9


def clamp_u8(value: int) -> int:
    if value < 0:
        return 0
    if value > 255:
        return 255
    return value


def relu_requant(acc: int, shift: int) -> int:
    if acc <= 0:
        return 0
    return clamp_u8(acc >> shift)


def to_hex_u8(value: int) -> str:
    return f"{value & 0xFF:02x}"


def to_hex_i32(value: int) -> str:
    return f"{value & 0xFFFFFFFF:08x}"


def write_mem(path: Path, values: list[int], width: int) -> None:
    if width == 8:
        text = "\n".join(to_hex_u8(v) for v in values)
    elif width == 32:
        text = "\n".join(to_hex_i32(v) for v in values)
    else:
        raise ValueError(width)
    path.write_text(text + "\n", encoding="ascii")


def make_demo_image() -> list[int]:
    img = [[0 for _ in range(IMG_W)] for _ in range(IMG_W)]

    # A simple synthetic "3" shape. This keeps the repo self-contained.
    for x in range(7, 22):
        img[4][x] = 230
        img[13][x] = 220
        img[22][x] = 230
    for y in range(5, 13):
        img[y][21] = 240
    for y in range(14, 22):
        img[y][21] = 240
    for y in range(19, 23):
        img[y][7] = 90

    # Slight blur/thickness.
    out = [[img[y][x] for x in range(IMG_W)] for y in range(IMG_W)]
    for y in range(1, IMG_W - 1):
        for x in range(1, IMG_W - 1):
            if img[y][x]:
                for dy, dx in ((0, 1), (1, 0), (0, -1), (-1, 0)):
                    out[y + dy][x + dx] = max(out[y + dy][x + dx], img[y][x] // 2)
    return [out[y][x] for y in range(IMG_W) for x in range(IMG_W)]


def conv1_pool(image: list[int], w1: list[int], b1: list[int]) -> list[int]:
    out: list[int] = []
    for py in range(P1_W):
        for px in range(P1_W):
            for oc in range(8):
                pool_max = 0
                for pdy in range(2):
                    for pdx in range(2):
                        cy = py * 2 + pdy
                        cx = px * 2 + pdx
                        acc = b1[oc]
                        for ky in range(3):
                            for kx in range(3):
                                sy = cy + ky - 1
                                sx = cx + kx - 1
                                if 0 <= sy < IMG_W and 0 <= sx < IMG_W:
                                    pix = image[sy * IMG_W + sx]
                                    wt = w1[oc * 9 + ky * 3 + kx]
                                    acc += pix * wt
                        pool_max = max(pool_max, relu_requant(acc, CONV1_SHIFT))
                out.append(pool_max)
    return out


def conv2_pool(p1: list[int], w2: list[int], b2: list[int]) -> list[int]:
    out: list[int] = []
    for py in range(P2_W):
        for px in range(P2_W):
            for oc in range(16):
                pool_max = 0
                for pdy in range(2):
                    for pdx in range(2):
                        cy = py * 2 + pdy
                        cx = px * 2 + pdx
                        acc = b2[oc]
                        for ky in range(3):
                            for kx in range(3):
                                sy = cy + ky - 1
                                sx = cx + kx - 1
                                if 0 <= sy < P1_W and 0 <= sx < P1_W:
                                    for ic in range(8):
                                        act = p1[((sy * P1_W + sx) * 8) + ic]
                                        wt = w2[(((oc * 8) + ic) * 9) + ky * 3 + kx]
                                        acc += act * wt
                        pool_max = max(pool_max, relu_requant(acc, CONV2_SHIFT))
                out.append(pool_max)
    return out


def fc_logits(p2: list[int], wfc: list[int], bfc: list[int]) -> list[int]:
    logits: list[int] = []
    for cls in range(10):
        acc = bfc[cls]
        base = cls * len(p2)
        for i, act in enumerate(p2):
            acc += act * wfc[base + i]
        logits.append(acc)
    return logits


def main() -> None:
    MEM.mkdir(parents=True, exist_ok=True)
    rng = random.Random(20260621)

    image = make_demo_image()

    w1 = [rng.randint(-5, 5) for _ in range(8 * 1 * 3 * 3)]
    b1 = [rng.randint(-256, 256) for _ in range(8)]
    w2 = [rng.randint(-4, 4) for _ in range(16 * 8 * 3 * 3)]
    b2 = [rng.randint(-512, 512) for _ in range(16)]
    wfc = [rng.randint(-3, 3) for _ in range(10 * 7 * 7 * 16)]
    bfc = [rng.randint(-1024, 1024) for _ in range(10)]

    p1 = conv1_pool(image, w1, b1)
    p2 = conv2_pool(p1, w2, b2)
    logits = fc_logits(p2, wfc, bfc)
    pred = max(range(10), key=lambda i: logits[i])

    write_mem(MEM / "image.mem", image, 8)
    write_mem(MEM / "w1.mem", w1, 8)
    write_mem(MEM / "b1.mem", b1, 32)
    write_mem(MEM / "w2.mem", w2, 8)
    write_mem(MEM / "b2.mem", b2, 32)
    write_mem(MEM / "wfc.mem", wfc, 8)
    write_mem(MEM / "bfc.mem", bfc, 32)
    write_mem(MEM / "expected_digit.mem", [pred], 8)

    (MEM / "reference_logits.txt").write_text(
        "\n".join(f"{i}: {logit}" for i, logit in enumerate(logits)) + f"\npredicted: {pred}\n",
        encoding="ascii",
    )

    print(f"Wrote memories to {MEM}")
    print(f"Reference prediction: {pred}")
    print("Logits:")
    for i, logit in enumerate(logits):
        print(f"  {i}: {logit}")


if __name__ == "__main__":
    main()
