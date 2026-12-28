"""Copies the music (Bgm/*.ogg) into game/music and writes music.json with titles and loop points.

    python -X utf8 tools/export_music.py <Bgm folder>
"""
import json
import os
import re
import shutil
import sys


ORIGINAL = {55: {'file': 'bgmme55', 'comment': '空の境界　俯瞰風景（殺人考察／外）', 'loop': True, 'loop_pos': 7.776}}


def parse_bgm_txt(path):
    text = open(path, 'rb').read().decode('cp932', 'replace')
    tracks, cur = [], None
    for line in text.splitlines():
        line = line.strip()
        m = re.match(r'\[BGM_(\d+)\]', line)
        if m:
            cur = {'id': int(m.group(1))}
            tracks.append(cur)
            continue
        if cur is None or line.startswith('//'):
            continue
        m = re.match(r'(\w+)\s*=\s*([^/]*?)\s*(?://\s*(.*))?$', line)
        if not m:
            continue
        key, val, comment = m.group(1), m.group(2).strip(), (m.group(3) or '').strip()
        if key == 'File':
            cur['file'] = val
            cur['comment'] = comment
        elif key == 'IsLoop':
            cur['loop'] = val == '1'
        elif key == 'LoopPos':
            try:
                cur['loop_pos'] = float(val)
            except ValueError:
                cur['loop_pos'] = 0.0
    return [t for t in tracks if t.get('file')]


def title_of(comment):
    m = re.match(r'(.*?)\s*[（(](.*)[）)]', comment)
    if m:
        return m.group(1).strip(), m.group(2).strip()
    return comment.strip(), ''


def main():
    src = sys.argv[1]
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out = os.path.join(root, 'game', 'music')
    os.makedirs(out, exist_ok=True)
    open(os.path.join(out, '.gdignore'), 'w').close()
    tracks = []
    for t in parse_bgm_txt(os.path.join(src, 'bgm.txt')):
        orig = ORIGINAL.get(t['id'])
        if orig and os.path.exists(os.path.join(src, orig['file'] + '.ogg')):
            t.update(orig)
        ogg = os.path.join(src, t['file'] + '.ogg')
        if not os.path.exists(ogg):
            continue
        dst = os.path.join(out, t['file'] + '.ogg')
        if not os.path.exists(dst) or os.path.getsize(dst) != os.path.getsize(ogg):
            shutil.copyfile(ogg, dst)
        title, scene = title_of(t.get('comment', ''))
        tracks.append({'id': t['id'], 'file': t['file'] + '.ogg',
                       'title': title or t['file'], 'scene': scene,
                       'loop': t.get('loop', False), 'loop_pos': t.get('loop_pos', 0.0)})
    with open(os.path.join(out, 'music.json'), 'w', encoding='utf8') as f:
        json.dump({'tracks': tracks}, f, ensure_ascii=False, indent=1)
    print('%d tracks -> %s' % (len(tracks), out))


if __name__ == '__main__':
    main()
