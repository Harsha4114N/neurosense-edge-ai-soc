import json, math, struct, zlib

W, H = 1100, 460
buf = bytearray([255] * (W * H * 3))

G = {
    '0':[14,17,19,21,25,17,14],'1':[4,12,4,4,4,4,14],'2':[14,17,1,2,4,8,31],
    '3':[31,2,4,2,1,17,14],'4':[2,6,10,18,31,2,2],'5':[31,16,30,1,1,17,14],
    '6':[6,8,16,30,17,17,14],'7':[31,1,2,4,8,8,8],'8':[14,17,17,14,17,17,14],
    '9':[14,17,17,15,1,2,12],'.':[0,0,0,0,0,12,12],'%':[25,25,2,4,8,19,19],
    '-':[0,0,0,14,0,0,0],'(':[2,4,8,8,8,4,2],')':[8,4,2,2,2,4,8],
    ':':[0,12,12,0,12,12,0],'@':[14,17,23,21,23,16,14],' ':[0,0,0,0,0,0,0],
    'A':[14,17,17,31,17,17,17],'B':[30,17,17,30,17,17,30],'C':[14,17,16,16,16,17,14],
    'D':[28,18,17,17,17,18,28],'E':[31,16,16,30,16,16,31],'F':[31,16,16,30,16,16,16],
    'G':[14,17,16,23,17,17,15],'H':[17,17,17,31,17,17,17],'I':[14,4,4,4,4,4,14],
    'K':[17,18,20,24,20,18,17],'L':[16,16,16,16,16,16,31],'M':[17,27,21,21,17,17,17],
    'N':[17,17,25,21,19,17,17],'O':[14,17,17,17,17,17,14],'P':[30,17,17,30,16,16,16],
    'R':[30,17,17,30,20,18,17],'S':[15,16,16,14,1,1,30],'T':[31,4,4,4,4,4,4],
    'U':[17,17,17,17,17,17,14],'V':[17,17,17,17,17,10,4],'W':[17,17,17,21,21,27,17],
    'Y':[17,17,10,4,4,4,4],'Z':[31,1,2,4,8,16,31]
}

def rect(x0, y0, x1, y1, c):
    for y in range(max(0, int(y0)), min(H, int(y1))):
        for x in range(max(0, int(x0)), min(W, int(x1))):
            i = (y * W + x) * 3
            buf[i:i+3] = bytes(c)

def text(x, y, s, c=(30, 41, 59), sc=2):
    for idx, ch in enumerate(s.upper()):
        rows = G.get(ch, G[' '])
        for r, bits in enumerate(rows):
            for col in range(5):
                if bits & (16 >> col):
                    rect(x + idx*6*sc + col*sc, y + r*sc, x + idx*6*sc + (col+1)*sc, y + (r+1)*sc, c)
def line(x0, y0, x1, y1, c, t=2, dash=False):
    steps = max(abs(int(x1 - x0)), abs(int(y1 - y0)), 1)
    for k in range(steps + 1):
        if dash and (k // 8) % 2 == 1: continue
        x = x0 + (x1 - x0) * k / steps
        y = y0 + (y1 - y0) * k / steps
        rect(x - t, y - t, x + t + 1, y + t + 1, c)

res = json.load(open("signoff/power_sweep/power_results.json"))
sp = [0, 25, 50, 75, 90]
tot = [res[f"sp{s:02d}_gated"][3] for s in sp]
sleep = res["sleep_gated"][3]
delta = [round(t - sleep, 3) for t in tot]

text(145, 18, "NEUROSENSE SOC - POST-LAYOUT VCD POWER VS SPARSITY (SKY130 1.8V 100MHZ)", (15, 23, 42), 2)

# Left Panel: Total Power vs Sparsity
X0, Y0, X1, Y1 = 85, 385, 505, 85
text(145, 58, "TOTAL SOC POWER (MW)", (15, 23, 42), 2)
for v in [13.8, 14.2, 14.6, 15.0, 15.4]:
    yy = Y0 - (v - 13.7) / 1.8 * (Y0 - Y1)
    line(X0, yy, X1, yy, (226, 232, 240), 1)
    text(20, yy - 6, f"{v:.1f}", (71, 85, 105), 2)
rect(X0, Y1, X0+2, Y0, (51, 65, 85)); rect(X0, Y0, X1, Y0+2, (51, 65, 85))

ys_def = Y0 - (15.20 - 13.7) / 1.8 * (Y0 - Y1)
ys_slp = Y0 - (sleep - 13.7) / 1.8 * (Y0 - Y1)
line(X0, ys_def, X1, ys_def, (148, 163, 184), 1, True)
text(235, ys_def - 16, "VECTORLESS DEFAULT: 15.20 MW", (100, 116, 139), 1)
line(X0, ys_slp, X1, ys_slp, (16, 185, 129), 1, True)
text(245, ys_slp + 6, f"SLEEP CLOCK FLOOR: {sleep:.2f} MW", (5, 150, 105), 1)

pts = [(X0 + 25 + s / 90.0 * (X1 - X0 - 50), Y0 - (v - 13.7) / 1.8 * (Y0 - Y1)) for s, v in zip(sp, tot)]
for i in range(len(pts)-1): line(pts[i][0], pts[i][1], pts[i+1][0], pts[i+1][1], (2, 132, 199), 2)
for (px, py), s, v in zip(pts, sp, tot):
    rect(px-5, py-5, px+6, py+6, (3, 105, 161))
    text(px - 18, Y0 + 12, f"{s}%", (51, 65, 85), 2)
    text(px - 22, py - 20, f"{v:.2f}", (2, 132, 199), 1)

# Right Panel: Active Compute Dynamic Power (Total - Sleep)
BX0, BY0, BX1, BY1 = 620, 385, 1045, 85
text(650, 58, "ACTIVE COMPUTE POWER: TOTAL - SLEEP (MW)", (15, 23, 42), 2)
for v in [0.0, 0.2, 0.4, 0.6, 0.8]:
    yy = BY0 - v / 0.85 * (BY0 - BY1)
    line(BX0, yy, BX1, yy, (226, 232, 240), 1)
    text(565, yy - 6, f"{v:.1f}", (71, 85, 105), 2)
rect(BX0, BY1, BX0+2, BY0, (51, 65, 85)); rect(BX0, BY0, BX1, BY0+2, (51, 65, 85))

cols = [(249,115,22), (251,146,60), (56,189,248), (2,132,199), (3,105,161)]
for idx, (s, d, col) in enumerate(zip(sp, delta, cols)):
    cx = BX0 + 48 + idx * 80
    top = BY0 - d / 0.85 * (BY0 - BY1)
    rect(cx - 22, top, cx + 22, BY0, col)
    text(cx - 18, BY0 + 12, f"{s}%", (51, 65, 85), 2)
    text(cx - 26, top - 16, f"{d:.2f} MW", col, 1)

def chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)

raw = b"".join(b"\x00" + bytes(buf[y*W*3:(y+1)*W*3]) for y in range(H))
png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", W, H, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
open("docs/power_vs_sparsity.png", "wb").write(png)
print("Saved docs/power_vs_sparsity.png")
