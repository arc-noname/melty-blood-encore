"""Sharp portraits (x3) with Real-ESRGAN: writes <folder>/sprites/hires/<md5 of the source>.webp, originals are not changed.

    python -X utf8 tools/upscale_art.py [mods/my_mod] [--app=folder with realesrgan-ncnn-vulkan.exe]
"""
import glob, hashlib, os, subprocess, sys, tempfile
import numpy as np
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__))
APP = os.path.join(HERE, '..', 'build', 'esrgan', 'app')
SCALE = 3


def bleed(im):
    a = np.asarray(im).astype(np.float32)
    al = a[..., 3:] / 255
    have = np.where(al > 0.12, a[..., :3], 0); done = (al > 0.12).astype(np.float32)
    for r in (1, 2, 4, 8, 16, 32, 64):
        n = np.stack([box(have[..., c] * done[..., 0], r) for c in range(3)], -1); d = box(done[..., 0], r)[..., None]
        fill = (done == 0) & (d > 1e-4)
        have = np.where(fill, n / np.maximum(d, 1e-4), have); done = np.maximum(done, fill.astype(np.float32))
    return Image.fromarray(np.clip(have, 0, 255).astype(np.uint8), 'RGB')


def box(x, r):
    for ax in (0, 1):
        p = [(0, 0), (0, 0)]; p[ax] = (r + 1, r)
        c = np.cumsum(np.pad(x.astype(np.float64), p), axis=ax)
        n = x.shape[ax]
        x = (np.take(c, range(2 * r + 1, n + 2 * r + 1), ax) - np.take(c, range(0, n), ax)) / (2 * r + 1)
    return x


def art(root):
    for pat in ('*/cutin/*.png', 'select/cut_*.png', 'side/csel/*.png'):
        yield from sorted(glob.glob(os.path.join(root, 'sprites', pat)))


def batch(app, todo, out):
    with tempfile.TemporaryDirectory() as t:
        os.mkdir(t + '/i'); os.mkdir(t + '/o')
        src = []
        for n, (_, f) in enumerate(todo):
            im = Image.open(f).convert('RGBA')
            src.append((im.size, bleed(im)))
            src[-1][1].save(f'{t}/i/{n}_c.png'); im.getchannel('A').convert('RGB').save(f'{t}/i/{n}_a.png')
        subprocess.run([os.path.join(app, 'realesrgan-ncnn-vulkan.exe'), '-i', t + '/i', '-o', t + '/o', '-n', 'realesr-animevideov3', '-s', '4',
                        '-m', os.path.join(app, 'models')], check=True, stderr=subprocess.DEVNULL)
        for n, (h5, _) in enumerate(todo):
            (w, h), low0 = src[n]
            sz = (w * SCALE, h * SCALE)
            c = Image.open(f'{t}/o/{n}_c.png').convert('RGB').resize(sz, Image.LANCZOS)
            d = np.asarray(low0).astype(np.float32) - np.asarray(c.resize((w, h), Image.BOX)).astype(np.float32)
            d = np.stack([np.asarray(Image.fromarray(box(d[..., k], 4).astype(np.float32)).resize(sz, Image.BILINEAR)) for k in range(3)], -1)
            c = Image.fromarray(np.clip(np.asarray(c) + d, 0, 255).round().astype(np.uint8), 'RGB')
            c.putalpha(Image.open(f'{t}/o/{n}_a.png').convert('L').resize(sz, Image.LANCZOS))
            c.save(f'{out}/{h5}.tmp', 'WEBP', quality=92, method=4)
            os.replace(f'{out}/{h5}.tmp', f'{out}/{h5}.webp')


def main():
    opt = dict(a[2:].split('=', 1) for a in sys.argv[1:] if a.startswith('--'))
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    root = args[0] if args else os.path.join(HERE, '..', 'game')
    out = os.path.join(root, 'sprites', 'hires')
    ready = {f[:-5] for d in (out, os.path.join(HERE, '..', 'game', 'sprites', 'hires')) if os.path.isdir(d) for f in os.listdir(d) if f.endswith('.webp')}
    todo = {}
    for f in art(root):
        k = hashlib.md5(open(f, 'rb').read()).hexdigest()
        if k not in ready:
            todo.setdefault(k, f)
    todo = list(todo.items())
    if todo:
        os.makedirs(out, exist_ok=True)
    for i in range(0, len(todo), 16):
        batch(opt.get('app', APP), todo[i:i + 16], out)
        print(f'{min(i + 16, len(todo))} of {len(todo)}', flush=True)
    print('done, new:', len(todo))


if __name__ == '__main__':
    main()
