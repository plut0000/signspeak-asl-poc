#!/usr/bin/env python3
"""Export the v3.0.1 BiLSTM from ONNX into the flat float32 file the Swift app loads.

Usage (from the repo root):
    python3 swift/tools/export_weights.py

Writes swift/SignSpeak.swiftpm/Resources/bilstm200.bin and labels.json, then checks
a numpy forward pass of the exported weights against onnxruntime.

File layout: the ASCII magic "SSBL", uint32 version 1, uint32 float count, then
little-endian float32 arrays in this order (row-major, out x in, PyTorch gate
order i, f, g, o, and each LSTM bias is b_ih + b_hh):
  proj.W [128, 450], proj.b [128]
  for layer in (0, 1), for direction in (forward, reverse):
      W_ih [512, in], W_hh [512, 128], b [512]      (in = 128 for layer 0, 256 for layer 1)
  attn.w [256], attn.b [1]
  head.W [200, 256], head.b [200]
"""
import json
import struct
import sys
from pathlib import Path

import numpy as np
import onnx
from onnx import numpy_helper

ROOT = Path(__file__).resolve().parents[2]
MODEL_DIR = ROOT / "models/asl-citizen-bilstm200"
ONNX_PATH = MODEL_DIR / "asl_citizen_bilstm200_rl.onnx"
OUT_DIR = ROOT / "swift/SignSpeak.swiftpm/Resources"
H = 128


def load_inits():
    model = onnx.load(str(ONNX_PATH), load_external_data=True)
    return {i.name: numpy_helper.to_array(i).astype(np.float32) for i in model.graph.initializer}


def onnx_bias_to_torch(b_dir):
    """ONNX B row = [Wb_i, Wb_o, Wb_f, Wb_c, Rb_i, Rb_o, Rb_f, Rb_c] -> combined i, f, g, o."""
    wb, rb = b_dir[: 4 * H], b_dir[4 * H :]
    s = (wb + rb).reshape(4, H)  # i, o, f, c
    return np.concatenate([s[0], s[2], s[3], s[1]])


def collect(inits):
    arrays = [inits["val_2"].T.copy(), inits["proj.0.bias"]]
    biases = {0: inits["val_115"], 1: inits["val_225"]}
    for layer in (0, 1):
        for d, suffix in enumerate(("", "_reverse")):
            arrays.append(inits[f"lstm.weight_ih_l{layer}{suffix}"])
            arrays.append(inits[f"lstm.weight_hh_l{layer}{suffix}"])
            arrays.append(onnx_bias_to_torch(biases[layer][d]))
    arrays += [inits["val_240"].reshape(-1), inits["attn.bias"].reshape(-1)]
    arrays += [inits["head.1.weight"], inits["head.1.bias"]]
    return arrays


def sigmoid(x):
    return 1.0 / (1.0 + np.exp(-x))


def lstm_dir(x, w_ih, w_hh, b, reverse):
    T = x.shape[0]
    gx = x @ w_ih.T + b
    h = np.zeros(H, np.float32)
    c = np.zeros(H, np.float32)
    out = np.zeros((T, H), np.float32)
    order = range(T - 1, -1, -1) if reverse else range(T)
    for t in order:
        g = gx[t] + w_hh @ h
        i, f, gg, o = sigmoid(g[:H]), sigmoid(g[H : 2 * H]), np.tanh(g[2 * H : 3 * H]), sigmoid(g[3 * H :])
        c = f * c + i * gg
        h = o * np.tanh(c)
        out[t] = h
    return out


def forward(arrays, feats):
    it = iter(arrays)
    pw, pb = next(it), next(it)
    x = np.maximum(feats @ pw.T + pb, 0)
    for _layer in (0, 1):
        f = lstm_dir(x, next(it), next(it), next(it), False)
        r = lstm_dir(x, next(it), next(it), next(it), True)
        x = np.concatenate([f, r], axis=1)
    aw, ab = next(it), next(it)
    scores = x @ aw + ab[0]
    a = np.exp(scores - scores.max())
    a /= a.sum()
    pooled = (x * a[:, None]).sum(axis=0)
    hw, hb = next(it), next(it)
    return hw @ pooled + hb


def main():
    inits = load_inits()
    arrays = collect(inits)
    flat = np.concatenate([a.reshape(-1) for a in arrays]).astype("<f4")
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    with open(OUT_DIR / "bilstm200.bin", "wb") as fh:
        fh.write(b"SSBL")
        fh.write(struct.pack("<II", 1, flat.size))
        fh.write(flat.tobytes())
    labels = json.loads((MODEL_DIR / "label_map200.json").read_text())["id_to_gloss"]
    glosses = [labels[str(i)] for i in range(len(labels))]
    (OUT_DIR / "labels.json").write_text(json.dumps(glosses, indent=0) + "\n")
    print(f"wrote {flat.size} floats ({flat.nbytes / 1e6:.2f} MB), {len(glosses)} labels")

    import onnxruntime as ort

    sess = ort.InferenceSession(str(ONNX_PATH), providers=["CPUExecutionProvider"])
    rng = np.random.default_rng(3)
    worst = 0.0
    for _ in range(3):
        feats = (rng.standard_normal((200, 450)) * 0.5).astype(np.float32)
        ref = sess.run(["logits"], {"features": feats[None]})[0][0]
        ours = forward(arrays, feats)
        worst = max(worst, float(np.abs(ref - ours).max()))
    print(f"numpy vs onnxruntime max |logit diff| = {worst:.2e}")
    if worst > 1e-3:
        sys.exit("mismatch")


if __name__ == "__main__":
    main()
