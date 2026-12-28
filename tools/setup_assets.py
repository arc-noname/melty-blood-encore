"""One-shot asset setup: takes your own copy of MELTY BLOOD Actress Again Current Code and fills game/ with everything
the engine needs (sprites, move data, sounds, stages, music, move lists). Nothing is written to the game folder.

    python -X utf8 tools/setup_assets.py "D:/Games/MBAACC" [--only=shiki,akiha] [--jobs=N] [--keep]

The folder must contain 0000.p, 0001x.p, 0002.p, 0003x.p, 0005x.p and (if present) the patch 0008x.p.
--only  export just these characters (effects, stages, music and menus are always exported)
--keep  keep the unpacked archives in build/assets (about 2 GB); by default they are removed at the end
"""
import os
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
from mb_pac import Pac  # noqa: E402

GAME = os.path.join(ROOT, 'game')
RAW = os.path.join(ROOT, 'build', 'assets')
# engine name: (character number in grp/, name of its command list in grp/Command/com_txt)
ROSTER = {
    'sion': 0, 'arc': 1, 'ciel': 2, 'akiha': 3, 'hisui_kohaku': 4, 'hisui': 5, 'kohaku': 6, 'shiki': 7, 'miyako': 8,
    'warakia': 9, 'nero': 10, 'v_sion': 11, 'warc': 12, 'akaakiha': 13, 'm_hisui': 14, 'nanaya': 15, 'satsuki': 17,
    'len': 18, 'p_ciel': 19, 'neco': 20, 'aoko': 22, 'wlen': 23, 'nechaos': 25, 'kishima': 28, 's_akiha': 29, 'ries': 30,
    'roa': 31, 'ryougi': 33, 'mech_neco': 34, 'mech_kohaku': 35, 'p_arc': 51}
TEAMS = {'hisui_kohaku': ('hisui', 'kohaku'), 'mech_neco': ('m_hisui_m', 'neco_p'), 'mech_kohaku': ('kohaku_m', 'm_hisui_p')}
LISTS = {'hisui_kohaku': 'hisui_and_kohaku', 'mech_neco': 'mech_and_neco', 'mech_kohaku': 'mech_and_kohaku'}
PORTRAITS = [('cut_3300.png', (146, 40, 364, 320)), ('cut_3301.png', (84, 4, 402, 413))]   # default profile icons


def unpack(game):
    need = ['0000.p', '0001x.p', '0002.p', '0003x.p', '0005x.p']
    miss = [n for n in need if not os.path.isfile(os.path.join(game, n))]
    if miss:
        sys.exit('not a MBAACC folder, missing: ' + ', '.join(miss))
    want = {'0002.p': ('data/',), '0003x.p': ('grp/',), '0005x.p': ('se/battle_se/', 'se/normal_se/'), '0000.p': ('bg/',),
            '0001x.p': ('Bgm/',), '0008x.p': ('data/', 'grp/')}
    for n in ('0000.p', '0001x.p', '0002.p', '0003x.p', '0005x.p', '0008x.p'):   # the patch goes last and wins
        p = os.path.join(game, n)
        if os.path.isfile(p):
            print(n, Pac(p).extract(RAW, want[n]), 'files', flush=True)


def run(tool, *args):
    env = dict(os.environ, MBAACC_SE=os.path.join(RAW, 'se'), MBAACC_GRP=os.path.join(RAW, 'grp'), PYTHONIOENCODING='utf8')
    r = subprocess.run([sys.executable, '-X', 'utf8', os.path.join(HERE, tool), *args], env=env, capture_output=True,
                       text=True, encoding='utf8')
    tail = (r.stdout.strip().splitlines() or [''])
    print(tool, *args[1:], '-', tail[0] if r.returncode == 0 else 'FAILED\n' + r.stderr, flush=True)
    return r.returncode == 0


def put(src, *dst):
    d = os.path.join(GAME, *dst)
    os.makedirs(os.path.dirname(d), exist_ok=True)
    shutil.copyfile(src, d)


def menus():
    from PIL import Image
    grp = os.path.join(RAW, 'grp')
    put(os.path.join(grp, 'c_sel_AA', 'csel_icon00.png'), 'sprites', 'select', 'icons.png')
    for n in range(100):
        p = os.path.join(grp, 'cut', 'cut_%02d00.png' % n)
        if os.path.isfile(p):
            put(p, 'sprites', 'select', 'cut_%02d.png' % n)
    for name, num in ROSTER.items():
        p = os.path.join(grp, 'c_sel_AA', 'Chara', 'csel_c%02d.png' % num)
        if os.path.isfile(p):
            put(p, 'sprites', 'side', 'csel', name + '.png')
        for moon in range(3):
            t = os.path.join(grp, 'Command', 'com_txt', '_cl_%s_%d.txt' % (LISTS.get(name, name), moon))
            if os.path.isfile(t):
                os.makedirs(os.path.join(GAME, 'movelist'), exist_ok=True)
                with open(t, 'rb') as f, open(os.path.join(GAME, 'movelist', '%s_%d.txt' % (name, moon)), 'wb') as g:
                    g.write(f.read().decode('cp932', 'replace').encode('utf8'))
    for n in ('eff00', 'eff01', 'ef21'):      # dust, sparks and flame particles
        put(os.path.join(grp, 'system', n + '.png'), 'sprites', 'tracefx', n + '.png')
    out = os.path.join(GAME, 'sprites', 'avatars')
    os.makedirs(out, exist_ok=True)
    for k, (f, box) in enumerate(PORTRAITS):
        Image.open(os.path.join(grp, 'cut', f)).convert('RGBA').crop(box).resize((112, 144), Image.LANCZOS).save(os.path.join(out, '33_%d.png' % k))
    with open(os.path.join(out, 'avatars.json'), 'w', encoding='utf8') as f:
        f.write('[%s]' % ', '.join('{"id": "33_%d", "char": 33, "name": "Shiki Ryougi"}' % k for k in range(len(PORTRAITS))))


def main():
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    opt = dict(a[2:].partition('=')[::2] for a in sys.argv[1:] if a.startswith('--'))
    if len(args) != 1:
        sys.exit(__doc__)
    names = [n for n in opt.get('only', '').split(',') if n] or list(ROSTER)
    bad = [n for n in names if n not in ROSTER]
    if bad:
        sys.exit('unknown: %s; known: %s' % (', '.join(bad), ', '.join(ROSTER)))
    unpack(args[0])
    data = os.path.join(RAW, 'data')
    parts = []
    for n in names:
        parts += [p for p in TEAMS.get(n, (n,)) if p not in parts]
    for n in names:      # teams keep only their portraits; the fighters themselves are exported one by one
        if n in TEAMS:
            for suf in ('', '_f', '_h'):
                os.makedirs(os.path.join(GAME, 'sprites', n + suf), exist_ok=True)
    jobs = [('export_char.py', data, 'effect')] + [('export_char.py', data, p, '0', str(m)) for p in parts for m in range(3)]
    jobs += [('export_stage.py', os.path.join(RAW, 'bg')), ('export_music.py', os.path.join(RAW, 'Bgm'))]
    with ThreadPoolExecutor(int(opt.get('jobs') or max(1, (os.cpu_count() or 4) // 2))) as ex:
        ok = list(ex.map(lambda j: run(*j), jobs))
    os.makedirs(os.path.join(GAME, 'sprites', 'common'), exist_ok=True)
    ok.append(run('export_cutin.py', *(names + [p for p in parts if p not in names])))
    menus()
    if 'keep' not in opt:
        shutil.rmtree(RAW)
    print('done' if all(ok) else 'finished with errors, see above')
    sys.exit(0 if all(ok) else 1)


if __name__ == '__main__':
    main()
