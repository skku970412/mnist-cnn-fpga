# Test Results

Date: 2026-06-21

## Environment

- Vivado: 2024.2
- Target part: `xc7a100tcsg324-1`
- Clock constraint: 100 MHz
- Board UART: `COM4`

## MNIST Training

Command:

```powershell
python tools\train_mnist_fc_export.py --epochs 50 --train-limit 0 --test-limit 0 --eval-samples 100 --batch-size 512 --lr 0.02
```

Metrics from `results/mnist_fc_metrics.json`:

| Metric | Value |
| --- | ---: |
| Method | fixed Conv/Pool features + trained int8 FC |
| Epochs | 50 |
| Best epoch | 21 |
| Full MNIST test correct | 8,273 / 10,000 |
| Full MNIST test accuracy | 82.73% |
| Exported 100-sample Python accuracy | 89.00% |
| First 1000 Python accuracy | 82.00% |
| Conv1 shift | 7 |
| Conv2 shift | 9 |

The exported files are:

```text
mem/w1.mem
mem/b1.mem
mem/w2.mem
mem/b2.mem
mem/wfc.mem
mem/bfc.mem
mem/image.mem
mem/expected_digit.mem
mem/mnist_eval/*.mem
mem/mnist_eval/labels.csv
```

## Python Exact Reference

Command:

```powershell
python tools\verify_mem_model.py
```

Result:

```text
VERIFY_MEM_MODEL_PASS predicted=7
```

Reference sample logits from `mem/reference_logits.txt`:

```text
0: -572
1: -1900
2: -534
3: 559
4: 114
5: -812
6: -2398
7: 4641
8: -82
9: 1293
predicted: 7
label: 7
```

## Parallel MAC Datapath

The current RTL includes four parallel datapath features:

- `rtl/conv1_kernel9_mac.v`: 9-lane Conv1 kernel MAC. The full 3x3 kernel is
  issued in one group, then reduced through a 2-stage pipeline after a BRAM
  read wait state.
- `rtl/conv2_channel8_mac.v`: 8-lane Conv2 input-channel MAC with a pipelined
  product/pair-sum/total-sum tree.
- `rtl/mnist_cnn_core.v`: sixteen Conv2 output-channel lanes using sixteen
  `conv2_channel8_mac` instances, so all 16 output channels are computed
  in the same spatial/kernel pass.
- `rtl/fc_systolic10_mac.v`: 10-lane output-stationary MAC block used by the FC
  layer with pipelined argmax reduction across all classes.

| Item | Result |
| --- | ---: |
| Conv1 kernel taps processed per group | 9 |
| Conv2 input channels consumed per group | 8 |
| Conv2 channel loop reduction | 8 serial MACs -> 1 parallel group |
| Conv2 output channels processed per group | 16 |
| FC classes processed per group | 10 |
| FC groups for 10 classes | 1 |
| RTL cycles after integration | 67,477 |
| Compute latency at 100 MHz | 0.675 ms |
| Hardware layer cycle profile | Conv1 53,312 / Conv2 11,809 / FC 2,356 |

## XSim Regression

Command:

```powershell
& D:\Xilinx\Vivado\2024.2\bin\vivado.bat -mode batch -source vivado\run_xsim.tcl -journal build_xsim.jou -log build_xsim.log
```

Results:

| Check | Result |
| --- | --- |
| CNN core RTL | PASS |
| UART directed RTL | PASS |
| Result UART formatter RTL | PASS |
| 7-segment status RTL | PASS |
| Button debounce RTL | PASS |
| Top-level UART end-to-end RTL | PASS |
| Top-level bad-checksum recovery RTL | PASS |
| Top-level manual start RTL | PASS |
| CNN output | `predicted_digit=7 expected=7 cycles=67477` |
| Hardware cycle counter | `hw_cycles=67477` |
| Hardware layer counters | `layer_cycles conv1=53312 conv2=11809 fc=2356 sum=67477` |
| CNN logits | `fc_accs=-572,-1900,-534,559,114,-812,-2398,4641,-82,1293` |
| UART output | `UART_LOADER_PASS good_writes=784 back_to_back=1 bad_writes=784` |
| Result UART output | `RESULT_UART_TX_PASS text=7,0x00010795,C1=0x00001234,C2=0x0000ABCD,FC=0x000000EF` |
| 7-segment output | `SEVENSEG_STATUS_PASS result=7.010795 status=run/Err` |
| Button debounce output | `BUTTON_DEBOUNCE_PASS pulses=2` |
| Top-level UART/LED/display output | `TOP_UART_E2E_PASS response=7,0x00010795,C1=0x0000d040,C2=0x00002e21,FC=0x00000934 led=01110101 display=7.010795` |
| Top-level recovery output | `TOP_UART_RECOVERY_PASS bad_checksum_blocked=1 response=7,0x00010795,C1=0x0000d040,C2=0x00002e21,FC=0x00000934 led=01110101` |
| Top-level manual-start output | `TOP_MANUAL_START_PASS bounce_blocked=1 response=7,0x00010795,C1=0x0000d040,C2=0x00002e21,FC=0x00000934 led=01110101` |

Approximate compute latency at 100 MHz: 0.675 ms.

## Feature-Map Checksum

Command:

```powershell
& D:\Xilinx\Vivado\2024.2\bin\vivado.bat -mode batch -source vivado\run_debug_features.tcl -journal debug_features.jou -log debug_features.log
python tools\check_feature_dump.py
```

Results:

```text
DEBUG predicted=7 cycles=67477 hw_cycles=67477 conv1_cycles=53312 conv2_cycles=11809 fc_cycles=2356 p1_sum=56688 p2_sum=13200
DEBUG fc_accs=-572,-1900,-534,559,114,-812,-2398,4641,-82,1293
FEATURE_DUMP_PASS p1_diff_count=0 p1_sum=56688 rows=196
```

This confirms the Conv1K9 feature-map banks match the Python fixed-point
reference, not only the final predicted digit.

## UVM-Lite Verification

Command:

```powershell
& D:\Xilinx\Vivado\2024.2\bin\vivado.bat -mode batch -source vivado\run_uvm_lite.tcl -journal build_uvm_lite.jou -log build_uvm_lite.log
```

Result:

```text
UVM_LITE_PASS good_packets=5 bad_packets=1
```

This testbench uses SystemVerilog transaction, driver, and scoreboard classes to
verify valid packets, a bad checksum packet, write ordering, and back-to-back
packet behavior.

## Vivado Synthesis/Implementation

Command:

```powershell
& D:\Xilinx\Vivado\2024.2\bin\vivado.bat -mode batch -source vivado\run_synth.tcl -journal build_synth.jou -log build_synth.log
```

Build status:

| Item | Result |
| --- | --- |
| Synthesis | `SYNTH_STATUS=synth_design Complete!` |
| Implementation/bitstream | `IMPL_STATUS=write_bitstream Complete!` |
| Bitgen | `Bitgen Completed Successfully.` |
| DRC errors | 0 |
| Bitstream | `build/mnist_cnn_top.bit` |
| Bitstream size | 3,825,898 bytes |

Timing summary from `build/reports/impl_timing_summary.rpt`:

| Metric | Value |
| --- | ---: |
| WNS | 0.385 ns |
| TNS | 0.000 ns |
| Failing setup endpoints | 0 |
| WHS | 0.049 ns |
| THS | 0.000 ns |
| Failing hold endpoints | 0 |

Utilization from `build/reports/impl_utilization.rpt`:

| Resource | Used | Available | Utilization |
| --- | ---: | ---: | ---: |
| Slice LUTs | 3,452 | 63,400 | 5.44% |
| Slice Registers | 2,172 | 126,800 | 1.71% |
| Block RAM Tile | 53.5 | 135 | 39.63% |
| DSP48E1 | 179 | 240 | 74.58% |

DSP inference evidence from `build_synth.log`:

```text
DSP Report: Generating DSP product2_reg_reg, operation Mode is: (A*B)'.
DSP Report: register product2_reg_reg is absorbed into DSP product2_reg_reg.
DSP Report: Generating DSP conv2_mac_inst/product0_reg_reg, operation Mode is: (A*B2)'.
DSP Report: Generating DSP conv2_mac_inst/pair01_sum_reg, operation Mode is: (C+(A*B2)')'.
DSP Report: Generating DSP conv2_mac_inst/total_sum, operation Mode is: PCIN+A:B+C.
DSP Report: Generating DSP conv2_mac1_inst/product0_reg_reg, operation Mode is: (A*B2)'.
DSP Report: Generating DSP conv2_mac1_inst/pair01_sum_reg, operation Mode is: (C+(A*B2)')'.
DSP Report: Generating DSP conv2_mac1_inst/total_sum, operation Mode is: PCIN+A:B+C.
DSP Report: Generating DSP conv2_mac2_inst/product0_reg_reg, operation Mode is: (A*B2)'.
DSP Report: Generating DSP conv2_mac3_inst/product0_reg_reg, operation Mode is: (A*B2)'.
DSP Report: Generating DSP conv2_mac7_inst/product0_reg_reg, operation Mode is: (A*B2)'.
DSP Report: Generating DSP acc00, operation Mode is: (C or P)+(0 or A*B).
DSP Report: operator product0 is absorbed into DSP acc00.
DSP Report: Generating DSP acc10, operation Mode is: (C or P)+(0 or A*B).
DSP Report: operator product1 is absorbed into DSP acc10.
DSP Report: Generating DSP acc20, operation Mode is: (C or P)+(0 or A*B).
DSP Report: operator product2 is absorbed into DSP acc20.
DSP Report: Generating DSP acc30, operation Mode is: (C or P)+(0 or A*B).
DSP Report: operator product3 is absorbed into DSP acc30.
DSP Report: Generating DSP acc90, operation Mode is: (C or P)+(0 or A*B).
DSP Report: operator product9 is absorbed into DSP acc90.
```

DRC warnings:

- `DPIP-1`: DSP input pipelining suggestion
- `DPOP-1`: DSP output pipelining suggestion
- `DPOP-2`: DSP multiplier-stage pipelining suggestion

These are warnings, not functional failures. Timing closes at 100 MHz.

## Board Programming

Command:

```powershell
& D:\Xilinx\Vivado\2024.2\bin\vivado.bat -mode batch -source vivado\program_bitstream.tcl -journal program_bitstream.jou -log program_bitstream.log
```

Result:

```text
PROGRAM_PASS <project-root>/build/mnist_cnn_top.bit
```

## Board Smoke Test

Command:

```powershell
python tools\board_smoke_test.py COM4 --repeat 3
```

Result from `results/board_smoke_profile_20260621.txt`:

```text
BOARD_SMOKE_PASS repeat=3 expected=7 checksum=0x16 avg_ms=80.868 min_ms=77.729 max_ms=86.684
```

## Board MNIST Accuracy

Command:

```powershell
python tools\evaluate_board_mnist.py COM4 --limit 100 --out results\mnist_board_accuracy_100_conv1k9_conv2out16_fc10_profile.csv
```

Final result from `results/mnist_board_accuracy_100_conv1k9_conv2out16_fc10_profile.txt`:

```text
MNIST_BOARD_EVAL total=100 correct=89 accuracy=0.8900 avg_latency_ms=80.353 out=results\mnist_board_accuracy_100_conv1k9_conv2out16_fc10_profile.csv
```

Board/Python exact-reference agreement:

| Comparison | Result |
| --- | ---: |
| FPGA prediction == Python exact prediction | 100 / 100 |
| FPGA prediction == MNIST label | 89 / 100 |
| FPGA hardware cycle count | 67,477 on all 100 samples |
| FPGA layer cycle profile | Conv1 53,312 / Conv2 11,809 / FC 2,356 on all 100 samples |

Example raw UART response:

```text
b'7,0x00010795,C1=0x0000D040,C2=0x00002E21,FC=0x00000934\r\n'
```

## Figures

Generated by:

```powershell
python tools\make_report_figures.py
```

Files:

```text
docs/figures/architecture.png
docs/figures/verification_flow.png
docs/figures/accuracy_results.png
docs/figures/resource_utilization.png
docs/figures/board_confusion_matrix.png
```

## Pass/Fail Summary

| Check | Result |
| --- | --- |
| PyTorch MNIST training/export | PASS |
| int8 `.mem` export | PASS |
| Python exact reference | PASS |
| CNN RTL XSim | PASS |
| Conv1 feature-map checksum | PASS |
| UART directed RTL XSim | PASS |
| Result UART formatter XSim | PASS |
| 7-segment status XSim | PASS |
| Button debounce XSim | PASS |
| Top-level UART end-to-end XSim | PASS |
| Top-level bad-checksum recovery XSim | PASS |
| Top-level manual-start bounce XSim | PASS |
| UVM-lite UART verification | PASS |
| Vivado synthesis | PASS |
| Vivado implementation | PASS |
| Bitstream generation | PASS |
| Timing closure | PASS |
| Board programming | PASS |
| Board single-image smoke test | PASS |
| Board MNIST 100-sample accuracy run | PASS |

## Current Limitations

- Full test-set accuracy is 82.73%, so this is a working compact MNIST FPGA demo, not a high-accuracy production CNN.
- The final trained path uses fixed Conv/Pool features plus a trained int8 FC head. The experimental full QAT trainer is present in `tools/train_mnist_qat.py`, but it did not converge well with the current fixed-shift quantization.
- UART transfer dominates board round-trip latency.

