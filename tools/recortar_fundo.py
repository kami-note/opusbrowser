"""Remove o fundo liso (#f6f7f9) de quadros PNG e grava PNGs RGBA.
Uso: python recortar_fundo.py ENTRADA_DIR SAIDA_DIR
1) rembg (isnet-anime) dá a máscara; 2) apaga fundo preso em vãos (cor ~= fundo exato);
3) tira o halo: encolhe a máscara 1 px e puxa a cor das bordas para dentro."""
import sys
from pathlib import Path
import numpy as np, cv2
from PIL import Image
from rembg import new_session, remove

BG = np.array([246, 247, 249], np.float32)
src, dst = Path(sys.argv[1]), Path(sys.argv[2]); dst.mkdir(parents=True, exist_ok=True)
sess = new_session("isnet-anime")

def processa(f):
    im = Image.open(f).convert("RGB"); W, H = im.size
    a = np.asarray(remove(im.resize((1024, 1024), Image.LANCZOS), session=sess).getchannel("A"), np.float32) / 255
    a = cv2.resize(a, (W, H), interpolation=cv2.INTER_CUBIC).clip(0, 1)
    rgb = np.asarray(im, np.float32)
    # fundo preso em vãos: cor praticamente idêntica ao fundo
    d = np.abs(rgb - BG).max(axis=2)
    a[(d < 5) & (a < 0.995)] = 0
    a[d < 2.5] = 0
    # cresce o fundo apagado só por pixels de cor quase igual ao fundo (limpa o pontilhado dos vãos)
    near_bg = (d < 16)
    bgm = (a == 0)
    for _ in range(10):
        g = cv2.dilate(bgm.astype(np.uint8), np.ones((3, 3), np.uint8)).astype(bool) & near_bg & ~bgm
        if not g.any(): break
        bgm |= g
    a[bgm] = 0
    # a máscara deve ser uma peça só: remove ilhas pequenas
    m = (a > 0.5).astype(np.uint8)
    n, lab, st, _ = cv2.connectedComponentsWithStats(m, 8)
    keep = np.zeros(n, bool); keep[1:] = st[1:, cv2.CC_STAT_AREA] > 0.0005 * W * H
    a[~keep[lab]] = 0
    # encolhe 1 px e suaviza a borda
    k = max(1, round(W / 1000))
    a = cv2.erode(a, np.ones((2 * k + 1, 2 * k + 1), np.uint8))
    a = cv2.GaussianBlur(a, (0, 0), 0.8 * k)
    a = np.where(a < 0.04, 0, a)
    # cor da borda: puxa de dentro (onde a máscara é sólida) para tirar o halo do fundo
    solid = (a > 0.98).astype(np.uint8)
    dist, idx = cv2.distanceTransformWithLabels(1 - solid, cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
    ys, xs = np.nonzero(solid)
    lut = np.zeros(idx.max() + 1, np.int64); lut[idx[ys, xs]] = ys * W + xs
    src_flat = lut[idx]
    near = (a > 0) & (solid == 0)
    flat = rgb.reshape(-1, 3)
    rgb2 = rgb.copy(); rgb2[near] = flat[src_flat[near]]
    out = np.dstack([rgb2, a * 255]).clip(0, 255).astype(np.uint8)
    Image.fromarray(out, "RGBA").save(dst / f.name, optimize=False)

files = sorted(src.glob("*.png"))
for i, f in enumerate(files, 1):
    processa(f)
    if i % 10 == 0 or i == len(files): print(f"{i}/{len(files)}", flush=True)
