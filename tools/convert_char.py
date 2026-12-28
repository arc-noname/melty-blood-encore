"""HA6 patterns -> the move format of game/scripts/fight/fighter.gd (durations, vectors, stances, boxes, commands)."""
import re
import struct

SEQ_NAMES = {
    0: 'stand', 10: 'walk_fwd', 11: 'walk_back', 12: 'crouch_start',
    13: 'crouch', 14: 'stand_up', 15: 'turn', 16: 'crouch_turn',
    35: 'jump_fwd', 36: 'jump_up', 37: 'jump_back',
    38: 'djump_fwd', 39: 'djump_up', 40: 'djump_back',
    43: 'dash', 45: 'backdash', 46: 'airdash_fwd', 47: 'airdash_back',
    50: 'intro',
    52: 'win', 248: 'timeup_lose',
    1: '5A', 2: '5B', 3: '5C', 4: '2A', 5: '2B', 6: '2C', 7: 'jA', 8: 'jB', 9: 'jC',
    17: 'guard_stand', 18: 'guard_crouch', 19: 'guard_air',
    23: 'hit_head', 24: 'hit_body', 25: 'hit_crouch', 26: 'down', 27: 'hit_air',
    28: 'tech', 33: 'wakeup',
    31: 'ground_tech',
    29: 'sweep_down',
    30: 'air_down',
    280: 'guard_crush', 281: 'guard_crush_end', 282: 'guard_crush_crouch', 283: 'guard_crush_crouch_end',
}
SYS_PATS = {300: 'hit_head', 301: 'hit_body', 302: 'hit_crouch', 305: 'hit_air', 306: 'hit_air', 308: 'air_down',
            320: 'guard_stand', 321: 'guard_crouch', 322: 'guard_air'}
HITSTOP = [6, 8, 10, 0, 15, 29, 3]
EXTRA_SEQS = [41]
CIRCUIT_SEQS = (260, 261, 262, 263)
HIGH_JUMP_SEQ = 41
STANCES = {0: 'stand', 1: 'air', 2: 'crouch'}


def _vec(a):
    if not a or not a['flags']:
        return None
    f, (vx, vy), (ax, ay) = a['flags'], a['speed'], a['accel']
    v = {}
    if f & 0x10:
        v.update(xm='set', x=vx, ax=ax)
    elif f & 0x20:
        v.update(xm='add', x=vx, ax=ax)
    if f & 0x01:
        v.update(ym='set', y=vy, ay=ay)
    elif f & 0x02:
        v.update(ym='add', y=vy, ay=ay)
    if v and a.get('maxSpeedX'):
        v['max_x'] = a['maxSpeedX']
    sf, (sx, sy, px, py), ph = a.get('sineFlags', 0), a['sine'], a['sinePh']
    if 'xm' in v and sf >> 4 == 1 and px:
        v['sin_x'] = [sx, px, int(px * ph[0])]
    if 'ym' in v and sf & 0xF == 1 and py:
        v['sin_y'] = [sy, py, int(py * ph[1])]
    return v or None


def pat_name(sid):
    return SEQ_NAMES.get(sid, 's%d' % sid)


EXPORTED = set(SEQ_NAMES)


def _spawn_side(s, fl):
    if fl & 0x800:
        s['flip'] = True
    if fl & 0x600:
        s['edge'] = 1 if fl & 0x400 else -1


def _next(i, af, n):
    ani, jump, flag = af['aniType'], af['jump'], af['aniFlag']
    if ani == 0:
        if flag & 4:
            jump += CUR_SID[0]
        if jump > 0 and jump in EXPORTED:
            return {'pattern': pat_name(jump)}
        return {'end': True}
    if ani == 2:
        nx = {'goto': i + jump if flag & 4 else jump}
        if flag & 2:
            nx['loop_end'] = i + af['loopEnd'] if flag & 8 else af['loopEnd']
        return nx
    return {'goto': 0, 'wrap': True} if i + 1 >= n else None


def _boxes(fr, lo, hi):
    out = []
    for k in range(lo, hi + 1):
        b = fr['boxes'].get(k)
        if b and not isinstance(b, tuple) and len(b) == 4:
            x1, y1, x2, y2 = b
            out.append([min(x1, x2) * 2, min(y1, y2) * 2, max(x1, x2) * 2, max(y1, y2) * 2])
    return out


def _target(v, frame_flag=10000):
    if v >= frame_flag:
        sid = v - frame_flag
        return {'pattern': pat_name(sid)} if sid in EXPORTED else None
    return {'frame': v}


def _cond(c):
    t, p = c['type'], list(c['params']) + [0] * 9
    if t in (6, 7):
        sid = p[2] + (CUR_SID[0] if t == 7 and p[4] else 0)
        if t == 7 and sid not in EXPORTED:
            return None
        tgt = {'frame': p[2]} if t == 6 else {'pattern': pat_name(sid)}
        any_btn = bool(p[3] & 4) or bin(p[1] & 0xFF).count('1') == 1
        return dict(tgt, t='btn', mask=p[1], mode='held' if p[3] & 2 else 'press', neg=bool(p[3] & 1),
                    any=any_btn, lever=p[0])
    if t == 3:
        tgt = _target(p[0])
        if not tgt:
            return None
        on = {1: 'any', 3: 'any', 5: 'block'}.get(p[1], 'hit')
        mask = {0: 2, 1: 3, 2: 0xE, 3: 0xF, 5: 1, 6: 0xC, 7: 0xD}.get(p[1] % 100)
        if mask is None:
            return None
        return dict(tgt, t='hit', on=on, mask=mask, nootg=p[1] >= 100, opp={1: 'ground', 2: 'air'}.get(p[2], ''))
    if t == 1:
        tgt = _target(p[1]) if p[1] >= 10000 else ({'pattern': pat_name(p[1])} if p[1] in EXPORTED else None)
        if p[1] >= 10000:
            tgt = {'frame': p[1] - 10000}
        if not tgt:
            return None
        return dict(tgt, t='lever', dir=p[0], neg=bool(p[2]))
    if t == 41:
        return {'t': 'puppet', 'frame': p[0]} if p[0] else None
    if t == 39:
        return {'t': 'mate_pat', 'frame': p[0], 'pat': pat_name(p[1])}
    if t == 100:
        return {'t': 'tag', 'frame': p[0]}
    if t == 51:
        d = {'t': 'btn', 'mask': 8, 'frame': p[0], 'mode': 'release', 'shield_ok': p[1]}
        if len(p) > 2 and p[2] > 0:
            d['la'] = True
        return d
    if t == 52:
        d = {'t': 'throw', 'frame': p[0], 'air': p[1] == 1}
        if len(p) > 2 and p[2] > 0:
            d['combo'] = p[2]
        return d
    if t == 37:
        return {'t': 'always', 'pattern': pat_name(p[0])}
    if t == 36:
        tgt = _target(p[0])
        if not tgt:
            return None
        return dict(tgt, t='circuit', mode=p[1], neg=bool(p[2]))
    if t == 60:
        tgt = {'pattern': 'stand'} if p[0] < 0 else _target(p[0])
        return dict(tgt, t='abc_release')
    if t == 14:
        tgt = _target(p[0])
        if not tgt:
            return None
        n = dict(tgt, t='near', side=p[1] % 1000, chars_only=p[1] // 10000 != 0,
                 box=p[2] % 1000, any_atk=(p[2] % 10000) // 1000 != 0, inv=bool(p[4] & 1),
                 nowall=p[1] % 10000 // 1000 != 0)
        if p[2] // 10000:
            n['cls'] = p[2] // 10000
        if p[3] and not p[4] & 1:
            n['stop'] = p[3]
        if p[4] & 6 and not p[4] & 1:
            n['face'] = -1 if p[4] & 4 else 1
        return n
    if t == 13:
        c = {'t': 'edge', 'off': p[3] * 2, 'side': p[4], 'rev': bool(p[5] & 1), 'turn': bool(p[5] & 2)}
        if p[2] != 255:
            return None
        if p[0] == -1:
            return c
        if p[1] != 0:
            return dict(c, pattern=pat_name(p[0])) if p[0] in EXPORTED else None
        return dict(c, frame=p[0])
    if t == 12:
        if p[3] != 0 or p[2] & 8:
            return None
        if p[2] & 2:
            if p[0] not in EXPORTED:
                return None
            tgt = {'pattern': pat_name(p[0])}
        else:
            tgt = {'frame': p[0]}
        return dict(tgt, t='dist', d=p[1] * 2, wall=bool(p[2] & 1), height=bool(p[2] & 4), off=p[4] * 2)
    if t == 25:
        tgt = _target(p[0])
        if not tgt:
            return None
        return dict(tgt, t='var', num=p[1], val=p[2], mode=p[3] % 10)
    if t == 15:
        return {'t': 'own_grab', 'frame': p[0], 'box': p[2] % 1000} if p[1] == 1 and p[0] < 10000 else None
    if t == 70:
        p = p + [-1] * (4 - len(p))
        return {'t': 'bounce', 'to': p[:4]} if any(v >= 0 for v in p[:4]) else None
    if t == 24:
        tgt = _target(p[0])
        return dict(tgt, t='pcount', idx=p[1] // 10, n=p[1] % 10) if tgt and 0 <= p[1] < 100 else None
    if t == 40:
        tgt = _target(p[0])
        return dict(tgt, t='time', ticks=p[1]) if tgt else None
    if t == 17:
        tgt = _target(p[0])
        return dict(tgt, t='touches', n=max(p[1], 1)) if tgt else None
    if t == 54:
        tgt = _target(p[0])
        return dict(tgt, t='owner_hit') if tgt else None
    if t == 19 and p[7] == 0:
        return {'t': 'reflect', 'scale': p[1]}
    if t == 19:
        tgt = _target(p[0])
        return dict(tgt, t='reflect_self') if tgt else None
    if t == 20:
        tgt = _target(p[0])
        return dict(tgt, t='near', side=0, chars_only=True, box=p[2], any_atk=False, inv=False) if tgt and p[2] in (1, 2) else None
    if t == 21:
        tgt = _target(p[0])
        if not tgt:
            return None
        ids = [x for x in p[1:7]] if p[7] != 0 else [p[1]]
        if -1 in ids:
            ids = ids[:ids.index(-1)]
        return dict(tgt, t='opp_char', ids=ids)
    if t == 18:
        tgt = _target(p[0])
        if not tgt:
            return None
        if p[1] == 256:
            return dict(tgt, t='owner_changed')
        return dict(tgt, t='owner_pat', pattern=pat_name(p[1])) if p[1] in EXPORTED else None
    if t == 38:
        mask = {0: 2, 1: 3, 2: 0xE, 3: 0xF, 5: 1, 6: 0xC, 7: 0xD}.get(p[1] % 100)
        if mask is None or p[4] % 10 > 1:
            return None
        return {'t': 'hit_var', 'mask': mask, 'nootg': p[1] >= 100, 'opp': {1: 'ground', 2: 'air'}.get(p[2], ''),
                'num': p[3], 'val': p[0], 'add': p[4] % 10 == 1, 'owner': p[4] // 10 == 0}
    if t == 55:
        a, b = _target(p[0]), _target(p[1])
        if not a or not b or 'frame' not in a or 'frame' not in b:
            return None
        return {'t': 'player_side', 'frame': a['frame'], 'frames': [a['frame'], b['frame']]}
    if t == 42:
        tgt = _target(p[0])
        return dict(tgt, t='no_match_point') if tgt else None
    if t == 8 and p[2] != 0:
        pats = [pat_name(p[0] + k) for k in range(max(1, p[3])) if p[0] + k in EXPORTED]
        return {'t': 'rand_pat', 'pats': pats, 'chance': p[1]} if pats else None
    if t == 8 and CUR_SID[0] != 0:
        tgt = _target(p[0])
        return dict(tgt, t='rand', chance=p[1]) if tgt else None
    if t == 4:
        tgt = _target(p[0])
        return dict(tgt, t='vel_sign', x=p[1], y=p[2]) if tgt else None
    if t == 27 and p[1] == 0:
        tgt = _target(p[0] + 10000)
        return dict(tgt, t='owner_state', mask=p[2] or 1) if tgt else None
    if t == 27:
        tgt = _target(p[0])
        return dict(tgt, t='owner_state', mask=p[2] or 1) if tgt else None
    if t == 28:
        tgt = _target(p[0])
        return dict(tgt, t='round_over') if tgt else None
    if t == 30:
        tgt = _target(p[0])
        return dict(tgt, t='facing', left=bool(p[1])) if tgt else None
    if t == 33:
        tgt = _target(p[0])
        return dict(tgt, t='silent') if tgt else None
    if t == 31:
        cmd = next((c for c in COMMANDS if c['id'] == p[0] and c.get('btn')), None)
        if not cmd:
            return None
        return {'t': 'cmd', 'motion': cmd['motion'], 'btn': cmd['btn'], 'num': p[1], 'val': p[2],
                **({'meter': cmd['meter']} if cmd.get('meter') else {})}
    return None


def _effects(fr, out):
    grab_xy = None
    for e in fr['EF']:
        t, no, p = e['type'], e['number'], list(e['params']) + [0] * 12
        if t in (101, 111):
            t, no = t - 100, CUR_SID[0] + no
        if t == 1 and no in EXPORTED:
            out.setdefault('spawn', []).append(
                {'pat': pat_name(no), 'x': p[0] * 2, 'y': p[1] * 2, 'follow': bool(p[2] & 4),
                 'screen': bool(p[3] & 128),
                 'erase_hit': bool(p[2] & 1), 'erase_pat': bool(p[2] & 32 or p[3] & 2),
                 'sync': bool(p[3] & 2)})
            if p[2] & 8:
                out['spawn'][-1]['with_owner'] = True
            _spawn_side(out['spawn'][-1], p[2])
            if p[3] & 0x400:
                out['spawn'][-1]['top'] = True
            if p[3] & 1:
                out['spawn'][-1]['shadow'] = True
            if p[3] & 8:
                out['spawn'][-1]['stop_owner'] = True
            if p[2] & 16 and not p[3] & 128:
                out['spawn'][-1]['cam'] = True
            if p[2] & 128:
                out['spawn'][-1]['floor'] = True
            if p[3] & 0x100:
                out['spawn'][-1]['opp'] = True
            if p[7]:
                out['spawn'][-1]['rot'] = p[7]
            if 0 < p[8] < 100:
                out['spawn'][-1]['pdec'] = [p[8] // 10, p[8] % 10]
        elif t == 14 and no != 350 and p[3] & 1 and 'grab' in out and not out['grab']['release']:
            out['grab'].update({'release': True, 'vec': p[4], 'untech': p[5], 'reverse': bool(p[3] & 2),
                                'hard': bool(p[3] & 32)})
            out['grab']['pose'] = no
            if p[3] & 4:
                out['grab']['floor'] = True
            if not p[3] & 16:
                out['grab']['rel_xy'] = [p[0] * 2, p[1] * 2]
        elif t == 14 and ('grab' not in out or not p[3] & 1):
            rel = bool(p[3] & 1)
            g = {'seq': no, 'x': p[0] * 2, 'y': p[1] * 2, 'rot': p[2],
                 'vec': p[4] if rel else 0, 'part': 0 if rel else p[4], 'untech': p[5],
                 'release': rel, 'reverse': bool(p[3] & 2), 'hard': bool(p[3] & 32)}
            if not rel:
                g['frame'] = p[5]
            if rel and p[3] & 4:
                g['floor'] = True
            if p[6] & 1:
                g['mover'] = True
            if p[6] & 2:
                g['nofloor'] = True
            if p[3] & 16:
                g['keep'] = True
            if 'grab' in out:
                out.setdefault('grab_more', []).append(g)
            else:
                out['grab'] = g
        elif t == 6 and no == 5:
            out.setdefault('turn', []).append({'mode': p[0], 'held': p[1] == 0} | ({'off': p[2] * 2} if p[2] else {}))
            if 'tp' in out:
                out['turn'][-1]['after_tp'] = True
        elif t == 4:
            out['grab'] = {'seq': no, 'x': p[0] * 2, 'y': p[1] * 2, 'rot': 0,
                           'flags': p[3], 'vec': p[4], 'untech': p[5], 'frame': p[7],
                           'part': 0, 'release': bool(p[3] & 1),
                           'reverse': bool(p[3] & 2), 'hard': bool(p[3] & 32)}
            if p[3] & 5 == 5:
                out['grab']['floor'] = True
        elif t == 5 and no == 1:
            out['throw_dmg'] = {'dmg': p[0], 'hitstop': p[2], 'count': p[1] != 0,
                                'scale': len(p) > 4 and p[4] != 0,
                                'first': 'grab' not in out,
                                'red': p[5] if len(p) > 5 else 0}
            if 0 < p[3] < 1500:
                out['throw_dmg']['snd'] = p[3]
        elif t == 5 and no == 2:
            out['flip_victim'] = True
        elif t == 6 and no == 151 and p[0] in (1, 2, 3):
            out['circuit_set'] = [p[0], p[1], p[2]]
        elif t == 6 and no == 19:
            out['prorate'] = p[0]
        elif t == 6 and no == 11 and p[1] != 0:
            out['stop_all'] = p[0]
        elif t == 6 and no == 15:
            out['bgm'] = p[0] != 0
        elif t == 6 and no == 112 and p[0] != 0:
            out['corr'] = [p[0], p[1]]
        elif t == 11 and no in EXPORTED:
            base = {'x': p[0] * 2, 'y': p[1] * 2, 'follow': bool(p[6] & 4), 'screen': bool(p[7] & 128)}
            if p[3] == 30000:
                base['circle'] = p[2] * 2
            else:
                base['rw'], base['rh'] = p[2] * 2, p[3] * 2
            for k, on in (('erase_hit', p[6] & 1), ('erase_pat', p[6] & 32 or p[7] & 2),
                          ('cam', p[6] & 16 and not p[7] & 128), ('floor', p[6] & 128),
                          ('with_owner', p[6] & 8), ('shadow', p[7] & 1)):
                if on:
                    base[k] = True
            _spawn_side(base, p[6])
            if p[8]:
                base['rot'] = p[8]
            if p[9]:
                base['rot_rand'] = p[9]
            if 0 < p[10] < 100:
                base['pdec'] = [p[10] // 10, p[10] % 10]
            pats = [pat_name(no + k) for k in range(max(p[4], 1)) if no + k in EXPORTED]
            if p[5] == 0:
                out.setdefault('spawn', []).extend(dict(base, pat=q) for q in pats)
            else:
                out.setdefault('spawn', []).extend(
                    dict(base, pat=pats[0], **({'pats': pats} if len(pats) > 1 else {})) for _ in range(p[5]))
        elif t == 6 and no == 16 and p[11] == 0:
            out['evel_ang'] = [p[0], p[1], p[2], p[3]]
        elif t == 6 and no == 16 and p[11] == 1:
            out['evel_to'] = [p[0], p[1], p[2]]
        elif t == 6 and no == 12:
            q = list(p) + [0] * 12
            if q[11] == 0:
                out.setdefault('tp', []).append(
                    {'x': q[0], 'y': q[1], 'cam': q[2] != 0, 'self': q[3] == 1, 'opp': bool(q[4] & 1)})
                if q[4] & 2:
                    out['tp'][-1]['here'] = True
                if 'grab' in out and out['grab']['release']:
                    out['grab']['first'] = True
            elif q[11] == 1:
                out.setdefault('tp', []).append(
                    {'x': q[0], 'y': q[1], 'cam': False, 'self': True, 'opp': False, 'abs': 2 if q[2] & 1 else 1})
            elif q[11] in (2, 3):
                out.setdefault('tp', []).append({'x': q[0], 'y': q[1], 'self': True, 'to': 'parent' if q[11] == 2 else 'edge'})
        elif t in (2, 10002) and no == 261:
            if p[2] in EXPORTED:
                out['streak'] = {'pat': pat_name(p[2]), 'len': p[3] * 2, 'each': t == 10002}
        elif t == 3 and no == 3:
            out['bite_fx'] = [p[0] * 2, p[1] * 2, p[3]]
        elif t == 3 and no == 9 and not p[2] and not p[4]:
            out['cut_fx'] = [p[0] * 2, p[1] * 2]
        elif t == 3 and no in (27, 28):
            out['dust'] = {'x': p[0] * 2, 'y': p[1] * 2, 'vx': p[2] or 1, 'vy': p[3] or 1, 'life': p[4] or 1, 'col': p[5],
                           'back': bool(p[6] & 1), 'n': p[7], 'size': 48 if no == 27 else 96}
        elif t == 3 and no == 30:
            base = {'x': p[0] * 2, 'y': p[1] * 2, 'col': 0, 'back': False, 'size': 128, 'still': True}
            out['dust'] = [dict(base, vx=1800, vy=400, vyc=200, life=30, n=80), dict(base, vx=600, vy=1400, life=45, n=50, brake=True),
                           dict(base, vx=1000, vy=1000, life=45, n=50, brake=True)]
        elif t == 3 and no in (23, 24):
            out.setdefault('fade', []).append({'no': no, 'len': p[2], 'color': p[3], 'layer': p[4], 'life': p[5] or p[2]})
        elif t == 6 and no in (17, 18, 21, 50):
            out.setdefault('camera', []).append([no, p[0], p[1], p[2], p[3], p[11]])
        elif t == 6 and no == 155:
            out['mate_show'] = [p[0], p[1]]
        elif t == 6 and no == 111:
            out['vsave'] = {'mode': p[0], 'zero': p[1] != 0, 'ay': p[2]}
        elif t == 6 and no in (100, 101) and 0 <= p[0] < 100:
            out.setdefault('pcount', []).append([p[0] // 10, p[0] % 10 if no == 100 else -(p[0] % 10)])
        elif t == 6 and no in (102, 103):
            out['air_count'] = out.get('air_count', 0) + (p[0] if no == 102 else -p[0])
        elif t == 6 and no == 105:
            out.setdefault('var_set', []).append({'num': p[0], 'val': p[1], 'add': p[2] % 10 == 1})
        elif t == 6 and no == 106:
            out['keep_on_hit'] = True
        elif t == 6 and no == 114:
            out['break_now'] = {'t': p[0], 'own': p[1] != 0}
        elif t == 6 and no == 150:
            out.setdefault('order', []).append([pat_name(p[0]), p[1]])
        elif t == 6 and no == 252:
            out['out_of_play'] = p[0]
        elif t == 6 and no == 254:
            out['intro_done'] = True
        elif t == 6 and no == 255:
            out['pose_done'] = True
        elif t == 6 and no == 6:
            out.setdefault('evel', []).append([p[11]] + p[:6])
        elif t == 6 and no == 8 and p[2] == 0:
            out['aim'] = p[1]
        elif t == 6 and no == 22 and p[5] in (0, 1, 2, 10):
            out.setdefault('oform', []).append([p[5], p[0], p[1]])
        elif t == 8:
            out.setdefault('sysfx', []).append({'n': no, 'x': p[0] * 2, 'y': p[1] * 2})
        elif t == 9:
            snd = {'bank': no, 'id': p[0], 'prob': p[1], 'n': max(1, p[2])}
            if p[6]:
                snd['mode'] = p[6]
                snd['opp'] = p[5]
            if p[3] == 1:
                snd['stop'] = True
            out.setdefault('sound', []).append(snd)
        elif t == 2 and no == 50:
            pr = list(e['params']) + [0] * 12
            if pr[8] == 0:
                out['pay'] = True
            elif pr[10]:
                out['meter_mult'] = [pr[9], pr[10]]
            cut = e['params'][4] if len(e['params']) > 4 else 0
            if p[2] == 3 and cut != 255:
                out['portrait'] = cut
            if p[2] in (0, 1, 2):
                out['superflash'] = {'self': p[2] == 0, 'len': 0 if p[2] == 2 else p[3] if p[2] == 1 and p[3] > 0 else 30}
                out['superflash']['x'], out['superflash']['y'] = p[0], p[1]
                if cut != 255:
                    out['superflash']['cutin'] = cut
        elif t == 6 and no == 2:
            out['inv_t'] = [p[0], p[1]]
        elif t == 6 and no == 0:
            out['prints'] = p[0]
        elif t == 6 and no == 0:
            out['prints'] = p[0]
        elif t == 6 and no == 10 and p and p[0] == 0:
            out['armor'] = p[1]
        elif t == 6 and no == 3:
            out['trail'] = [p[0], p[1], p[2]]
        elif t == 6 and no == 13:
            out['glow'] = [p[0], p[1]]
        elif t == 6 and no == 4:
            out['gauge'] = [p[0], p[1], p[2], p[3]]
        elif t == 6 and no == 14:
            out['drain'] = [p[0], p[1], p[2], p[3]]
        elif t == 6 and no == 24 and p[2]:
            out['gq_raw'] = p[0]
        elif t == 6 and no == 20 and p[2]:
            out['guard_add'] = p[0]
        elif t == 6 and no == 107:
            out['age'] = [p[0], p[1]]
        elif t == 6 and no == 24:
            out['charge_fx'] = p[0]
            out['gq'] = p[0]
        elif t == 6 and no == 7:
            out['shield_fx'] = True
        elif t == 6 and no == 1:
            n = len(e['params'])
            out['screen'] = {'shake': p[0], 'bg': p[1] if n > 1 else -1, 'len': p[2] if n > 2 else 0}
            if n > 3:
                out['slow'] = p[3]


HIT_SE = {12: 6, 13: 6, 14: None, 15: 2, 16: 8, 17: 8, 18: 8, 19: 8, 20: 8}


def _atk(at, guard):
    d = at.get('ATVV', [0, 0])
    w = d[0] & 0xFFFFFFFF
    sp = at.get('ATSP', [0])[0]
    he = (at.get('ATHE', [0, 0]) + [0, 0])[:2]
    snd = he[1] or HIT_SE.get(he[0], he[0])
    w2 = (d[1] if len(d) > 1 else 0) & 0xFFFFFFFF
    out = {
        'dmg': w >> 16, 'red': w & 0xFFFF,
        'guard_dmg': w2 & 0xFFFF, 'meter': w2 >> 16,
        'prorate': at.get('ATHS', [100])[0] or 100,
        'prorate_type': at.get('ATHT', [0])[0],
        'flags': at.get('ATF1', [0])[0],
        'guard': guard,
        'hv': at.get('ATHV', [3, 8, 50])[:3],
        'gv': at.get('ATGV', [3, 60, 50])[:3],
        'hitstop': HITSTOP[sp] if 0 <= sp < len(HITSTOP) else 6,
        'hfx': he[0],
    }
    if at.get('ATKK', [0])[0]:
        out['added'] = at['ATKK'][0]
    if at.get('ATUH', [0])[0]:
        out['grav'] = round(struct.unpack('<f', struct.pack('<I', at['ATUH'][0] & 0xFFFFFFFF))[0], 4)
    if at.get('ATSU', [0])[0]:
        out['untech'] = at['ATSU'][0]
    if at.get('ATBT', [0])[0]:
        out['break_t'] = at['ATBT'][0]
    if at.get('ATNG', [0])[0]:
        out['ng'] = True
    if snd is not None:
        out['snd'] = snd
    return out


CUR_SID = [0]


def convert_seq(sid, seq):
    CUR_SID[0] = sid
    src = seq['frames']
    n = len(src)
    frames, land, stance = [], 0, 'stand'
    hit_id, prev_at = 0, None
    for i, fr in enumerate(src):
        af, a = fr['AF'], fr['AS']
        if a:
            stance = STANCES.get(a['stance'], 'stand')
        out = {'dur': max(1, af['dur']), 'spr': [sid, i], 'stance': stance}
        if af.get('priority', 0):
            out['prio'] = af['priority']
        v = _vec(a)
        if v:
            out['vec'] = v
        if a and a['status'][0] & 3:
            out['slide'] = a['status'][0] & 3
        nx = _next(i, af, n)
        if nx and nx.get('wrap') and any(_boxes(f, 25, 32) for f in src):
            nx = {'end': True}
        if nx:
            out['next'] = nx
        if af['loopCount'] > 0:
            out['loop_count'] = af['loopCount']
        if a and a['canMove']:
            out['air_control' if stance == 'air' else 'control'] = True
            if a['status'][0] & 4 and stance != 'air':
                out['no_walk'] = True
            if a['status'][1] & 0x80000000 and stance != 'air':
                out['no_guard'] = True
        hurt = _boxes(fr, 1, 8)
        if hurt:
            out['hurt'] = hurt
        else:
            out['invuln'] = True
        if a and a.get('inv'):
            out['inv'] = a['inv']
        if a and a['counter']:
            out['ch'] = a['counter']
        if a:
            if a['cancelN']:
                out['cn'] = a['cancelN']
            if a['cancelS']:
                out['cs'] = a['cancelS']
            if a['status'][1] & 1:
                out['exc'] = True
            if a['status'][1] & 4 and a['cancelN']:
                out['jonly'] = True
        hit = _boxes(fr, 25, 32)
        if fr['AT'] and hit:
            guard = fr['AT'].get('ATGD', [0])[0]
            atk = _atk(fr['AT'], guard)
            same = prev_at and {k: v for k, v in atk.items() if k not in ('dmg', 'red')} == \
                {k: v for k, v in prev_at.items() if k not in ('dmg', 'red')}
            if not prev_at or (a and a.get('hits')) or not same:
                hit_id += 1
            out['hit'] = hit
            out['atk'] = dict(atk, id=hit_id)
            prev_at = atk
        else:
            prev_at = None
        if any(c['type'] == 51 for c in fr['IF']):
            out['shield'] = True
        if _boxes(fr, 9, 9):
            out['det'] = _boxes(fr, 9, 9)
        for k in (10, 15):
            if _boxes(fr, k, k):
                out['tbox%d' % (k - 6)] = _boxes(fr, k, k)
        if _boxes(fr, 12, 12):
            out['refl'] = _boxes(fr, 12, 12)
        if _boxes(fr, 13, 13):
            out['pick'] = _boxes(fr, 13, 13)
        clash_to = next((c['params'][0] for c in fr['IF'] if c['type'] == 3 and len(c['params']) > 1
                         and c['params'][1] == 6), None)
        if a and a.get('hits'):
            out['hits_set'] = a['hits']
        if _boxes(fr, 11, 11):
            out['clash'] = _boxes(fr, 11, 11)
        if _boxes(fr, 11, 11) and clash_to is not None:
            out['clash_ok'] = clash_to
        if not _boxes(fr, 0, 0):
            out['nocol'] = True
        else:
            out['push'] = _boxes(fr, 0, 0)[0]
        if any(x['type'] == 100 for x in fr['IF']) and _boxes(fr, 9, 9):
            out['tagbox'] = _boxes(fr, 9, 9)[0]
        for x in fr['IF']:
            if x['type'] == 16:
                q = list(x['params']) + [0] * 2
                out['cam_follow'] = [int(q[0] == 0), int(q[1] == 0)]
        conds = []
        for x in fr['IF']:
            c = _cond(x)
            if not c:
                continue
            q = list(x['params']) + [0] * 4
            code = {3: q[3], 17: q[2]}.get(x['type'], 0)
            if 0 < code < 100:
                c['pdec'] = [code // 10, code % 10]
            if x['type'] not in (1, 7, 8, 18, 21) and 0 < c.get('frame', 0) < n:
                k = fr['IF'].index(x)
                tgt_if = src[c['frame']]['IF'] or []
                if any(_cond(y) for y in tgt_if[k + 1:]):
                    c['chain'] = sum(1 for y in tgt_if[:k + 1] if _cond(y))
            conds.append(c)
        if conds:
            out['cond'] = conds
        for x in fr['IF']:
            if x['type'] == 26:
                p = list(x['params']) + [0] * 4
                out['drift'] = {'mode': p[0], 'x': p[1], 'y': p[2], 'cap': p[3]}
        for x in fr['IF']:
            if x['type'] == 34:
                p = list(x['params']) + [0] * 8
                if any(p[:5]):
                    out['homing'] = {'mode': p[7], 'x': p[0], 'y': p[1], 'speed': p[2], 'div': p[3], 'turn': bool(p[4] & 1)}
        for x in fr['IF']:
            if x['type'] == 2:
                p = list(x['params']) + [0] * 4
                d = {k: True for k, on in (('h', p[0] & 1), ('v', p[0] & 2), ('land', p[1]), ('end', p[2])) if on}
                if d and 0 < p[3] < 100:
                    d['pdec'] = [p[3] // 10, p[3] % 10]
                if d:
                    out['despawn'] = d
        ok = []
        for x in fr['IF']:
            if x['type'] == 35:
                p = list(x['params']) + [0] * 8
                ids = [v for v in p[1:5] if 0 < v < 10000]
                if ids:
                    q = p[7]
                    ok.append({'mode': p[0], 'ids': ids, 'prio': 5000 - q if q < 10000 else q - 10000})
            elif x['type'] == 11:
                p = list(x['params']) + [0] * 8
                if 0 < p[0] < 10000:
                    q = p[7]
                    ok.append({'mode': p[1], 'ids': [p[0]], 'prio': 5000 - q if q < 10000 else q - 10000})
        if ok:
            out['cmd_ok'] = ok
        _effects(fr, out)
        if af['layers'] and af['layers'][0]['pat']:
            for s in out.get('spawn', []):
                for key in ('x', 'y', 'rw', 'rh', 'circle'):
                    if key in s:
                        s[key] = int(s[key] / 2)
        sp = {}
        for k in range(18, 23):
            b = fr['boxes'].get(k)
            if b and not isinstance(b, tuple) and len(b) == 4:
                sp[str(k - 17)] = [b[0] * 2, b[1] * 2]
        if sp:
            out['spec'] = sp
        if af['landJump'] and af['aniFlag'] & 1 and af['landJump'] in EXPORTED:
            out['land_pat'] = pat_name(af['landJump'])
        land = land or af['landJump']
        if af['landJump'] and af['landJump'] != land:
            out['land'] = af['landJump']
        if sid in CIRCUIT_SEQS and any(e['type'] == 2 and e['number'] == 26 for e in fr['EF']):
            out['circuit_on'] = True
        frames.append(out)
    p = {'seq': sid, 'name_jp': seq['name'], 'frames': frames}
    if seq.get('level'):
        p['level'] = seq['level']
    if seq.get('psts') == 1 and not seq.get('level'):
        p['weak'] = True
    if seq.get('psts') == 5:
        p['proj'] = True
    if land and land < len(frames):
        p['land_frame'] = land
    return p


def _dash_fixup(p):
    fr = p['frames']
    brake = next((f['next']['loop_end'] for f in fr
                  if 'next' in f and 'loop_end' in f['next']), None)
    if brake is None:
        return
    for i, f in enumerate(fr[:brake]):
        if f.pop('control', False):
            f['jump_ok'] = True


def _takeoff(p):
    return next((i for i, f in enumerate(p['frames']) if f['stance'] == 'air' and 'vec' in f), None)


def _high_jump(base, hj):
    import copy
    p = copy.deepcopy(base)
    i, j = _takeoff(p), _takeoff(hj) if hj else None
    if i is not None and j is not None:
        v = p['frames'][i]['vec']
        hv = hj['frames'][j]['vec']
        v['y'], v['ay'] = hv['y'], hv['ay']
    return p


def _push_box(seqs):
    try:
        x1, y1, x2, y2 = seqs[0]['frames'][0]['boxes'][0]
        return (x2 - x1), -y1 * 2
    except (KeyError, IndexError, TypeError, ValueError):
        return 22, 150


def parse_vectors(path):
    t = open(path, 'rb').read().decode('cp932', 'replace')
    vecs = {}
    for m in re.finditer(r'^Vec_(\d+)\s*=\s*(-?\d+)\s*,\s*(-?\d+)\s*,\s*(-?\d+)\s*,\s*(-?\d+)', t, re.M):
        vecs[int(m.group(1))] = [int(m.group(i)) for i in range(2, 6)]
    bounds = {}
    for m in re.finditer(r'\[BoundList_(\d+)\](.*?)(?=^\[|\Z)', t, re.S | re.M):
        body = m.group(2)
        vs = re.findall(r'^Vec\d\d\s*=\s*(-?\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*(-?\d+)\s*,\s*(-?\d+)\s*,\s*([01]+)', body, re.M)
        if not vs:
            continue
        uk = re.search(r'^UkemiTime\s*=\s*(\d+)', body, re.M)
        vn, hit_ani, guard_ani, ht, gt = [int(x) for x in vs[0][:5]]
        b = {
            'vec': vecs.get(vn, [0, 0, 0, 0]),
            'hit_pat': SYS_PATS.get(hit_ani, ''), 'guard_pat': SYS_PATS.get(guard_ani, ''),
            'air': hit_ani in (305, 306, 308),
            'time': ht,
            'gtime': gt,
            'flags': int(vs[0][5], 2),
            'ukemi': int(uk.group(1)) if uk else 0,
        }
        if len(vs) > 1:
            b['bounce'] = vecs.get(int(vs[1][0]), [0, 0, 0, 0])
        bounds[int(m.group(1))] = b
    return bounds


VT_HIT = {900: 'hit_head', 903: 'hit_head', 906: 'hit_head', 23: 'hit_head',
          901: 'hit_body', 904: 'hit_body', 907: 'hit_body', 24: 'hit_body',
          902: 'hit_crouch', 905: 'hit_crouch', 908: 'hit_crouch', 25: 'hit_crouch',
          26: 'down', 27: 'hit_air', 29: 'sweep_down', 30: 'air_down'}
VT_GUARD = {17: 'guard_stand', 18: 'guard_crouch'}
VT_AIR = (26, 27, 29, 30, 351, 354)


def parse_vector_txt(path, old=None):
    lines = open(path, 'rb').read().decode('cp932', 'replace').splitlines()
    vecs, rows = {}, {}
    part, cur, need = 0, None, 0
    for ln in lines:
        s = ln.split('//')[0].strip()
        if not s:
            continue
        if s == 'END':
            part += 1
            continue
        t = s.split()
        if part == 0:
            if len(t) >= 5 and re.fullmatch(r'-?\d+', t[0]):
                vecs[int(t[0])] = [int(x) for x in t[1:5]]
        elif need == 0:
            if len(t) >= 4 and re.fullmatch(r'\d+', t[0]) and not re.fullmatch(r'-?\d+', t[1]):
                cur = {'cnt': int(t[2]), 'ukemi': int(t[3]), 'v': []}
                rows[int(t[0])] = cur
                need = cur['cnt']
        else:
            cur['v'].append([int(x) if i < 5 else int(x, 2) for i, x in enumerate(t[:6])])
            need -= 1
    old = old or {}
    bounds = {}
    for k, r in rows.items():
        if not r['v']:
            continue
        vn, hit_ani, guard_ani, ht, gt, fl = r['v'][0]
        o = old.get(k)
        b = {
            'vec': vecs.get(vn, [0, 0, 0, 0]),
            'hit_pat': VT_HIT.get(hit_ani) or (o['hit_pat'] if o else ''),
            'guard_pat': o['guard_pat'] if o else VT_GUARD.get(guard_ani, ''),
            'air': o['air'] if o else hit_ani in VT_AIR,
            'time': ht, 'gtime': gt, 'flags': fl, 'ukemi': r['ukemi'],
        }
        if len(r['v']) > 1:
            b['bounce'] = vecs.get(r['v'][1][0], [0, 0, 0, 0])
            b['bounce_seq'] = r['v'][1][1]
        bounds[k] = b
    return bounds


VICTIM_SEQS = [350, 351, 352, 353, 354]


def parse_commands(path):
    if not path:
        return []
    out = []
    pair = {}
    sec = ''
    for line in open(path, 'rb').read().decode('cp932', 'replace').splitlines():
        line = line.split('//')[0].strip()
        if line.startswith('['):
            sec = line
        tm = re.match(r'^(Ground|Air)\s*=\s*(\d+)(?:\s*,\s*(\d+))?', line)
        if sec == '[ThrowParam]' and tm:
            out.append({'id': -1, 'motion': '', 'btn': '', 'seq': int(tm.group(2)), 'meter': 0,
                        'reach': int(tm.group(3) or 0),
                        'kind': 'throw_' + tm.group(1).lower(), 'stand': True, 'air': False, 'crouch': False})
            continue
        chj = re.match(r'^CancelHighJumpPat\s*=\s*(\d+)', line)
        if chj and int(chj.group(1)) > 0:
            out.append({'id': -4, 'motion': '', 'btn': '', 'seq': int(chj.group(1)), 'meter': 0,
                        'kind': 'cancel_hj', 'stand': False, 'air': False, 'crouch': False})
            continue
        ih = re.match(r'^CancelSparkPat_Air\s*=\s*(\d+)', line)
        if ih and int(ih.group(1)) > 0:
            out.append({'id': -3, 'motion': '', 'btn': '', 'seq': int(ih.group(1)), 'meter': 0,
                        'kind': 'ih_air', 'stand': False, 'air': False, 'crouch': False})
            continue
        sc = re.match(r'^(Ground|Crouch|Air)\s*=\s*(\d+)', line)
        if sec == '[ShieldCounter]' and sc:
            out.append({'id': -2, 'motion': '', 'btn': '', 'seq': int(sc.group(2)), 'meter': 0,
                        'kind': 'sc_' + {'Ground': 'stand', 'Crouch': 'crouch', 'Air': 'air'}[sc.group(1)],
                        'stand': False, 'air': False, 'crouch': False})
            continue
        pm = re.match(r'^(\d+)\s+\S+\s+\d{8}\s+\d{8}\s+\d+\s+\d+\s+([12])(\s|$)', line)
        if pm:
            pair[int(pm.group(1))] = int(pm.group(2))
        m = re.match(r'^(\d+)\s+(\S+)\s+(\d{8})\s+(\d{8})\s+(\d+)\s+(\d+)(?:\s+\d+\s+(\d+))?', line)
        if not m:
            continue
        cid, cmd, fl, fl2, seq, meter, tobi = m.groups()
        tobi = int(tobi or 0)
        hj = re.match(r'^0V([89])$', cmd)
        if hj and fl[5] == '1':
            out.append({'id': int(cid), 'motion': '', 'btn': '', 'seq': int(seq), 'meter': 0,
                        'kind': 'hjump_' + ('up' if hj.group(1) == '8' else 'fwd'),
                        'stand': True, 'air': False, 'crouch': False})
            continue
        if hj and fl[2] == '1':
            out.append({'id': int(cid), 'motion': cmd, 'btn': '', 'seq': int(seq), 'meter': 0, 'kind': 'lever',
                        'stand': fl[7] == '1', 'air': fl[6] == '1', 'crouch': fl[5] == '1', 'cont': True})
            continue
        if cmd in ('D', 'V+D') and fl[:2] == '11':
            key = 'crouch' if cmd == 'V+D' else ('air' if fl[6] == '1' and fl[5] != '1' else 'stand')
            out.append({'id': int(cid), 'motion': '', 'btn': '', 'seq': int(seq), 'meter': 0,
                        'kind': 'shield_' + key, 'stand': False, 'air': False, 'crouch': False})
            continue
        if cmd == '2+A+B':
            kind = 'evade_ground' if fl[7] == '1' else ('evade_cancel' if int(meter) > 0 else 'evade_air')
            out.append({'id': int(cid), 'motion': '', 'btn': '', 'seq': int(seq), 'meter': int(meter),
                        'kind': kind, 'stand': False, 'air': False, 'crouch': False})
            continue
        nm = re.match(r'^([1-9V])\+([ABC])$', cmd)
        bare = re.match(r'^([ABC])$', cmd)
        n0 = re.match(r'^(0)\+([ABC])$', cmd) if fl[0] in '12' else None
        d0 = re.match(r'^(D)$', cmd) if fl[0] in '12' and fl[2] == '1' else None
        if (nm or n0 or bare or d0) and fl[0] in '12':
            d = {'id': int(cid), 'motion': '5' if n0 else nm.group(1) if nm else '', 'btn': (n0 or nm).group(2) if n0 or nm else (bare or d0).group(1),
                 'seq': int(seq), 'meter': min(int(meter), 30000), 'kind': 'ex' if fl[0] == '2' else 'special', 'lever': True,
                 'stand': fl[7] == '1', 'air': fl[6] == '1', 'crouch': fl[5] == '1'}
            if 0 < tobi < 100:
                d['tobi'] = [tobi // 10, tobi % 10]
            if fl[2] == '1':
                d['cont'] = True
            if fl[3] == '1':
                d['clear'] = True
            out.append(d)
            continue
        if bare and fl[0] == '0' and fl[2] == '1':
            out.append({'id': int(cid), 'motion': '', 'btn': bare.group(1), 'seq': int(seq), 'meter': 0,
                        'kind': 'normal', 'stand': fl[7] == '1', 'air': fl[6] == '1', 'crouch': fl[5] == '1',
                        'cont': True, 'any_dir': True})
            continue
        if nm and fl[0] == '0':
            d = {'id': int(cid), 'motion': nm.group(1), 'btn': nm.group(2), 'seq': int(seq), 'meter': 0,
                 'kind': 'normal', 'stand': fl[7] == '1', 'air': fl[6] == '1', 'crouch': fl[5] == '1'}
            if fl[2] == '1':
                prev = out[-1] if out else None
                chain = prev and prev.get('kind') == 'normal' and prev.get('from') and prev['id'] == int(cid) - 1
                base = ('2' if nm.group(1) in 'V123' else '5') + nm.group(2)
                d['from'] = ('s%d' % prev['seq']) if chain else base
                d['cont'] = True
            out.append(d)
            continue
        if cmd in ('1', '3') and fl in ('00001100', '00001101'):
            out.append({'id': int(cid), 'motion': '', 'btn': '', 'seq': int(seq), 'meter': 0, 'kind': 'crouch_walk',
                        'dir': int(cmd), 'stand': fl[7] == '1', 'air': False, 'crouch': True})
            continue
        lv = re.match(r'^([0-9V])$', cmd)
        if (lv or cmd == '0202') and fl[2] == '1' and (lv and fl[0] in '12' or fl[0] == '0'):
            d = {'id': int(cid), 'motion': cmd, 'btn': '', 'seq': int(seq),
                 'meter': min(int(meter), 30000), 'kind': 'lever', 'stand': fl[7] == '1', 'air': fl[6] == '1',
                 'crouch': fl[5] == '1', 'cont': True}
            if 0 < tobi < 100:
                d['tobi'] = [tobi // 10, tobi % 10]
            out.append(d)
            continue
        mo = re.match(r'^0([1-9]0[1-9])$', cmd)
        if mo and fl[0] in '12' and fl[2] == '0':
            nums = line.split('//')[0].split()
            d = {'id': int(cid), 'motion': mo.group(1), 'btn': '', 'seq': int(seq), 'meter': min(int(meter), 30000),
                 'kind': 'special', 'stand': fl[7] == '1', 'air': fl[6] == '1', 'crouch': fl[5] == '1', 'lead0': True}
            if len(nums) > 8 and int(nums[8]):
                d['act'] = int(nums[8])
            out.append(d)
            continue
        cm = re.match(r'^([0-9]+)([ABCD])$', cmd)
        as_normal = bool(cm) and fl[0] == '0' and fl[2] == '0' and len(cm.group(1).lstrip('0')) > 1
        if not cm or fl[0] not in '12' and not as_normal and not (fl[2] == '1' and len(cm.group(1)) > 1):
            continue
        motion = cm.group(1).lstrip('0')
        lead0 = cm.group(1).startswith('0')
        if len(motion) < 2:
            continue
        d = {'id': int(cid), 'motion': motion, 'btn': cm.group(2), 'seq': int(seq),
             'meter': min(int(meter), 30000), 'kind': 'ex' if fl[0] == '2' else 'special',
             'stand': fl[7] == '1', 'air': fl[6] == '1', 'crouch': fl[5] == '1'}
        if 0 < tobi < 100:
            d['tobi'] = [tobi // 10, tobi % 10]
        if fl[2] == '1':
            d['cont'] = True
        if as_normal:
            d['as_normal'] = True
        if lead0:
            d['lead0'] = True
        if fl[3] == '1':
            d['clear'] = True
        if fl2[4] == '1':
            d['self_ok'] = True
        if fl[1] == '1':
            d['guard_cancel' if fl2[3] == '1' or fl[2] == '1' else 'guard_ok'] = True
        if int(meter) == 65535:
            d.update(meter=0, circuit=True)
        out.append(d)
    for c in out:
        if c['id'] in pair:
            c['pair'] = pair[c['id']]
    txt = open(path, 'rb').read().decode('cp932', 'replace')
    if '[ExComCheck]' in txt:
        ex = dict(re.findall(r'^(\d+_\w+)\s*=\s*(-?\d+)', txt.split('[ExComCheck]', 1)[1].split('\n[', 1)[0], re.M))
        for k in [k for k in ex if k.endswith('_CheckNum')]:
            n = k[:-len('_CheckNum')]
            if int(ex.get(n + '_Type', 0)) == 1 and int(ex.get(n + '_P1', 0)) == 5:
                for c in out:
                    if c['id'] == int(ex[k]):
                        c['pick'] = int(ex.get(n + '_P0', 0)) // 64 * 2
    out.sort(key=lambda c: c['id'])
    return out


def find_throws(seqs, commands=()):
    tp = {c['kind'][6:]: c['seq'] for c in commands if c['kind'].startswith('throw_') and c['seq'] in seqs}
    if 'ground' in tp and 'air' in tp:
        return tp['ground'], tp['air']
    ground = next((k for k in sorted(seqs) if any(
        c['type'] == 52 and (list(c['params']) + [0, 0])[1] != 1
        for f in seqs[k]['frames'] for c in f['IF'])), None)
    air = next((k for k in sorted(seqs) if '空中投げ' in seqs[k]['name'] and seqs[k]['frames']), None)
    return ground, air


def find_throw_reach(commands=()):
    return next((c['reach'] for c in commands if c['kind'] == 'throw_ground' and c.get('reach')), 48) * 2


def _by_name(seqs, *parts, nth=0):
    hits = [k for k in sorted(seqs) if seqs[k]['frames'] and all(p in seqs[k]['name'] for p in parts)]
    return hits[nth] if len(hits) > nth else None


def find_shield_tech(seqs, commands=()):
    shield = {'stand': _by_name(seqs, 'ブロッキング', '立'), 'crouch': _by_name(seqs, 'ブロッキング', '屈'),
              'air': _by_name(seqs, 'ブロッキング', 'Ｊ')}
    for c in commands:
        if c['kind'].startswith('shield_') and c['seq'] in seqs and seqs[c['seq']]['frames']:
            shield[c['kind'][7:]] = c['seq']
    thrower = [k for k in sorted(seqs) if '投げ抜けられ' in seqs[k]['name'] and seqs[k]['frames']]
    techer = [k for k in sorted(seqs) if '投げ抜け' in seqs[k]['name'] and '投げ抜けられ' not in seqs[k]['name']
              and seqs[k]['frames']]
    tech = {}
    for key, lst in (('thrower', thrower), ('techer', techer)):
        if lst:
            tech[key + '_ground'] = lst[0]
            tech[key + '_air'] = lst[1] if len(lst) > 1 else lst[0]
    return {k: v for k, v in shield.items() if v}, tech


def reachable(seqs, roots):
    seen, todo = set(), [r for r in roots if r in seqs]
    rider = any(c['type'] == 15 for s in seqs.values() for f in s['frames'] for c in f['IF'])
    while todo:
        sid = todo.pop()
        if sid in seen:
            continue
        seen.add(sid)
        for f in seqs[sid]['frames']:
            af = f['AF']
            nxt = []
            if af['aniType'] == 0 and (af['jump'] > 0 or af['aniFlag'] & 4 and af['jump']):
                nxt.append(af['jump'] + (sid if af['aniFlag'] & 4 else 0))
            if af['landJump'] and af['aniFlag'] & 1:
                nxt.append(af['landJump'])
            for c in f['IF']:
                p = list(c['params']) + [0] * 5
                if c['type'] in (3, 14, 17, 18, 24, 25, 33, 36, 40, 54) and p[0] >= 10000:
                    nxt.append(p[0] - 10000)
                elif c['type'] == 7:
                    nxt.append(p[2] + (sid if p[4] else 0))
                elif c['type'] == 1 and 0 < p[1] < 10000:
                    nxt.append(p[1])
                elif c['type'] == 12 and p[2] & 2:
                    nxt.append(p[0])
                elif c['type'] == 13 and p[1] != 0:
                    nxt.append(p[0])
                elif c['type'] == 37 or c['type'] == 27 and p[1] == 0:
                    nxt.append(p[0])
                elif c['type'] == 42 and p[0] >= 10000:
                    nxt.append(p[0] - 10000)
                elif c['type'] == 8 and p[2] != 0:
                    nxt += [p[0] + k for k in range(max(1, p[3]))]
            for e in f['EF']:
                k = max((list(e['params']) + [0] * 5)[4], 1) if e['type'] in (11, 111) else 1
                if rider and e['type'] == 14 and e['number'] >= 400:
                    nxt.append(e['number'])
                if e['type'] in (1, 11):
                    nxt += [e['number'] + j for j in range(k)]
                elif e['type'] in (101, 111):
                    nxt += [sid + e['number'] + j for j in range(k)]
                elif e['type'] == 6 and e['number'] == 150 and PAIR[0] and not MATE_ROOTS:
                    nxt.append(e['params'][0])
                elif e['type'] in (2, 10002) and e['number'] == 261 and len(e['params']) > 2:
                    nxt.append(e['params'][2])
            todo += [n for n in nxt if n in seqs and n not in seen and seqs[n]['frames']]
    return seen


def find_shield_counter(seqs, commands=()):
    return {c['kind'][3:]: c['seq'] for c in commands
            if c['kind'].startswith('sc_') and c['seq'] in seqs and seqs[c['seq']]['frames']}


CHARGE_SEQ = 265


def find_full_circuit(seqs, commands=()):
    ih = next((c['seq'] for c in commands if c['kind'] == 'ih_air' and c['seq'] in seqs), None)
    if ih is None:
        return {}
    out = {'ih_air': ih}
    if CHARGE_SEQ in seqs:
        out['charge'] = CHARGE_SEQ
    return out


PAIR_SEQS = [52, 53, 210, 211, 212, 213, 220, 221, 222, 223, 224, 245, 246, 247, 248, 249, 250, 625, 626, 627]
PAIR = [False]
MATE_ROOTS = set()


def PAIR_ROOTS(seqs):
    return {x for x in PAIR_SEQS if x in seqs and seqs[x]["frames"]}


def export_set(seqs, commands):
    PAIR[0] = any(c.get('pair') == 1 for c in commands)
    g, a = find_throws(seqs, commands)
    sh, te = find_shield_tech(seqs, commands)
    sh = dict(sh, **{'sc_' + k: v for k, v in find_shield_counter(seqs, commands).items()})
    la = find_last_arc(seqs)
    roots = set(SEQ_NAMES) | {c['seq'] for c in commands} | set(VICTIM_SEQS) | {x for x in (g, a) if x} \
        | set(CIRCUIT_SEQS) | ({la} | last_arc_branches(seqs, la) if la else set()) \
        | set(sh.values()) | set(te.values()) | set(find_full_circuit(seqs, commands).values()) \
        | (PAIR_ROOTS(seqs) if PAIR[0] and not MATE_ROOTS else set()) | MATE_ROOTS & set(seqs)
    return reachable(seqs, roots) | set(EXTRA_SEQS) & set(seqs)


def _shield_fix(pats, name):
    fr = pats[name]['frames']
    loop = next((f['next']['goto'] for f in fr if 'goto' in f.get('next', {})), 0)
    for i, f in enumerate(fr):
        for c in f.get('cond', []):
            if 'shield_ok' in c:
                f['shield_ok'] = c['shield_ok']
                if c.pop('la', False):
                    f['shield_la'] = True
                if i >= loop and loop > 0:
                    f['shield_hold'] = {'exit': c['frame']}
    return name


def find_last_arc(seqs):
    for sid in sorted(seqs):
        for f in seqs[sid]['frames']:
            for c in f['IF']:
                p = list(c['params']) + [0] * 3
                if c['type'] == 51 and p[2] > 0 and seqs.get(p[2], {}).get('frames'):
                    return p[2]
    for sid in (66, 67, 68):
        fr = seqs.get(sid, {}).get('frames', [])
        for f in fr:
            for c in f['IF']:
                p = list(c['params']) + [0] * 3
                if c['type'] == 36 and p[1] == 3 and p[0] < len(fr):
                    af = fr[p[0]]['AF']
                    if af['aniType'] == 0 and af['jump'] in seqs:
                        return af['jump']
    for sid in sorted(seqs):
        n = seqs[sid]['name']
        if n.startswith('★') and ('ＬＡ' in n or 'ラストアーク' in n) and seqs[sid]['frames']:
            return sid
    for sid in sorted(seqs):
        if 'LA' in seqs[sid]['name'] and '分岐' in seqs[sid]['name'] and seqs[sid]['frames']:
            return sid
    return None


def last_arc_branches(seqs, la):
    return {c['params'][0] - 10000 for f in seqs.get(la, {}).get('frames', []) for c in f['IF']
            if c['type'] == 25 and c['params'][0] >= 10000}


def _cont_sources(seqs):
    src = {}
    for sid in sorted(seqs):
        for f in seqs[sid]['frames']:
            for x in f['IF']:
                if x['type'] == 35:
                    for v in (list(x['params']) + [0] * 8)[1:7]:
                        if 0 < v < 10000:
                            src.setdefault(v, sid)
    return src


COMMANDS = []


SOUND_GAIN = {('wlen', 157, 41, 92): 8.0}


def convert(seqs, char, bounds=None, commands=None):
    commands = commands or []
    COMMANDS[:] = commands
    src = _cont_sources(seqs)
    for c in commands:
        if c.get('cont') and c['id'] in src:
            c['from'] = pat_name(src[c['id']])
    sids = export_set(seqs, commands)
    EXPORTED.clear()
    EXPORTED.update(sids)
    pats = {}
    for sid in sorted(sids):
        if sid in EXTRA_SEQS and sid not in SEQ_NAMES:
            continue
        pats[pat_name(sid)] = convert_seq(sid, seqs[sid])
    for (who, sid, i, num), db in SOUND_GAIN.items():
        if who == char.split('_')[0] and pat_name(sid) in pats:
            for e in pats[pat_name(sid)]['frames'][i].get('sound', []):
                if e['id'] == num:
                    e['db'] = db
    if char.split('_f')[0].split('_h')[0] == 'v_sion':
        for p in pats.values():
            for f in p['frames']:
                for e in f.get('spawn', []):
                    if e['pat'] in ('s169', 's475', 's477', 's478', 's539'):
                        e['erase_hit'] = False
    if 'dash' in pats:
        _dash_fixup(pats['dash'])
    own = {c['kind']: c['seq'] for c in commands if c['kind'].startswith('hjump_') and c['seq'] in seqs}
    hj = convert_seq(HIGH_JUMP_SEQ, seqs[HIGH_JUMP_SEQ]) if HIGH_JUMP_SEQ in seqs else None
    for k in ('up', 'fwd'):
        if 'hjump_' + k in own:
            p = convert_seq(own['hjump_' + k], seqs[own['hjump_' + k]])
            pats['hjump_' + k] = p
        elif 'jump_' + k in pats:
            pats['hjump_' + k] = _high_jump(pats['jump_' + k], hj)
    fall = 0
    up = pats.get('jump_up')
    if up and 'land_frame' in up:
        last = up['frames'][up['land_frame'] - 1]
        fall = last.get('next', {}).get('goto', up['land_frame'] - 1)
    elif up:
        fall = next((f['next']['goto'] for f in reversed(up['frames']) if 'goto' in f.get('next', {})), len(up['frames']) - 1)
    if up and not (fall < len(up['frames']) and up['frames'][fall]['stance'] == 'air'):
        air = [i for i, f in enumerate(up['frames']) if f['stance'] == 'air']
        if air:
            fall = up['frames'][air[-1]].get('next', {}).get('goto', air[-1])
    fall = ['jump_up', fall]
    if not up and 70 in seqs:
        fall = ['s70', 5]
    w, h = _push_box(seqs)
    return {
        'name': char, 'source': 'HA6', 'sprites': char,
        'comment': 'Generated by tools/export_char.py from HA6. 128 units = 1 px of the 640x480 screen.',
        'push_width': w, 'height': h, 'fall': fall,
        'poses': {}, 'patterns': pats, 'bounds': bounds or {}, 'hp': 11400,
        'seq_map': {str(k): pat_name(k) for k in sorted(sids)},
        'hjump_seq': {'hjump_' + c['kind'][6:]: c['seq'] for c in commands if c['kind'].startswith('hjump_')},
        'commands': [dict(c, pattern=pat_name(c['seq'])) for c in commands
                     if c['seq'] in sids and not c['kind'].startswith(('hjump_', 'throw_', 'shield_', 'evade_', 'cancel_hj'))],
        'cancel_hjump': next((pat_name(c['seq']) for c in commands if c['kind'] == 'cancel_hj' and c['seq'] in sids), ''),
        'evade': {c['kind'][6:]: {'pattern': pat_name(c['seq']), 'meter': c['meter']} for c in commands
                  if c['kind'].startswith('evade_') and c['seq'] in sids},
        'circuit': dict({k: pat_name(v) for k, v in zip(('ground', 'air', 'spark', 'spark_air'), CIRCUIT_SEQS) if v in sids},
                        **{k: pat_name(v) for k, v in find_full_circuit(seqs, commands).items()}),
        'last_arc': pat_name(find_last_arc(seqs)) if find_last_arc(seqs) in sids else '',
        'throw_reach': find_throw_reach(commands),
        'throws': {k: pat_name(v) for k, v in zip(('ground', 'air'), find_throws(seqs, commands)) if v},
        'shield': {k: _shield_fix(pats, pat_name(v)) for k, v in find_shield_tech(seqs, commands)[0].items()},
        'tech': {k: pat_name(v) for k, v in find_shield_tech(seqs, commands)[1].items()},
        'shield_counter': {k: pat_name(v) for k, v in find_shield_counter(seqs, commands).items()},
    }
