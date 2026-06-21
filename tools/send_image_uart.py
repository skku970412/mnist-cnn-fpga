from __future__ import annotations

from pathlib import Path
import sys
import time


def read_image_mem(path: Path) -> bytes:
    values = []
    for line in path.read_text(encoding="ascii").splitlines():
        line = line.strip()
        if line:
            values.append(int(line, 16) & 0xFF)
    if len(values) != 784:
        raise ValueError(f"expected 784 bytes, got {len(values)}")
    return bytes(values)


def main() -> None:
    if len(sys.argv) < 2:
        print("usage: python tools/send_image_uart.py COM_PORT [mem/image.mem] [baud]")
        raise SystemExit(2)

    try:
        import serial  # type: ignore
    except ImportError as exc:
        raise SystemExit("Install pyserial first: python -m pip install pyserial") from exc

    port = sys.argv[1]
    image_path = Path(sys.argv[2]) if len(sys.argv) >= 3 else Path("mem/image.mem")
    baud = int(sys.argv[3]) if len(sys.argv) >= 4 else 115200

    payload = read_image_mem(image_path)
    checksum = sum(payload) & 0xFF
    packet = bytes([0x55, 0xAA]) + payload + bytes([checksum])

    with serial.Serial(port, baudrate=baud, timeout=1) as ser:
        ser.write(packet)
        ser.flush()
        time.sleep(0.1)
        response = ser.read_until(b"\n", size=96)

    print(f"sent {len(payload)} bytes, checksum=0x{checksum:02x}")
    if response:
        print("response:", response)


if __name__ == "__main__":
    main()
