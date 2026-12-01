#!/usr/bin/env python3
"""
Export PlantVillage MobileNetV2 (38-class) to ncnn for on-device leaf health.

Source (public):
  https://huggingface.co/Daksh159/plant-disease-mobilenetv2
  File: mobilenetv2_plant.pth
  Dataset: PlantVillage / New Plant Diseases Dataset (Augmented)

App maps classes → green (healthy*) vs yellow (disease / chlorosis).

Outputs under mobile/assets/models/:
  leaf_health.param / leaf_health.bin / leaf_labels.json
"""

from __future__ import annotations

import json
import subprocess
import sys
import urllib.request
import zipfile
from pathlib import Path

import torch
import torch.nn as nn
from torchvision import models

ROOT = Path(__file__).resolve().parents[1]
OUT_DIR = ROOT / "mobile" / "assets" / "models"
WORK = ROOT / "tools" / "_leaf_export_work"
ONNX_PATH = WORK / "leaf_health.onnx"
NCNN_TAG = "20250916"

CLASS_NAMES = [
    "Apple___Apple_scab",
    "Apple___Black_rot",
    "Apple___Cedar_apple_rust",
    "Apple___healthy",
    "Blueberry___healthy",
    "Cherry_(including_sour)___Powdery_mildew",
    "Cherry_(including_sour)___healthy",
    "Corn_(maize)___Cercospora_leaf_spot Gray_leaf_spot",
    "Corn_(maize)___Common_rust_",
    "Corn_(maize)___Northern_Leaf_Blight",
    "Corn_(maize)___healthy",
    "Grape___Black_rot",
    "Grape___Esca_(Black_Measles)",
    "Grape___Leaf_blight_(Isariopsis_Leaf_Spot)",
    "Grape___healthy",
    "Orange___Haunglongbing_(Citrus_greening)",
    "Peach___Bacterial_spot",
    "Peach___healthy",
    "Pepper,_bell___Bacterial_spot",
    "Pepper,_bell___healthy",
    "Potato___Early_blight",
    "Potato___Late_blight",
    "Potato___healthy",
    "Raspberry___healthy",
    "Soybean___healthy",
    "Squash___Powdery_mildew",
    "Strawberry___Leaf_scorch",
    "Strawberry___healthy",
    "Tomato___Bacterial_spot",
    "Tomato___Early_blight",
    "Tomato___Late_blight",
    "Tomato___Leaf_Mold",
    "Tomato___Septoria_leaf_spot",
    "Tomato___Spider_mites Two-spotted_spider_mite",
    "Tomato___Target_Spot",
    "Tomato___Tomato_Yellow_Leaf_Curl_Virus",
    "Tomato___Tomato_mosaic_virus",
    "Tomato___healthy",
]


def is_healthy(name: str) -> bool:
    return "healthy" in name.lower()


def download_weights() -> Path:
    WORK.mkdir(parents=True, exist_ok=True)
    try:
        from huggingface_hub import hf_hub_download

        return Path(
            hf_hub_download(
                repo_id="Daksh159/plant-disease-mobilenetv2",
                filename="mobilenetv2_plant.pth",
            )
        )
    except Exception as e:
        print("HF hub failed:", e)
        url = (
            "https://huggingface.co/Daksh159/plant-disease-mobilenetv2"
            "/resolve/main/mobilenetv2_plant.pth"
        )
        dest = WORK / "mobilenetv2_plant.pth"
        if not dest.exists():
            urllib.request.urlretrieve(url, dest)
        return dest


def try_load_class_names(ckpt_dir: Path) -> list[str]:
    # Prefer upstream class_names.json if present next to snapshot
    for p in [
        ckpt_dir / "class_names.json",
        ckpt_dir.parent / "class_names.json",
    ]:
        if p.exists():
            data = json.loads(p.read_text(encoding="utf-8"))
            if isinstance(data, list) and len(data) == 38:
                return data
            if isinstance(data, dict) and "classes" in data:
                return list(data["classes"])
    try:
        from huggingface_hub import hf_hub_download

        path = hf_hub_download(
            repo_id="Daksh159/plant-disease-mobilenetv2",
            filename="class_names.json",
        )
        data = json.loads(Path(path).read_text(encoding="utf-8"))
        if isinstance(data, list):
            return data
        if isinstance(data, dict) and "classes" in data:
            return list(data["classes"])
    except Exception as e:
        print("class_names.json not found, using built-in list:", e)
    return CLASS_NAMES


def build_model() -> nn.Module:
    """Match Daksh159: classifier[1] = Sequential(Dropout, Linear(38))."""
    m = models.mobilenet_v2(weights=None)
    in_features = m.classifier[1].in_features
    m.classifier[1] = nn.Sequential(
        nn.Dropout(p=0.2),
        nn.Linear(in_features, 38),
    )
    return m


def load_checkpoint(model: nn.Module, ckpt_path: Path) -> None:
    obj = torch.load(ckpt_path, map_location="cpu", weights_only=False)
    if isinstance(obj, nn.Module):
        model.load_state_dict(obj.state_dict())
        return
    if not isinstance(obj, dict):
        raise TypeError(f"unexpected checkpoint type: {type(obj)}")

    sd = obj.get("state_dict", obj.get("model", obj))
    if isinstance(sd, nn.Module):
        model.load_state_dict(sd.state_dict())
        return

    cleaned = {}
    for k, v in sd.items():
        nk = k
        for pfx in ("module.", "model.", "backbone."):
            if nk.startswith(pfx):
                nk = nk[len(pfx) :]
        cleaned[nk] = v

    missing, unexpected = model.load_state_dict(cleaned, strict=False)
    print("strict=False missing:", missing)
    print("strict=False unexpected:", unexpected)
    if any("classifier" in m for m in missing):
        raise RuntimeError(
            f"classifier weights not loaded (missing={missing}, unexpected={unexpected})"
        )


def ensure_onnx2ncnn() -> Path:
    tools_dir = WORK / "ncnn_tools"
    exe = tools_dir / "onnx2ncnn.exe"
    if exe.exists():
        return exe
    url = (
        f"https://github.com/Tencent/ncnn/releases/download/{NCNN_TAG}/"
        f"ncnn-{NCNN_TAG}-windows-vs2022.zip"
    )
    zip_path = WORK / "ncnn-win.zip"
    if not zip_path.exists():
        print("Downloading ncnn windows tools…")
        urllib.request.urlretrieve(url, zip_path)
    tools_dir.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(zip_path, "r") as zf:
        members = [m for m in zf.namelist() if m.endswith("onnx2ncnn.exe")]
        if not members:
            raise RuntimeError("onnx2ncnn.exe missing in zip")
        member = members[0]
        base = member.rsplit("/", 1)[0]
        for m in zf.namelist():
            if m == base or not m.startswith(base):
                continue
            name = m.rsplit("/", 1)[-1]
            if not name:
                continue
            if name.lower().endswith((".dll", ".exe")):
                (tools_dir / name).write_bytes(zf.read(m))
    if not exe.exists():
        raise RuntimeError("failed to extract onnx2ncnn.exe")
    return exe


def main() -> int:
    print("=== PlantVillage MobileNetV2 → ncnn ===")
    ckpt = download_weights()
    print("weights:", ckpt)
    names = try_load_class_names(ckpt.parent)
    print("classes:", len(names))

    model = build_model()
    load_checkpoint(model, ckpt)
    model.eval()

    WORK.mkdir(parents=True, exist_ok=True)
    dummy = torch.randn(1, 3, 224, 224)
    torch.onnx.export(
        model,
        dummy,
        str(ONNX_PATH),
        input_names=["input"],
        output_names=["logits"],
        opset_version=13,
        dynamo=False,
    )
    print("ONNX:", ONNX_PATH, ONNX_PATH.stat().st_size)

    # smoke: softmax argmax on random should run
    with torch.no_grad():
        logits = model(dummy)
        print("logits shape:", tuple(logits.shape), "sample:", logits[0, :4].tolist())

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    param = OUT_DIR / "leaf_health.param"
    bin_path = OUT_DIR / "leaf_health.bin"
    exe = ensure_onnx2ncnn()
    cmd = [str(exe), str(ONNX_PATH), str(param), str(bin_path)]
    print("Running:", " ".join(cmd))
    subprocess.check_call(cmd, cwd=str(exe.parent))
    print("param", param.stat().st_size, "bin", bin_path.stat().st_size)

    healthy = [i for i, n in enumerate(names) if is_healthy(n)]
    labels = {
        "labels": names,
        "binary": ["green", "yellow"],
        "vi": {"green": "Xanh (khỏe)", "yellow": "Vàng / bệnh"},
        "healthy_indices": healthy,
        "input": 224,
        "mean": [0.485, 0.456, 0.406],
        "std": [0.229, 0.224, 0.225],
        "source_url": "https://huggingface.co/Daksh159/plant-disease-mobilenetv2",
        "source_file": "mobilenetv2_plant.pth",
        "dataset": "PlantVillage / New Plant Diseases Dataset (Augmented)",
        "mapping": "healthy* → green; all other classes → yellow (diseased/chlorosis)",
    }
    (OUT_DIR / "leaf_labels.json").write_text(
        json.dumps(labels, indent=2, ensure_ascii=False), encoding="utf-8"
    )
    print("OK →", OUT_DIR)
    return 0


if __name__ == "__main__":
    sys.exit(main())
