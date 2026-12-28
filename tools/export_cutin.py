"""Exports portraits, VS and victory art into game/sprites/<fighter>/cutin (needs MBAACC_GRP, see setup_assets.py)."""
import os
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GRP = os.environ.get('MBAACC_GRP', os.path.join(ROOT, 'build', 'pdump', '0003x', 'out', 'grp'))
CHAR_ID = {'mech_neco': 34, 'm_hisui_m': 34, 'neco_p': 34, 'mech_kohaku': 35, 'kohaku_m': 35, 'm_hisui_p': 35, 'ries': 30, 'nechaos': 25, 'p_ciel': 19, 'm_hisui': 14, 'nero': 10, 'warakia': 9, 'miyako': 8, 'kishima': 28, 'neco': 20, 'akaakiha': 13, 'warc': 12, 'roa': 31, 'p_arc': 51, 's_akiha': 29, 'nanaya': 15, 'len': 18, 'sion': 0, 'arc': 1, 'ciel': 2, 'hisui': 5, 'hisui_kohaku': 4, 'shiki': 7, 'akiha': 3, 'kohaku': 6, 'aoko': 22, 'wlen': 23, 'v_sion': 11, 'satsuki': 17, 'ryougi': 33}


def main():
    out = os.environ.get('EXPORT_DIR', os.path.join(ROOT, 'game', 'sprites'))
    only = sys.argv[1:]
    for name, cid in CHAR_ID.items():
        if only and name not in only:
            continue
        for folder in [name] + [name + suf for suf in ('_f', '_h') if os.path.isdir(os.path.join(out, name + suf))]:
            d = os.path.join(out, folder, 'cutin')
            os.makedirs(d, exist_ok=True)
            n = 0
            for k in range(5):
                src = os.path.join(GRP, 'cut', 'cut_%02d%02d.png' % (cid, k))
                if os.path.exists(src):
                    Image.open(src).convert('RGBA').save(os.path.join(d, '%02d.png' % k))
                    n += 1
            vs = os.path.join(GRP, 'vsdemo_AA', 'vs_cut', 'vs_cut%02d.png' % cid)
            if os.path.exists(vs):
                Image.open(vs).convert('RGBA').save(os.path.join(d, 'vs_cut.png'))
                n += 1
            fl = os.path.join(GRP, 'vsdemo_AA', 'vs_flash', 'vs_fl%02d.png' % cid)
            if os.path.exists(fl):
                Image.open(fl).convert('RGBA').save(os.path.join(d, 'vs_fl.png'))
                n += 1
            for k in range(8):
                w = os.path.join(GRP, 'win_AA', 'win_chara', 'win_chara_%02d%02d.png' % (cid, k))
                if os.path.exists(w):
                    Image.open(w).convert('RGBA').save(os.path.join(d, 'win_%d.png' % k))
                    n += 1
            if cid == 4 or name in ('mech_neco', 'mech_kohaku'):
                Image.open(os.path.join(GRP, 'win_AA', 'win_chara', 'win_chara_%02d00.png' % cid)).convert('RGBA').save(os.path.join(d, '00.png'))
            print(folder, 'portraits:', n)
    flare = Image.open(os.path.join(GRP, 'system', 'Flare00.png')).convert('RGB')
    flare.save(os.path.join(out, 'common', 'flare00.png'))
    print('flare00.png done')


if __name__ == '__main__':
    main()
