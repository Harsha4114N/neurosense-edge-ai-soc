import numpy as np

def rle_encode_decode_check(trials=500):
    rng = np.random.default_rng(2026)
    for t in range(trials):
        sp = rng.uniform(0.0, 0.98)
        W = rng.integers(-127, 127, size=16, dtype=np.int8)
        W[W == 0] = 1
        W[rng.random(16) < sp] = 0
        acts = rng.integers(-127, 127, size=16, dtype=np.int8)

        # RLE encode (max run z=15, max 16 slots)
        slots, z = [], 0
        for val in W:
            w = int(val)
            if w == 0 and z < 15: z += 1
            else:
                slots.append((z, w))
                z = 0
        while len(slots) < 16: slots.append((15, 0))

        # RTL-exact RLE decode + zero-skip MAC
        in_idx, acc_rle, exec_macs = 0, 0, 0
        for skip_z, w_val in slots[:16]:
            target = in_idx + skip_z
            if target >= 16: break
            a_val = int(acts[target])
            if w_val != 0 and a_val != 0:
                acc_rle += w_val * a_val
                exec_macs += 1
            in_idx = target + 1

        acc_ref = int(np.sum(W.astype(np.int32) * acts.astype(np.int32)))
        assert acc_rle == acc_ref, f"Mismatch on trial {t}: {acc_rle} != {acc_ref}"
    print(f"PASS: {trials}/{trials} constrained-random RLE sparse vectors matched bit-exact (0%-98% sparsity).")

if __name__ == "__main__":
    rle_encode_decode_check(500)
