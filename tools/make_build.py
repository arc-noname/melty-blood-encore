"""Packs a self-contained Windows build into build/release/Melty Blood Encore/ (start it with Play.bat).

    python -X utf8 tools/make_build.py --godot="C:/Godot/Godot_v4.6.2-stable_win64.exe" [--zip]

The path can also be given in the GODOT environment variable. Both the standard and the .NET edition of Godot work;
for the .NET edition the script also copies GodotSharp and the installed .NET 8 runtime.
The result contains files of MELTY BLOOD Actress Again Current Code: keep it for yourself, do not distribute it.
"""
import glob
import json
import os
import re
import sys
import zipfile
from concurrent.futures import ThreadPoolExecutor
from shutil import copy2

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NAME = 'Melty Blood Encore'
OUT = os.path.join(ROOT, 'build', 'release', NAME)
KEEP_CACHE = ('imported', 'global_script_class_cache.cfg', 'uid_cache.bin')
BAT = '''@echo off
cd /d "%~dp0"
if exist "engine\\dotnet" set "DOTNET_ROOT=%~dp0engine\\dotnet"
start "" "engine\\Melty Blood Encore.exe" --path game
'''
README = '''Melty Blood Encore: personal build
Run Play.bat (Windows 10/11, 64-bit). Nothing to install.
Mods go to the mods folder (see mods/README.md) and are turned on in the Mods menu.
Contains MBAACC game files: for personal use only, do not distribute.
'''


def option(name):
    return next((a.split('=', 1)[1] for a in sys.argv[1:] if a.startswith('--%s=' % name)), '')


def tree(src, dst, skip=lambda rel: False):
    for r, _, fs in os.walk(src):
        for f in fs:
            p = os.path.join(r, f)
            rel = os.path.relpath(p, src)
            if not skip(rel):
                yield p, os.path.join(dst, rel)


def skip_game(rel):
    a = rel.split(os.sep)
    return a[0] == '.gitignore' or (a[0] == '.godot' and a[1] not in KEEP_CACHE)


def skip_mod(rel):
    """Drafts (_name, .name), the docs of the folder and mods marked "private" stay out; --own packs private ones too"""
    top = rel.split(os.sep)[0]
    f = os.path.join(ROOT, 'mods', top, 'mod.json')
    if rel[0] in '_.':
        return True
    if '--own' in sys.argv or not os.path.isfile(f):
        return False
    return bool(json.load(open(f, encoding='utf8')).get('private'))


def copy(pair):
    s, d = pair
    a = os.stat(s)
    if os.path.exists(d):
        b = os.stat(d)
        if a.st_size == b.st_size and abs(a.st_mtime - b.st_mtime) < 2:
            return
    os.makedirs(os.path.dirname(d), exist_ok=True)
    copy2(s, d)


def dotnet():
    """The newest installed .NET 8 runtime: (dotnet folder, version)"""
    base = os.path.join(os.environ.get('ProgramFiles', r'C:\Program Files'), 'dotnet')
    v = [os.path.basename(p) for p in glob.glob(os.path.join(base, 'shared', 'Microsoft.NETCore.App', '8.*'))]
    if not v:
        sys.exit('the .NET edition of Godot needs the .NET 8 runtime (or use the standard edition)')
    return base, max(v, key=lambda s: [int(x) for x in re.findall(r'\d+', s)])


def main():
    godot = option('godot') or os.environ.get('GODOT', '')
    if not os.path.isfile(godot):
        sys.exit('Godot not found, pass --godot=path/to/Godot.exe')
    if not os.path.isdir(os.path.join(ROOT, 'game', '.godot', 'imported')):
        sys.exit('import the project first: <godot> --headless --path game --import')
    eng = os.path.join(OUT, 'engine')
    job = list(tree(os.path.join(ROOT, 'game'), os.path.join(OUT, 'game'), skip_game))
    job += tree(os.path.join(ROOT, 'mods'), os.path.join(OUT, 'mods'), skip_mod)
    job.append((godot, os.path.join(eng, NAME + '.exe')))
    sharp = os.path.join(os.path.dirname(godot), 'GodotSharp', 'Api', 'Debug')
    if os.path.isdir(sharp):
        base, ver = dotnet()
        job += tree(sharp, os.path.join(eng, 'GodotSharp', 'Api', 'Debug'))
        for sub in (os.path.join('host', 'fxr', ver), os.path.join('shared', 'Microsoft.NETCore.App', ver)):
            job += tree(os.path.join(base, sub), os.path.join(eng, 'dotnet', sub))
        job += [(os.path.join(base, f), os.path.join(eng, 'dotnet', f)) for f in ('LICENSE.txt', 'ThirdPartyNotices.txt')
                if os.path.exists(os.path.join(base, f))]
    with ThreadPoolExecutor(8) as ex:
        list(ex.map(copy, job))
    with open(os.path.join(OUT, 'Play.bat'), 'w', encoding='ascii', newline='\r\n') as f:
        f.write(BAT)
    with open(os.path.join(OUT, 'README.txt'), 'w', encoding='utf8', newline='\r\n') as f:
        f.write(README)
    want = {d for _, d in job}
    for p, _ in list(tree(os.path.join(OUT, 'game', 'scripts'), '')):   # two copies of one class_name would not load
        if p not in want:
            os.remove(p)
    files = [os.path.join(r, x) for r, _, fs in os.walk(OUT) for x in fs]
    print(OUT, len(files), 'files,', sum(map(os.path.getsize, files)) // 2**20, 'MB')
    if '--zip' in sys.argv:
        z = os.path.join(ROOT, 'build', 'release', NAME + '.zip')
        with zipfile.ZipFile(z, 'w', zipfile.ZIP_DEFLATED, compresslevel=1) as zf:
            for p in files:
                zf.write(p, os.path.relpath(p, os.path.dirname(OUT)))
        print(z, os.path.getsize(z) // 2**20, 'MB')


if __name__ == '__main__':
    main()
