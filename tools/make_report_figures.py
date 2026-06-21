from __future__ import annotations

from pathlib import Path
import csv
import json

import matplotlib.pyplot as plt
import numpy as np


ROOT = Path(__file__).resolve().parents[1]
FIG_DIR = ROOT / "docs" / "figures"
RESULTS = ROOT / "results"


def save_architecture() -> None:
    FIG_DIR.mkdir(parents=True, exist_ok=True)
    fig, ax = plt.subplots(figsize=(12, 3.4))
    ax.axis("off")

    boxes = [
        ("UART / .mem\n28x28 image", 0.02, 0.35, 0.13, 0.30),
        ("Image BRAM\n784 x 8", 0.17, 0.35, 0.11, 0.30),
        ("Conv1 K9\n3x3 1->8\nReLU + Pool", 0.30, 0.30, 0.13, 0.40),
        ("Conv2 out16 x8\n3x3 8->16\nReLU + Pool", 0.45, 0.30, 0.13, 0.40),
        ("FC systolic10\n10-class MAC", 0.60, 0.32, 0.13, 0.36),
        ("Pipelined\nArgmax", 0.76, 0.35, 0.09, 0.30),
        ("7-seg status /\nUART TX", 0.88, 0.35, 0.09, 0.30),
    ]

    for text, x, y, w, h in boxes:
        rect = plt.Rectangle((x, y), w, h, facecolor="#e9f2ff", edgecolor="#24527a", linewidth=1.5)
        ax.add_patch(rect)
        ax.text(x + w / 2, y + h / 2, text, ha="center", va="center", fontsize=9)

    for i in range(len(boxes) - 1):
        _, x, y, w, h = boxes[i]
        _, nx, ny, nw, nh = boxes[i + 1]
        ax.annotate(
            "",
            xy=(nx, ny + nh / 2),
            xytext=(x + w, y + h / 2),
            arrowprops=dict(arrowstyle="->", linewidth=1.4, color="#333333"),
        )

    ax.set_title("MNIST CNN FPGA Accelerator Data Path", fontsize=13, weight="bold")
    fig.tight_layout()
    fig.savefig(FIG_DIR / "architecture.png", dpi=180)
    plt.close(fig)


def save_verification_flow() -> None:
    fig, ax = plt.subplots(figsize=(11, 4.2))
    ax.axis("off")
    steps = [
        ("1. MNIST train\nPyTorch", 0.08, 0.72),
        ("2. int8 export\n.mem files", 0.35, 0.72),
        ("3. Python exact\nreference", 0.62, 0.72),
        ("4. XSim RTL\ncore + top UART recovery", 0.08, 0.28),
        ("5. Vivado\nbitstream", 0.35, 0.28),
        ("6. Board UART\naccuracy", 0.62, 0.28),
    ]
    for text, x, y in steps:
        rect = plt.Rectangle((x, y), 0.2, 0.18, facecolor="#eef7ed", edgecolor="#3a6b35", linewidth=1.4)
        ax.add_patch(rect)
        ax.text(x + 0.1, y + 0.09, text, ha="center", va="center", fontsize=10)

    arrows = [
        ((0.28, 0.81), (0.35, 0.81)),
        ((0.55, 0.81), (0.62, 0.81)),
        ((0.72, 0.72), (0.18, 0.46)),
        ((0.28, 0.37), (0.35, 0.37)),
        ((0.55, 0.37), (0.62, 0.37)),
    ]
    for start, end in arrows:
        ax.annotate("", xy=end, xytext=start, arrowprops=dict(arrowstyle="->", linewidth=1.4, color="#333333"))

    ax.text(0.86, 0.50, "Evidence:\n- metrics JSON\n- XSim logs\n- Vivado reports\n- board CSV", fontsize=10, va="center")
    ax.set_title("Verification Flow", fontsize=13, weight="bold")
    fig.tight_layout()
    fig.savefig(FIG_DIR / "verification_flow.png", dpi=180)
    plt.close(fig)


def save_results_chart() -> None:
    metrics = json.loads((RESULTS / "mnist_fc_metrics.json").read_text(encoding="ascii"))
    board_rows = list(csv.DictReader((RESULTS / "mnist_board_accuracy_100_conv1k9_conv2out16_fc10_profile.csv").open(encoding="ascii")))
    board_acc = sum(int(r["correct"]) for r in board_rows) / len(board_rows)
    python_acc = float(metrics["test_accuracy"])
    sample_acc = float(metrics["sample_accuracy"])

    labels = ["Python\n10k test", "Python\n100 sample", "FPGA board\n100 sample"]
    vals = [python_acc * 100.0, sample_acc * 100.0, board_acc * 100.0]
    colors = ["#4c78a8", "#59a14f", "#f28e2b"]

    fig, ax = plt.subplots(figsize=(8.5, 4.0))
    bars = ax.bar(labels, vals, color=colors)
    ax.set_ylim(0, 100)
    ax.set_ylabel("Accuracy (%)")
    ax.set_title("MNIST Accuracy Results", fontsize=13, weight="bold")
    ax.grid(axis="y", linestyle="--", alpha=0.35)
    for bar, val in zip(bars, vals):
        ax.text(bar.get_x() + bar.get_width() / 2, val + 1.2, f"{val:.2f}%", ha="center", fontsize=10)
    fig.tight_layout()
    fig.savefig(FIG_DIR / "accuracy_results.png", dpi=180)
    plt.close(fig)


def save_resource_chart() -> None:
    resources = [
        ("LUT", 3452, 63400),
        ("FF", 2172, 126800),
        ("BRAM tile", 53.5, 135),
        ("DSP48E1", 179, 240),
    ]
    labels = [r[0] for r in resources]
    pct = [r[1] / r[2] * 100.0 for r in resources]

    fig, ax = plt.subplots(figsize=(8.5, 4.0))
    bars = ax.bar(labels, pct, color=["#76b7b2", "#edc948", "#b07aa1", "#e15759"])
    ax.set_ylim(0, max(5.0, max(pct) * 1.4))
    ax.set_ylabel("Utilization (%)")
    ax.set_title("Post-Implementation Resource Utilization", fontsize=13, weight="bold")
    ax.grid(axis="y", linestyle="--", alpha=0.35)
    for bar, val, res in zip(bars, pct, resources):
        ax.text(
            bar.get_x() + bar.get_width() / 2,
            val + 0.1,
            f"{res[1]} / {res[2]}\n{val:.2f}%",
            ha="center",
            fontsize=9,
        )
    fig.tight_layout()
    fig.savefig(FIG_DIR / "resource_utilization.png", dpi=180)
    plt.close(fig)


def save_confusion_matrix() -> None:
    rows = list(csv.DictReader((RESULTS / "mnist_board_accuracy_100_conv1k9_conv2out16_fc10_profile.csv").open(encoding="ascii")))
    mat = np.zeros((10, 10), dtype=int)
    for row in rows:
        mat[int(row["label"]), int(row["fpga_pred"])] += 1

    fig, ax = plt.subplots(figsize=(6.2, 5.4))
    im = ax.imshow(mat, cmap="Blues")
    ax.set_xlabel("FPGA prediction")
    ax.set_ylabel("Label")
    ax.set_title("Board Evaluation Confusion Matrix (100 samples)", fontsize=12, weight="bold")
    ax.set_xticks(range(10))
    ax.set_yticks(range(10))
    for y in range(10):
        for x in range(10):
            if mat[y, x]:
                ax.text(x, y, str(mat[y, x]), ha="center", va="center", fontsize=8)
    fig.colorbar(im, ax=ax, fraction=0.046, pad=0.04)
    fig.tight_layout()
    fig.savefig(FIG_DIR / "board_confusion_matrix.png", dpi=180)
    plt.close(fig)


def main() -> None:
    save_architecture()
    save_verification_flow()
    save_results_chart()
    save_resource_chart()
    save_confusion_matrix()
    print(f"REPORT_FIGURES_PASS {FIG_DIR}")


if __name__ == "__main__":
    main()

