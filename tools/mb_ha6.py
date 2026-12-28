"""Parser for .HA6 (Hantei6DataFile): animation, state, movement, boxes, raw EF/IF. Based on the logic of Hantei-chan."""
import struct


def _tag(data, pos):
    return data[pos:pos + 4]


class Reader:
    def __init__(self, data):
        self.d = data
        self.p = 0

    def tag(self):
        t = self.d[self.p:self.p + 4]
        self.p += 4
        return t

    def u32(self):
        v = struct.unpack_from('<I', self.d, self.p)[0]
        self.p += 4
        return v

    def i32(self):
        v = struct.unpack_from('<i', self.d, self.p)[0]
        self.p += 4
        return v

    def f32(self):
        v = struct.unpack_from('<f', self.d, self.p)[0]
        self.p += 4
        return v

    def ints(self, n):
        v = list(struct.unpack_from('<%di' % n, self.d, self.p))
        self.p += 4 * n
        return v

    def raw(self, n):
        v = self.d[self.p:self.p + n]
        self.p += n
        return v

    def eof(self):
        return self.p >= len(self.d)


def _new_layer():
    return {'spr': -1, 'pat': 0, 'ox': 0, 'oy': 0, 'blend': 1,
            'rgba': [255, 255, 255, 255], 'rot': [0.0, 0.0, 0.0],
            'scale': [1.0, 1.0], 'prio': 0}


def load_af(r, fr):
    layer = None
    af = fr['AF']
    while not r.eof():
        t = r.tag()
        if t == b'AFGP':  # MBAACC graphics: usePat, spriteId
            usepat, spr = r.ints(2)
            layer = _new_layer()
            layer['pat'], layer['spr'] = usepat, spr
            af['layers'].append(layer)
        elif t == b'AFGX':
            idx, usepat, spr = r.ints(3)
            layer = _new_layer()
            layer['pat'], layer['spr'] = usepat, spr
            af['layers'].append(layer)
        elif t == b'AFOF':
            x, y = r.ints(2)
            if layer is None:
                layer = _new_layer(); af['layers'].append(layer)
            layer['ox'], layer['oy'] = x, y
        elif t == b'AFPL':
            layer['prio'] = r.i32()
        elif t == b'AFAL':
            layer['blend'], a = r.ints(2)
            layer['rgba'][3] = a
        elif t == b'AFRG':
            layer['rgba'][0:3] = r.ints(3)
        elif t == b'AFAZ':
            layer['rot'][2] = r.f32()
        elif t == b'AFAY':
            layer['rot'][1] = r.f32()
        elif t == b'AFAX':
            layer['rot'][0] = r.f32()
        elif t == b'AFZM':
            layer['scale'] = [r.f32(), r.f32()]
        elif t[:3] == b'AFD':
            c = t[3:4]
            if b'0' <= c <= b'9':
                af['dur'] = c[0] - 48
            elif c == b'L':
                af['dur'] = r.i32()
        elif t[:3] == b'AFY':
            c = t[3:4]
            if layer is None:
                layer = _new_layer(); af['layers'].append(layer)
            layer['ox'] = 0
            if b'0' <= c <= b'9':
                v = c[0] - 48
                if v < 4:
                    v += 10
                layer['oy'] = v
            elif c == b'X':
                layer['oy'] = 10
        elif t[:3] == b'AFF':
            c = t[3:4]
            if c in (b'1', b'2'):
                af['aniType'] = c[0] - 48
            elif c == b'L':
                af['aniType'] = r.i32()
            elif c == b'E':
                af['aniFlag'] = r.u32()
        elif t == b'AFJH':
            af['afjh'] = r.i32()
        elif t == b'AFJP':
            af['jump'] = r.i32()
        elif t == b'AFHK':
            af['interp'] = r.i32()
        elif t == b'AFPA':
            r.raw(4)
        elif t == b'AFPR':
            af['priority'] = r.i32()
        elif t == b'AFCT':
            af['loopCount'] = r.i32()
        elif t == b'AFLP':
            af['loopEnd'] = r.i32()
        elif t == b'AFJC':
            af['landJump'] = r.i32()
        elif t == b'AFTN':
            a, b = r.ints(2)
            if layer:
                layer['rot'][0] = 0.5 if a else 0.0
                layer['rot'][1] = 0.5 if b else 0.0
        elif t == b'AFRT':
            af['AFRT'] = r.i32()
        elif t == b'AFID':
            af['frameId'] = r.i32()
        elif t == b'AFED':
            break
        else:
            raise ValueError('Unknown AF tag %r at %d' % (t, r.p))


def load_as(r):
    s = {'flags': 0, 'speed': [0, 0], 'accel': [0, 0], 'maxSpeedX': 0,
         'canMove': 0, 'stance': 0, 'cancelN': 0, 'cancelS': 0,
         'counter': 0, 'hits': 0, 'inv': 0, 'status': [0, 0],
         'sineFlags': 0, 'sine': [0, 0, 0, 0], 'sinePh': [0.0, 0.0]}
    while not r.eof():
        t = r.tag()
        if t == b'ASV0':
            s['flags'] = r.u32()
            s['speed'] = r.ints(2)
            s['accel'] = r.ints(2)
        elif t == b'ASVX':
            s['flags'] = 0x11
            s['speed'] = [0, 0]
            s['accel'] = [0, 0]
        elif t == b'ASMV':
            s['canMove'] = r.i32()
        elif t == b'ASS1':
            s['stance'] = 1
        elif t == b'ASS2':
            s['stance'] = 2
        elif t == b'ASCN':
            s['cancelN'] = r.i32()
        elif t == b'ASCS':
            s['cancelS'] = r.i32()
        elif t == b'ASCT':
            s['counter'] = r.i32()
        elif t == b'ASCF':
            r.i32()
        elif t == b'AST0':
            s['sineFlags'] = r.u32() & 0xFF
            s['sine'] = r.ints(4)
            s['sinePh'] = [r.f32(), r.f32()]
        elif t == b'ASMX':
            s['maxSpeedX'] = r.i32()
        elif t == b'ASAA':
            s['hits'] = r.i32()
        elif t == b'ASYS':
            s['inv'] = r.i32()
        elif t[:3] == b'ASF':
            s['status'][t[3] - 48] = r.u32()
        elif t == b'ASED':
            break
        else:
            raise ValueError('Unknown AS tag %r at %d' % (t, r.p))
    return s


AT_SIZES = {b'ATGD': 1, b'ATHS': 1, b'ATVV': 2, b'ATHT': 1, b'ATHH': 1,
            b'ATF1': 1, b'ATAT': 1, b'ATAM': 1, b'ATCA': 1, b'ATC0': 3,
            b'ATHE': 2, b'ATKK': 1, b'ATNG': 1, b'ATUH': 1, b'ATBT': 1,
            b'ATSN': 1, b'ATSU': 1, b'ATSP': 1, b'ATSA': 1, b'ATSH': 1,
            b'ATGN': 1}


def load_at(r):
    at = {}
    while not r.eof():
        t = r.tag()
        if t == b'ATED':
            break
        if t in (b'ATGV', b'ATHV'):
            n = r.i32()
            at[t.decode()] = r.ints(n)
        elif t == b'ATV2':
            r.ints(2)
            at['ATV2'] = r.ints(12)
        elif t in AT_SIZES:
            at[t.decode()] = r.ints(AT_SIZES[t])
        else:
            raise ValueError('Unknown AT tag %r at %d' % (t, r.p))
    return at


def load_block(r, end_tag):
    blk = {'type': 0, 'number': 0, 'params': []}
    while not r.eof():
        t = r.tag()
        if t[2:] in (b'TP',):
            blk['type'] = r.i32()
        elif t[2:] == b'NO':
            blk['number'] = r.i32()
        elif t[2:] == b'PR':
            n = r.i32()
            blk['params'] = r.ints(n)
        elif t == end_tag:
            break
        else:
            raise ValueError('Unknown %r tag %r' % (end_tag, t))
    return blk


def load_frame(r, seq_ctx):
    fr = {'AF': {'layers': [], 'dur': 0, 'aniType': 0, 'aniFlag': 0, 'jump': 0,
                 'landJump': 0, 'interp': 0, 'priority': 0, 'loopCount': 0,
                 'loopEnd': 0},
          'AS': None, 'AT': None, 'EF': [], 'IF': [], 'boxes': {}}
    while not r.eof():
        t = r.tag()
        if t in (b'HRNM', b'HRAT'):
            loc = r.i32()
            xy = r.ints(4)
            if t == b'HRAT':
                loc += 25
            fr['boxes'][loc] = xy
            seq_ctx['boxes'].append(xy)
        elif t in (b'HRNS', b'HRAS'):
            loc, src = r.ints(2)
            if t == b'HRAS':
                loc += 25
            fr['boxes'][loc] = ('ref', src)
        elif t == b'ATST':
            fr['AT'] = load_at(r)
        elif t == b'ASST':
            fr['AS'] = load_as(r)
            seq_ctx['AS'].append(fr['AS'])
        elif t == b'ASSM':
            v = r.i32()
            fr['AS'] = dict(seq_ctx['AS'][v]) if v < len(seq_ctx['AS']) else None
        elif t == b'AFST':
            load_af(r, fr)
        elif t == b'EFST':
            r.i32()
            fr['EF'].append(load_block(r, b'EFED'))
        elif t == b'IFST':
            r.i32()
            fr['IF'].append(load_block(r, b'IFED'))
        elif t in (b'FSNA', b'FSNH', b'FSNE', b'FSNI'):
            r.i32()
        elif t == b'FEND':
            break
        else:
            raise ValueError('Unknown frame tag %r at %d' % (t, r.p))
    return fr


def decode_name(b):
    try:
        return b.decode('cp932')
    except UnicodeDecodeError:
        return b.decode('cp932', 'replace')


def load_sequence(r):
    seq = {'name': '', 'level': 0, 'flag': 0, 'psts': 0, 'frames': []}
    ctx = {'boxes': [], 'AS': []}
    while not r.eof():
        t = r.tag()
        if t == b'PTCN':
            n = r.u32(); r.raw(n)
        elif t in (b'PSTS', b'PLVL', b'PFLG', b'PUPS', b'PDST'):
            v = r.i32()
            key = {b'PSTS': 'psts', b'PLVL': 'level', b'PFLG': 'flag', b'PUPS': 'pups', b'PDST': 'pdst'}[t]
            seq[key] = v
        elif t == b'PTT2':
            n = r.u32()
            seq['name'] = decode_name(r.raw(n).split(b'\0')[0])
        elif t == b'PTIT':
            seq['name'] = decode_name(r.raw(32).split(b'\0')[0])
        elif t == b'PDS2':
            n = r.u32()
            r.raw(n)
        elif t == b'FSTR':
            seq['frames'].append(load_frame(r, ctx))
        elif t == b'PEND':
            break
        else:
            raise ValueError('Unknown seq tag %r at %d' % (t, r.p))
    for fr in seq['frames']:
        for k, v in list(fr['boxes'].items()):
            if isinstance(v, tuple):
                fr['boxes'][k] = ctx['boxes'][v[1]] if v[1] < len(ctx['boxes']) else None
                if fr['boxes'][k] is None:
                    del fr['boxes'][k]
    return seq


def load_ha6(path):
    data = open(path, 'rb').read()
    if not data.startswith(b'Hantei6DataFile'):
        raise ValueError('not HA6')
    r = Reader(data)
    r.p = 0x20
    assert r.tag() == b'_STR'
    count = r.u32()
    seqs = {}
    while not r.eof():
        t = r.tag()
        if t == b'PSTR':
            sid = r.u32()
            if _tag(data, r.p) == b'PEND':
                r.p += 4
                continue
            seqs[sid] = load_sequence(r)
        elif t == b'_END':
            break
    return count, seqs


if __name__ == '__main__':
    import sys
    n, seqs = load_ha6(sys.argv[1])
    print('sequences', n, 'non-empty', len(seqs))
    for sid in sorted(seqs)[:int(sys.argv[2]) if len(sys.argv) > 2 else 60]:
        s = seqs[sid]
        print(sid, repr(s['name']), len(s['frames']))
