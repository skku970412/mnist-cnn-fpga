from __future__ import annotations

import math


CLOCK_HZ = 100_000_000
CURRENT_CYCLES = 67_477

P1_OUTPUTS = 14 * 14 * 8
P2_OUTPUTS = 7 * 7 * 16
FC_CLASSES = 10
FC_FEATURES = 7 * 7 * 16


def conv1_cycles(kernel_lanes: int, read_wait: int = 1, reduce_wait: int = 2) -> int:
    groups_per_pool = math.ceil(9 / kernel_lanes)
    per_group = 1 + read_wait + 1 + reduce_wait + 1
    return P1_OUTPUTS * (1 + 4 * (1 + groups_per_pool * per_group + 1) + 1)


def conv2_cycles(output_lanes: int) -> int:
    # Current Conv2 already consumes all 8 input channels per group.
    groups_per_layer = math.ceil(P2_OUTPUTS / output_lanes)
    return groups_per_layer * (4 * (1 + 9 * 6 + 1) + 1)


def fc_cycles(class_lanes: int) -> int:
    class_groups = math.ceil(FC_CLASSES / class_lanes)
    return class_groups * (1 + FC_FEATURES * 3 + 3)


CURRENT_MODEL = conv1_cycles(9) + conv2_cycles(16) + fc_cycles(10)
CONTROL_MARGIN = CURRENT_CYCLES - CURRENT_MODEL


def estimate(kernel_lanes: int, conv2_output_lanes: int, fc_class_lanes: int) -> int:
    modeled = (
        conv1_cycles(kernel_lanes)
        + conv2_cycles(conv2_output_lanes)
        + fc_cycles(fc_class_lanes)
        + CONTROL_MARGIN
    )
    return max(modeled, 0)


def row(name: str, kernel_lanes: int, conv2_output_lanes: int, fc_class_lanes: int) -> str:
    cycles = estimate(kernel_lanes, conv2_output_lanes, fc_class_lanes)
    latency_ms = cycles / CLOCK_HZ * 1000.0
    speedup = CURRENT_CYCLES / cycles
    return f"| {name} | {cycles} | {latency_ms:.3f} | {speedup:.2f}x |"


def main() -> None:
    print("MNIST CNN scaling estimate")
    print(f"current_cycles={CURRENT_CYCLES}")
    print(f"current_model_cycles={CURRENT_MODEL}")
    print(f"control_margin={CONTROL_MARGIN}")
    print()
    print("| configuration | estimated_cycles | latency_ms_at_100MHz | speedup_vs_current |")
    print("| --- | ---: | ---: | ---: |")
    print(row("current Conv1K9 + Conv2out16 + FC10", 9, 16, 10))


if __name__ == "__main__":
    main()
