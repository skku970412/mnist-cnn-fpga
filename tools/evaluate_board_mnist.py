from __future__ import annotations

from pathlib import Path
import argparse
import csv
import time

from send_image_uart import read_image_mem


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_LABELS = ROOT / "mem" / "mnist_eval" / "labels.csv"


def send_packet(ser, payload: bytes) -> tuple[bytes, float]:
    checksum = sum(payload) & 0xFF
    packet = bytes([0x55, 0xAA]) + payload + bytes([checksum])
    start = time.perf_counter()
    ser.write(packet)
    ser.flush()
    response = ser.read_until(b"\n", size=96)
    elapsed_ms = (time.perf_counter() - start) * 1000.0
    return response, elapsed_ms


def parse_response(response: bytes) -> tuple[int, int | None, dict[str, int], str]:
    text = response.strip().decode("ascii", errors="replace")
    if not text:
        return -1, None, {}, text

    parts = text.split(",")
    digit_text = parts[0].strip()
    pred = int(digit_text) if digit_text.isdigit() else -1
    cycles = None
    profile: dict[str, int] = {}
    if len(parts) >= 2:
        try:
            cycles = int(parts[1].strip(), 0)
        except ValueError:
            cycles = None
    for token in parts[2:]:
        if "=" not in token:
            continue
        name, value = token.split("=", 1)
        try:
            profile[name.strip().lower()] = int(value.strip(), 0)
        except ValueError:
            continue
    return pred, cycles, profile, text


def main() -> None:
    parser = argparse.ArgumentParser(description="Evaluate FPGA board on exported MNIST samples")
    parser.add_argument("port", help="serial port, for example COM4")
    parser.add_argument("--labels", default=str(DEFAULT_LABELS))
    parser.add_argument("--limit", type=int, default=100)
    parser.add_argument("--baud", type=int, default=115200)
    parser.add_argument("--timeout", type=float, default=2.0)
    parser.add_argument("--out", default="results/mnist_board_accuracy.csv")
    args = parser.parse_args()

    try:
        import serial  # type: ignore
    except ImportError as exc:
        raise SystemExit("Install pyserial first: python -m pip install pyserial") from exc

    labels_path = Path(args.labels)
    rows = list(csv.DictReader(labels_path.open(newline="", encoding="ascii")))
    rows = rows[: args.limit]
    if not rows:
        raise SystemExit(f"no rows in {labels_path}")

    out_rows: list[dict[str, object]] = []
    correct = 0
    latencies: list[float] = []

    with serial.Serial(args.port, baudrate=args.baud, timeout=args.timeout) as ser:
        time.sleep(0.2)
        ser.reset_input_buffer()
        ser.reset_output_buffer()

        for i, row in enumerate(rows):
            image_path = labels_path.parent / row["file"]
            payload = read_image_mem(image_path)
            response, elapsed_ms = send_packet(ser, payload)
            pred, cycles, profile, text = parse_response(response)
            label = int(row["label"])
            ok = int(pred == label)
            correct += ok
            latencies.append(elapsed_ms)
            out_row = {
                "trial": i + 1,
                "file": row["file"],
                "label": label,
                "python_pred": int(row["python_pred"]),
                "fpga_pred": pred,
                "correct": ok,
                "fpga_cycles": "" if cycles is None else cycles,
                "conv1_cycles": profile.get("c1", ""),
                "conv2_cycles": profile.get("c2", ""),
                "fc_cycles": profile.get("fc", ""),
                "latency_ms": f"{elapsed_ms:.3f}",
                "raw_response": repr(response),
            }
            out_rows.append(out_row)
            cycle_text = "" if cycles is None else f" fpga_cycles={cycles}"
            profile_text = ""
            if {"c1", "c2", "fc"}.issubset(profile):
                profile_text = (
                    f" conv1_cycles={profile['c1']}"
                    f" conv2_cycles={profile['c2']}"
                    f" fc_cycles={profile['fc']}"
                )
            print(
                f"trial={i + 1} label={label} python_pred={row['python_pred']} "
                f"fpga_pred={pred}{cycle_text}{profile_text} latency_ms={elapsed_ms:.3f} correct={ok}"
            )
            time.sleep(0.03)

    out_path = Path(args.out)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    with out_path.open("w", newline="", encoding="ascii") as f:
        writer = csv.DictWriter(
            f,
            fieldnames=[
                "trial",
                "file",
                "label",
                "python_pred",
                "fpga_pred",
                "correct",
                "fpga_cycles",
                "conv1_cycles",
                "conv2_cycles",
                "fc_cycles",
                "latency_ms",
                "raw_response",
            ],
        )
        writer.writeheader()
        writer.writerows(out_rows)

    total = len(out_rows)
    accuracy = correct / total
    avg_ms = sum(latencies) / total
    print(
        f"MNIST_BOARD_EVAL total={total} correct={correct} "
        f"accuracy={accuracy:.4f} avg_latency_ms={avg_ms:.3f} out={out_path}"
    )


if __name__ == "__main__":
    main()
