#!/usr/bin/env python3
# Tests for build_details.py (box only): the parser on page shapes taken from saved Wowhead WoW Forever quest pages
# (quest 1050, 94982, 537), the record encoding, and a build into a temp folder.  Run: python3 tools/questchains/test_details.py
import os, sys, tempfile, json, subprocess
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_details as b

fails = 0
def ok(c, name):
    global fails
    print(('PASS  ' if c else 'FAIL  ') + name)
    if not c: fails += 1

def page(qid, name, body_after_h1, desc, rewards_html, gains_html, g_quest, items_json='{}', infobox=''):
    return ('<html><body><div id="infobox-contents-0"><ul class="first last">%s</ul></div>'
            '<h1 class="heading-size-1">%s</h1>%s<h2 class="heading-size-3">Description</h2>%s'
            '<h2 class="heading-size-3"><a href="javascript:">Progress</a></h2><div>p</div>%s%s'
            '<script>$.extend(g_quests[%d], %s);\n</script><script>WH.Gatherer.addData(3, 16, %s);\n</script>'
            '<a href="/forever/quest=%d">x</a><h2>Guides</h2></body></html>') % (infobox, name, body_after_h1, desc, rewards_html, gains_html, qid, g_quest, items_json, qid)

IB = ('<li><div>Level: 38</div></li><li><div>Requires level 28</div></li><li><div>Type: Dungeon</div></li>'
      '<li><div><span class="icontiny" style="background-image: url(&quot;quest-start.gif&quot;)">Start: <a href="https://www.wowhead.com/forever/npc=3979/librarian-mae">Librarian Mae</a></span></div></li>'
      '<li><div><span class="icontiny" style="background-image: url(&quot;quest-end.gif&quot;)">End: <a href="/forever/npc=3980/other-npc">Other NPC</a></span></div></li>'
      '<li><div>Race: Undead</div></li><li><div>Class: Paladin</div></li>')
BODY = ('Retrieve <a href="/forever/item=5536/x">Mythology</a> and bring it back.<br><br>Then &lt;name&gt; waits.'
        '<table class="icon-list"><tbody><tr data-icon-list-quantity="1"><th></th><td><a href="/forever/item=5536/x" class="q1">Mythology of the Titans</a>'
        '<span class="icon-list-quantity-wrapper">&nbsp;(<span class="icon-list-quantity">1</span>)</span></td></tr></tbody></table>'
        '<script>x</script><div id="lksjdowlha"><h2 class="heading-size-3">Relevant Locations</h2><span>This quest starts and ends in <a>Ironforge</a>.</span></div>\n<div style="clear: left"></div>')
REWARDS = ('<h2 class="heading-size-3">Rewards</h2>You will receive:<table class="icontab"><tr><th></th><td><span class="q3"><a href="/forever/item=7746/x">Commendation</a></span></td></tr></table>'
           '<h2 class="heading-size-3">x</h2>')
GAINS = ('<h2 class="heading-size-3">Gains</h2>Upon completion of this quest you will gain:<ul><li><div id="quest-reward-xp">8,900 experience</div></li>'
         '<li><div><span>150</span> reputation with <a href="/forever/faction=47/ironforge">Ironforge</a></div></li></ul>')
GQ = json.dumps({"id": 1050, "itemrewards": [[7746, 1]], "itemchoices": [[9, 2]], "level": 38, "reqlevel": 28, "money": 13000, "reprewards": [[47, 150]], "xp": 3550})
ITEMS = json.dumps({"7746": {"name_enus": "Explorers' League Commendation", "quality": 3}, "9": {"name_enus": "Axe | Of Pipes", "quality": 2}})

h = page(1050, 'Mythology of the Titans', BODY, 'The future is inevitable!<br><br>Bring it to me &amp; we win.', REWARDS, GAINS, GQ, ITEMS, IB)
d = b.parse(h, 1050)
ok(d and d['name'] == 'Mythology of the Titans', 'the page parses; the name')
ok(d['o'] == 'Retrieve Mythology and bring it back.\n\nThen <name> waits.', 'objectives: tags dropped, <br> to lines, entities decoded')
ok(d['r'] == ['Mythology of the Titans (1)'], 'requirement lines with the quantity')
ok(d['d'] == 'The future is inevitable!\n\nBring it to me & we win.', 'description')
ok(d['l'] == 38 and d['m'] == 28 and d['t'] == 'Dungeon' and d['a'] == 'Undead' and d['c'] == 'Paladin', 'level, required level, type, race, class (whole numbers)')
ok(d['s'] == [('npc', 3979, 'Librarian Mae')] and d['e'] == [('npc', 3980, 'Other NPC')], 'start and end NPC')
ok(d['z'] == 'This quest starts and ends in Ironforge.', 'zone sentence')
ok(d['i'] == [(7746, 1, 3, "Explorers' League Commendation")] and d['h'] == [(9, 2, 2, 'Axe | Of Pipes')], 'reward items and choose-one items with count, quality, name')
ok(d['x'] == 8900 and d['g'] == 13000, 'XP (the page shows 8,900) and money in copper, whole numbers')
ok(d['p'] == [(47, 150, 'Ironforge')], 'reputation: faction, amount, name')
ok(all(isinstance(d[k], int) for k in ('l', 'm', 'x', 'g')), 'numbers are ints')

# a page without a description, rewards or xp: only what is there, nothing invented
h2 = ('<html><h1 class="heading-size-1">Bare</h1>Do a thing.<h2>Guides</h2> quest=77 </html>')
d2 = b.parse(h2, 77)
ok(d2 == {'name': 'Bare', 'o': 'Do a thing.'}, 'a bare page: just the name and objectives')
ok(b.parse(h2, 78) is None, 'a page for another quest is refused')
ok(b.parse('<html>blocked</html>', 77) is None, 'a block page is refused')

# the provided item
h3 = page(5, 'Prov', 'Deliver the crate.<div class="pad"></div>\n\nProvided item: \n<table class="icon-list"><tbody><tr><td><a>Crate</a><span>&nbsp;(<span>1</span>)</span></td></tr></tbody></table>', 'D', '', '', '{"id":5}')
d3 = b.parse(h3, 5)
ok(d3['o'] == 'Deliver the crate.' and d3['r'] == ['Provided: Crate (1)'], 'a provided item is labelled, not shown as an objective')

# (1.2.94) a 'Required money' row: the coins, not '40 (1)'
MONEY_TD = ('<span>Required money: </span><span class="moneygold">40</span><span class="icon-list-quantity-wrapper" data-icon-list-quantity="1">'
            '&nbsp;(<span class="icon-list-quantity">1</span>)</span>')
ok(b.required_money(MONEY_TD) == 400000, 'Required money: 40 gold = 400000 copper')
ok(b.required_money('<span>Required money: </span><span class="moneysilver">10</span><span class="icon-list-quantity-wrapper">(1)</span>') == 1000, 'Required money: 10 silver')
ok(b.required_money('<span>Required money: </span><span class="moneygold">1,234</span> <span class="moneysilver">5</span> <span class="moneycopper">6</span>') == 12340506, 'gold, silver and copper together')
ok(b.required_money('<a>Some item</a><span>&nbsp;(1)</span>') is None and b.required_money('<span>Required money: </span>') is None, 'not a money row: None')
h4 = page(8921, 'Money', 'Bring it.<table class="icon-list"><tbody><tr><th></th><td><a href="/forever/item=1/x" class="q1">Thing</a><span class="icon-list-quantity-wrapper">&nbsp;(<span class="icon-list-quantity">2</span>)</span></td></tr>'
          '<tr data-icon-list-quantity="1"><th><p>&nbsp;</p></th><td>' + MONEY_TD + '</td></tr></tbody></table><script>x</script>', 'D', '', '', '{"id":8921,"level":60}')
d4 = b.parse(h4, 8921)
ok(d4['r'] == ['Thing (2)', 'Required money: @400000'], 'the requirement rows: the item with its count, the money as @copper with no (1)')

# the record: separators never inside a value, only keys with values
rec = b.record(d)
ok(rec.count(b.RS) == len([k for k in d if k != 'name']) - 1, 'one field per key, separated by RS')
ok('Axe | Of Pipes' in rec and b.RS not in 'Axe | Of Pipes', 'a pipe is kept')
ok(b.record({'d': 'a' + b.RS + 'b'}) == 'da b', 'a separator inside a value becomes a space')
ok(b.lua_str('a"b\\c\nd\x1e') == '"a\\"b\\\\c\\nd\\030"', 'Lua string escaping')

# a build in a temp folder
with tempfile.TemporaryDirectory() as t:
    pages = os.path.join(t, 'pages'); os.makedirs(pages)
    open(os.path.join(pages, 'quest-1050.html'), 'w', encoding='utf-8').write(h)
    open(os.path.join(pages, 'quest-999.html'), 'w', encoding='utf-8').write(h)   # not a chain quest: ignored
    chains = os.path.join(t, 'QuestChains.lua')
    open(chains, 'w').write('x = { { { 1050, "Mythology of the Titans" }, { 1051, "Next" } } }')
    out = os.path.join(t, 'out', 'QuestDetails.lua')
    st = b.build([pages], chains, out)
    ok(st['chain_quests'] == 2 and st['pages'] == 1 and st['records'] == 1, 'build: only chain quests with a saved page')
    src = open(out, encoding='utf-8').read()
    ok('ns.QuestDetailData = {' in src and '[1050] = "' in src and '[999]' not in src, 'the Lua file: one string per quest')
    ok('Questie' not in src, 'no Questie in the data file')

print('%d failed' % fails)
sys.exit(1 if fails else 0)
