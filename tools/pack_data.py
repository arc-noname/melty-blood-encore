"""Packs sprites/ and stages/ of a build into game/packs/*.pck, one file per fighter, like the .p files of the original.

Used by make_build.py; the game/ folder of the project keeps ordinary files. Nothing is lost on the way:
- identical files are stored once (the three moons of a fighter share most of their pictures and voices);
- PNG becomes lossless WebP with the same pixels (cached in build/webp, the first run takes about 10 minutes);
- game/links.json tells where every file is, and Mods finds it by its usual path, for example res://sprites/arc/0000.png.
JSON files and sprites/common stay ordinary files. Mods stay ordinary folders and win over the packs.
"""
import io
import json
import os
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from hashlib import md5

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WEBP = os.path.join(ROOT, 'build', 'webp')
WORK = os.path.join(ROOT, 'build', 'packs')
UNPACK = '''@echo off
cd /d "%~dp0"
if exist "engine\\dotnet" set "DOTNET_ROOT=%~dp0engine\\dotnet"
echo Copies the game's sprites, voices and stages to the "unpacked" folder as ordinary PNG and WAV files, for making mods.
set "who="
set /p "who=Fighter folder (for example arc), stages, or Enter for everything: "
echo Please wait...
start "" /wait "engine\\Melty Blood Encore.exe" --headless --path game --script res://scripts/data/unpack.gd -- --mods= --who=%who%
if exist unpacked start "" unpacked
'''
PACKER = '''extends SceneTree
func _init() -> void:
	for job in JSON.parse_string(FileAccess.get_file_as_string("res://job.json")):
		var p := PCKPacker.new()
		var err := p.pck_start(job["pck"])
		for f in job["files"]:
			if err == OK: err = p.add_file("res://" + f[0], f[1])
		if err == OK: err = p.flush()
		print("packed " if err == OK else "FAILED ", job["pck"])
	quit()
'''


def packable(rel):
    return rel.split('/')[0] in ('sprites', 'stages') and not rel.startswith('sprites/common/') and rel.endswith(('.png', '.wav', '.webp'))


def frame(rel):
    """SpriteSkin converts frames and PAT textures to RGBA8 itself; any other picture must keep the format its PNG had"""
    return re.fullmatch(r'sprites/[^/]+/(\d{4}|pat_\d+)\.png', rel) is not None


def webp(src, h, any_mode):
    """Path of the WebP twin, or None when it is not smaller or the game would get another pixel format"""
    out = os.path.join(WEBP, h[:2], h + ('k' if any_mode else '') + '.webp')
    if os.path.exists(out):
        return out if os.path.getsize(out) else None
    from PIL import Image
    im = Image.open(src)
    im.load()
    data = b''
    if im.mode == 'RGB' or im.mode == 'RGBA' and (any_mode or im.getchannel('A').getextrema()[0] < 255) or im.mode == 'LA' and any_mode:
        if 'transparency' not in im.info and max(im.size) <= 16383:
            want = im.convert('RGBA')
            b = io.BytesIO()
            (im if im.mode == 'RGB' else want).save(b, 'WEBP', lossless=True, quality=100, method=5, exact=True)
            if b.tell() < os.path.getsize(src):
                assert Image.open(b).convert('RGBA').tobytes() == want.tobytes(), src
                data = b.getvalue()
    os.makedirs(os.path.dirname(out), exist_ok=True)
    with open(out + '.part', 'wb') as f:
        f.write(data)
    os.replace(out + '.part', out)
    return out if data else None


def pack(job, out, godot):
    """job: [(source, destination)], out: the game/ folder of the build. Writes packs/ and links.json there,
    returns what is left to copy and the set of files written."""
    rest, mine = [], []
    for s, d in job:
        rel = os.path.relpath(d, out).replace(os.sep, '/') if d.startswith(out + os.sep) else ''
        if packable(rel):
            mine.append((s, d, rel))
        else:
            rest.append((s, d))

    def digest(x):
        with open(x[0], 'rb') as f:
            return md5(f.read()).hexdigest()
    with ThreadPoolExecutor(8) as ex:
        sums = list(ex.map(digest, mine))
    groups = {}
    for x, h in zip(mine, sums):
        groups.setdefault(h, []).append(x)
    # HiArt looks for the large version of a picture by the md5 of its file: leave those as they are
    hires = {os.path.basename(r)[:-5] for _, _, r in mine if r.startswith('sprites/hires/')}
    todo = [h for h, g in groups.items() if g[0][2].endswith('.png') and h not in hires]
    with ThreadPoolExecutor(max(2, (os.cpu_count() or 4) - 2)) as ex:
        small = dict(zip(todo, ex.map(lambda h: webp(groups[h][0][0], h, all(frame(x[2]) for x in groups[h])), todo)))

    fighters = {r.split('/')[1] for r in (os.path.relpath(d, out).replace(os.sep, '/') for _, d in rest) if re.fullmatch(r'sprites/[^/]+/char\.json', r)}
    at, files, packs = {}, {}, {}
    for h, g in groups.items():
        g.sort(key=lambda x: (len(x[2]), x[2]))
        src, _, real = g[0]
        if small.get(h):
            src, real = small[h], real[:-4] + '.webp'
        top, who = real.split('/')[:2]
        name = 'stages' if top == 'stages' else re.sub('_[fh]$', '', who) if who in fighters else 'screens'
        packs.setdefault(name, []).append((real, src, h))
        rf, rn = real.rsplit('/', 1)
        for s, d, rel in g:
            folder, n = rel.rsplit('/', 1)
            if n != n.lower() and n != rn:
                rest.append((s, d))   # a name with capitals could not be restored from the link
            elif n == n.lower() and os.path.splitext(n)[0] == os.path.splitext(rn)[0]:
                files.setdefault(folder.lower(), {})[n] = at.setdefault(rf + '/*' + os.path.splitext(rn)[1], len(at))
            else:
                files.setdefault(folder.lower(), {})[n.lower()] = real
    done = {os.path.join(out, 'links.json')}
    os.makedirs(os.path.join(out, 'packs'), exist_ok=True)
    os.makedirs(WORK, exist_ok=True)
    jobs, sigs = [], {}
    for name, fs in sorted(packs.items()):
        fs.sort()
        p = os.path.join(out, 'packs', name + '.pck')
        done.add(p)
        sig = md5(repr([(r, h, os.path.getsize(s)) for r, s, h in fs]).encode()).hexdigest()
        f = os.path.join(WORK, name + '.sig')
        if os.path.isfile(p) and os.path.isfile(f) and open(f).read() == '%s %d' % (sig, os.path.getsize(p)):
            continue
        jobs.append({'pck': p.replace(os.sep, '/'), 'files': [[r, s.replace(os.sep, '/')] for r, s, _ in fs]})
        sigs[p] = (f, sig)
    if jobs:
        for n, t in (('project.godot', 'config_version=5\n'), ('pack.gd', PACKER), ('job.json', json.dumps(jobs))):
            with open(os.path.join(WORK, n), 'w', encoding='utf8') as f:
                f.write(t)
        r = subprocess.run([godot, '--headless', '--path', WORK, '--script', 'res://pack.gd'], capture_output=True, text=True, encoding='utf8', errors='replace')
        for p, (f, sig) in sigs.items():
            if 'packed ' + p.replace(os.sep, '/') not in r.stdout:
                sys.exit('could not write ' + p + '\n' + r.stdout[-2000:] + r.stderr[-2000:])
            with open(f, 'w') as g:
                g.write('%s %d' % (sig, os.path.getsize(p)))
    with open(os.path.join(out, 'links.json'), 'w', encoding='utf8', newline='\n') as f:
        json.dump({'at': list(at), 'files': files}, f, separators=(',', ':'), ensure_ascii=False)
    return rest, done


def prune(top):
    """Empty folders left from an earlier build"""
    for r, _, _ in os.walk(top, topdown=False):
        if not os.listdir(r):
            os.rmdir(r)
