import os, numpy as np

np.random.seed(42)
OUT_DIR = os.path.dirname(os.path.abspath(__file__))

def extract_features_rtl_exact(samples_32):
    s = np.clip(samples_32.astype(np.int32), -2048, 2047)
    energy = int(np.sum(np.abs(s)))
    feats = np.zeros(16, dtype=np.int8)
    for k in range(16):
        pair = abs(int(s[2 * k]) + int(s[2 * k + 1]))
        feats[k] = np.int8(min(127, pair >> 5))
    return energy, feats

def generate_sample(cls):
    t = np.arange(32)
    noise = np.random.randint(-25, 26, size=32)
    if cls == 0:
        sig = np.random.randint(-35, 36, size=32)
    elif cls == 1:
        sig = (900 * np.sin(2 * np.pi * t / 16.0) + noise).astype(np.int32)
    elif cls == 2:
        sig = (1100 * np.sin(2 * np.pi * t / 4.0) + noise).astype(np.int32)
    else:
        sig = noise.copy()
        sig[4:10] += 1600
        sig[20:26] -= 1500
    return np.clip(sig, -2048, 2047)

X_tr, Y_tr = [], []
for _ in range(400):
    for c in range(4):
        _, f = extract_features_rtl_exact(generate_sample(c))
        X_tr.append(f.astype(np.float32) / 128.0)
        Y_tr.append(c)
X_tr, Y_tr = np.array(X_tr), np.array(Y_tr)

W1, b1 = np.random.randn(16, 16) * 0.4, np.zeros(16)
W2, b2 = np.random.randn(4, 16) * 0.4, np.zeros(4)

for ep in range(450):
    if ep in (250, 350):
        W1[np.abs(W1) < np.percentile(np.abs(W1), 68)] = 0.0
        W2[np.abs(W2) < np.percentile(np.abs(W2), 65)] = 0.0
    h_pre = X_tr @ W1.T + b1
    h = np.maximum(0, h_pre)
    logits = h @ W2.T + b2
    probs = np.exp(logits - np.max(logits, axis=1, keepdims=True))
    probs /= np.sum(probs, axis=1, keepdims=True)
    dl = probs
    dl[np.arange(len(Y_tr)), Y_tr] -= 1.0
    dl /= len(Y_tr)
    dh = (dl @ W2) * (h_pre > 0)
    m1 = (W1 != 0) if ep >= 250 else 1.0
    m2 = (W2 != 0) if ep >= 250 else 1.0
    W1 -= 0.08 * (dh.T @ X_tr) * m1
    b1 -= 0.08 * np.sum(dh, axis=0)
    W2 -= 0.08 * (dl.T @ h) * m2
    b2 -= 0.08 * np.sum(dl, axis=0)

W1_q = np.clip(np.round(W1 * 64.0), -127, 127).astype(np.int8)
b1_q = np.clip(np.round(b1 * 64.0), -127, 127).astype(np.int8)
W2_q = np.clip(np.round(W2 * 64.0), -127, 127).astype(np.int8)
b2_q = np.clip(np.round(b2 * 64.0), -127, 127).astype(np.int8)

def encode_rle(W):
    out = []
    for row in W:
        entries, z = [], 0
        for val in row:
            w = int(val)
            if w == 0 and z < 15:
                z += 1
            else:
                entries.append(((z & 0xF) << 8) | (w & 0xFF))
                z = 0
        while len(entries) < 16:
            entries.append(0xF00)
        out.extend(entries[:16])
    return out

def infer_rtl(feats):
    h = np.zeros(16, dtype=np.int8)
    exec_m = 0
    for n in range(16):
        acc = int(b1_q[n]) << 6
        for i in range(16):
            w, a = int(W1_q[n, i]), int(feats[i])
            if w != 0 and a != 0:
                acc += w * a
                exec_m += 1
        h[n] = np.int8(min(127, max(0, acc) >> 6))
    logits = np.zeros(4, dtype=np.int16)
    for n in range(4):
        acc = int(b2_q[n]) << 6
        for i in range(16):
            w, a = int(W2_q[n, i]), int(h[i])
            if w != 0 and a != 0:
                acc += w * a
                exec_m += 1
        logits[n] = np.int16(acc >> 6)
    pred = int(np.argmax(logits))
    return pred, int(logits[pred]), 320, exec_m

for fn, arr, fmt in [("weights_l1.hex", encode_rle(W1_q), "{:03X}\n"),
                     ("bias_l1.hex", [int(x) & 0xFF for x in b1_q], "{:02X}\n"),
                     ("weights_l2.hex", encode_rle(W2_q), "{:03X}\n"),
                     ("bias_l2.hex", [int(x) & 0xFF for x in b2_q], "{:02X}\n")]:
    with open(f"{OUT_DIR}/{fn}", "w") as f:
        for v in arr: f.write(fmt.format(v))

with open(f"{OUT_DIR}/sensor_stream.hex", "w") as fa, open(f"{OUT_DIR}/golden_expected.txt", "w") as fe:
    fe.write("Frame | TrueCls | Energy | PredCls | Score | ExecMACs | SkipMACs\n")
    ok, tot_all, ex_all = 0, 0, 0
    for fid in range(8):
        c = fid % 4
        smp = generate_sample(c)
        for s in smp: fa.write(f"{int(s) & 0xFFF:03X}\n")
        en, ft = extract_features_rtl_exact(smp)
        pr, sc, tm, em = infer_rtl(ft)
        ok += int(pr == c); tot_all += tm; ex_all += em
        fe.write(f"  {fid}   |    {c}    | {en:6d} |    {pr}    | {sc:5d} |   {em:3d}    |   {tm - em:3d}\n")

print(f"W1 Sparsity: {100*np.mean(W1_q==0):.1f}% | W2 Sparsity: {100*np.mean(W2_q==0):.1f}%")
print(f"MAC Savings: {100*(tot_all-ex_all)/tot_all:.1f}% ({ex_all}/{tot_all} MACs) | Accuracy: {ok}/8")
