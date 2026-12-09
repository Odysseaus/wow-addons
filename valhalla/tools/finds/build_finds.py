#!/usr/bin/env python3
# Valhalla 1.2.77 (1.2.78: each book's item and turn-in quest too): Data/Forever/Finds.lua (library books and rare mobs) from tools/finds-data/forever-1277.
# Source: Wowhead WoW Forever tooltips (scrape_finds.py). Rules, so nothing is made up:
#  - a rare is kept when its tooltip says (Rare) / (Rare Elite), names a zone Valhalla draws, and has a
#    real spawn. A spawn at 0,0 is Wowhead's placeholder, not a place: dropped. Dungeon rares have only
#    0,0, so none is placed. Spots within 1 map-percent are one; more than 6 spots in a zone keep the
#    one nearest the middle (the townsfolk walk rule).
#  - a book's spots are its object's spawn points (clusters 1 map-percent), except the owner's three
#    answers (BOOK_SPOTS) which follow the Wowhead library guide.
import json, os, re, sys, importlib.util
HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, '..', '..'))
PACK = os.path.join(HERE, '..', 'finds-data', 'forever-1277')
OUT = os.path.join(REPO, 'Valhalla', 'Data', 'Forever', 'Finds.lua')
spec = importlib.util.spec_from_file_location('bt', os.path.join(HERE, '..', 'townsfolk', 'build_townsfolk.py'))
bt = importlib.util.module_from_spec(spec); spec.loader.exec_module(bt)

# the Wowhead library guide's own spots (/way lines and its Wailing Caverns note), for the three books the
# Forever object tooltips put somewhere else or nowhere. ('map', zone name, x, y) is an outdoor map;
# ('inst', instance map id, floor, x, y) is a floor of a dungeon map.
BOOK_SPOTS = {
    409562: [('map', 'Westfall', 45.4, 70.5)],                               # (the object tooltip says Zephras Isle)
    408014: [('map', 'Loch Modan', 35.5, 48.3), ('map', 'Westfall', 52.7, 53.8)],   # both, as the owner chose
    409692: [('inst', 43, 1, 52.8, 54.7)],                                   # inside Wailing Caverns; the tooltip has no spot
}
# a pointer on the outdoor map for a book that is inside a dungeon: the dungeon's entrance (Places.lua)
BOOK_POINTERS = {409692: 43}
LIBRARIANS = {
    'A': {'name': 'Garion Wendell', 'where': 'Stormwind, Mage Tower', 'x': 49.0, 'y': 86.4},
    'H': {'name': 'Owen Thadd', 'where': 'Undercity, Magic Quarter', 'x': 74.0, 'y': 32.4},
}

def lua_str(s):
    return '"' + (s or '').replace('\\', '\\\\').replace('"', '\\"').replace('\n', ' ') + '"'

def good(p):
    return len(p) >= 2 and 0 < p[0] <= 100 and 0 < p[1] <= 100

def spots(pts):
    reps = bt.cluster(pts, 1.0)
    if len(reps) > 6:
        sx = sum(p[0] for p in reps) / len(reps); sy = sum(p[1] for p in reps) / len(reps)
        reps = [min(reps, key=lambda p: (p[0] - sx) ** 2 + (p[1] - sy) ** 2)]
    return sorted(reps)

def main():
    maps = bt.valhalla_maps()
    zones = json.load(open(os.path.join(PACK, 'zones.json')))
    report = {'rares_kept': 0, 'rares_pins': 0, 'rares_skipped': [], 'books_pins': 0, 'books': 0, 'book_notes': []}
    # ---- rares
    rares = []
    for line in open(os.path.join(PACK, 'rares.jsonl')):
        r = json.loads(line)
        name = zones.get(str(r['zone']))
        pts = [p for g in r['coords'].values() for p in g if good(p)]
        uis = maps.get(bt.norm(name or ''))
        why = None
        if '[UNUSED]' in (r['name'] or '').upper(): why = 'unused NPC'
        elif r['zone'] is None: why = 'no zone in the tooltip'
        elif not uis or len(uis) != 1: why = 'no Valhalla map for %s' % name
        elif not pts: why = 'no spawn point'
        if why:
            report['rares_skipped'].append({'id': r['id'], 'name': r['name'], 'zone': name, 'why': why,
                                            'raw': [p for g in r['coords'].values() for p in g][:2]})
            continue
        ui = next(iter(uis))
        report['rares_kept'] += 1
        for x, y in spots(pts):
            rares.append({'id': r['id'], 'name': r['name'], 'level': r['level'] or '??', 'elite': r['rank'] == 'Rare Elite',
                          'map': ui, 'x': x, 'y': y})
    report['rares_pins'] = len(rares)
    # ---- books
    books = []
    for b in json.load(open(os.path.join(PACK, 'books.json'))):
        report['books'] += 1
        oid = b['object']
        if oid in BOOK_SPOTS:
            for s in BOOK_SPOTS[oid]:
                if s[0] == 'map':
                    ui = next(iter(maps[bt.norm(s[1])]))
                    books.append({'id': oid, 'item': b['item'], 'quest': b['quest'], 'title': b['item_name'], 'zone': s[1], 'map': ui, 'x': s[2], 'y': s[3]})
                else:
                    books.append({'id': oid, 'item': b['item'], 'quest': b['quest'], 'title': b['item_name'], 'zone': 'Wailing Caverns', 'inst': s[1], 'floor': s[2], 'x': s[3], 'y': s[4]})
            if oid in BOOK_POINTERS:
                books.append({'id': oid, 'item': b['item'], 'quest': b['quest'], 'title': b['item_name'], 'zone': 'The Barrens', 'map': next(iter(maps[bt.norm('The Barrens')])),
                              'entrance': BOOK_POINTERS[oid], 'inside': 'Wailing Caverns'})
            continue
        uis = maps.get(bt.norm(b['zone']))
        pts = [p for g in b['coords'].values() for p in g if good(p)]
        if not uis or len(uis) != 1 or not pts:
            report['book_notes'].append('%s: dropped (map %s, points %d)' % (b['title'], uis, len(pts)))
            continue
        ui = next(iter(uis))
        for x, y in bt.cluster(pts, 1.0):
            books.append({'id': oid, 'item': b['item'], 'quest': b['quest'], 'title': b['item_name'], 'zone': b['zone'], 'map': ui, 'x': x, 'y': y})
    report['books_pins'] = len(books)
    lines = [
        '-- Library books and rare mobs for the map and the minimap (Map/Finds.lua).',
        '-- Generated by tools/finds/build_finds.py; regenerate rather than edit.',
        '-- Source: Wowhead WoW Forever tooltips, https://nether.wowhead.com/forever/tooltip/{npc|object|item|quest|zone}/<id>.',
        '-- Books: the 40 library books (objects 386691 ... 463214). Each one\'s title is its item\'s name; its spots are',
        '-- its object\'s spawn points, except the three the Wowhead library guide places (Bewitchments and Glamours,',
        '-- Rumi of Gnomeregan in two places, Secrets of the Dreamers inside Wailing Caverns).',
        '-- Rares: every NPC tagged (Rare) or (Rare Elite) whose tooltip gives a zone Valhalla draws and a real spawn',
        '-- (a spawn at 0,0 is Wowhead\'s placeholder and is not used). Spots within 1 map-percent are one; more than 6',
        '-- in a zone keep the one nearest the middle.',
        '-- { map = uiMapID, x, y } is a spot on a zone\'s map (0..100); { inst = instance mapID, floor, x, y } is a spot on',
        '-- a dungeon map\'s floor; { map, entrance = instance mapID, inside = name } points at a dungeon\'s entrance.',
        '',
        'local _, ns = ...',
        '',
        'ns.FindsData = {',
        '\tlibrarians = {',
    ]
    for f, v in LIBRARIANS.items():
        lines.append('\t\t%s = { name = %s, where = %s, x = %g, y = %g },' % (f, lua_str(v['name']), lua_str(v['where']), v['x'], v['y']))
    lines += ['\t},', '\tbooks = {']
    for b in books:
        if 'inst' in b:
            pos = 'inst = %d, floor = %d, x = %g, y = %g' % (b['inst'], b['floor'], b['x'], b['y'])
        elif 'entrance' in b:
            pos = 'map = %d, entrance = %d, inside = %s' % (b['map'], b['entrance'], lua_str(b['inside']))
        else:
            pos = 'map = %d, x = %g, y = %g' % (b['map'], b['x'], b['y'])
        lines.append('\t\t{ id = %d, item = %d, quest = %d, title = %s, zone = %s, %s },' % (b['id'], b['item'], b['quest'], lua_str(b['title']), lua_str(b['zone']), pos))
    lines += ['\t},', '\trares = {']
    for r in sorted(rares, key=lambda r: (r['map'], r['id'], r['x'], r['y'])):
        lines.append('\t\t{ id = %d, name = %s, level = %s, elite = %s, map = %d, x = %g, y = %g },' % (
            r['id'], lua_str(r['name']), lua_str(r['level']), 'true' if r['elite'] else 'false', r['map'], r['x'], r['y']))
    lines += ['\t},', '}']
    open(OUT, 'w', encoding='utf-8').write('\n'.join(lines) + '\n')
    json.dump(report, open(os.path.join(PACK, 'build.json'), 'w'), indent=1, sort_keys=True)
    print(json.dumps({k: (v if not isinstance(v, list) else len(v)) for k, v in report.items()}))
    print('book notes', report['book_notes'])

if __name__ == '__main__':
    main()
