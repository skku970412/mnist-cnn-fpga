from __future__ import annotations

from pathlib import Path
import argparse
import time

from send_image_uart import read_image_mem


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_EXPECTED = ROOT / "mem" / "expected_digit.mem"


def default_expected_digit() -> str:
    if DEFAULT_EXPECTED.exists():
        text = DEFAULT_EXPECTED.read_text(encoding="ascii").strip()
        if text:
            return str(int(text, 16))
    return "7"


def main() -> None:
    parser = argparse.ArgumentParser(description="Repeated UART board smoke test")
    parser.add_argument("port", help="serial port, for example COM4")
    parser.add_argument("--image", default="mem/image.mem", help="784-byte hex image memory")
    parser.add_argument("--baud", type=int, default=115200)
    parser.add_argument("--expected", default=default_expected_digit(), help="expected ASCII digit")
    parser.add_argument("--repeat", type=int, default=5)
    parser.add_argument("--timeout", type=float, default=2.0)
    args = parser.parse_args()

    try:
        import serial  # type: ignore
    except ImportError as exc:
        raise SystemExit("Install pyserial first: python -m pip install pyserial") from exc

    payload = read_image_mem(Path(args.image))
    checksum = sum(payload) & 0xFF
    packet = bytes([0x55, 0xAA]) + payload + bytes([checksum])
    expected = args.expected.encode("ascii")

    latencies_ms: list[float] = []
    failures = 0

    with serial.Serial(args.port, baudrate=args.baud, timeout=args.timeout) as ser:
        time.sleep(0.2)
        ser.reset_input_buffer()
        ser.reset_output_buffer()

        for idx in range(args.repeat):
            start = time.perf_counter()
            ser.write(packet)
            ser.flush()
            response = ser.read_until(b"\n", size=96)
            elapsed_ms = (time.perf_counter() - start) * 1000.0
            latencies_ms.append(elapsed_ms)

            clean = response.strip()
            digit = clean.split(b",", 1)[0]
            ok = digit == expected
            failures += 0 if ok else 1
            print(
                f"trial={idx + 1} response={response!r} "
                f"latency_ms={elapsed_ms:.3f} ok={int(ok)}"
            )
            time.sleep(0.05)

    avg_ms = sum(latencies_ms) / len(latencies_ms)
    min_ms = min(latencies_ms)
    max_ms = max(latencies_ms)
    if failures:
        raise SystemExit(
            f"BOARD_SMOKE_FAIL failures={failures} repeat={args.repeat} "
            f"avg_ms={avg_ms:.3f} min_ms={min_ms:.3f} max_ms={max_ms:.3f}"
        )

    print(
        f"BOARD_SMOKE_PASS repeat={args.repeat} expected={args.expected} "
        f"checksum=0x{checksum:02x} avg_ms={avg_ms:.3f} "
        f"min_ms={min_ms:.3f} max_ms={max_ms:.3f}"
    )


if __name__ == "__main__":
    main()
