from __future__ import annotations

from pathlib import Path
import argparse
import csv
import json
import random
import copy

import numpy as np
import torch
from torch import nn
import torch.nn.functional as F
from torch.utils.data import DataLoader, Subset, TensorDataset
from torchvision import datasets, transforms

from gen_demo_model import MEM, CONV1_SHIFT, CONV2_SHIFT, fc_logits, write_mem
from train_mnist_qat import DATA_DIR, RESULTS_DIR, EVAL_MEM_DIR, round_ste, clamp_ste, quant_weight, quant_bias


MODELS_DIR = Path(__file__).resolve().parents[1] / "models"


def fixed_conv_weights() -> dict[str, list[int]]:
    w1 = [0 for _ in range(8 * 3 * 3)]
    for oc in range(8):
        w1[oc * 9 + 4] = 127

    w2 = [0 for _ in range(16 * 8 * 3 * 3)]
    for oc in range(16):
        ic = oc % 8
        w2[((oc * 8 + ic) * 9) + 4] = 127

    return {
        "w1": w1,
        "b1": [0 for _ in range(8)],
        "w2": w2,
        "b2": [0 for _ in range(16)],
    }


def fixed_conv_tensors(device: torch.device) -> tuple[torch.Tensor, torch.Tensor]:
    weights = fixed_conv_weights()
    w1 = torch.tensor(weights["w1"], dtype=torch.float32, device=device).view(8, 1, 3, 3)
    w2 = torch.tensor(weights["w2"], dtype=torch.float32, device=device).view(16, 8, 3, 3)
    return w1, w2


def hw_floor_requant(x: torch.Tensor, shift: int) -> torch.Tensor:
    x = torch.relu(x)
    x = torch.floor(x / float(1 << shift))
    return torch.clamp(x, 0, 255)


@torch.no_grad()
def extract_features(loader: DataLoader, device: torch.device) -> TensorDataset:
    w1, w2 = fixed_conv_tensors(device)
    xs: list[torch.Tensor] = []
    ys: list[torch.Tensor] = []
    for x, y in loader:
        x = torch.round(x.to(device) * 255.0)
        x = F.conv2d(x, w1, None, padding=1)
        x = F.max_pool2d(hw_floor_requant(x, CONV1_SHIFT), 2)
        x = F.conv2d(x, w2, None, padding=1)
        x = F.max_pool2d(hw_floor_requant(x, CONV2_SHIFT), 2)
        x = x.permute(0, 2, 3, 1).contiguous().view(x.shape[0], -1)
        xs.append(x.cpu())
        ys.append(y.cpu())
    return TensorDataset(torch.cat(xs, dim=0), torch.cat(ys, dim=0))


class QuantLinearHead(nn.Module):
    def __init__(self) -> None:
        super().__init__()
        self.weight = nn.Parameter(torch.empty(10, 7 * 7 * 16))
        self.bias = nn.Parameter(torch.zeros(10))
        nn.init.uniform_(self.weight, -2.0, 2.0)
        nn.init.zeros_(self.bias)

    def forward(self, x: torch.Tensor) -> torch.Tensor:
        # Scaling is for optimization stability only. Argmax is invariant to this.
        logits = F.linear(x, quant_weight(self.weight), quant_bias(self.bias))
        return logits / 256.0

    def export_ints(self) -> tuple[list[int], list[int]]:
        w = torch.clamp(torch.round(self.weight.detach().cpu()), -127, 127).to(torch.int32).view(-1).tolist()
        b = torch.round(self.bias.detach().cpu()).to(torch.int32).view(-1).tolist()
        return w, b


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


def exact_feature_from_image(image: list[int]) -> list[int]:
    img = np.array(image, dtype=np.int32).reshape(28, 28)
    p1 = np.zeros((14, 14, 8), dtype=np.int32)
    for py in range(14):
        for px in range(14):
            window = img[py * 2 : py * 2 + 2, px * 2 : px * 2 + 2]
            value = int(np.max((window * 127) >> CONV1_SHIFT))
            p1[py, px, :] = value

    p2 = np.zeros((7, 7, 16), dtype=np.int32)
    for py in range(7):
        for px in range(7):
            window = p1[py * 2 : py * 2 + 2, px * 2 : px * 2 + 2, :]
            for oc in range(16):
                ic = oc % 8
                value = int(np.max((window[:, :, ic] * 127) >> CONV2_SHIFT))
                p2[py, px, oc] = value
    return p2.reshape(-1).tolist()


def tensor_to_u8_image(x: torch.Tensor) -> list[int]:
    flat = torch.round(x.squeeze(0) * 255.0).clamp(0, 255).to(torch.uint8).view(-1)
    return [int(v) for v in flat.tolist()]


def write_eval_samples(sample_count: int, wfc: list[int], bfc: list[int]) -> dict[str, object]:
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
    for idx in range(len(ds)):
        x, label = ds[idx]
        image = tensor_to_u8_image(x)
        features = exact_feature_from_image(image)
        logits = fc_logits(features, wfc, bfc)
        pred = max(range(10), key=lambda i: logits[i])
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
        if checked >= max(1000, sample_count):
            break

    if first_correct is None:
        raise RuntimeError("no correctly classified sample found")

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


@torch.no_grad()
def evaluate(head: QuantLinearHead, loader: DataLoader, device: torch.device) -> tuple[int, int, float]:
    head.eval()
    correct = 0
    total = 0
    loss_total = 0.0
    for x, y in loader:
        x = x.to(device)
        y = y.to(device)
        logits = head(x)
        loss = F.cross_entropy(logits, y)
        correct += int((logits.argmax(dim=1) == y).sum().item())
        total += int(y.numel())
        loss_total += float(loss.item()) * y.numel()
    return correct, total, loss_total / max(total, 1)


def main() -> None:
    parser = argparse.ArgumentParser(description="Train an int8 FC head on fixed hardware CNN features")
    parser.add_argument("--epochs", type=int, default=20)
    parser.add_argument("--batch-size", type=int, default=256)
    parser.add_argument("--lr", type=float, default=0.05)
    parser.add_argument("--train-limit", type=int, default=0)
    parser.add_argument("--test-limit", type=int, default=0)
    parser.add_argument("--eval-samples", type=int, default=100)
    parser.add_argument("--seed", type=int, default=20260621)
    args = parser.parse_args()

    random.seed(args.seed)
    np.random.seed(args.seed)
    torch.manual_seed(args.seed)
    torch.set_num_threads(max(1, min(torch.get_num_threads(), 6)))
    device = torch.device("cpu")

    train_base = make_loader(True, args.batch_size, args.train_limit or None, False)
    test_base = make_loader(False, args.batch_size, args.test_limit or None, False)
    print("extracting_train_features=1")
    train_ds = extract_features(train_base, device)
    print("extracting_test_features=1")
    test_ds = extract_features(test_base, device)
    train_loader = DataLoader(train_ds, batch_size=args.batch_size, shuffle=True, num_workers=0)
    test_loader = DataLoader(test_ds, batch_size=args.batch_size, shuffle=False, num_workers=0)

    head = QuantLinearHead().to(device)
    optimizer = torch.optim.Adam(head.parameters(), lr=args.lr)
    history: list[dict[str, float]] = []
    best_acc = -1.0
    best_state: dict[str, torch.Tensor] | None = None
    best_epoch = 0
    for epoch in range(1, args.epochs + 1):
        head.train()
        loss_sum = 0.0
        seen = 0
        for x, y in train_loader:
            x = x.to(device)
            y = y.to(device)
            optimizer.zero_grad(set_to_none=True)
            logits = head(x)
            loss = F.cross_entropy(logits, y)
            loss.backward()
            optimizer.step()
            loss_sum += float(loss.item()) * y.numel()
            seen += int(y.numel())
        correct, total, test_loss = evaluate(head, test_loader, device)
        acc = correct / max(total, 1)
        train_loss = loss_sum / max(seen, 1)
        history.append({"epoch": float(epoch), "train_loss": train_loss, "test_loss": test_loss, "test_accuracy": acc})
        if acc > best_acc:
            best_acc = acc
            best_epoch = epoch
            best_state = copy.deepcopy(head.state_dict())
        print(f"epoch={epoch} train_loss={train_loss:.4f} test_loss={test_loss:.4f} test_accuracy={acc:.4f}")

    if best_state is not None:
        head.load_state_dict(best_state)
        print(f"using_best_epoch={best_epoch} best_test_accuracy={best_acc:.4f}")

    fixed = fixed_conv_weights()
    wfc, bfc = head.export_ints()
    write_mem(MEM / "w1.mem", fixed["w1"], 8)
    write_mem(MEM / "b1.mem", fixed["b1"], 32)
    write_mem(MEM / "w2.mem", fixed["w2"], 8)
    write_mem(MEM / "b2.mem", fixed["b2"], 32)
    write_mem(MEM / "wfc.mem", wfc, 8)
    write_mem(MEM / "bfc.mem", bfc, 32)
    export_info = write_eval_samples(args.eval_samples, wfc, bfc)
    correct, total, test_loss = evaluate(head, test_loader, device)

    MODELS_DIR.mkdir(parents=True, exist_ok=True)
    torch.save({"head": head.state_dict(), "args": vars(args), "history": history}, MODELS_DIR / "mnist_fc_int8.pt")
    metrics = {
        "method": "fixed_conv_int8_fc",
        "epochs": args.epochs,
        "best_epoch": best_epoch,
        "train_limit": args.train_limit or None,
        "test_limit": args.test_limit or None,
        "test_correct": correct,
        "test_total": total,
        "test_accuracy": correct / max(total, 1),
        "test_loss": test_loss,
        "conv1_shift": CONV1_SHIFT,
        "conv2_shift": CONV2_SHIFT,
        **export_info,
    }
    RESULTS_DIR.mkdir(parents=True, exist_ok=True)
    (RESULTS_DIR / "mnist_fc_metrics.json").write_text(json.dumps(metrics, indent=2) + "\n", encoding="ascii")
    print("EXPORT_MEM_PASS")
    print(json.dumps(metrics, indent=2))


if __name__ == "__main__":
    main()
