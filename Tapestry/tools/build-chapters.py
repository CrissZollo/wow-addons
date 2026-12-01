#!/usr/bin/env python3
"""Generate Tapestry's Quests.lua and Chapters.lua from Questie's data for WoW Forever.

    Tapestry/tools/build-chapters.py "<_forever_>/Interface/AddOns"

It needs Questie and QuestieDB installed in that AddOns folder:
  - QuestieDB_Forever.toc stores every quest as CBOR in its TOC metadata; this script decodes the
    fields Tapestry needs (name, level, races, classes, prerequisites, zone, objective text);
  - QuestieDB/support/Forever/Zones gives each zone's map, name and parent zone, and the dungeons;
  - Questie/Database/Corrections/QuestieQuestBlacklist.lua lists quests that aren't in the game.

Three kinds of chapters come out:
  - stories: hand-picked storylines (STORIES below), walked back from their last quest through the
    prerequisites. To add one, add its last quest and check the printed steps; "exclude" drops
    quests the walk pulls in that don't belong;
  - zones and dungeons: every quest in the zone that a character can do once and isn't optional
    (no repeatable, profession, event or breadcrumb quests), so a whole zone is 100 % doable.
"""
import base64
import re
import struct
import sys
from collections import defaultdict
from pathlib import Path

HERE = Path(__file__).resolve().parent.parent
OUT_QUESTS = HERE / "Quests.lua"
OUT_CHAPTERS = HERE / "Chapters.lua"

# Race bits: 1 Human, 2 Orc, 4 Dwarf, 8 Night Elf, 16 Undead, 32 Tauren, 64 Gnome, 128 Troll.
ALLIANCE, HORDE = 1 | 4 | 8 | 64, 2 | 16 | 32 | 128
STORIES = [
    # key, title, uiMapID for the picture, final quests, options ("races" limits it to those races)
    ("elwynn", "Elwynn Forest", 1429, [91777, 46], {"races": 1}),
    ("dunmorogh", "Dun Morogh", 1426, [291], {"races": 4 | 64}),
    ("teldrassil", "Teldrassil", 1438, [98065], {"races": 8, "exclude": [934]}),
    ("durotar", "Durotar", 1411, [924], {"races": 2 | 128}),
    ("mulgore", "Mulgore", 1412, [776], {"races": 32}),
    ("tirisfal", "Tirisfal Glades", 1420, [411, 98545, 99152], {"races": 16}),
    ("zephras", "Zephras Isle", 2521, [94946, 95349], {}),
    ("darkshore", "Darkshore: The Tower of Althalaxx", 1439, [981], {}),
    ("westfall", "Westfall: The Defias", 1436, [166, 92819], {}),
    ("barrens", "The Barrens", 1413, [873, 3924], {"races": HORDE}),
    ("orgrimmar", "Orgrimmar: Hidden Enemies", 1454, [5730], {}),
    ("silverpine", "Silverpine Forest", 1421, [442], {}),
    ("duskwood", "Duskwood: Morbent Fel", 1431, [55], {}),
    ("stalvan", "Duskwood: The Legend of Stalvan", 1431, [98], {}),
    ("ashenvale", "Ashenvale: Raene's Cleansing", 1440, [1046], {}),
    ("diplomat", "Stormwind: The Missing Diplomat", 1453, [1267], {}),
    ("hillsbrad", "Hillsbrad: Battle of Hillsbrad", 1424, [550], {}),
    ("needles", "Thousand Needles: Final Passage", 1441, [1394], {}),
    ("stranglethorn", "Stranglethorn: Big Game Hunter", 1434, [208], {}),
    ("yenniku", "Stranglethorn: Saving Yenniku", 1434, [592], {}),
    ("arathi", "Arathi Highlands: Trol'kalar", 1417, [646], {"exclude": [638]}),
    ("feralas", "Feralas: Rise of the Silithid", 1444, [4267], {}),
    ("wpl", "Western Plaguelands", 1422, [5237, 5238], {}),
    ("darrowshire", "Eastern Plaguelands: Darrowshire", 1423, [5942], {}),
    ("blasted", "Blasted Lands: Rakh'likh", 1419, [3628], {}),
]

CLASS_MAP = 947  # the whole world's map for the class chapter
# Zones that aren't a quest-by-quest journey: PvP brackets and battlegrounds.
SKIP_AREAS = {16606, 2597, 3277, 3358}
# Names the game uses for quests that were never finished.
UNFINISHED = re.compile(r"<NYI>|<TXT>|DEPRECATED|UNUSED|\[PH\]")


# ------------------------------------------------------------------ QuestieDB decoding
def cbor(b, i=0):
    ib = b[i]
    mt, ai = ib >> 5, ib & 31
    i += 1
    if mt == 7:
        if ai in (20, 21):
            return ai == 21, i
        if ai in (22, 23):
            return None, i
        if ai == 26:
            return struct.unpack(">f", b[i:i + 4])[0], i + 4
        if ai == 27:
            return struct.unpack(">d", b[i:i + 8])[0], i + 8
        raise ValueError(f"CBOR simple {ai}")
    if ai < 24:
        v = ai
    else:
        n = {24: 1, 25: 2, 26: 4, 27: 8}[ai]
        v, i = int.from_bytes(b[i:i + n], "big"), i + n
    if mt == 0:
        return v, i
    if mt == 1:
        return -1 - v, i
    if mt in (2, 3):
        return b[i:i + v].decode("utf-8", "replace"), i + v
    if mt == 4:
        out = []
        for _ in range(v):
            x, i = cbor(b, i)
            out.append(x)
        return out, i
    if mt == 5:
        out = {}
        for _ in range(v):
            k, i = cbor(b, i)
            out[k], i = cbor(b, i)
        return out, i
    if mt == 6:
        return cbor(b, i)
    raise ValueError(f"CBOR major {mt}")


# QuestieDB field numbers (QuestieDB/src/meta/questMeta.lua)
NAME, LEVEL, RACES, CLASSES, OBJECTIVES = 1, 5, 6, 7, 8
PRE_GROUP, PRE_SINGLE, EXCLUSIVE, ZONE, SKILL, NEXT, SPECIAL, BREADCRUMB_FOR = 12, 13, 16, 17, 18, 22, 24, 27


def load_quests(toc):
    rx = re.compile(r"^## X-Quest-(\d+)-(S|\d+): (.*)$")
    quests = {}
    for line in open(toc, encoding="utf-8"):
        m = rx.match(line.rstrip("\r\n"))
        if not m or m[3].startswith("~"):  # "~" = value split into chunks; not needed here
            continue
        try:
            value = cbor(base64.b64decode(m[3]))[0]
        except Exception:
            continue
        q = quests.setdefault(int(m[1]), {})
        if m[2] == "S":
            items = value.items() if isinstance(value, dict) else enumerate(value, 1)
            for k, v in items:
                if k != "p" and v is not None:
                    q[k] = v
        else:
            q[int(m[2])] = value
    return quests


def load_blacklist(path):
    """Quest IDs Questie hides on WoW Forever (it counts as Classic Era there)."""
    era = {"Expansions.Current": "1", "Expansions.Era": "1", "Expansions.Tbc": "2",
           "Expansions.Wotlk": "3", "Expansions.Cata": "4", "Expansions.MoP": "5",
           "HIDE_ON_MAP": "False", "Questie.IsTitanReforged": "False", "Questie.IsChinaRegion": "False",
           "ContentPhases.activePhases.TBC": "1"}
    text = Path(path).read_text(encoding="utf-8")
    out = set()
    for m in re.finditer(r"^\s*\[(\d+)\]\s*=\s*(.+?),?\s*(?:--.*)?$", text, re.M):
        expr = m[2].rstrip(",").strip()
        if "Blacklist" in expr:
            continue
        for k, v in era.items():
            expr = expr.replace(k, v)
        expr = expr.replace("~=", "!=").replace("true", "True").replace("false", "False")
        try:
            if eval(expr, {"__builtins__": {}}, {}):  # noqa: S307 - only numbers and booleans are left
                out.add(int(m[1]))
        except Exception:
            print(f"  (blacklist: couldn't read {m[1]} = {m[2]})")
    return out


def load_zones(support):
    """{area: (uiMapID, name)}, {subzone: parent}, {dungeon area: (name, parent zone)}"""
    maps = {}
    for m in re.finditer(r"\[(\d+)\]\s*=\s*(\d+),\s*--\s*(.+)$",
                         (support / "areaIdToUiMapId.lua").read_text(encoding="utf-8"), re.M):
        name = m[3].strip()
        if "->" not in name:
            maps[int(m[1])] = (int(m[2]), name)
        else:
            maps.setdefault(int(m[1]), (int(m[2]), name.split("->")[-1].strip()))
    parents = {int(a): int(b) for a, b in re.findall(
        r"\[(\d+)\]\s*=\s*(\d+)", (support / "subZoneToParentZone.lua").read_text(encoding="utf-8"))}
    dungeons = {}
    for m in re.finditer(r'\[(\d+)\]\s*=\s*\{"([^"]+)",(nil|\{[^}]*\}),(\d+)',
                         (support / "dungeons.lua").read_text(encoding="utf-8")):
        area, name, alts, parent = int(m[1]), m[2], m[3], int(m[4])
        dungeons[area] = (name, parent)
        for alt in re.findall(r"\d+", alts):
            parents[int(alt)] = area  # a dungeon's own areas count for the dungeon, not the zone outside
    return maps, parents, dungeons


# ------------------------------------------------------------------ chapters
class Data:
    def __init__(self, quests, blacklist):
        self.q = quests
        self.black = blacklist
        self.leads_to = defaultdict(list)
        for i, q in quests.items():
            if q.get(NEXT):
                self.leads_to[q[NEXT]].append(i)

    def races(self, i):
        return self.q[i].get(RACES, 0) & 0xFFFF

    def doable(self, i):
        """In the game, can be done once by someone, and isn't optional."""
        q = self.q.get(i)
        return (q is not None and i not in self.black and not q.get(SPECIAL, 0) & 1 and not q.get(SKILL)
                and not q.get(BREADCRUMB_FOR) and not UNFINISHED.search(q.get(NAME, "")))

    def before(self, i):
        q = self.q[i]
        pre = (q.get(PRE_GROUP) or []) + (q.get(PRE_SINGLE) or [])
        return pre or self.leads_to.get(i, [])

    def story_order(self, members):
        """Prerequisites before the quests that need them, lowest level first, chains kept together."""
        order, placed = [], set()

        def place(i):
            if i in placed or i not in members:
                return
            placed.add(i)
            for p in sorted(self.before(i), key=lambda p: (self.q.get(p, {}).get(LEVEL, 0), p)):
                place(p)
            order.append(i)

        for i in sorted(members, key=lambda i: (self.q[i].get(LEVEL, 0), i)):
            place(i)
        return order

    def merge_alternatives(self, members):
        """Steps: quests only one of which can be done (mutually exclusive, or alternative starts for
        the same races) become one step. Returns {first id: [ids]}."""
        steps = {i: [i] for i in members}
        groups = []
        for i in members:
            q = self.q[i]
            excl = [e for e in (q.get(EXCLUSIVE) or []) if e in steps]
            if excl:
                groups.append([i] + excl)
            alts = q.get(PRE_SINGLE) or ([] if q.get(PRE_GROUP) else self.leads_to.get(i, []))
            alts = [a for a in alts if a in steps]
            if len(alts) > 1:
                by_race = defaultdict(list)
                for a in alts:
                    by_race[self.races(a)].append(a)
                groups += [same for same in by_race.values() if len(same) > 1]
        for g in groups:
            g = [x for x in g if x in steps]
            if len(g) < 2:
                continue
            keep = min(g)
            ids = set()
            for x in g:
                ids.update(steps.pop(x))
            steps[keep] = sorted(ids)
        return steps

    def story(self, finals, exclude, chapter_races):
        members = set()

        def visit(i):
            if i in members or i not in self.q or i in exclude or self.q[i].get(CLASSES):
                return
            if chapter_races and self.races(i) and not self.races(i) & chapter_races:
                return
            members.add(i)
            for p in self.before(i):
                visit(p)

        for f in finals:
            visit(f)
        return self.steps({i for i in members if self.doable(i)})

    def steps(self, members):
        merged = self.merge_alternatives(members)
        return [merged[i] for i in self.story_order(set(merged))]


def lua_str(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n").replace("\r", "") + '"'


def lua_steps(steps):
    return ", ".join(str(s[0]) if len(s) == 1 else "{ " + ", ".join(map(str, s)) + " }" for s in steps)


def main():
    if len(sys.argv) != 2:
        print(__doc__)
        return 1
    addons = Path(sys.argv[1])
    quests = load_quests(addons / "QuestieDB" / "QuestieDB_Forever.toc")
    black = load_blacklist(addons / "Questie" / "Database" / "Corrections" / "QuestieQuestBlacklist.lua")
    maps, parents, dungeons = load_zones(addons / "QuestieDB" / "support" / "Forever" / "Zones")
    print(f"{len(quests)} quests, {len(black)} not in the game, {len(maps)} map areas, {len(dungeons)} dungeons")
    data = Data(quests, black)

    chapters, used = [], set()
    for key, title, mapid, finals, opt in STORIES:
        steps = data.story(finals, set(opt.get("exclude", [])), opt.get("races", 0))
        chapters.append(("story", key, title, mapid, opt.get("races", 0), steps))

    # Zones and dungeons: every doable quest, grouped by its zone (subzones count for their zone).
    by_area = defaultdict(set)
    for i, q in quests.items():
        area = q.get(ZONE, 0)
        if area <= 0 or not data.doable(i):
            continue
        for _ in range(5):
            if area in dungeons or area in maps and area not in parents:
                break
            area = parents.get(area, area)
        by_area[area].add(i)
    for area, members in by_area.items():
        if area in SKIP_AREAS:
            continue
        # WoW Forever has no paintings for most dungeon maps: those fall back to the zone outside.
        fallback = None
        if area in dungeons:
            name, parent = dungeons[area]
            parent = parents.get(parent, parent)
            fallback = maps.get(parent, (None,))[0]
            mapid = maps.get(area, (fallback,))[0]
            kind = "dungeon"
        elif area in maps:
            mapid, name = maps[area]
            kind = "zone"
        else:
            continue
        if not mapid or len(members) < 3:
            continue
        chapters.append((kind, f"{kind}{area}", name, (mapid, fallback), 0, data.steps(members)))

    # Class quests: one chapter; each character sees its own class's.
    members = {i for i, q in quests.items() if q.get(ZONE, 0) < 0 and q.get(CLASSES) and data.doable(i)}
    chapters.append(("class", "class", "Class quests", CLASS_MAP, 0, data.steps(members)))

    for _, _, _, _, _, steps in chapters:
        for s in steps:
            used.update(s)

    # ---- write
    lines = [
        "-- GENERATED by tools/build-chapters.py from Questie's WoW Forever quest data. Don't edit by hand.",
        "-- [quest id] = { name, level, races (0 = all), classes (0 = all), objective }",
        "local _, ns = ...",
        "ns.quests = {",
    ]
    for i in sorted(used):
        q = quests[i]
        objective = " ".join(x for x in (q.get(OBJECTIVES) or []) if isinstance(x, str)).strip()
        lines.append(f"  [{i}] = {{ {lua_str(q.get(NAME, '?'))}, {q.get(LEVEL, 0)}, {data.races(i)}, "
                     f"{q.get(CLASSES, 0) & 0xFFFF}, {lua_str(objective)} }},")
    lines.append("}")
    OUT_QUESTS.write_text("\n".join(lines) + "\n", encoding="utf-8")

    lines = [
        "-- GENERATED by tools/build-chapters.py. Don't edit by hand: change STORIES there and run it again.",
        "-- steps: quest IDs in story order; { a, b } = either one counts.",
        "local _, ns = ...",
        "ns.chapters = {",
    ]
    counts = defaultdict(int)
    for kind, key, title, mapid, races, steps in chapters:
        counts[kind] += 1
        mapid, fallback = mapid if isinstance(mapid, tuple) else (mapid, None)
        extra = f"map2 = {fallback}, " if fallback and fallback != mapid else ""
        lines.append(f"  {{ kind = \"{kind}\", key = {lua_str(key)}, title = {lua_str(title)}, map = {mapid}, "
                     f"{extra}races = {races}, steps = {{ {lua_steps(steps)} }} }},")
        print(f"  {kind:8} {title:40} map {mapid:<5} {fallback or '':<5} {len(steps)} steps")
    lines.append("}")
    OUT_CHAPTERS.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"\n{dict(counts)}; {len(used)} quests -> {OUT_QUESTS.name}, {OUT_CHAPTERS.name}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
