from __future__ import annotations

from pathlib import Path
import argparse
import csv
import json
import random

import numpy as np
import torch
from torch import nn
import torch.nn.functional as F
from torch.utils.data import DataLoader, Subset
from torchvision import datasets, transforms

from gen_demo_model import (
    MEM,
    CONV1_SHIFT,
    CONV2_SHIFT,
    conv1_pool,
    conv2_pool,
    fc_logits,
    write_mem,
)


ROOT = Path(__file__).resolve().parents[1]
DATA_DIR = ROOT / "data"
MODELS_DIR = ROOT / "models"
RESULTS_DIR = ROOT / "results"
EVAL_MEM_DIR = MEM / "mnist_eval"


def round_ste(x: torch.Tensor) -> torch.Tensor:
    return (torch.round(x) - x).detach() + x


def floor_ste(x: torch.Tensor) -> torch.Tensor:
    return (torch.floor(x) - x).detach() + x


def clamp_ste(x: torch.Tensor, lo: float, hi: float) -> torch.Tensor:
    clipped = torch.clamp(x, lo, hi)
    return (clipped - x).detach() + x


def quant_weight(w: torch.Tensor) -> torch.Tensor:
    return clamp_ste(round_ste(w), -127.0, 127.0)


def quant_bias(b: torch.Tensor) -> torch.Tensor:
    return round_ste(b)


def requant_relu(x: torch.Tensor, shift: int) -> torch.Tensor:
    x = torch.relu(x)
    x = floor_ste(x / float(1 << shift))
    return clamp_ste(x, 0.0, 255.0)


class QuantMNIST(nn.Module):
    def __init__(self) -> None:
        super().__init__()
        self.w1 = nn.Parameter(torch.empty(8, 1, 3, 3))
        self.b1 = nn.Parameter(torch.zeros(8))
        self.w2 = nn.Parameter(torch.empty(16, 8, 3, 3))
        self.b2 = nn.Parameter(torch.zeros(16))
        self.wfc = nn.Parameter(torch.empty(10, 7 * 7 * 16))
        self.bfc = nn.Parameter(torch.zeros(10))
        self.reset_parameters()

    def reset_parameters(self) -> None:
        nn.init.uniform_(self.w1, -2.0, 2.0)
        nn.init.uniform_(self.w2, -2.0, 2.0)
        nn.init.uniform_(self.wfc, -2.0, 2.0)
        nn.init.uniform_(self.b1, -32.0, 32.0)
        nn.init.uniform_(self.b2, -32.0, 32.0)
        nn.init.uniform_(self.bfc, -32.0, 32.0)

    def forward(self, x: torch.Tensor) -> torch.Tensor:
        # MNIST tensors arrive in [0, 1]; hardware receives uint8 pixels.
        x = round_ste(x * 255.0)
        x = F.conv2d(x, quant_weight(self.w1), quant_bias(self.b1), padding=1)
        x = F.max_pool2d(requant_relu(x, CONV1_SHIFT), 2)
        x = F.conv2d(x, quant_weight(self.w2), quant_bias(self.b2), padding=1)
        x = F.max_pool2d(requant_relu(x, CONV2_SHIFT), 2)
        x = x.permute(0, 2, 3, 1).contiguous().view(x.shape[0], -1)
        return F.linear(x, quant_weight(self.wfc), quant_bias(self.bfc))

    def export_ints(self) -> dict[str, list[int]]:
        def q8(t: torch.Tensor) -> list[int]:
            return torch.clamp(torch.round(t.detach().cpu()), -127, 127).to(torch.int32).view(-1).tolist()

        def q32(t: torch.Tensor) -> list[int]:
            return torch.round(t.detach().cpu()).to(torch.int32).view(-1).tolist()

        return {
            "w1": q8(self.w1),
            "b1": q32(self.b1),
            "w2": q8(self.w2),
            "b2": q32(self.b2),
            "wfc": q8(self.wfc),
            "bfc": q32(self.bfc),
        }


def make_loader(train: bool, batch_size: int, limit: int | None, shuffle: bool) -> DataLoader:
    ds = datasets.MNIST(
        root=str(DATA_DIR),
        train=train,
        download=True,
        transform=transforms.ToTensor(),
    )
    if limit is not None:
        ds = Subset(ds, list(range(limit)))
    return DataLoader(ds, batch_size=batch_size, shuffle=shuffle, num_workers=0)


@torch.no_grad()
def evaluate(model: nn.Module, loader: DataLoader, device: torch.device) -> tuple[int, int, float]:
    model.eval()
    correct = 0
    total = 0
    loss_total = 0.0
    for x, y in loader:
        x = x.to(device)
        y = y.to(device)
        logits = model(x)
        loss = F.cross_entropy(logits, y)
        loss_total += float(loss.item()) * y.numel()
        correct += int((logits.argmax(dim=1) == y).sum().item())
        total += int(y.numel())
    return correct, total, loss_total / max(total, 1)


def tensor_to_u8_image(x: torch.Tensor) -> list[int]:
    flat = torch.round(x.squeeze(0) * 255.0).clamp(0, 255).to(torch.uint8).view(-1)
    return [int(v) for v in flat.tolist()]


def exact_predict(image: list[int], weights: dict[str, list[int]]) -> tuple[int, list[int]]:
    p1 = conv1_pool(image, weights["w1"], weights["b1"])
    p2 = conv2_pool(p1, weights["w2"], weights["b2"])
    logits = fc_logits(p2, weights["wfc"], weights["bfc"])
    pred = max(range(10), key=lambda i: logits[i])
    return pred, logits


def write_eval_samples(
    model: QuantMNIST,
    weights: dict[str, list[int]],
    sample_count: int,
    device: torch.device,
) -> dict[str, object]:
    EVAL_MEM_DIR.mkdir(parents=True, exist_ok=True)
    for old in EVAL_MEM_DIR.glob("*.mem"):
        old.unlink()

    ds = datasets.MNIST(
        root=str(DATA_DIR),
        train=False,
        download=False,
        transform=transforms.ToTensor(),
    )

    rows: list[dict[str, object]] = []
    first_correct: tuple[list[int], int, int, list[int]] | None = None
    checked = 0
    correct = 0

    model.eval()
    with torch.no_grad():
        for idx in range(len(ds)):
            x, label = ds[idx]
            image = tensor_to_u8_image(x)
            pred, logits = exact_predict(image, weights)
            checked += 1
            if pred == int(label):
                correct += 1
                if first_correct is None:
                    first_correct = (image, int(label), pred, logits)
            if len(rows) < sample_count:
                path = EVAL_MEM_DIR / f"sample_{len(rows):03d}_label_{int(label)}.mem"
                write_mem(path, image, 8)
                rows.append(
                    {
                        "index": idx,
                        "file": path.name,
                        "label": int(label),
                        "python_pred": pred,
                        "correct": int(pred == int(label)),
                    }
                )
            if checked >= max(sample_count, 1000):
                break

    if first_correct is None:
        raise RuntimeError("no correctly classified test sample found for simulation image")

    with (EVAL_MEM_DIR / "labels.csv").open("w", newline="", encoding="ascii") as f:
        writer = csv.DictWriter(f, fieldnames=["index", "file", "label", "python_pred", "correct"])
        writer.writeheader()
        writer.writerows(rows)

    image, label, pred, logits = first_correct
    write_mem(MEM / "image.mem", image, 8)
    write_mem(MEM / "expected_digit.mem", [label], 8)
    (MEM / "reference_logits.txt").write_text(
        "\n".join(f"{i}: {logit}" for i, logit in enumerate(logits)) + f"\npredicted: {pred}\nlabel: {label}\n",
        encoding="ascii",
    )

    return {
        "sample_count": len(rows),
        "sample_accuracy": sum(int(row["correct"]) for row in rows) / max(len(rows), 1),
        "first_1000_accuracy": correct / max(checked, 1),
        "simulation_label": label,
        "simulation_prediction": pred,
    }


def export_mem(model: QuantMNIST, sample_count: int, device: torch.device) -> dict[str, object]:
    weights = model.export_ints()
    MEM.mkdir(parents=True, exist_ok=True)
    write_mem(MEM / "w1.mem", weights["w1"], 8)
    write_mem(MEM / "b1.mem", weights["b1"], 32)
    write_mem(MEM / "w2.mem", weights["w2"], 8)
    write_mem(MEM / "b2.mem", weights["b2"], 32)
    write_mem(MEM / "wfc.mem", weights["wfc"], 8)
    write_mem(MEM / "bfc.mem", weights["bfc"], 32)
    return write_eval_samples(model, weights, sample_count, device)


def main() -> None:
    parser = argparse.ArgumentParser(description="Train/export fixed-point MNIST CNN")
    parser.add_argument("--epochs", type=int, default=5)
    parser.add_argument("--batch-size", type=int, default=128)
    parser.add_argument("--lr", type=float, default=0.01)
    parser.add_argument("--train-limit", type=int, default=0, help="0 means full train set")
    parser.add_argument("--test-limit", type=int, default=0, help="0 means full test set")
    parser.add_argument("--eval-samples", type=int, default=100)
    parser.add_argument("--seed", type=int, default=20260621)
    args = parser.parse_args()

    random.seed(args.seed)
    np.random.seed(args.seed)
    torch.manual_seed(args.seed)
    torch.set_num_threads(max(1, min(torch.get_num_threads(), 6)))

    device = torch.device("cpu")
    train_limit = args.train_limit or None
    test_limit = args.test_limit or None
    train_loader = make_loader(True, args.batch_size, train_limit, True)
    test_loader = make_loader(False, args.batch_size, test_limit, False)

    model = QuantMNIST().to(device)
    optimizer = torch.optim.Adam(model.parameters(), lr=args.lr)

    history: list[dict[str, float]] = []
    for epoch in range(1, args.epochs + 1):
        model.train()
        running_loss = 0.0
        seen = 0
        for x, y in train_loader:
            x = x.to(device)
            y = y.to(device)
            optimizer.zero_grad(set_to_none=True)
            logits = model(x)
            loss = F.cross_entropy(logits, y)
            loss.backward()
            optimizer.step()
            running_loss += float(loss.item()) * y.numel()
            seen += int(y.numel())

        correct, total, test_loss = evaluate(model, test_loader, device)
        train_loss = running_loss / max(seen, 1)
        acc = correct / max(total, 1)
        row = {
            "epoch": float(epoch),
            "train_loss": train_loss,
            "test_loss": test_loss,
            "test_accuracy": acc,
        }
        history.append(row)
        print(
            f"epoch={epoch} train_loss={train_loss:.4f} "
            f"test_loss={test_loss:.4f} test_accuracy={acc:.4f}"
        )

    MODELS_DIR.mkdir(parents=True, exist_ok=True)
    torch.save({"model": model.state_dict(), "args": vars(args), "history": history}, MODELS_DIR / "mnist_qat.pt")

    export_info = export_mem(model, args.eval_samples, device)
    correct, total, test_loss = evaluate(model, test_loader, device)
    metrics = {
        "epochs": args.epochs,
        "train_limit": train_limit,
        "test_limit": test_limit,
        "test_correct": correct,
        "test_total": total,
        "test_accuracy": correct / max(total, 1),
        "test_loss": test_loss,
        "conv1_shift": CONV1_SHIFT,
        "conv2_shift": CONV2_SHIFT,
        **export_info,
    }
    RESULTS_DIR.mkdir(parents=True, exist_ok=True)
    (RESULTS_DIR / "mnist_qat_metrics.json").write_text(json.dumps(metrics, indent=2) + "\n", encoding="ascii")
    print("EXPORT_MEM_PASS")
    print(json.dumps(metrics, indent=2))


if __name__ == "__main__":
    main()
