"""Parser for .pat (PAniDataFile): effect parts that HA6 layers refer to. Based on the logic of Hantei-chan."""
import struct
import sys


def _name(d, p):
    return d[p:p + 32].split(b'\0')[0].decode('cp932', 'replace')


def load_pat(path):
    d = open(path, 'rb').read()
    assert d[:12] == b'PAniDataFile', 'not a PAniDataFile'
    p = 0x20
    assert d[p:p + 4] == b'_STR'
    p += 4
    groups, parts, texs, names = {}, {}, {}, {}

    def u32():
        nonlocal p
        v = struct.unpack_from('<I', d, p)[0]; p += 4
        return v

    def i32():
        nonlocal p
        v = struct.unpack_from('<i', d, p)[0]; p += 4
        return v

    def f32():
        nonlocal p
        v = struct.unpack_from('<f', d, p)[0]; p += 4
        return v

    def tag():
        nonlocal p
        t = d[p:p + 4]; p += 4
        return t

    while p < len(d):
        t = tag()
        if t == b'P_ST':
            gid = u32()
            groups[gid] = []
            while True:
                t = tag()
                if t == b'PANM':
                    names[gid] = _name(d, p); p += 32
                elif t == b'PRST':
                    pr = {'prop': u32(), 'x': 0, 'y': 0, 'add': 0, 'flip': 0, 'sx': 1.0, 'sy': 1.0,
                          'bgra': [255, 255, 255, 255], 'addc': [0, 0, 0, 0], 'prio': 0, 'part': 0, 'rot': 0.0}
                    while True:
                        t = tag()
                        if t == b'PRXY':
                            pr['x'], pr['y'] = i32(), i32()
                        elif t == b'PRAL':
                            pr['add'] = 1 if d[p] else 0; p += 1
                        elif t == b'PRRV':
                            pr['flip'] = d[p]; p += 1
                        elif t == b'PRFL':
                            p += 1
                        elif t == b'PRZM':
                            pr['sx'], pr['sy'] = f32(), f32()
                        elif t == b'PRSP':
                            pr['addc'] = list(d[p:p + 4]); p += 4
                        elif t == b'PRAN':
                            pr['rot'] = f32()
                        elif t == b'PRPR':
                            pr['prio'] = u32()
                        elif t == b'PRID':
                            pr['part'] = u32()
                        elif t == b'PRCL':
                            pr['bgra'] = list(d[p:p + 4]); p += 4
                        elif t == b'PRA3':
                            p += 4; pr['rot'] = struct.unpack_from('<3f', d, p)[2]; p += 12
                        elif t == b'PRED':
                            break
                        else:
                            raise ValueError('PR %r @%d' % (t, p))
                    groups[gid].append(pr)
                elif t == b'P_ED':
                    break
                else:
                    raise ValueError('P_ %r @%d' % (t, p))
        elif t == b'PPST':
            pid = u32()
            pp = {'cc': [0, 0], 'uv': [0, 0, 0, 0], 'ss': [0, 0], 'tex': 0, 'name': ''}
            while True:
                t = tag()
                if t == b'PPNM':
                    pp['name'] = _name(d, p); p += 32
                elif t == b'PPCC':
                    pp['cc'] = [i32(), i32()]
                elif t == b'PPUV':
                    pp['uv'] = [i32() for _ in range(4)]
                elif t == b'PPSS':
                    pp['ss'] = [i32(), i32()]
                elif t == b'PPTP':
                    pp['tex'] = u32()
                elif t in (b'PPPP', b'PPTX', b'PPPA', b'PPTE'):
                    p += 4
                elif t == b'PPJP':
                    p += 8
                elif t == b'PPED':
                    break
                else:
                    raise ValueError('PP %r @%d' % (t, p))
            parts[pid] = pp
        elif t == b'PGST':
            tid = u32()
            tx = {}
            while True:
                t = tag()
                if t == b'PGNM':
                    tx['name'] = _name(d, p); p += 32
                elif t == b'PGTP':
                    p += 4
                elif t == b'PGTX':
                    w, h, bpp = u32(), u32(), u32()
                    assert bpp == 32
                    tx['w'], tx['h'], tx['data'] = w, h, d[p:p + w * h * 4]
                    p += w * h * 4
                elif t == b'PGED':
                    break
                else:
                    raise ValueError('PG %r @%d' % (t, p))
            texs[tid] = tx
        elif t == b'_END':
            break
        else:
            raise ValueError('top %r @%d' % (t, p))
    return {'groups': groups, 'parts': parts, 'texs': texs, 'names': names}


def tex_image(tx):
    from PIL import Image
    im = Image.frombytes('RGBA', (tx['w'], tx['h']), tx['data'])
    b, g, r, a = im.split()
    return Image.merge('RGBA', (r, g, b, a))


if __name__ == '__main__':
    pat = load_pat(sys.argv[1])
    print('groups %d, parts %d, textures %d' % (len(pat['groups']), len(pat['parts']), len(pat['texs'])))
    for g in sorted(pat['groups']):
        if pat['groups'][g]:
            print(g, pat['names'].get(g, ''), len(pat['groups'][g]),
                  'add' if any(p['add'] for p in pat['groups'][g]) else '')


def render_group(pat, gid, size=512):
    from PIL import Image
    import math
    canvas = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    c = size // 2
    texcache = {}
    prs = sorted(pat['groups'].get(gid, []), key=lambda r: -r['prio'])
    for pr in prs:
        pp = pat['parts'].get(pr['part'])
        if not pp or pp['tex'] not in pat['texs']:
            continue
        if pp['tex'] not in texcache:
            texcache[pp['tex']] = tex_image(pat['texs'][pp['tex']])
        tex = texcache[pp['tex']]
        kx, ky = tex.width / 256.0, tex.height / 256.0
        l, t, w, h = pp['uv']
        if w <= 0 or h <= 0:
            continue
        cut = tex.crop((int(l * kx), int(t * ky), int((l + w) * kx), int((t + h) * ky)))
        W = max(1, int(round(pp['ss'][0] * abs(pr['sx']))))
        H = max(1, int(round(pp['ss'][1] * abs(pr['sy']))))
        cut = cut.resize((W, H), Image.BILINEAR)
        if pr['flip'] & 1:
            cut = cut.transpose(Image.FLIP_LEFT_RIGHT)
        if pr['flip'] & 2:
            cut = cut.transpose(Image.FLIP_TOP_BOTTOM)
        b, g, r, a = pr['bgra']
        if (r, g, b, a) != (255, 255, 255, 255):
            R, G, B, A = cut.split()
            R = R.point(lambda v: v * r // 255); G = G.point(lambda v: v * g // 255)
            B = B.point(lambda v: v * b // 255); A = A.point(lambda v: v * a // 255)
            cut = Image.merge('RGBA', (R, G, B, A))
        ox = -pp['cc'][0] * pr['sx'] + pr['x']
        oy = -pp['cc'][1] * pr['sy'] + pr['y']
        if pr['rot']:
            big = Image.new('RGBA', (size, size), (0, 0, 0, 0))
            big.paste(cut, (int(c + ox), int(c + oy)), cut)
            big = big.rotate(-pr['rot'] * 360, center=(c + pr['x'], c + pr['y']), resample=Image.BILINEAR)
            canvas = Image.alpha_composite(canvas, big)
        else:
            layer = Image.new('RGBA', (size, size), (0, 0, 0, 0))
            layer.paste(cut, (int(c + ox), int(c + oy)), cut)
            canvas = Image.alpha_composite(canvas, layer)
    add = sum(1 for pr in prs if pr['add']) * 2 >= max(1, len(prs))
    return canvas, c, c, add


def export_group(pat, gid, used):
    out = []
    for i, pr in sorted(enumerate(pat['groups'].get(gid, [])), key=lambda t: (-t[1]['prio'], -t[1]['prop'])):
        pp = pat['parts'].get(pr['part'])
        if not pp or pp['tex'] not in pat['texs']:
            continue
        used.add(pp['tex'])
        b, g, r, a = pr['bgra']
        d = {'id': pr['prop'], 'tex': pp['tex'], 'cc': pp['cc'], 'ss': pp['ss'], 'uv': pp['uv'],
             'xy': [pr['x'], pr['y']], 'sc': [round(pr['sx'], 4), round(pr['sy'], 4)], 'rot': round(pr['rot'], 5),
             'col': [r, g, b, a]}
        if pr['add']:
            d['add'] = True
        if pr['flip']:
            d['flip'] = pr['flip']
        out.append(d)
    return out
