"""Decoder for .cg (BMP Cutter3) sprites and .pal palettes. Based on the logic of Hantei-chan."""
import struct
import numpy as np

HEADER_IMG = struct.Struct('<32s i I I I i i i i I I')
ALIGN = struct.Struct('<i i i i h h h h')


def _fix_palette(raw):
    pal = np.frombuffer(raw, dtype='<u4').copy()
    alpha = np.where((pal >> 24) != 0, 0xFF, 0).astype(np.uint32)
    pal = (pal & 0xFFFFFF) | (alpha << 24)
    pal[0] = 0
    return pal


def load_pal(path):
    d = open(path, 'rb').read()
    n = struct.unpack_from('<I', d, 0)[0]
    off = 4
    if n * 0x400 + 4 > len(d):
        n = struct.unpack_from('<I', d, 12)[0]
        off = 16
    return [_fix_palette(d[off + i * 0x400: off + (i + 1) * 0x400]) for i in range(n)]


class CG:
    def __init__(self, path):
        d = open(path, 'rb').read()
        if not d.startswith(b'BMP Cutter3'):
            raise ValueError('not a BMP Cutter3 file')
        self.d = d
        base = 0x10 + 4
        self.palette = _fix_palette(d[base:base + 0x400])
        h = base + 0x800 * 4
        hdr = struct.unpack_from('<16I', d, h)
        self.page_count = hdr[0] + 1
        self.nalign = hdr[2]
        self.nimages = hdr[3]
        self.cell = hdr[4] or 16
        idx_off = h + 12 * 4
        self.indices = struct.unpack_from('<3001I', d, idx_off)
        self.align_off = self.indices[3000]
        self.pages = {}
        self._build()

    def image(self, n):
        if n >= self.nimages:
            return None
        off = self.indices[n]
        if off == 0 or off + HEADER_IMG.size > len(self.d):
            return None
        f = HEADER_IMG.unpack_from(self.d, off)
        return {'name': f[0].split(b'\0')[0].decode('cp932', 'replace'),
                'type': f[1], 'w': f[2], 'h': f[3], 'bpp': f[4],
                'x1': f[5], 'y1': f[6], 'x2': f[7], 'y2': f[8],
                'astart': f[9], 'alen': f[10], 'data': off + HEADER_IMG.size}

    def align(self, i):
        return ALIGN.unpack_from(self.d, self.align_off + i * ALIGN.size)

    def _build(self):
        g, row = self.cell, 256 // self.cell
        for i in range(min(self.nimages, 0x3000)):
            im = self.image(i)
            if not im or im['type'] == -1:
                continue
            if im['astart'] + im['alen'] > self.nalign:
                continue
            addr = im['data']
            if im['bpp'] == 32:
                if im['type'] == 3:
                    addr += 4
                elif im['type'] in (2, 4):
                    addr += 1024
            for j in range(im['alen']):
                x, y, aw, ah, sx, sy, simg, copy = self.align(im['astart'] + j)
                if copy != 0:
                    continue
                w, h = aw // g, ah // g
                cx, cy = sx // g, sy // g
                if cx + w >= row:
                    w = row - cx
                if cy + h >= row:
                    h = row - cy
                mult = 4 if im['type'] == 1 else 1
                page = self.pages.setdefault(simg, {})
                for a in range(h):
                    for b in range(w):
                        page[(cy + a) * row + cx + b] = (
                            addr, aw, ((b * g) + (a * aw * g)) * mult)
                if im['type'] == 4:
                    mult = 2
                addr += aw * ah * mult

    def indexed(self, n):
        im = self.image(n)
        return bool(im) and im['type'] == 0 and im['bpp'] == 8

    def draw(self, n, palette=None, index=False):
        im = self.image(n)
        if not im or im['type'] == -1:
            return None
        if im['astart'] + im['alen'] > self.nalign:
            return None
        x1, y1 = im['x1'], im['y1']
        W = im['x2'] - x1 + 1
        H = im['y2'] - y1 + 1
        if W <= 0 or H <= 0:
            return None
        pal = self.palette if palette is None else palette
        if im['bpp'] == 32:
            if im['type'] == 3:
                color = struct.unpack_from('<I', self.d, im['data'])[0] & 0xFFFFFF
                pal = np.array([0] + [(i << 24) | color for i in range(1, 256)], dtype=np.uint32)
            elif im['type'] in (2, 4):
                p = np.frombuffer(self.d, dtype='<u4', count=256, offset=im['data']).copy()
                pal = p | np.uint32(0xFF000000)
                if im['type'] == 2:
                    pal[0] = 0
        out = np.zeros((H, W), dtype=np.uint32)
        buf = np.frombuffer(self.d, dtype=np.uint8)
        g, row = self.cell, 256 // self.cell
        for j in range(im['alen']):
            x, y, aw, ah, sx, sy, simg, copy = self.align(im['astart'] + j)
            w, h = aw // g, ah // g
            cell_n = (sy // g) * row + sx // g
            page = self.pages.get(simg, {})
            for a in range(h):
                for b in range(w):
                    cell = page.get(cell_n + a * row + b)
                    if not cell:
                        continue
                    start, cw, coff = cell
                    dx = x + b * g - x1
                    dy = y + a * g - y1
                    if im['type'] == 1:
                        src = np.frombuffer(self.d, dtype='<u4', count=cw * (g - 1) + g, offset=start + coff)
                        tile = np.stack([src[r * cw:r * cw + g] for r in range(g)])
                        out[dy:dy + g, dx:dx + g] = tile[:max(0, min(g, H - dy)), :max(0, min(g, W - dx))]
                        continue
                    s = start + coff
                    idx = np.stack([buf[s + r * cw: s + r * cw + g] for r in range(g)])
                    col = pal[idx]
                    if index and im['type'] == 0:
                        col = idx.astype(np.uint32) * np.uint32(0x010101) | (col & np.uint32(0xFF000000))
                    if im['type'] == 4:
                        s2 = s + aw * ah
                        al = np.stack([buf[s2 + r * cw: s2 + r * cw + g] for r in range(g)]).astype(np.uint32)
                        col = (col & 0xFFFFFF) | (al << 24)
                    hh = max(0, min(g, H - dy)); ww = max(0, min(g, W - dx))
                    out[dy:dy + hh, dx:dx + ww] = col[:hh, :ww]
        return self._to_rgba(out, im['type'] == 1), x1, y1

    @staticmethod
    def _to_rgba(arr, is_bgr32):
        r = (arr & 0xFF).astype(np.uint8)
        g = ((arr >> 8) & 0xFF).astype(np.uint8)
        b = ((arr >> 16) & 0xFF).astype(np.uint8)
        a = ((arr >> 24) & 0xFF).astype(np.uint8)
        if is_bgr32:
            r, b = b, r
        return np.dstack([r, g, b, a])
