#!/usr/bin/env python3
# Valhalla 1.2.77: Wowhead WoW Forever rare mobs and library books.
# www.wowhead.com list pages answer with a WAF challenge, so this walks the tooltip API the way
# tools/townsfolk/scrape_forever.py does: https://nether.wowhead.com/forever/tooltip/{npc|object|quest|zone}/<id>
#   scrape_finds.py rares   -> tools/finds-data/forever-1277/rares.jsonl (every NPC tagged (Rare) / (Rare Elite))
#   scrape_finds.py books   -> tools/finds-data/forever-1277/books.json (the 40 library books' objects)
# Nothing is filled in from another source: a record keeps what the tooltip says.
import json, os, re, sys, time, urllib.request, urllib.error
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.abspath(os.path.join(HERE, '..', 'finds-data', 'forever-1277'))
UA = 'Mozilla/5.0 (compatible; ValhallaAddonResearch; user-directed)'
BASE = 'https://nether.wowhead.com/forever/tooltip/%s/%d'
NPC_RANGES = [(1, 25001), (260000, 262501)]    # the ranges the townsfolk walk used
RANK = re.compile(r'\((Rare Elite|Rare)\)')
LEVEL = re.compile(r'Level\s+([0-9?]+(?:\s*-\s*[0-9?]+)?)')

def get(kind, i, tries=4):
    for n in range(tries):
        try:
            req = urllib.request.Request(BASE % (kind, i), headers={'User-Agent': UA})
            with urllib.request.urlopen(req, timeout=20) as r:
                return json.loads(r.read().decode()), None
        except urllib.error.HTTPError as e:
            if e.code == 404: return None, None
            err = 'HTTP %d' % e.code
        except Exception as e:
            err = str(e)[:60]
        time.sleep(1 + n)
    return None, err

def text(html):
    return re.sub(r'\s+', ' ', re.sub(r'<[^>]+>', ' ', html or '')).strip()

def rare_of(i):
    d, err = get('npc', i)
    if err: return {'id': i, 'error': err}
    if not d: return None
    line = text(d.get('tooltip'))
    m = RANK.search(line)
    if not m: return None
    lv = LEVEL.search(line)
    mp = d.get('map') or {}
    return {'id': i, 'name': d.get('name'), 'rank': m.group(1), 'level': lv.group(1).replace(' ', '') if lv else None,
            'tip': line, 'zone': mp.get('zone'), 'coords': mp.get('coords') or {}}

def rares():
    os.makedirs(OUT, exist_ok=True)
    ids = [i for a, b in NPC_RANGES for i in range(a, b)]
    out, errors = [], []
    with ThreadPoolExecutor(16) as ex:
        for r in ex.map(rare_of, ids):
            if not r: continue
            (errors if 'error' in r else out).append(r)
    with open(os.path.join(OUT, 'rares.jsonl'), 'w') as f:
        for r in out: f.write(json.dumps(r, sort_keys=True) + '\n')
    print('rares', len(out), 'errors', len(errors), errors[:5])

def zones():
    seen = {}
    path = os.path.join(OUT, 'rares.jsonl')
    for line in open(path):
        r = json.loads(line)
        if r.get('zone') is not None: seen[r['zone']] = None
    zpath = os.path.join(OUT, 'zones.json')
    for z in sorted(seen):
        d, _ = get('zone', z)
        seen[z] = d.get('name') if d else None
    json.dump({str(k): v for k, v in seen.items()}, open(zpath, 'w'), indent=1, sort_keys=True)
    print('zones', len(seen))

if __name__ == '__main__':
    what = sys.argv[1] if len(sys.argv) > 1 else 'rares'
    if what == 'rares': rares(); zones()
    elif what == 'zones': zones()

def books():
    ids = json.load(open(os.path.join(OUT, 'books_ids.json')))['books']
    def one(b):
        o, e1 = get('object', b['object']); it, e2 = get('item', b['item']); q, e3 = get('quest', b['quest'])
        mp = (o or {}).get('map') or {}
        return dict(b, container=(o or {}).get('name'), item_name=(it or {}).get('name'), quest_name=(q or {}).get('name'),
                    zone_id=mp.get('zone'), coords=mp.get('coords') or {}, errors=[e for e in (e1, e2, e3) if e])
    with ThreadPoolExecutor(8) as ex: rows = list(ex.map(one, ids))
    json.dump(rows, open(os.path.join(OUT, 'books.json'), 'w'), indent=1, sort_keys=True)
    print('books', len(rows), 'no coords', [r['title'] for r in rows if not r['coords']])

if __name__ == '__main__' and len(sys.argv) > 1 and sys.argv[1] == 'books': books()
