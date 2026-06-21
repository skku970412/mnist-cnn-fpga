# Scaling Roadmap

## Current Baseline

- Board-verified current latency from RTL simulation: 67,477 cycles
- Approximate compute latency at 100 MHz: 0.675 ms
- Board UART round-trip average for one packet/result: 80.353 ms
- Hardware-reported inference cycles over UART: 67,477 (`0x00010795`)
- Hardware layer cycle profile: Conv1 53,312 / Conv2 11,809 / FC 2,356
- Resources: 3,452 LUT, 2,172 FF, 53.5 BRAM tiles, 179 DSP48E1

The board round-trip is dominated by 115200 baud UART packet transfer, while the CNN compute itself is under 1 ms.

The current build includes a 9-lane Conv1 full-kernel MAC, an 8-lane Conv2
input-channel MAC, 16 Conv2 output-channel lanes, and a 10-lane systolic-style FC
MAC. The top-level also includes a latched 8-digit 7-segment status display for
the predicted digit and hardware cycle count, UART-visible layer profiling, plus
a debounced manual start button for rerunning the currently loaded image.

## Next Hardware Step

The highest-value next scaling step is II=1 valid-pipeline scheduling for
Conv2, followed by Conv2 kernel tap lanes:

```text
p1_mem_bank[8]     -> already implemented for Conv2 input-channel parallelism
conv1_kernel3      -> previous build
conv1_kernel9      -> implemented in the current build
conv2_out_lanes[2] -> implemented in the current build
conv2_out_lanes[4] -> implemented in the current build
conv2_out_lanes[8] -> implemented in the current build
conv2_out_lanes[16] -> implemented in the current build
valid_out pipeline -> remove FSM bubbles from Conv2 inner loops
conv2_tap_lanes[3] -> next DSP-heavy Conv2 target after banking cleanup
fc_class_lanes[10] -> implemented in the current build
```

Expected impact:

- Conv1K9, Conv2out16, and FC10 are implemented and board-verified.
- Conv1K9 needs one BRAM read wait state and a 2-stage reduce pipeline, so the measured result is 67,477 cycles rather than a pure combinational 9-tap lower bound.
- Conv2 3-tap lanes or a deeper II=1 valid-pipeline rewrite can still help, but DSP use is already 74.58%.
- DSP and BRAM usage will grow because weight ROMs and feature maps need more banking/replication.

## Training/Accuracy Step

The current build already uses trained MNIST weights. To push accuracy higher:

- Train the full Conv1/Conv2/FC path with quantization-aware training.
- Revisit fixed shifts and activation scaling.
- Export `w1.mem`, `b1.mem`, `w2.mem`, `b2.mem`, `wfc.mem`, `bfc.mem`.
- Use `tools/verify_mem_model.py`, XSim, then board UART smoke test.

The current measured baseline is 82.73% on the full MNIST test set and 89.00% on the 100-sample board run.

## Estimated Scaling

Run:

```powershell
python tools\estimate_scaling.py
```

Latest estimate is recorded in `results/scaling_estimate_20260621.txt`.

