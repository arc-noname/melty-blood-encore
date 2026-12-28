"""Exports one fighter: sprites, skin.json, char.json and sounds into game/sprites/<fighter>[_f|_h].

    python -X utf8 tools/export_char.py <data folder> <fighter> [palette] [moon: 0 C, 1 F, 2 H]
"""
import json
import os
import sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mb_ha6 import load_ha6  # noqa: E402
from mb_cg import CG, load_pal  # noqa: E402
from convert_char import convert, parse_vectors, parse_vector_txt, parse_commands, export_set  # noqa: E402
from mb_pat import export_group, tex_image  # noqa: E402


def load_char(data_dir, char, moon):
    import re
    files = [char + '.HA6']
    txt = os.path.join(data_dir, '%s_%d.txt' % (char, moon))
    if os.path.exists(txt):
        t = open(txt, 'rb').read().decode('cp932', 'replace')
        sec = t.split('[DataFile]', 1)[1].split('[', 1)[0] if '[DataFile]' in t else ''
        files = re.findall(r'File\d+\s*=\s*(\S+)', sec) or files
    seqs = {}
    for f in files:
        path = next((os.path.join(data_dir, n) for n in os.listdir(data_dir) if n.lower() == f.lower()), None)
        if not path:
            continue
        _, s = load_ha6(path)
        for k, v in s.items():
            if v['frames']:
                seqs[k] = v
    return seqs, files

LEADER = {'neco_p': 'm_hisui_m', 'm_hisui_p': 'kohaku_m'}


def mate_roots(data_dir, leader, moon):
    q, _ = load_char(data_dir, leader, moon)
    out = set()
    for s in q.values():
        for f in s['frames']:
            for e in f['EF']:
                if e['type'] == 6 and e['number'] == 150:
                    out.add(e['params'][0])
                elif e['type'] == 14 and e['number'] >= 360:
                    out.add(e['number'])
    return out


def cut_file(data_dir, char, moon):
    import re
    txt = os.path.join(data_dir, '%s_%d.txt' % (char, moon))
    m = None
    if os.path.exists(txt):
        t = open(txt, 'rb').read().decode('cp932', 'replace')
        m = re.search(r'File\d+\s*=\s*(\S+)', t.split('[BmpcutFile]', 1)[1].split('[', 1)[0]) if '[BmpcutFile]' in t else None
    want = (m.group(1) if m else char + '.cg').lower()
    return os.path.join(data_dir, next(n for n in os.listdir(data_dir) if n.lower() == want))


MOVE_BY_NAME = [
    (43, lambda n: 'ダッシュ' in n and '空中' not in n and '煙' not in n),
    (45, lambda n: ('バックステップ' in n or 'バックダッシュ' in n) and '空中' not in n),
    (46, lambda n: '空中' in n and 'ダッシュ' in n and ('前' in n or not any(c in n for c in '後下バ'))),
    (47, lambda n: '空中' in n and 'ダッシュ' in n and ('後' in n or 'バック' in n)),
]


CHAR_IDS = {'ries': 30, 'nechaos': 25, 'm_hisui_m': 14, 'neco_p': 20, 'kohaku_m': 6, 'm_hisui_p': 14, 'p_ciel': 19, 'm_hisui': 14, 'nero': 10, 'warakia': 9, 'miyako': 8, 'kishima': 28, 'neco': 20, 'akaakiha': 13, 'warc': 12, 'roa': 31, 'p_arc': 51, 's_akiha': 29, 'nanaya': 15, 'len': 18, 'sion': 0, 'arc': 1, 'ciel': 2, 'hisui': 5, 'akiha': 3, 'kohaku': 6, 'shiki': 7, 'v_sion': 11, 'satsuki': 17, 'aoko': 22, 'wlen': 23, 'ryougi': 33}


def movement_from_commands(cmd_path):
    import re
    out = {}
    if not cmd_path or not os.path.exists(cmd_path):
        return out
    want = {('0606', 5): 43, ('0404', 5): 45, ('0606', 6): 46, ('0404', 6): 47}
    for line in open(cmd_path, 'rb').read().decode('cp932', 'replace').splitlines():
        m = re.match(r'^(\d+)\s+(0606|0404)\s+(\d{8})\s+\d{8}\s+(\d+)', line.split('//')[0].strip())
        if not m:
            continue
        for (cmd, bit), slot in want.items():
            if m.group(2) == cmd and m.group(3)[bit] == '1' and slot not in out:
                out[slot] = int(m.group(4))
    return out


def remap_movement(seqs, cmd_path=None):
    moved = {}
    orig = seqs
    by_cmd = movement_from_commands(cmd_path)
    def nm(k):
        return orig[k]['name'].replace('\u3000', '').replace(' ', '')
    for slot, ok in MOVE_BY_NAME:
        if slot in by_cmd and by_cmd[slot] in orig and orig[by_cmd[slot]]['frames']:
            if by_cmd[slot] != slot:
                moved[slot] = by_cmd[slot]
            continue
        if slot in orig and ok(nm(slot)):
            continue
        src = next((k for k in sorted(orig) if ok(nm(k)) and orig[k]['frames']), None)
        if src is None and slot == 47 and 46 in moved:
            nx = orig.get(moved[46] + 1)
            if nx and not nx['name'].strip() and any(f.get('AS') and f['AS']['speed'][0] < 0 for f in nx['frames']):
                src = moved[46] + 1
        moved[slot] = src
    return moved


def rename_movement(moved):
    import convert_char as cc
    names = {slot: cc.SEQ_NAMES.pop(slot) for slot in moved if slot in cc.SEQ_NAMES}
    for slot, src in moved.items():
        if src is not None and slot in names:
            cc.SEQ_NAMES[src] = names[slot]


ORIGIN = (128, 224)


def _pad_wav(path):
    import struct
    b = bytearray(open(path, 'rb').read())
    if b[:4] != b'RIFF' or b[8:12] != b'WAVE':
        return
    p = 12
    while p + 8 <= len(b):
        sz = struct.unpack_from('<I', b, p + 4)[0]
        end = p + 8 + sz
        if sz & 1 and end == len(b):
            b.append(0)
            struct.pack_into('<I', b, 4, len(b) - 8)
            open(path, 'wb').write(bytes(b))
            return
        p = end + (sz & 1)


def export_sounds(data_dir, char, out):
    import re, shutil
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    src = os.path.join(os.environ.get('MBAACC_SE', os.path.join(root, 'build', 'mbaa', 'se')), 'battle_se')
    lst = os.path.join(data_dir, '%s_SeList.txt' % char)
    if not os.path.exists(lst) or not os.path.isdir(src):
        return {}
    have = {n.lower(): n for n in os.listdir(src)}
    os.makedirs(os.path.join(out, 'se'), exist_ok=True)
    se = {}
    for line in open(lst, 'rb').read().decode('cp932', 'replace').splitlines():
        m = re.match(r'^\s*(\d+)\s*=\s*([^\s/]+)', line)
        if not m:
            continue
        fn = have.get(m.group(2).lower() + '.wav')
        if not fn:
            continue
        dst = os.path.join(out, 'se', fn)
        shutil.copyfile(os.path.join(src, fn), dst)
        _pad_wav(dst)
        se[str(int(m.group(1)))] = fn
    return se


PAT_BASE = 10000


def load_pat_file(data_dir, char, files):
    import re
    from mb_pat import load_pat
    names = []
    for txt in ('%s.txt' % char,) + tuple(f.rsplit('.', 1)[0] + '.txt' for f in files):
        p = os.path.join(data_dir, txt)
        if os.path.exists(p):
            t = open(p, 'rb').read().decode('cp932', 'replace')
            if '[PAniFile]' in t:
                names += re.findall(r'File\d+\s*=\s*(\S+)', t.split('[PAniFile]', 1)[1].split('[', 1)[0])
    names = names or [char + '.pat']
    for n in names:
        path = next((os.path.join(data_dir, f) for f in os.listdir(data_dir) if f.lower() == n.lower()), None)
        if path:
            try:
                return load_pat(path)
            except (ValueError, AssertionError, KeyError) as e:
                print('cannot read pat %s: %s' % (n, e))
    return None


def export_common_sounds(root):
    import shutil
    src = os.path.join(os.environ.get('MBAACC_SE', os.path.join(root, 'build', 'mbaa', 'se')), 'normal_se')
    if not os.path.isdir(src):
        return 0
    dst = os.path.join(root, 'game', 'sprites', 'common', 'se')
    os.makedirs(dst, exist_ok=True)
    n = 0
    for fn in os.listdir(src):
        if fn.lower().endswith('.wav'):
            shutil.copyfile(os.path.join(src, fn), os.path.join(dst, fn.upper().replace('.WAV', '.wav')))
            _pad_wav(os.path.join(dst, fn.upper().replace('.WAV', '.wav')))
            n += 1
    fix = os.path.join(root, 'tools', 'se_override')
    for fn in os.listdir(fix) if os.path.isdir(fix) else ():
        if fn.lower().endswith('.wav'):
            shutil.copyfile(os.path.join(fix, fn), os.path.join(dst, fn))
            _pad_wav(os.path.join(dst, fn))
    return n


def main():
    from PIL import Image
    data_dir, char = sys.argv[1], sys.argv[2]
    pal_idx = int(sys.argv[3]) if len(sys.argv) > 3 else 0
    moon = int(sys.argv[4]) if len(sys.argv) > 4 else 0   # 0 Crescent, 1 Full, 2 Half
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out = os.path.join(os.environ.get('EXPORT_DIR', os.path.join(root, 'game', 'sprites')), char + ('', '_f', '_h')[moon])
    os.makedirs(out, exist_ok=True)
    open(os.path.join(root, 'game', 'sprites', '.gdignore'), 'w').close()

    seqs, files = load_char(data_dir, char, moon)
    global export_set
    if char == 'effect':
        import convert_char as cc
        cc.SEQ_NAMES.clear()
        cc.export_set = lambda s, c: set(s)
        export_set = cc.export_set
    cmd_path = os.path.join(data_dir, '%s_%d_c.txt' % (char, moon))
    moved = remap_movement(seqs, cmd_path) if char != 'effect' else {}
    if moved:
        print('movement by name:', moved)
        rename_movement(moved)
    cg = CG(cut_file(data_dir, char, moon))
    pal_path = os.path.join(data_dir, char + '.pal')
    pals = load_pal(pal_path) if os.path.exists(pal_path) else []
    pal = pals[pal_idx] if pals else None
    n_pal = 0
    if pals and char != 'effect':
        uniq = []
        for p in pals:
            if not any((p == q).all() for q in uniq):
                uniq.append(p)
        n_pal = len(uniq)
        arr = np.stack(uniq).astype(np.uint32)
        rgba = np.dstack([(arr & 0xFF), (arr >> 8) & 0xFF, (arr >> 16) & 0xFF, (arr >> 24) & 0xFF]).astype(np.uint8)
        Image.fromarray(rgba, 'RGBA').save(os.path.join(out, 'palettes.png'))
    indexed = set()

    cmd_path = os.path.join(data_dir, '%s_%d_c.txt' % (char, moon))
    commands = parse_commands(cmd_path if os.path.exists(cmd_path) else None)
    if char in LEADER:
        import convert_char as cc
        commands = []
        cc.MATE_ROOTS |= mate_roots(data_dir, LEADER[char], moon)
    elif char in LEADER.values():
        import convert_char as cc
        cc.MATE_ROOTS.add(-1)
    pat = load_pat_file(data_dir, char, files)
    skin_scale = 1 if char == 'effect' else 2
    groups, part_tex = {}, set()
    anims, sprites = {}, {}
    for sid in sorted(export_set(seqs, commands)):
        s = seqs.get(sid)
        if not s:
            continue
        frames = []
        for fr in s['frames']:
            af = fr['AF']
            lay = next((l for l in af['layers'] if l['spr'] >= 0 and (not l['pat'] or pat)), None)
            spr = -1
            if lay and lay['pat']:
                spr = PAT_BASE + lay['spr']
                if spr not in groups:
                    groups[spr] = export_group(pat, lay['spr'], part_tex)
            elif lay:
                spr = lay['spr']
                if spr not in sprites:
                    ix = n_pal > 0 and cg.indexed(spr)
                    r = cg.draw(spr, pal, index=ix)
                    if r:
                        rgba, x1, y1 = r
                        if ix:
                            Image.fromarray(np.dstack([rgba[:, :, 0], rgba[:, :, 3]]), 'LA').save(os.path.join(out, '%04d.png' % spr))
                            indexed.add(spr)
                        else:
                            Image.fromarray(rgba, 'RGBA').save(os.path.join(out, '%04d.png' % spr))
                        sprites[spr] = [x1 - ORIGIN[0], y1 - ORIGIN[1]]
            fd = {'spr': spr if spr in sprites or spr in groups else -1,
                  'ox': lay['ox'] if lay else 0, 'oy': lay['oy'] if lay else 0}
            if lay and lay.get('blend', 1) == 2 and spr not in groups:
                fd['add'] = True
            if lay and lay.get('blend', 1) == 3:
                fd['sub'] = True
            if lay and lay.get('rgba', [255] * 4)[3] < 255 :
                fd['alpha'] = lay['rgba'][3] / 255
            if lay and list(lay.get('rgba', [255] * 4)[:3]) != [255, 255, 255]:
                fd['rgb'] = list(lay['rgba'][:3])
            if lay and lay.get('scale', [1, 1]) != [1.0, 1.0]:
                fd['scale'] = lay['scale']
            if af.get('interp'):
                fd['interp'] = af['interp']
            if lay and any(abs(v) > 1e-4 for v in lay.get('rot', [0, 0, 0])):
                fd['rot'] = [round(v, 4) for v in lay['rot']]
                if af.get('AFRT'):
                    fd['zfirst'] = True
            frames.append(fd)
        anims[str(sid)] = {'name': s['name'], 'frames': frames}

    skin = {'char': char, 'palette': pal_idx, 'scale': skin_scale, 'palettes': n_pal,
            'indexed': sorted(indexed),
            'sprites': {str(k): v for k, v in sprites.items()}, 'anims': anims}
    if groups:
        skin['groups'] = {str(k): v for k, v in groups.items()}
        skin['part_tex'] = sorted(part_tex)
        for t in part_tex:
            tex_image(pat['texs'][t]).save(os.path.join(out, 'pat_%d.png' % t))
    with open(os.path.join(out, 'skin.json'), 'w', encoding='utf8') as f:
        json.dump(skin, f, ensure_ascii=False, indent=1)
    with open(os.path.join(out, 'char.json'), 'w', encoding='utf8') as f:
        vl = os.path.join(data_dir, 'VectorList.txt')
        bounds = parse_vectors(vl) if os.path.exists(vl) else {}
        vt = os.path.join(data_dir, 'vector.txt')
        if os.path.exists(vt):
            bounds = parse_vector_txt(vt, bounds)
        c = convert(seqs, char, bounds, commands)
        c['moon'], c['files'] = moon, files
        c['sprites'] = os.path.basename(out)
        if os.path.exists(cmd_path):
            import re as _re
            t = open(cmd_path, 'rb').read().decode('cp932', 'replace')
            m = _re.search(r'Guard\s*=\s*([\d.]+)\s*,\s*([\d.]+)\s*,\s*([\d.]+)\s*,\s*([\d.]+)', t)
            if m:
                c['defense'] = [float(x) for x in m.groups()]
            m = _re.search(r'^AirJumpNum\s*=\s*(\d+)', t, _re.M)
            c['air_jumps'] = int(m.group(1)) if m else 1
            dc = []
            for line in t.splitlines():
                mm = _re.match(r'^\d+\s+(0606|0404|6\+A\+B|4\+A\+B)\s+(\d{8})\s', line)
                if mm and mm.group(2)[4] == '0':
                    k = ('AB' if '+' in mm.group(1) else '') + mm.group(1)[1 if mm.group(1)[0] == '0' else 0]
                    if mm.group(2)[6] == '1':
                        dc.append('a' + k)
                    if mm.group(2)[7] == '1':
                        dc.append(k)
            c['dash_cancel'] = sorted(set(dc))
            for line in t.splitlines():
                mm = _re.match(r'^\d+\s+0606\s+(\d{8})\s+\d{8}\s+\d+\s+\d+\s+\d+\s+\d+\s+(\d+)', line.split('//')[0].strip())
                if mm and mm.group(1)[6] == '1':
                    c['air_dash_limit'] = int(mm.group(2))
                    break
            m = _re.search(r'^Flags\s*=\s*(\d+)', t, _re.M)
            if m and int(m.group(1)) == 1:
                c['bullets'] = {'max': 13, 'var': 1}
            m = _re.search(r'^TagHeart\s*=\s*(\d+)', t, _re.M)
            if m:
                c['tag_heart'] = int(m.group(1))
            for cmd in c['commands']:
                src = [k for k, pt in c['patterns'].items() if any(cmd['id'] in e['ids'] for f_ in pt['frames'] for e in f_.get('cmd_ok', []))]
                if cmd.get('cont') and cmd.get('from') and src and cmd['from'] not in src:
                    cmd['from'] = src[0]
        c['char_id'] = CHAR_IDS.get(char.lower(), -1)
        c['remap'] = {}
        c['se'] = export_sounds(data_dir, char, out)
        json.dump(c, f, ensure_ascii=False, indent=1)
    base_cut = os.path.join(root, 'game', 'sprites', char, 'cutin')
    if moon and os.path.isdir(base_cut):
        import shutil
        shutil.copytree(base_cut, os.path.join(out, 'cutin'), dirs_exist_ok=True)
    print('%s: %d sprites, %d anims -> %s' % (char, len(sprites), len(anims), out))
    print('common sounds: %d' % export_common_sounds(root))


if __name__ == '__main__':
    main()
