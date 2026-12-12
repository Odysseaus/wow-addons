#!/usr/bin/env python3
"""Build Valhalla/Data/Forever/QuestItems.lua (item -> quest table with a category per item).

Source: Wowhead WoW Forever tooltips only (https://nether.wowhead.com/forever/tooltip/{item|quest}/<id>), plus the
saved Forever quest pages in chain-data (exact item ids). Nothing is guessed: an item gets a quest only when
  A  its id is linked in the objective / "Provided item" list of a saved quest page,
  B  its name is one of a quest's "Requirements:" entries (an exact name, not a phrase),
  S  its own tooltip says "This Item Begins a Quest" (link to the quest),
  C  its name (2+ words or 10+ letters) is a phrase in a quest's text, for at most 3 quests;
a name shared by several item ids is only resolved by tier A; otherwise the item is "unclear".
(1.2.86) Two more inputs, both from Wowhead Forever, kept in search_sources.json next to this script:
  W  Wowhead's search data (https://www.wowhead.com/forever/search?q=<item name>, the hit with the item's id): for an item
     that tiers A/B/S/C left "no quest found", "readable" or "unclear", a hit whose only source is one quest gives that
     quest (role q). Hits that are mixed, several quests, or not found are flagged and add nothing.
  K  keys: every item of class 13 (Key) in the Forever item data, plus hand-checked key-like items of other classes
     (the three Blackrock Depths keys, Seal of Ascension, Drakefire Amulet), each with a label for the line it shows.
Usage: build_questitems.py <data dir with i*.json items, quests_all.json> <chain-data/pages> <Finds.lua> <out.lua> [report.json]
"""
import sys, re, json, html, glob, os, collections

D, PAGES, FINDS, OUT = sys.argv[1].rstrip('/') + '/', sys.argv[2], sys.argv[3], sys.argv[4]
REPORT = sys.argv[5] if len(sys.argv) > 5 else None
SRC = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'search_sources.json')))

def plain(t):
    t = re.sub(r'<br\s*/?>', '\n', t or '')
    t = re.sub(r'</(td|tr|table|div|p)>', '\n', t)
    t = re.sub(r'<[^>]+>', '', t)
    return html.unescape(t.replace('\xa0', ' '))

def norm(s):
    s = html.unescape(s).lower().replace('\u2019', "'")
    s = re.sub(r"[^a-z0-9' ]", ' ', s)
    s = re.sub(r'\s+', ' ', s).strip()
    return re.sub(r'^(a|an|the) ', '', s)

items = {}
for f in sorted(glob.glob(D + 'i*.json')):
    if os.path.basename(f) in ('items_all.json',): continue
    for k, v in json.load(open(f)).items():
        if v and v != 'ERR' and isinstance(v, dict) and v.get('tooltip'): items[int(k)] = v
quests = {}
for k, v in json.load(open(D + 'quests_all.json')).items():
    if not v or not v.get('tooltip'): continue
    lines = [l.strip() for l in plain(v['tooltip']).split('\n')]
    title = (v.get('name') or '').strip()
    reqs, body, inreq = [], [], False
    for l in lines:
        if not l: continue
        if l.startswith('Requirements:'): inreq = True; continue
        if inreq and l.startswith('- '): reqs.append(re.sub(r'\s+x\s*\d+$', '', l[2:].strip()))
        elif l != title: body.append(l)
    quests[int(k)] = {'title': title, 'text': ' '.join(body), 'reqs': reqs}

info = {}
for k, v in items.items():
    t = v['tooltip']; txt = plain(t)
    info[k] = {'q': 'Quest Item' in txt, 'read': 'Right Click to Read' in txt, 'txt': txt,
        'starts': [int(x) for x in re.findall(r'quest=(\d+)[^"]*"[^>]*>This Item Begins a Quest', t)],
        'slugs': {int(a): b for a, b in re.findall(r'quest=(\d+)/([a-z0-9-]+)"[^>]*>This Item Begins a Quest', t)},
        'classes': re.findall(r'Classes:\s*([A-Za-z, ]+)', txt)}

# tier A: exact ids on saved quest pages
page_rel = collections.defaultdict(dict)
for f in sorted(glob.glob(PAGES + '/quest-*.html')):
    h = open(f, errors='replace').read()
    qid = int(re.search(r'quest-(\d+)\.html', f).group(1))
    i = h.find('<div class="text">'); j = h.find('<script type="application/json"', i)
    seg = h[i:j] if i >= 0 else ''
    label = ''
    for p in re.split(r'(<table class="icon-list">.*?</table>)', seg, flags=re.S):
        if p.startswith('<table class="icon-list">'):
            role = 'p' if 'Provided item' in label else 'o'
            for iid, _ in re.findall(r'<a href="/forever/item=(\d+)/[^"]*" class="q\d?">([^<]+)</a>', p):
                iid = int(iid)
                if not (role == 'o' and page_rel[iid].get(qid) == 'p'): page_rel[iid][qid] = role
            label = ''
        else:
            label = re.sub(r'<[^>]+>', ' ', re.sub(r'<script>.*?</script>', '', p, flags=re.S))[-120:]

books = {int(a): int(b) for a, b in re.findall(r'item = (\d+), quest = (\d+)', open(FINDS).read())}
nameitems = collections.defaultdict(list)
for k, v in items.items(): nameitems[norm(v['name'])].append(k)

reqmap = collections.defaultdict(list)
for qid, q in quests.items():
    for r in q['reqs']: reqmap[norm(r)].append(qid)

def token(i):
    t = info[i]['txt']
    if 'Crafting Reagent' in t: return False
    if re.search(r'Equip:|Durability|\bArmor\b|Held In|Two-Hand|One-Hand|Main Hand|Off Hand|Ranged|Requires Level', t) and not info[i]['q']: return False
    return True

# universe: quest-class items, quest starters, items on saved quest pages
U = {k for k, d in info.items() if d['q'] or d['starts']} | {k for k in page_rel if k in items}
# items the game does not mark as quest items but that a quest asks for by exact name: 1 to 3 quests, a name no other
# sampled item has, nothing to use or equip, not a crafting material (a quest "needs" it; an ordinary potion or cloth is left out)
EXT = set()
for k, d in info.items():
    if k in U: continue
    n = norm(items[k]['name'])
    if 0 < len(reqmap.get(n, [])) <= 3 and len(nameitems[n]) == 1 and token(k) and re.search(r'Unique|Binds when picked up', d['txt']) and not re.search(r'Restores|Conjured|Slot (Bag|Quiver|Ammo)|Teaches|Right Click to Open|Duration:|Max Stack: (1\d\d|[2-9]\d\d)', d['txt']) and not re.search(r'soul shard|potion|elixir|flask|\boil\b|\bbag\b|\bpack\b|recipe|pattern|schematic|formula|plans?:|\bbolt\b|\bbar\b|\bore\b|\bleather\b|\bcloth\b|\bgem\b|crate|shipment', items[k]['name'], re.I):
        EXT.add(k)
U |= EXT
# the rows Objectives/ItemTooltip.lua cites by hand from Wowhead Forever (item page + quest page), so the list agrees with the tooltip
MANUAL = {285356: ('n', '', {93963: 'o'}),
          8483: ('r', 'Water Pouch Bounty', {1707: 'o', 1878: 'o'}),   # quest 1878 is the repeatable one (its text: "Back again")
          9240: ('n', '', {2770: 'o'}), 9241: ('n', '', {2770: 'o'}), 10444: ('n', '', {3449: 'o'}),
          # 1.2.86: hand-cited from Wowhead Forever (item page + quest page)
          273799: ('n', '', {96077: 'o'}),   # Thomas's Ring: quest 96077 (the quest text never names the ring)
          12262: ('n', '', {4729: 'o'})}     # Empty Worg Pup Cage: quest 4729
U |= {k for k in MANUAL if k in items}
# keys (1.2.86): the line each key shows. Dungeon and raid keys open an instance; attunement items are what a raid or dungeon
# entrance quest chain hands out; any other key (class 13, or a quest key) is "Keep: key".
KEYS = {int(k): v for k, v in SRC['keys'].items()}
DUNGEON_KEYS = {7146, 277507, 12382, 6893, 11140, 18249, 267089, 271721, 11000, 13704, 11078, 11197, 11602}
ATTUNE = {12344, 16309, 12219, 12323, 12324, 18412}
KEY_LABEL = lambda k: 'Attunement' if k in ATTUNE else ('Dungeon or raid key' if k in DUNGEON_KEYS else 'Key')

byname = collections.defaultdict(list)
for k in U: byname[norm(items[k]['name'])].append(k)
shared = {n: ids for n, ids in byname.items() if len(ids) > 1}
qtext = {qid: norm(q['title'] + ' . ' + q['text']) for qid, q in quests.items()}
rels = collections.defaultdict(dict)   # item -> quest -> role letter: o objective, p provided, s starts, m mentioned
tier = collections.defaultdict(dict)
unclear = set()
for k in U:
    for qid, role in page_rel.get(k, {}).items(): rels[k][qid] = role; tier[k][qid] = 'A'
    for qid in info[k]['starts']:
        if qid not in rels[k]: rels[k][qid] = 's'; tier[k][qid] = 'S'
    n = norm(items[k]['name'])
    if n in shared and k not in page_rel: unclear.add(k); continue
    for qid in reqmap.get(n, []):
        if qid not in rels[k]: rels[k][qid] = 'o'; tier[k][qid] = 'B'
    if len(n.split()) < 2 and len(n) < 10: continue
    pat = re.compile(r'(?<![a-z0-9])' + re.escape(n) + r'(?![a-z0-9])')
    hits = [qid for qid, t in qtext.items() if pat.search(t)]
    if 0 < len(hits) <= 3:
        for qid in hits:
            if qid not in rels[k]: rels[k][qid] = 'm'; tier[k][qid] = 'C'
for k, (_, _, qm) in MANUAL.items():
    rels[k] = dict(qm); tier[k] = {q: 'A' for q in qm}

# reputation / faction turn-in tokens and event tokens (items quests consume, named in a faction's or event's quests)
FAMS = [('Argent Dawn', r'argent dawn|scourgestone|argent crusade'),
 ('Thorium Brotherhood', r"thorium brotherhood|brotherhood's|lokhtos|thorium point"),
 ('Cenarion Circle', r'cenarion'),
 ('Timbermaw Hold', r'timbermaw|furbolg|earn their trust'),
 ('Zandalar Tribe', r'zandalar|zul.?gurub|hakkari|bijou|paragons of power'),
 ("Ahn'Qiraj", r'qiraj|silithus|scarab|idol'),
 ('Battleground', r'alterac valley|warsong gulch|arathi basin|battleground|mark of honor|frostwolf|stormpike|silverwing|defiler|league of arathor')]
FAMP = [(n, re.compile(r, re.I)) for n, r in FAMS]
EVENT = re.compile(r"(winter veil|hallow'?s end|lunar festival|love is in the air|midsummer|brewfest|noblegarden|harvest festival|children'?s week|darkmoon|fire festival|reindeer|stolen treats)", re.I)
EVENT_LABEL = {'reindeer': 'Winter Veil', 'stolen treats': 'Winter Veil'}
fam = collections.defaultdict(lambda: collections.defaultdict(set))
evname = collections.defaultdict(collections.Counter)
for qid, q in quests.items():
    txt = q['title'] + ' ' + q['text']
    fs = [n for n, p in FAMP if p.search(txt)]
    em = EVENT.search(txt)
    ev = em.group(1).lower() if em else None
    for r in q['reqs']:
        for i in nameitems.get(norm(r), []):
            for n in fs: fam[i][n].add(qid)
            if ev: fam[i]['Event'].add(qid); evname[i][ev] += 1
rep, evt = {}, {}
for i, c in fam.items():
    if not token(i): continue
    q = info[i]['q']; best = None
    for n, s in c.items():
        if n == 'Event': continue
        if (not q and len(s) >= 1) or (q and len(s) >= 3):
            if not best or len(s) > len(best[1]): best = (n, s)
    if best: rep[i] = best
    elif 'Event' in c and ((not q) or len(c['Event']) >= 2): evt[i] = ('Event', c['Event'])

DEP = re.compile(r'^OLD|\bDEP$|^\[PH\]|^DEBUG |Deprecated|Deptecated|Depricated|\bUnused\b')
KEYNAME = re.compile(r"\bkeys?\b|key fragment|attunement|seal of ascension|brand of|orb of command|\bmark of drakkisath", re.I)
KEYQ = re.compile(r'attunement|\bkey\b', re.I)
DUNGEON = re.compile(r"blackrock|molten core|onyxia|blackwing|scholomance|stratholme|maraudon|zul.?farrak|sunken temple|temple of atal|dire maul|razorfen|shadowfang|scarlet monastery|gnomeregan|deadmines|wailing caverns|uldaman|blackfathom|ragefire|stockade|ahn.?qiraj|naxxramas|karazhan|hakkar|attunement", re.I)
KEYCHAIN = re.compile(r'skeleton key|key to scholomance|maraudine key|attunement|seal of ascension|core fragment|master key to the depths', re.I)
PROF2 = re.compile(r"(journeyman|expert|artisan|master|apprentice) (alchemist|blacksmith|engineer|enchanter|herbalist|leatherworker|tailor|cook|miner|skinner)|(alchemy|blacksmithing|engineering|enchanting|herbalism|leatherworking|tailoring|cooking|first aid|fishing|skinning) (trainer|recipe|formula|schematic|pattern)", re.I)
CLASSW = re.compile(r'\b(warrior|paladin|hunter|rogue|priest|shaman|mage|warlock|druid)\b', re.I)
WRIT = re.compile(r"craftsman'?s writ", re.I)   # a writ that starts a skeleton-key quest is not a key
PROF = re.compile(r"\b(alchemy|alchemist|blacksmithing|blacksmith|armorsmith|weaponsmith|engineering|enchanting|herbalism|leatherworking|tailoring|cooking|first aid|fishing|skinning)\b", re.I)

def kind_of(k):
    nm = items[k]['name'] if k in items else ''
    rq = rels.get(k, {})
    if k in MANUAL: return MANUAL[k][0], MANUAL[k][1]
    if k in items and DEP.search(nm): return 'd', ''
    if k in books: return 'b', 'Library book'
    if k in rep: return 'r', rep[k][0]
    if k in evt:
        e = evname[k].most_common(1)[0][0]
        e = EVENT_LABEL.get(e, e.title().replace("'S", "'s"))
        return 'e', e
    qs = [quests[q] for q in rq if q in quests]
    if k in items and not WRIT.search(nm) and (KEYNAME.search(nm) or (info[k]['q'] and any(KEYQ.search(q['title']) for q in qs))) and (any(DUNGEON.search(q['title'] + ' ' + q['text']) or KEYCHAIN.search(q['title'] + ' ' + q['text']) for q in qs) or KEYCHAIN.search(nm + ' ' + info[k]['txt'])): return 'k', KEY_LABEL(k)
    if k in items and (info[k]['classes'] or (qs and all(CLASSW.search(q['title']) for q in qs))): return 'c', 'Class quest'
    if k in items and (re.search(r'Requires (Alchemy|Blacksmithing|Enchanting|Engineering|Herbalism|Leatherworking|Mining|Skinning|Tailoring|Cooking|First Aid|Fishing)', info[k]['txt']) and info[k]['q'] or (qs and info[k]['q'] and any(PROF.search(q['title']) or PROF2.search(q['text']) for q in qs))): return 'p', 'Profession quest'
    if rq: return 'n', ''
    if k in unclear: return 'u', ''
    if info[k]['read']: return 'l', ''
    return 'x', ''

# W: Wowhead search data for what the quest tiers left without a quest
sstat = collections.Counter(); sflag = {}; sapplied = {}; stitle = {}
STOP = set('the of and to a an for in on from with your you his her their its this that item'.split())
def weak(k, qid):
    q = quests.get(qid)
    if not q: return None
    words = [w for w in norm(items[k]['name']).replace("'", ' ').split() if len(w) > 3 and w not in STOP]
    t = norm(q['title'] + ' . ' + q['text'] + ' . ' + ' . '.join(q['reqs'])).replace("'", ' ')
    return not any(w in t for w in words)
for k in sorted(U):
    if k in MANUAL or kind_of(k)[0] not in 'xlu': continue
    h = SRC['search'].get(str(k))
    if not h: sstat['not searched'] += 1; sflag[k] = 'not searched'; continue
    if h.get('err') or h.get('nf'): sstat['search failed or not found'] += 1; sflag[k] = 'search failed or not found'; continue
    if not h['q']: sstat['no quest source'] += 1; continue
    if h['s'] != [4] or h['sm'] != len(h['q']): sstat['mixed sources (flagged, not added)'] += 1; sflag[k] = 'mixed sources'; continue
    if len(h['q']) > 1: sstat['several quests (flagged, not added)'] += 1; sflag[k] = 'several quests'; continue
    qid, qn = h['q'][0]
    if weak(k, qid):
        sstat['quest text shares no word with the item (flagged, not added)'] += 1; sflag[k] = 'quest text does not mention the item'; continue
    if qid not in quests: stitle[qid] = qn; sstat['quest missing from the quest list (added, title from the hit)'] += 1
    rels[k][qid] = 'q'; tier[k][qid] = 'W'; unclear.discard(k); sapplied[k] = qid
    sstat['quest added'] += 1
slugtitle = {}
for k in list(rels):
    for qid in [q for q in rels[k] if q not in quests]:
        if tier[k].get(qid) == 'W': slugtitle[qid] = stitle[qid]
        elif tier[k].get(qid) == 'S' and qid in info[k]['slugs']:
            slugtitle[qid] = info[k]['slugs'][qid].replace('-', ' ').title()   # a quest Wowhead's list lacks: its link's name; the game's own title wins at run time
        else:
            del rels[k][qid]; tier[k].pop(qid, None)
table = {}
for k in sorted(U | set(rep) | set(evt) | set(books)):
    if k not in items: continue
    kd, label = kind_of(k)
    table[k] = (kd, label, rels.get(k, {}))
for k in sorted(KEYS):
    if k in MANUAL: continue
    table[k] = ('k', KEY_LABEL(k), rels.get(k, {}))
for k in ATTUNE:
    if k in table: table[k] = ('k', 'Attunement', table[k][2])
NAMES = {k: (items[k]['name'] if k in items else KEYS[k]['name']) for k in table}
KIND = {'d': 'deprecated', 'b': 'library book', 'r': 'repeatable faction turn-in', 'e': 'event / holiday', 'k': 'key, dungeon/raid key or attunement',
        'c': 'class quest', 'p': 'profession quest', 'n': 'quest item with quest(s)', 'u': 'unclear (name shared)', 'l': 'readable lore, no quest', 'x': 'no quest found'}
if REPORT:
    cnt = collections.Counter(v[0] for v in table.values())
    json.dump({'kinds': {KIND[k]: n for k, n in cnt.items()}, 'total': len(table), 'items_sampled': len(items), 'quests': len(quests),
        'tiers': collections.Counter(t for k in table for t in tier[k].values()),
        'rep_by_family': collections.Counter(v[1] for v in table.values() if v[0] == 'r'),
        'table': {k: [v[0], v[1], v[2]] for k, v in table.items()}, 'names': NAMES, 'search': sstat, 'flagged': {k: v for k, v in sflag.items()}, 'applied': sapplied}, open(REPORT, 'w'), default=dict)

# Lua output: items["id"] = "kind|label|q:role,q:role"; quest titles once
used = sorted({q for v in table.values() for q in v[2]})
def lua(s): return '"' + s.replace('\\', '\\\\').replace('"', '\\"') + '"'
out = ['-- Quest item verdicts: which quest(s) an item is for, and what kind of item it is.',
 '-- Generated by tools/questitems/build_questitems.py; regenerate rather than edit.',
 '-- Source: Wowhead WoW Forever tooltips, https://nether.wowhead.com/forever/tooltip/{item|quest}/<id>, and the saved Forever',
 '-- quest pages. A quest is listed for an item only when its id is on a quest page (A), the item name is a quest\'s',
 '-- "Requirements" entry (o), the item\'s own tooltip says it begins that quest (s), or its name is a phrase in that quest\'s',
 '-- text (m, at most 3 quests), or Wowhead\'s search data names it as the one quest the item comes from (q). Kinds: d deprecated, b library book, r faction turn-in, e event, k key (label: dungeon or raid key, attunement, key),',
 '-- c class quest, p profession quest, n quest item, u unclear (name shared by several items), l readable lore, x none found.',
 '', 'local _, ns = ...', '', 'ns.QuestItemData = {', '\tversion = 1,', '\titems = {']
for k, (kd, label, rq) in sorted(table.items()):
    qs = ','.join('%d%s' % (q, r) for q, r in sorted(rq.items()))
    out.append('\t\t[%d] = %s,' % (k, lua('%s|%s|%s' % (kd, label, qs))))
out += ['\t},', '\tquests = {']
for q in used:
    t = quests[q]['title'] if q in quests else slugtitle.get(q)
    if t: out.append('\t\t[%d] = %s,' % (q, lua(t)))
out += ['\t},', '}', '']
open(OUT, 'w').write('\n'.join(out))
print('items', len(table), 'quests', len(used), dict(collections.Counter(KIND[v[0]] for v in table.values())))
