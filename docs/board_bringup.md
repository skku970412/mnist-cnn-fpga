# Board Bring-Up

## Program Bitstream

Connect the Nexys4 DDR board over USB/JTAG, then run:

```powershell
cd <project-root>
& D:\Xilinx\Vivado\2024.2\bin\vivado.bat -mode batch -source vivado\program_bitstream.tcl
```

Expected output:

```text
PROGRAM_PASS <project-root>/build/mnist_cnn_top.bit
```

This step passed on 2026-06-21 with:

```text
PROGRAM_PASS <project-root>/build/mnist_cnn_top.bit
```

## Send Demo Image

After programming, send the generated 28x28 image over UART. The top-level
design starts inference automatically after a valid image packet is received.

```powershell
python tools\send_image_uart.py COM_PORT mem\image.mem 115200
```

Replace `COM_PORT` with the board's serial port, for example `COM5`.

## Expected Board Behavior

- `led[0]`: image packet loaded, latched until reset
- `led[1]`: CNN core busy
- `led[2]`: inference done, latched until the next run starts
- `led[3]`: checksum error
- `led[7:4]`: predicted digit in binary
- 8-digit 7-segment: latched result/status display
  - result example: `7.010795` = predicted digit `7` plus cycle count low hex `010795`
  - busy status: `run`
  - checksum error status: `Err`
- UART TX: ASCII digit plus hardware cycle/profile counts
- `start_btn`: debounced one-shot rerun trigger for the currently loaded image

## Packet Format

```text
0x55 0xAA
784 payload bytes
checksum = sum(payload) & 0xff
```

The current trained MNIST build uses `mem/mnist_eval/labels.csv` for board-side accuracy testing.

Observed single-image UART result on `COM4` for the exported reference sample:

```text
response: b'7,0x00010795,C1=0x0000D040,C2=0x00002E21,FC=0x00000934\r\n'
```

For full board accuracy:

```powershell
python tools\evaluate_board_mnist.py COM4 --limit 100 --out results\mnist_board_accuracy_100_conv1k9_conv2out16_fc10_profile.csv
```

For repeated single-image smoke testing:

```powershell
python tools\board_smoke_test.py COM4 --repeat 3
```

Latest 100-sample result:

```text
MNIST_BOARD_EVAL total=100 correct=89 accuracy=0.8900 avg_latency_ms=80.353 out=results\mnist_board_accuracy_100_conv1k9_conv2out16_fc10_profile.csv
```

Latest smoke-test result:

```text
BOARD_SMOKE_PASS repeat=3 expected=7 checksum=0x16 avg_ms=80.868 min_ms=77.729 max_ms=86.684
```

The result UART now returns the predicted digit, total FPGA-measured inference
cycles, and per-layer cycle counters:

```text
b'7,0x00010795,C1=0x0000D040,C2=0x00002E21,FC=0x00000934\r\n'
```

