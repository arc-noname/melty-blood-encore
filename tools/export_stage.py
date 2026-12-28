"""Exports stages (bg/bgNN.dat, "bgmake" format) into game/stages/bgNN.

    python -X utf8 tools/export_stage.py <bg folder> [01 02 ...]
"""
import glob
import json
import os
import re
import struct
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mb_cg import CG  # noqa: E402

FRAME = 132
LAYER = 0x68


class Effects:

    def __init__(self, d):
        import numpy as np
        self.np = np
        off, size = struct.unpack_from('<2I', d, 0x14)
        self.s = d[off:off + size]
        if not self.s:
            return
        t = struct.unpack_from('<I', self.s, 0x9C68)[0]
        self.tex = [t + o for o in struct.unpack_from('<50I', self.s, t + 0x1C)]
        self.side = struct.unpack_from('<50I', self.s, t + 0xD64)

    def get(self, n):
        s, np = self.s, self.np
        o = struct.unpack_from('<I', s, 0x28 + n * 4)[0] if s else 0
        if not o:
            return None
        found = [o + k * LAYER for k in range(40) if struct.unpack_from('<i', s, o + k * LAYER + 0x20)[0] != -1]
        if not found:
            return None
        if len(found) > 1:
            raise ValueError('effect %d of %d layers is not supported' % (n, len(found)))
        q = found[0]
        pid, x, y = struct.unpack_from('<3i', s, q + 0x20)
        flip, add = s[q + 0x30], s[q + 0x31]
        kx, ky = struct.unpack_from('<2i', s, q + 0x34)
        a, r, g, b = s[q + 0x40:q + 0x44]
        tex, _, u, v, w, h, dw, dh, cx, cy = struct.unpack_from('<10i', s, struct.unpack_from('<I', s, 0xFC8 + pid * 4)[0])
        side = self.side[tex]
        m = side // 256
        u, v, w, h = u * m, v * m, w * m, h * m
        mx, my = (w < 0) ^ (dw < 0) ^ bool(flip & 1), (h < 0) ^ (dh < 0) ^ bool(flip & 2)
        u, w = (u + w, -w) if w < 0 else (u, w)
        v, h = (v + h, -h) if h < 0 else (v, h)
        x0, y0 = min(-cx, dw - cx), min(-cy, dh - cy)
        px = np.frombuffer(s, np.uint8, side * side * 4, self.tex[tex]).reshape(side, side, 4)
        img = px[v:v + h, u:u + w][..., [2, 1, 0, 3]]
        if mx:
            img = img[:, ::-1]
        if my:
            img = img[::-1]
        return img.copy(), {'pos': [x, y], 'box': [x0, y0, abs(dw), abs(dh)], 'scale': [kx / 1000, ky / 1000],
                            'color': [r, g, b, a], 'add': bool(add)}


def parse(d):
    if not d.startswith(b'bgmake'):
        raise ValueError('not a bgmake file')
    cg_off, cg_len = struct.unpack_from('<2I', d, 0x1c)
    objs = []
    for slot, o in enumerate(struct.unpack_from('<256i', d, 0x54)):
        if o == -1:
            continue
        nf, par, pri, if_off, ef_off = struct.unpack_from('<5i', d, o)
        if nf <= 0:
            continue

        def rows(ids, base):
            out = []
            for i in ids:
                if i >= 0 and base != -1:
                    kind, no, *p = struct.unpack_from('<2h5i', d, o + base + i * 0x34)
                    out.append([kind, no] + p)
            return out

        frames = []
        for k in range(nf):
            f = o + 60 + k * FRAME
            img, x, y, dur = struct.unpack_from('<HhhH', d, f)
            blend = d[f + 9]
            fr = {'x': x, 'y': y, 'dur': max(1, dur), 'blend': blend, 'alpha': d[f + 10] if blend else 255,
                  'next': d[f + 11], 'to': d[f + 12]}
            fr['img' if img >= 10000 else 'fx'] = img - 10000 if img >= 10000 else img
            if d[f + 11] == 5:
                fr['exit'] = d[f + 21]
            if d[f + 22]:
                fr['loops'] = d[f + 22]
            if d[f + 20]:
                fr['smooth'] = True
            if any(d[f + 44:f + 48]):
                fr['move'] = [bool(b) for b in d[f + 44:f + 48]] + list(struct.unpack_from('<2h', d, f + 52)) \
                    + list(struct.unpack_from('<2h', d, f + 60))
            for key, at, base in (('if', 100, if_off), ('ef', 116, ef_off)):
                r = rows(struct.unpack_from('<8h', d, f + at), base)
                if r:
                    fr[key] = r
            frames.append(fr)
        objs.append({'slot': slot, 'z': pri, 'parallax': par, 'fg': d[o + 21] != 0,
                     
                     'auto': d[o + 20] == 0, 'frames': frames})
    by_slot = {o['slot']: o for o in objs}
    need, todo = set(), [o['slot'] for o in objs if o['auto']]
    while todo:
        n = todo.pop()
        if n in need or n not in by_slot:
            continue
        need.add(n)
        for fr in by_slot[n]['frames']:
            for kind, no, *p in fr.get('ef', []):
                todo += [no] if kind == 1 else range(no, no + max(1, p[4])) if kind == 2 else []
    return d[cg_off:cg_off + cg_len], [o for o in objs if o['slot'] in need], len(objs) - len(need)


def export(path, out_root):
    from PIL import Image
    name = os.path.splitext(os.path.basename(path))[0]
    d = open(path, 'rb').read()
    cg_bytes, objs, unused = parse(d)
    out = os.path.join(out_root, name)
    os.makedirs(out, exist_ok=True)
    fx, effects, images, files = Effects(d), {}, {}, set()

    def save(rgba, file):
        Image.fromarray(rgba, 'RGBA').save(os.path.join(out, file))
        files.add(file)

    with tempfile.TemporaryDirectory() as tmp:
        cgp = os.path.join(tmp, name + '.cg')
        open(cgp, 'wb').write(cg_bytes)
        cg = CG(cgp)
        for o in objs:
            fade = any(fr.get('smooth') for fr in o['frames'])
            for fr in o['frames']:
                if 'fx' in fr:
                    n = fr['fx']
                    if str(n) not in effects:
                        r = fx.get(n)
                        if r is None:
                            del fr['fx']
                            continue
                        save(r[0], 'fx%03d.png' % n)
                        effects[str(n)] = r[1]
                    continue
                i = fr['img']
                if fr['alpha'] == 0 and not fade:
                    del fr['img']
                    continue
                if str(i) not in images:
                    r = cg.draw(i)
                    if not r:
                        del fr['img']
                        continue
                    save(r[0], '%03d.png' % i)
                    images[str(i)] = [r[1], r[2]]
    old = sorted(f for f in os.listdir(out) if re.fullmatch(r'(fx)?\d{3}\.png', f) and f not in files)
    if old:
        print('  %s: leftover pictures from earlier exports: %s' % (name, ', '.join(old)))
    stage = {'name': name, 'origin': [128, 224], 'images': images, 'effects': effects, 'objects': objs}
    with open(os.path.join(out, 'stage.json'), 'w', encoding='utf8') as f:
        json.dump(stage, f, ensure_ascii=False, separators=(',', ':'))
    return name, len(files), len(objs), unused


def main():
    src = sys.argv[1]
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out_root = os.path.join(root, 'game', 'stages')
    os.makedirs(out_root, exist_ok=True)
    open(os.path.join(out_root, '.gdignore'), 'w').close()
    only = set(sys.argv[2:])
    for p in sorted(glob.glob(os.path.join(src, 'bg*.dat'))):
        if only and os.path.basename(p)[2:-4] not in only:
            continue
        try:
            print('%s: %d pictures, %d objects, %d unused' % export(p, out_root))
        except Exception as e:
            print('%s: error %s' % (os.path.basename(p), e))
    all_names = sorted(n for n in os.listdir(out_root)
                       if os.path.exists(os.path.join(out_root, n, 'stage.json')))
    with open(os.path.join(out_root, 'stages.json'), 'w', encoding='utf8') as f:
        json.dump({'stages': all_names}, f, indent=1)


if __name__ == '__main__':
    main()
