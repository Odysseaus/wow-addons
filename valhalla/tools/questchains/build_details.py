#!/usr/bin/env python3
# Valhalla 1.2.90: quest details for the quest chain window's detail window (Objectives/QuestChainDetail.lua).
# Reads full saved Wowhead WoW Forever quest pages (https://www.wowhead.com/forever/quest=<id>, the page's rendered HTML, box only)
# and writes Valhalla/Data/Forever/QuestDetails.lua: for every chain quest (Data/Forever/QuestChains.lua) that has a saved page,
# its description, objectives, requirement lines, level, required level, type, race/class, start and end NPC (or object/item), zone,
# reward items, choose-one items, XP, money (copper), reputation and spells learned. Whole numbers only; a field the page does not
# have is left out (never guessed). Nothing is fetched here: the pages come from the box's headless-Chrome harvest
# (chain-data/pages-detail/harvest.py; before it, chain-data/pages/).
#
#   python3 tools/questchains/build_details.py build  [--pages DIR ...] [--chains FILE] [--out FILE]
#   python3 tools/questchains/build_details.py check  [--pages DIR ...] [--chains FILE]      (counts only, writes nothing)
#
# Record (one Lua string per quest, decoded on demand by Objectives/QuestChainDetail.lua, QD.Decode): fields separated by RS (\30),
# each one a key letter then its value; lists separated by US (\31); the parts of a list entry by GS (\29).
#   d description  o objectives  r requirement lines (list)  l level  m required level  t type  a race  c class
#   s start (list: kind GS id GS name)  e end (same)  z zone sentence
#   i reward items (list: id GS count GS quality GS name)  h choose-one items (same)  x xp  g money (copper)
#   p reputation (list: faction id GS amount GS name)  n spells learned (list of names)
import html as _html, json, os, re, sys, time, datetime

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..'))
DEFAULT_CHAINS = os.path.join(ROOT, 'Valhalla', 'Data', 'Forever', 'QuestChains.lua')
DEFAULT_OUT = os.path.join(ROOT, 'Valhalla', 'Data', 'Forever', 'QuestDetails.lua')
DEFAULT_PAGES = ['/workspace/valhalla/chain-data/pages', '/workspace/valhalla/chain-data/pages-detail']
RS, US, GS = '\x1e', '\x1f', '\x1d'

def chain_ids(path):
    t = open(path, encoding='utf-8').read()
    return sorted(set(int(x) for x in re.findall(r'\{\s*(\d+),\s*"', t)))

def text_of(h):
    """HTML fragment -> plain text: <br> and block ends are line breaks, tags dropped, entities decoded, blank lines collapsed."""
    h = re.sub(r'<br\s*/?>', '\n', h)
    h = re.sub(r'</(p|div|li|tr)>', '\n', h)
    h = re.sub(r'<[^>]+>', '', h)
    h = _html.unescape(h).replace('\xa0', ' ').replace('\r', '')
    h = re.sub(r'[ \t]+', ' ', h)
    h = re.sub(r' *\n *', '\n', h)
    h = re.sub(r'\n{3,}', '\n\n', h)
    return h.strip()

def required_money(td_html):
    """(1.2.94) a requirement row 'Required money: <span class="moneygold">40</span> ...' -> copper, else None. The money spans
    (moneygold / moneysilver / moneycopper) are the coins; the quantity '(1)' after them is not part of it."""
    if 'Required money' not in td_html: return None
    m = re.search(r'Required money:\s*</span>(.*?)(?:<span class="icon-list-quantity-wrapper|$)', td_html, re.S)
    if not m: return None
    mult = {'gold': 10000, 'silver': 100, 'copper': 1}
    total = 0
    for kind, n in re.findall(r'<span class="money(gold|silver|copper)">\s*([\d,]+)\s*</span>', m.group(1)):
        v = whole(n)
        if v is None: return None
        total += v * mult[kind]
    return total if total > 0 else None

def whole(x):
    try: return int(str(x).replace(',', '').strip())
    except Exception: return None

def clean(s):
    # no record separators inside a value
    return s.replace(RS, ' ').replace(US, ' ').replace(GS, ' ')

def g_quest(h, qid):
    m = re.search(r'\$\.extend\(g_quests\[%d\], (\{.*?\})\);\n' % qid, h, re.S)
    if not m: return {}
    try: return json.loads(m.group(1))
    except Exception: return {}

def gatherer(h, typ):
    out = {}
    for m in re.finditer(r'WH\.Gatherer\.addData\(%d, \d+, (\{.*?\})\);\n' % typ, h, re.S):
        try: out.update(json.loads(m.group(1)))
        except Exception: pass
    return out

def links(frag):
    out = []
    for m in re.finditer(r'<a href="[^"]*?/(npc|object|item)=(\d+)[^"]*"[^>]*>(.*?)</a>', frag, re.S):
        out.append((m.group(1), int(m.group(2)), text_of(m.group(3))))
    return out

def parse(h, qid):
    """One saved quest page -> dict of fields (only what the page has), or None when it is not that quest's page."""
    m = re.search(r'<h1 class="heading-size-1">(.*?)</h1>', h, re.S)
    if not m or ('quest=%d' % qid) not in h: return None
    d = {'name': text_of(m.group(1))}
    q = g_quest(h, qid)
    # objectives: the text under the title, up to the requirement table / first block
    rest = h[m.end():]
    cut = re.search(r'<table class="icon-list"|<script|<div id="lksjdowlha"|<h2|<div class="pad"', rest)
    obj = text_of(rest[:cut.start()] if cut else rest[:2000])
    provided = False
    if obj.endswith('Provided item:'): obj = obj[:-len('Provided item:')].strip(); provided = True
    elif re.search(r'<div class="pad"></div>\s*Provided item:', rest[:4000]): provided = True
    if obj: d['o'] = obj
    # requirement lines
    t = re.search(r'<table class="icon-list">(.*?)</table>', rest[:12000], re.S)
    if t:
        lines = []
        for tr in re.findall(r'<tr[^>]*>(.*?)</tr>', t.group(1), re.S):
            td = re.search(r'<td[^>]*>(.*?)</td>', tr, re.S)
            rm = required_money(td.group(1)) if td else None
            if rm:
                # (1.2.94) kept as 'Required money: @<copper>': the window draws the coin icons; no '(1)' quantity
                lines.append('Required money: @%d' % rm)
                continue
            s = text_of(td.group(1)) if td else ''
            s = re.sub(r'\s*\((\d+)\)$', r' (\1)', s)
            if s: lines.append(('Provided: ' if provided else '') + s)
        if lines: d['r'] = lines
    # description
    m2 = re.search(r'Description</h2>(.*?)<h2', h, re.S)
    if m2:
        s = text_of(m2.group(1))
        if s: d['d'] = s
    # levels, type, race, class, start, end
    if whole(q.get('level')) is not None: d['l'] = whole(q['level'])
    if whole(q.get('reqlevel')): d['m'] = whole(q['reqlevel'])
    ib = re.search(r'<div id="infobox-contents-0">(.*?)</ul></div>', h, re.S)
    if ib:
        for li in re.findall(r'<li>(.*?)</li>', ib.group(1), re.S):
            tx = text_of(li)
            for key, name in (('Type:', 't'), ('Race:', 'a'), ('Class:', 'c')):
                if tx.startswith(key):
                    v = tx[len(key):].strip()
                    if v: d[name] = v
            if 'quest-start' in li: d['s'] = links(li)
            if 'quest-end' in li: d['e'] = links(li)
    m3 = re.search(r'Relevant Locations</h2>(.*?)</div>', h, re.S)
    if m3:
        s = text_of(m3.group(1))
        if s: d['z'] = s
    # rewards
    items = gatherer(h, 3)
    def item_list(ids):
        out = []
        for e in ids or []:
            try: iid, n = int(e[0]), int(e[1])
            except Exception: continue
            info = items.get(str(iid)) or {}
            name = clean(info.get('name_enus') or '')
            if not name:
                mm = re.search(r'/item=%d/[^"]*"[^>]*>([^<]+)</a>' % iid, h)
                name = text_of(mm.group(1)) if mm else ''
            out.append((iid, n, whole(info.get('quality')) if info.get('quality') is not None else None, name))
        return out
    if q.get('itemrewards'): d['i'] = item_list(q['itemrewards'])
    if q.get('itemchoices'): d['h'] = item_list(q['itemchoices'])
    xm = re.search(r'id="quest-reward-xp">([\d,]+) experience', h)
    if xm and whole(xm.group(1)): d['x'] = whole(xm.group(1))
    if whole(q.get('money')): d['g'] = whole(q['money'])
    fac = {}
    for mm in re.finditer(r'<span>(\d[\d,]*)</span> reputation with <a href="[^"]*?/faction=(\d+)[^"]*"[^>]*>(.*?)</a>', h, re.S):
        fac[int(mm.group(2))] = text_of(mm.group(3))
    reps = []
    for e in q.get('reprewards') or []:
        try: fid, amt = int(e[0]), int(e[1])
        except Exception: continue
        reps.append((fid, amt, fac.get(fid, '')))
    if reps: d['p'] = reps
    lm = re.search(r'You will learn:(.*?)(?:<h2|You will receive|<div class="pad"|Upon completion)', h, re.S)
    if lm:
        names = [text_of(x[2]) for x in re.findall(r'<a href="[^"]*?/(spell)=(\d+)[^"]*"[^>]*>(.*?)</a>', lm.group(1), re.S)]
        names = [n for n in names if n]
        if names: d['n'] = names
    return d

# --- the record string and the Lua file ---
def enc_links(lst): return US.join(GS.join([k, str(i), clean(n)]) for k, i, n in lst)
def enc_items(lst): return US.join(GS.join([str(i), str(n), '' if qu is None else str(qu), clean(nm)]) for i, n, qu, nm in lst)
def enc_reps(lst): return US.join(GS.join([str(f), str(a), clean(nm)]) for f, a, nm in lst)
def record(d):
    f = []
    def add(k, v):
        if v not in (None, '', [], ()): f.append(k + v)
    add('d', clean(d.get('d', ''))); add('o', clean(d.get('o', '')))
    add('r', US.join(clean(x) for x in d.get('r', [])))
    for k in ('l', 'm', 'x', 'g'):
        if d.get(k) is not None: f.append(k + str(int(d[k])))
    for k in ('t', 'a', 'c', 'z'): add(k, clean(d.get(k, '')))
    add('s', enc_links(d.get('s', []))); add('e', enc_links(d.get('e', [])))
    add('i', enc_items(d.get('i', []))); add('h', enc_items(d.get('h', [])))
    add('p', enc_reps(d.get('p', []))); add('n', US.join(clean(x) for x in d.get('n', [])))
    return RS.join(f)

def lua_str(s):
    out = []
    for ch in s:
        o = ord(ch)
        if ch == '\\': out.append('\\\\')
        elif ch == '"': out.append('\\"')
        elif ch == '\n': out.append('\\n')
        elif o < 32 or o == 127: out.append('\\%03d' % o)
        else: out.append(ch)
    return '"' + ''.join(out) + '"'

def find_pages(dirs, wanted):
    """qid -> newest saved page path among the dirs"""
    best = {}
    for dd in dirs:
        if not os.path.isdir(dd): continue
        for fn in os.listdir(dd):
            m = re.match(r'quest-(\d+)\.html$', fn)
            if not m: continue
            qid = int(m.group(1))
            if qid not in wanted: continue
            p = os.path.join(dd, fn); mt = os.path.getmtime(p)
            if qid not in best or mt > best[qid][0]: best[qid] = (mt, p)
    return {k: v[1] for k, v in best.items()}

def build(dirs, chains, out, write=True):
    ids = chain_ids(chains); wanted = set(ids)
    pages = find_pages(dirs, wanted)
    recs, skipped, mt = {}, [], []
    for qid in sorted(pages):
        h = open(pages[qid], encoding='utf-8', errors='ignore').read()
        d = parse(h, qid)
        if not d or not any(k in d for k in ('d', 'o', 'i', 'h', 'x', 'g', 'r', 'l')): skipped.append(qid); continue
        recs[qid] = record(d); mt.append(os.path.getmtime(pages[qid]))
    stats = {'chain_quests': len(ids), 'pages': len(pages), 'records': len(recs), 'skipped': skipped,
             'with_description': sum(1 for r in recs.values() if RS + 'd' in RS + r), 'bytes': sum(len(r) for r in recs.values())}
    if write:
        built = datetime.datetime.now().astimezone().isoformat(timespec='seconds')
        first = datetime.datetime.fromtimestamp(min(mt)).astimezone().isoformat(timespec='seconds') if mt else ''
        last = datetime.datetime.fromtimestamp(max(mt)).astimezone().isoformat(timespec='seconds') if mt else ''
        lines = [
            '-- Quest details for the quest chain window\'s detail window (Objectives/QuestChainDetail.lua).',
            '-- Generated by tools/questchains/build_details.py from full Wowhead WoW Forever quest pages (https://www.wowhead.com/forever/quest=<id>)',
            '-- read on the box (pages saved %s to %s); rebuild rather than edit. Nothing is fetched at runtime.' % (first, last),
            '-- One string per quest, fields separated by \\30, each a key letter and its value; see build_details.py for the keys.',
            '-- A quest with no entry has no saved page: the window shows only what your quest log knows.',
            '',
            'local _, ns = ...', '',
            'ns.QuestDetailData = {',
            '\tversion = 1,',
            '\tmeta = { source = "Wowhead WoW Forever (quest pages)", built = %s, pages = %d, quests = %d, chainQuests = %d, first = %s, last = %s },' % (
                lua_str(built), len(pages), len(recs), len(ids), lua_str(first), lua_str(last)),
            '\tq = {',
        ]
        for qid in sorted(recs): lines.append('\t\t[%d] = %s,' % (qid, lua_str(recs[qid])))
        lines += ['\t},', '}', '']
        os.makedirs(os.path.dirname(out), exist_ok=True)
        open(out, 'w', encoding='utf-8', newline='\n').write('\n'.join(lines))
    return stats

def main(argv):
    cmd = argv[0] if argv else 'check'
    dirs, chains, out, i = [], DEFAULT_CHAINS, DEFAULT_OUT, 1
    while i < len(argv):
        if argv[i] == '--pages': dirs.append(argv[i + 1]); i += 2
        elif argv[i] == '--chains': chains = argv[i + 1]; i += 2
        elif argv[i] == '--out': out = argv[i + 1]; i += 2
        else: print('unknown argument', argv[i]); return 2
    if cmd not in ('build', 'check'): print(__doc__); return 2
    st = build(dirs or DEFAULT_PAGES, chains, out, write=(cmd == 'build'))
    print('chain quests %(chain_quests)d, saved pages for them %(pages)d, records %(records)d (with a description %(with_description)d), %(bytes)d bytes of text' % st)
    if st['skipped']: print('skipped (page without usable fields): %s' % st['skipped'][:30])
    if cmd == 'build': print('wrote', out)
    return 0

if __name__ == '__main__': sys.exit(main(sys.argv[1:]))
