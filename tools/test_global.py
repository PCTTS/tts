"""Offline checks for lua/Global.lua: runs it in real Lua (via lupa) with stand-ins for the TTS API.

Usage:  python -I tools/test_global.py
Checks: the script compiles; onLoad builds well-formed UI XML with unique ids; search finds the right names;
the search panel's result rows get text; spawning creates a figure (or a card in the player's hand) with the
right images; the map picker lists the arenas and puts a board with its flags on the table; statuses arm, stack, replace and clear; the
toolbar's frame, status colour squares and full card lists (who sees them, picking from them); a flag gets its
Capture menu and takes the capturing player's colour. (TTS's own Lua, MoonSharp, has quirks real Lua doesn't — still test in TTS.)
"""
import json, math, re, sys, xml.etree.ElementTree as ET
from pathlib import Path

import lupa
from lupa import LuaRuntime

REPO = Path(__file__).resolve().parent.parent


def board(arena, kind):
    """The published board file (kind: mesh/texture) an arena's map.json names, as the arena index lists it."""
    b = json.loads((REPO / "arenas" / arena / "map.json").read_text(encoding="utf-8"))["board"]
    return f"arenas/{arena}/{b[kind]}"

PRELUDE = r"""
Vector = setmetatable({}, { __call = function(_, x, y, z) return Vector.new(x, y, z) end })
local VM = {}
VM.__index = VM
VM.__add = function(a, b) return Vector.new(a.x + b.x, a.y + b.y, a.z + b.z) end
VM.__sub = function(a, b) return Vector.new(a.x - b.x, a.y - b.y, a.z - b.z) end
VM.__mul = function(a, k) return Vector.new(a.x * k, a.y * k, a.z * k) end
function Vector.new(x, y, z) return setmetatable({ x = x, y = y, z = z }, VM) end
function VM:normalized()
  local m = math.sqrt(self.x ^ 2 + self.y ^ 2 + self.z ^ 2)
  return Vector.new(self.x / m, self.y / m, self.z / m)
end

calls = { attrs = {}, values = {}, spawned = {}, printed = {} }
UI = {
  setCustomAssets = function(a) calls.assets = a end,
  setXml = function(x) calls.xml = x end,
  setAttribute = function(id, k, v) calls.attrs[id .. "." .. k] = v end,
  getAttribute = function(id, k) return calls.attrs[id .. "." .. k] end,
  setValue = function(id, v) calls.values[id] = v end,
}
WebRequest = { get = function(url, cb)
  local text = ROSTER_JSON
  if url:find("cards/", 1, true) then text = CARDS_JSON elseif url:find("data/pokemon", 1, true) then text = STATS_JSON
  elseif url:find("arenas/index", 1, true) then text = ARENAS_JSON end
  cb({ is_error = false, text = text })
end }
JSON = { decode = function(s) return py_json_decode(s) end, encode = function(t) return py_json_encode(t) end }
function print(s) calls.printed[#calls.printed + 1] = s end
function printToAll(s) calls.printed[#calls.printed + 1] = s end
Wait = { frames = function(f) f() end, time = function(f) f() end, stop = function() end }
Player = setmetatable({}, { __index = function(_, c)
  return { color = c, steam_name = c .. "Player", broadcast = function(msg) calls.broadcast = msg end,
    getHandObjects = function() return (handHeld or {})[c] or {} end,
    getPointerPosition = function() return pointerSpot end }
end })
rawset(Player, "Action", { Copy = 0, Cut = 1, Delete = 2, PickUp = 8 })
Color = { fromString = function(c)
  return ({ Red = { r = 0.856, g = 0.1, b = 0.094 }, Blue = { r = 0.118, g = 0.53, b = 1 } })[c] or { r = 1, g = 1, b = 1 }
end }
objects = {}
local guids = 0
function stub(o)
  if not o.guid then guids = guids + 1; o.guid = string.format("g%05d", guids) end
  o.hasTag = o.hasTag or function(tag) for _, t in ipairs(o.tags or {}) do if t == tag then return true end end return false end
  o.getLock = o.getLock or function() return o.locked or false end
  o.getName = o.getName or function() return o.nickname or "" end   -- every real TTS object has a name
  o.getStates = o.getStates or function() return nil end            -- every real TTS object has these
  o.getCustomObject = o.getCustomObject or function() return {} end
  o.getRotation = o.getRotation or function() return Vector(0, 0, 0) end
  o.getScale = o.getScale or function() return o.scale or Vector(1, 1, 1) end
  o.setScale = o.setScale or function(v) o.scale = Vector(v[1], v[2], v[3]) end
  o.destruct = o.destruct or function() o.destroyed = true end
  o.clearContextMenu = o.clearContextMenu or function() end
  o.addContextMenuItem = o.addContextMenuItem or function() end
  o.getSnapPoints = o.getSnapPoints or function() return o.snaps or {} end
  o.setSnapPoints = o.setSnapPoints or function(p) o.snaps = p end
  o.setLock = o.setLock or function(v) o.locked = v end
  o.setRotation = o.setRotation or function(v) o.rot = Vector(v[1] or v.x, v[2] or v.y, v[3] or v.z) end
  o.UI = o.UI or { setXml = function(x) o.uiXml = x end, setAttribute = function() end,
    setCustomAssets = function(a) o.assets = a end, getXml = function() return o.uiXml or "" end }
  o.setDescription = o.setDescription or function(d) o.desc = d end
  o.setColorTint = o.setColorTint or function(c) o.tint = c end
  o.setVectorLines = o.setVectorLines or function(l) o.lines = l end
  o.clearButtons = o.clearButtons or function() o.buttons = {} end
  o.getButtons = o.getButtons or function() return o.buttons or {} end
  o.createButton = o.createButton or function(b) o.buttons = o.buttons or {}; o.buttons[#o.buttons + 1] = b end
  -- its own frame: TTS turns clockwise seen from above for a positive yaw
  local function turned(v, k)
    local a = math.rad(o.getRotation().y) * k
    return v.x * math.cos(a) + v.z * math.sin(a), -v.x * math.sin(a) + v.z * math.cos(a)
  end
  o.positionToWorld = o.positionToWorld or function(v)
    local p = o.getPosition()
    local x, z = turned(v, 1)
    return Vector(p.x + x, p.y + v.y, p.z + z)
  end
  o.positionToLocal = o.positionToLocal or function(v)
    local p = o.getPosition()
    local x, z = turned(Vector(v.x - p.x, 0, v.z - p.z), -1)
    return Vector(x, v.y - p.y, z)
  end
  objects[#objects + 1] = o
  return o
end
function getObjectFromGUID(g)
  for _, o in ipairs(objects) do if o.guid == g and not o.destroyed then return o end end
end
-- team stands: near (south) at z = -26.4 facing the near player, far (north) turned 180 degrees
local function makeStand(z, yaw)
  local s = { tags = { "Stand" }, type = "Generic", locked = true, snaps = {} }
  s.getSnapPoints = function() return s.snaps end
  s.setSnapPoints = function(p) s.snaps = p end
  s.getCustomObject = function() return { mesh = "https://pctts.github.io/tts/props/stand-v2.obj" } end
  s.UI = { setXml = function(x) s.uiXml = x end, getXml = function() return s.uiXml or "" end }
  s.getPosition = function() return Vector(0, 0.961, z) end
  s.getRotation = function() return Vector(0, yaw, 0) end
  s.positionToWorld = function(v)
    if yaw == 0 then return Vector(v.x, 0.961 + v.y, z + v.z) end
    return Vector(-v.x, 0.961 + v.y, z - v.z)
  end
  s.positionToLocal = function(v)
    if yaw == 0 then return Vector(v.x, v.y - 0.961, v.z - z) end
    return Vector(-v.x, v.y - 0.961, z - v.z)
  end
  return stub(s)
end
southStand, northStand = makeStand(-26.4, 0), makeStand(26.4, 180)
function spawnObjectData(t)
  calls.spawned[#calls.spawned + 1] = t
  local kind = t.data.Name == "CardCustom" and "Card" or ((t.data.Name == "Figurine_Custom" or (t.data.CustomMesh and t.data.CustomMesh.TypeIndex == 1)) and "Figurine" or "Generic")
  local cm = t.data.CustomMesh
  return stub({ tags = t.data.Tags, type = kind, memo = t.data.Memo, name = t.data.Name, locked = t.data.Locked,
    getName = function() return t.data.Nickname end,
    getPosition = function()   -- always a Vector in TTS, whatever it was spawned with
      local p = t.position or {}
      return p.x and p or Vector(p[1] or 0, p[2] or 0, p[3] or 0)
    end,
    setPosition = function(v) t.position = Vector(v[1] or v.x, v[2] or v.y, v[3] or v.z) end,
    getRotation = function()
      local r = t.rotation or {}
      return r.x and r or Vector(r[1] or 0, r[2] or 0, r[3] or 0)
    end,
    setRotation = function(v) t.rotation = Vector(v[1] or v.x, v[2] or v.y, v[3] or v.z) end,
    getCustomObject = function() return cm and { mesh = cm.MeshURL, diffuse = cm.DiffuseURL } or {} end })
end

-- the 3D board on the table (Pugilis)
board = { type = "Generic", locked = true, tags = { "Board3D" }, getName = function() return "Pugilis" end,
  getPosition = function() return Vector(0.01, 0.961, -0.01) end }
stub(board)
Tables = { getCustomURL = function() return calls.tableURL or "https://example.com/old-table.jpg" end,
  setCustomURL = function(u) calls.tableURL = u end }
function getAllObjects()
  local live = {}
  for _, o in ipairs(objects) do if not o.destroyed then live[#live + 1] = o end end
  return live
end
"""


def main():
    lua = LuaRuntime(unpack_returned_tuples=True)

    def to_lua(v):
        if isinstance(v, dict):
            return lua.table_from({k: to_lua(x) for k, x in v.items()})
        if isinstance(v, list):
            return lua.table_from([to_lua(x) for x in v])
        return v

    def from_lua(v):
        if lupa.lua_type(v) == "table":
            keys = list(v.keys())
            if keys and all(isinstance(k, int) for k in keys) and sorted(keys) == list(range(1, len(keys) + 1)):
                return [from_lua(v[k]) for k in sorted(keys)]
            return {str(k): from_lua(v[k]) for k in keys}
        return v

    g = lua.globals()
    g.py_json_decode = lambda s: to_lua(json.loads(s)) if s else None
    g.py_json_encode = lambda t: json.dumps(from_lua(t))
    g.ROSTER_JSON = (REPO / "figures" / "index.txt").read_text(encoding="utf-8")
    g.CARDS_JSON = (REPO / "cards" / "index.txt").read_text(encoding="utf-8")
    g.STATS_JSON = (REPO / "data" / "pokemon.txt").read_text(encoding="utf-8")
    g.ARENAS_JSON = (REPO / "arenas" / "index.txt").read_text(encoding="utf-8")
    lua.execute(PRELUDE)

    src = (REPO / "lua" / "Global.lua").read_text(encoding="utf-8")
    # TTS runs Lua 5.2 (MoonSharp); lupa runs 5.5, which also accepts newer syntax. Flag 5.3+ operators.
    code = re.sub(r"--\[(=*)\[.*?\]\1\]|\[(=*)\[.*?\]\2\]", "", src, flags=re.S)   # long comments/strings
    code = re.sub(r"--[^\n]*|\"(?:\\.|[^\"\\\n])*\"|'(?:\\.|[^'\\\n])*'", "", code)  # comments, strings
    newer = [op for op in ("//", "<<", ">>", " & ", " | ", " ~ ") if op in code]
    assert not newer, f"Lua 5.3+ operators TTS can't run: {newer}"
    res = g.load(src, "Global.lua")  # a function, or (nil, error message)
    fn = res[0] if isinstance(res, tuple) else res
    assert fn, f"syntax error: {res[1]}"
    fn()
    # the table as the base save holds it (the script doesn't make these): each team stand's 9 pedestals and card
    # snap points, the spectator stand with its 6, and the turn token on 1 (Pugilis is on the table: 15 turns)
    lua.execute(r"""
      for _, stand in ipairs({ southStand, northStand }) do
        stand.memo = JSON.encode({ slots = 9 })
        stand.setSnapPoints(standSnapPoints(9))
        for _, x in ipairs(SLOTS[9]) do
          spawnPedestal(stand.positionToWorld(Vector(x, STAND.pedestal.y, STAND.pedestal.z)), stand.getRotation().y)
        end
      end
      local c = SPECTATORS.pos
      spawnObjectData({
        data = { Name = "Custom_Model", Nickname = "Spectator stand", Tags = { "SpectatorStand" }, Locked = true,
          Memo = JSON.encode({ turns = 15 }),
          CustomMesh = { MeshURL = BASE_URL .. "props/spectators-v3.obj", DiffuseURL = BASE_URL .. "props/spectators-v3.jpg" } },
        position = c, rotation = { 0, SPECTATORS.yaw, 0 } })
      for _, k in ipairs({ -1, 1 }) do
        for _, z in ipairs(SPECTATORS.z) do
          spawnPedestal(Vector(c[1] + SPECTATORS.seatX, c[2] + SPECTATORS.top, c[3] + k * z), k < 0 and 0 or 180, true,
            JSON.encode({ spect = true }))
        end
      end
      setTurnTrack(15)
    """)
    g.onLoad("")
    calls = g.calls
    failures = []

    def check(ok, what):
        print(("ok    " if ok else "FAIL  ") + what)
        if not ok:
            failures.append(what)

    def backdrop(spawned, image):
        """The arena's surroundings went onto one locked backdrop panel showing `image`, and only one is on the table."""
        bd = [x for x in spawned if x.data.Tags and x.data.Tags[1] == "ArenaBackdrop"]
        live = [o for o in g.getAllObjects().values() if o.hasTag("ArenaBackdrop")]
        return (len(bd) == 1 and bd[0].data.Locked and bd[0].data.CustomMesh.DiffuseURL.endswith(image)
                and bd[0].data.CustomMesh.MeshURL.endswith("props/backdrop-v1.obj") and len(live) == 1)

    # UI: well-formed XML, unique ids, icons registered
    xml = calls.xml
    try:
        root = ET.fromstring("<root>" + xml + "</root>")
        ids = [e.get("id") for e in root.iter() if e.get("id")]
        check(len(ids) == len(set(ids)), f"UI XML parses; {len(ids)} ids, all unique")
        check("tooltip" not in xml and "tooltip" not in (REPO / "lua" / "Global.lua").read_text(encoding="utf-8"),
              "no hover text on any button (toolbar or pieces)")
        bar = next(e for e in root.iter() if e.get("id") == "toolbar")
        check((bar.get("width"), bar.get("height"), bar.get("offsetXY")) == ("38", "434", "0 8"),
              f"toolbar is 38 x 434: eleven icons under a 16-tall strip, raised by half the strip so the icons stay put "
              f"({bar.get('width')} x {bar.get('height')}, {bar.get('offsetXY')})")
        hide = next(e for e in bar if e.get("id") == "barHide")
        tab = next(e for e in root.iter() if e.get("id") == "barTab")
        first = next(e for e in bar if e.get("id") == "tool_dex")
        check(hide.get("onClick") == "barCollapse" and hide.get("height") == "16" and hide.get("width") == "38"
              and first.get("offsetXY") == "0 -19",
              "the strip across the toolbar's top tucks it away; the first icon sits just under it")
        check(tab.get("onClick") == "barExpand" and tab.get("active") == "false" and tab.get("rectAlignment") == "MiddleRight"
              and tab.get("offsetXY") == "0 213" and (tab.get("width"), tab.get("height")) == ("30", "24")
              and tab not in list(bar),
              "the tab that brings it back sits at the screen's edge with its top where the bar's was, outside the bar, "
              "hidden at first")
        hud = next(e for e in root.iter() if e.get("id") == "hud")
        check(hud.get("rectAlignment") == "UpperRight" and hud.get("height") == "66.667%" and bar in list(hud),
              "the toolbar sits in a frame over the top two-thirds of the screen (so a third of the way down)")
        dock = next(e for e in root.iter() if e.get("id") == "dock")
        panels = [e for e in dock if (e.get("id") or "").endswith("_White")]
        check(len(panels) == 7 and all(e.get("rectAlignment") == "UpperRight" and not e.get("pivot") for e in panels)
              and dock.get("height") == "434" and dock.get("offsetXY") == "-42 8" and dock in list(hud),
              "White's seven panels hang from the top of a dock the toolbar's height (so their top stays put)")
        check(not any((e.get("id") or "").startswith(("paste_", "tool_paste")) for e in root.iter()),
              "no paste tool or panel of its own")
        dexp = next(e for e in root.iter() if e.get("id") == "dex_White")
        kids = list(dexp)
        ids_ = [k.get("id") or (k[0].get("id") if len(k) else None) or k.tag for k in kids]
        rows = [e for e in dexp.iter("Text") if (e.get("id") or "").startswith("pasteRow_White_")]
        box = next(e for e in dexp.iter() if e.get("id") == "pasteIn_White")
        check(dexp.get("visibility") == "White" and box.get("lineType") == "MultiLineNewline"
              and box.get("onValueChanged") == "pasteChanged" and box.get("characterLimit") == "0"
              and ids_.index("dexIn_White") < ids_.index("dexRes_White_8") < ids_.index("pasteIn_White")
              < ids_.index("pasteRow_White_1") < ids_.index("pasteRow_White_9") < ids_.index("pasteSpawn_White") == len(kids) - 2
              and [b.get("onClick") for b in kids[-2]] == ["pasteSpawn", "pasteClear"]
              and len(rows) == 9 and all(r.get("active") == "false" for r in rows)
              and int(dexp.get("height")) == 86 + g.PASTE_EXTRA,
              f"the Pokéball's panel (White's only): the search and its results, then the paste box, 9 hidden preview "
              f"rows, and Spawn and Clear at the bottom ({ids_[:2]}…{ids_[-3:]})")
        lists = {k: next(e for e in root.iter() if e.get("id") == k + "List") for k in ("items", "skills")}
        counts = {k: len([b for b in v.iter("Button")]) for k, v in lists.items()}
        check(counts == {"items": 248, "skills": 67}, f"scrolling lists hold every item and warrior skill ({counts})")
        body = next(e for e in root.iter() if e.get("id") == "skillsListBody")
        cover = next((e for e in root.iter() if e.get("id") == "skillsListCover"), None)
        check(cover is not None and cover.get("height") == "20", "each list has a cover strip over its sideways scrollbar")
        check((body.get("height"), body.get("padding")) == (str(67 * 32 - 4), "0 20 0 0"),
              f"a list's body is as tall as its rows, with room for the scrollbar ({body.get('height')}, {body.get('padding')})")
        dflt = next(e for e in root.iter("Defaults"))
        drow = next(e for e in dflt if e.get("class") == "row")
        dbox = next(e for e in dflt if e.get("class") == "search")
        pbox = next(e for e in root.iter() if e.get("id") == "pasteIn_White")
        check((drow.get("colors"), drow.get("textColor")) == (g.ROW_COLORS, g.ROW_TEXT) == ("#30363B|#3E464C|#4B555C|#30363B", "#DCE1E5")
              and (dbox.get("colors"), dbox.get("textColor")) == (g.BOX_COLORS, g.BOX_TEXT)
              and (pbox.get("colors"), pbox.get("textColor")) == (g.BOX_COLORS, g.BOX_TEXT)
              and "#E4E4E4" not in xml,
              "every panel's rows are dark buttons with light text and its text boxes dark (no light grey rows left)")
        hint_rows = list(g.parseTeamList(g.PASTE_HINT).values())
        check(pbox.get("placeholder") == g.PASTE_HINT and g.PASTE_HINT.startswith("Paste a team list...") and len(hint_rows) == 3
              and all(r.dex and len(list(r.bad.values())) == 0 for r in hint_rows)
              and [r.dex for r in hint_rows] == ["Gengar", "Garchomp", "Blastoise"]
              and (hint_rows[0]["items"], hint_rows[0].abilities, hint_rows[0].skills) == ("Focus Sash", "Levitate", "Adrenaline")
              and g.PASTE_HINT.split(chr(10))[1] == "e.g.," and "skills" not in dict(hint_rows[1])
              and all(len(line) <= 44 for line in g.PASTE_HINT.split(chr(10))),
              "the empty paste box shows what it is for and, under 'e.g.,', an example team that itself reads as three "
              "Pokémon with real cards (each on one line: Pokémon | Item | Ability | Warrior Skill)")
        sb = next(e for e in root.iter() if e.get("id") == "statusRes_White_burn")
        sp = next(e for e in root.iter() if e.get("id") == "status_White")
        check(sb.get("colors").startswith("#FF4421|") and sb.get("textColor") == "#FFFFFF" and sb.get("text") == "Burned"
              and len(list(sp.iter("Button"))) == 1 + 8 + 1
              and [len(list(h.iter("Button"))) for h in sp.iter("HorizontalLayout")] == [1, 2, 2, 2, 2]
              and not any((e.get("id") or "").startswith("statusSwatch") for e in root.iter())
              and next(e for e in root.iter() if e.get("id") == "statusRes_White_toxic").get("colors").startswith("#733B6B|")
              and next(e for e in root.iter() if e.get("id") == "statusRes_White_poison").get("colors").startswith(g.TYPE_COLORS.Poison + "|")
              and g.STATUS_BY_KEY.toxic.color == "#733B6B" and g.STATUS_BY_KEY.poison.color == g.TYPE_COLORS.Poison,
              "the status panel is the eight statuses two to a row, each a button in its type's colour (Burned: Fire "
              "#FF4421, white text; Badly poisoned a darker purple than Poisoned), then Clear")
    except ET.ParseError as e:
        check(False, f"UI XML parses ({e})")
    check(len(list(calls.assets.values())) == 11, "eleven toolbar icons registered")
    order = re.findall(r'<Button id="tool_(\w+)"', xml)
    check(order == ["dex", "items", "abilities", "skills", "status", "weather", "calc", "db", "maps", "hide", "flip"]
          and list(g.CARD_KINDS.values()) == ["items", "abilities", "skills"],
          f"the toolbar follows the stand's rows: items, abilities, then warrior skills (the bottom row) ({order})")
    check(not [e for e in root.iter() if (e.get("id") or "").startswith(("hide_", "flip_"))],
          "the hidden-zone and turn-round tools have no panel: their icons just act")
    check(len(g.catalog.dex.list) == 704, "roster downloaded (704 names)")
    check(len(g.catalog["items"].list) == 248 and len(g.catalog.skills.list) == 67 and len(g.catalog.abilities.list) == 418,
          "cards downloaded (248 items, 67 warrior skills, 418 abilities)")
    check('class="hint"' not in xml and "Msg_" not in xml, "the panels have no hint lines")
    maps_panel = xml[xml.index('id="maps_White"'):xml.index('</VerticalLayout>', xml.index('id="maps_White"'))]
    check('onClick="closePanel"' in maps_panel, "the map panel has an X to close it")
    check(g.onChat is None, "no chat commands")

    # search
    names, _ = g.searchRoster("gard", 8)
    names = list(names.values())
    check(names[:2] == ["Gardevoir", "Gardevoir Mega"] and "Zygarde 10%" in names, f"'gard' -> {names}")
    names = list(g.searchRoster("mega z", 8)[0].values())
    check(set(names) == {"Absol Mega Z", "Garchomp Mega Z", "Lucario Mega Z"}, f"'mega z' -> {names}")

    # panel rows get text
    player = lua.table_from({"color": "White"})
    g.searchChanged(player, "char", "dexIn_White")
    check(calls.attrs["dexRes_White_1.text"] == "Charizard" and calls.attrs["dexRes_White_1.active"] == "true",
          "search panel row 1 shows 'Charizard'")
    check(calls.attrs["dexRes_White_8.active"] == "false", "unused rows hidden")

    # on load: the saved table's team stands (9 pedestals each) get their card snap points, the spectator stand (with
    # its 6) its turn track for the arena on the table (Pugilis: 15 turns), the token on 1
    lua.execute(r"""
      function pedsOf(stand)
        local xs = {}
        for _, p in ipairs(standPedestals(stand)) do xs[#xs + 1] = p.x end
        return xs
      end
      function tagged(tag)
        local out = {}
        for _, o in ipairs(getAllObjects()) do if o.hasTag(tag) then out[#out + 1] = o end end
        return out
      end
    """)
    sx, nx = list(g.pedsOf(g.southStand).values()), list(g.pedsOf(g.northStand).values())
    nine = [-18.8, -14.1, -9.4, -4.7, 0, 4.7, 9.4, 14.1, 18.8]
    check(all(abs(a - b) < 1e-6 for a, b in zip(sx, nine)) and len(sx) == 9 and len(nx) == 9
          and json.loads(g.southStand.memo)["slots"] == 9 and len(g.southStand.snaps) == 27,
          "each team stand's 9 pedestals are found in their slots, and on load it has its 27 card snap points")
    spect = list(g.tagged("SpectatorStand").values())
    seats = sorted((round(p.getPosition().x, 3), round(p.getPosition().z, 3)) for p in g.tagged("Pedestal").values()
                   if json.loads(p.memo or "{}").get("spect"))
    check(len(spect) == 1 and spect[0].getPosition().x == 37.0 and spect[0].getRotation().y == 180
          and spect[0].getCustomObject().mesh.endswith("props/spectators-v3.obj")
          and seats == [(37.1, z) for z in (-12.5, -7.5, -2.5, 2.5, 7.5, 12.5)]
          and all(abs(p.getPosition().y - (0.961 + 2.6)) < 1e-9 for p in g.tagged("Pedestal").values()),
          "the spectator stand at the right end, as tall as the team stands, turned so its turn track faces the board, "
          "with 6 evenly spaced pedestals along its middle, 3 on each half")
    token = list(g.tagged("TurnToken").values())
    sp = spect[0]
    gold = ET.fromstring(sp.uiXml)
    check(json.loads(sp.memo)["turns"] == 15 and gold.get("position") == "270 1400 -261"
          and gold.get("color") == "#E8C462" and gold.find("Text").text == "15" and gold.find("Text").get("rotation") == "0 0 90"
          and len(token) == 1
          and abs(token[0].getPosition().z - 14) < 1e-9 and abs(token[0].getPosition().x - 34.3) < 1e-9
          and abs(token[0].getPosition().y - (0.961 + 2.6 + 0.1)) < 1e-9 and token[0].getRotation().y == 0,
          "the stand's turn track (slots 1-15 along its board side) shows Pugilis's last turn (15) in gold; the token "
          "starts on 1 at the far end (the left, seen from the board)")
    lua.execute("calls.spawned = {}")

    # spawning
    g.searchPick(player, "-1", "dexRes_White_1")
    spawned = calls.spawned[1]
    check(spawned is not None and list(spawned.data.Tags.values()) == ["Pokemon", "Hideable"],
          "a Pokemon is spawned with two tags: Pokemon, and the one the hidden zones over the board look for")
    check(spawned is not None and spawned.data.Nickname == "Charizard" and spawned.data.Name == "Custom_Model"
          and spawned.data.CustomMesh.MeshURL.endswith("models/standee-v1.obj")
          and spawned.data.CustomMesh.ColliderURL.endswith("models/standee-collider-v1.obj")
          and spawned.data.CustomMesh.DiffuseURL.endswith("standees/v3/charizard.webp") and spawned.data.CustomMesh.TypeIndex == 1,
          "clicking row 1 spawns Charizard as a standee (art on an arrowed base)")
    memo = json.loads(spawned.data.Memo)
    want = json.loads((REPO / "data" / "pokemon.json").read_text(encoding="utf-8"))["Charizard"]["hp"]
    check(memo.get("hp") == want and memo.get("maxHp") == want, f"it starts at full HP ({memo})")
    check(memo.get("owner") == "White", "it belongs to White (who spawned it)")
    check(abs(spawned.position.x - (-18.8)) < 0.01 and abs(spawned.position.z - (-28.0)) < 0.01,
          f"White's Pokemon goes on the first pedestal of the near stand ({spawned.position.x:.2f}, {spawned.position.z:.2f})")

    # maps: the arenas from arenas/index.json; picking one puts its board, snap points and pieces on the table
    got = [(m.name, bool(m.current)) for m in g.mapList().values()]
    check(got == [("Avia", False), ("Chrysalia", False), ("Fontaine", False), ("Greenleaf", False), ("Illusio", False), ("Ingis", False),
                  ("Nixtorm", False), ("Pugilis", True), ("Spectra", False), ("Terrera Mountain", False), ("Valora", False),
                  ("Violight", False), ("Viperia", False), ("Yaksha", False)],
          f"map list shows the fourteen arenas, Pugilis on the table ({got})")

    def row(name):   # the map panel's row for an arena (alphabetical)
        return f"mapRes_White_{[m.name for m in g.mapList().values()].index(name) + 1}"
    g.toolClick(player, "-1", "tool_maps")
    check(calls.attrs["maps_White.active"] == "true" and calls.attrs["dex_White.active"] == "false"
          and calls.attrs[row("Pugilis") + ".text"] == "Pugilis" and calls.attrs[row("Pugilis") + ".colors"].startswith("#8DB8F7"),
          "map button opens the map panel (and closes the search panel); the map on the table is highlighted, no label")
    n = len(calls.spawned)
    g.mapPick(player, "-1", row("Pugilis"))
    check(len(calls.spawned) == n, "picking the arena that's already on the table does nothing")
    lua.execute("board.destroyed = true")
    g.refreshMaps("White")
    g.mapPick(player, "-1", row("Pugilis"))
    new = [calls.spawned[i] for i in range(n + 1, len(calls.spawned) + 1)]
    brd = new[0].data if new else None
    flags = [s for s in new[1:] if s.data.Tags[1] == "Flag"]
    check(brd is not None and brd.Nickname == "Pugilis" and brd.Tags[1] == "Board3D" and brd.Locked
          and brd.CustomMesh.MeshURL.endswith(board("pugilis", "mesh")) and brd.CustomMesh.ColliderURL == brd.CustomMesh.MeshURL
          and brd.CustomMesh.DiffuseURL.endswith(board("pugilis", "texture")) and not brd.CustomMesh.Convex,
          "picking Pugilis puts its 3D board on the table (its own mesh as collider)")
    check(len(flags) == 4 and backdrop(new, "misc/pugilis-dirt-v1.jpg") and calls.tableURL is None,
          "with its 4 flags and its surroundings on the backdrop panel (the table itself untouched)")

    # Illusio: floating islands with 6 flags, 6 portals in their starting colours, 6 bridges that start dropped
    n = len(calls.spawned)
    g.refreshMaps("White")
    g.mapPick(player, "-1", row("Illusio"))
    new = [calls.spawned[i] for i in range(n + 1, len(calls.spawned) + 1)]
    kinds = [s.data.Tags[1] for s in new if s.data.Tags[1] != "TurnToken"]
    check(kinds[0] == "Board3D" and new[0].data.CustomMesh.MeshURL.endswith(board("illusio", "mesh"))
          and kinds.count("Flag") == 6 and kinds.count("Portal") == 6 and kinds.count("Bridge") == 6
          and backdrop(new, "misc/sky-placeholder-v1.jpg"),
          "picking Illusio: its board, 6 flags, 6 portals, 6 bridges and the sky under the table")
    portals = [s for s in new if s.data.Tags[1] == "Portal"]
    pairs = sorted(json.loads(p.data.Memo)["pair"] for p in portals)
    tints = {json.loads(p.data.Memo)["pair"]: round(p.data.ColorDiffuse.g, 3) for p in portals}
    check(pairs == [1, 1, 2, 2, 3, 3] and len(set(tints.values())) == 3, "the portals start in three pairs, one colour each")
    br = [s for s in new if s.data.Tags[1] == "Bridge"]
    st = [json.loads(b.data.Memo) for b in br]
    check(all(not s["up"] and abs(b.position.y - (s["y"] - 1.6)) < 1e-6 and abs(s["y"] - (0.961 + 3.3147)) < 0.01
              for b, s in zip(br, st)) and sorted(s["tiles"] for s in st) == [1, 1, 2, 2, 2, 2],
          "the bridges (two 1-tile, four 2-tile) start dropped 1.6 below the islands")

    # Ingis: its board with the rock coordinates, three capture zone frames (neutral), the volcanic table
    n = len(calls.spawned)
    g.refreshMaps("White")
    g.mapPick(player, "-1", row("Ingis"))
    new = [calls.spawned[i] for i in range(n + 1, len(calls.spawned) + 1)]
    kinds = [s.data.Tags[1] for s in new if s.data.Tags[1] != "TurnToken"]
    zones = [s for s in new if s.data.Tags[1] == "Zone"]
    check(kinds[0] == "Board3D" and new[0].data.CustomMesh.MeshURL.endswith(board("ingis", "mesh"))
          and len(zones) == 3 and len(kinds) == 5 and all(abs(z.data.ColorDiffuse.r - 0.6) < 1e-6 for z in zones)
          and backdrop(new, "misc/volcano-placeholder-v1.jpg"),
          "picking Ingis: its board, 3 neutral capture zone frames and the volcanic table")
    idx = json.loads((REPO / "arenas" / "index.json").read_text(encoding="utf-8"))["Ingis"]
    lava = [p for p in idx["snaps"] if abs(p[1] - (0.415 - 0.1 + 0.02)) < 0.01]
    high = [p for p in idx["snaps"] if abs(p[1] - (0.415 + 0.968 + 0.02)) < 0.01]
    check(len(idx["snaps"]) == 256 and len(lava) == 44 and len(high) == 52,
          f"a snap point on all 256 tiles: 52 on the ridge, 44 on the (slightly sunken) lava ({len(high)}, {len(lava)})")

    # Viperia: 16 x 15, its 3 flags, no snap points on the walls, the jungle table
    n = len(calls.spawned)
    g.refreshMaps("White")
    g.mapPick(player, "-1", row("Viperia"))
    new = [calls.spawned[i] for i in range(n + 1, len(calls.spawned) + 1)]
    kinds = [s.data.Tags[1] for s in new if s.data.Tags[1] != "TurnToken"]
    vmap = json.loads((REPO / "arenas" / "viperia" / "map.json").read_text(encoding="utf-8"))
    walls = sum(row.count("#") for row in vmap["grid"])
    vidx = json.loads((REPO / "arenas" / "index.json").read_text(encoding="utf-8"))["Viperia"]
    check(kinds[0] == "Board3D" and new[0].data.CustomMesh.MeshURL.endswith(board("viperia", "mesh"))
          and kinds.count("Flag") == 3 and len(kinds) == 5 and len(vidx["snaps"]) == 16 * 15 - walls
          and backdrop(new, "misc/jungle-placeholder-v1.jpg"),
          f"picking Viperia: its board, 3 flags, snap points on all {16 * 15 - walls} tiles but the {walls} walls, the jungle table")
    sp = g.tagged("SpectatorStand")[1]
    tok = list(g.tagged("TurnToken").values())
    check(not [x for x in new if x.data.Tags[1] in ("TurnToken", "SpectatorStand")]
          and json.loads(sp.memo)["turns"] == 10 and ET.fromstring(sp.uiXml).get("position") == "270 400 -261"
          and ET.fromstring(sp.uiXml).find("Text").text == "10"
          and len(tok) == 1 and abs(tok[0].getPosition().z - 14) < 1e-9 and abs(tok[0].getPosition().x - 34.3) < 1e-9,
          "a new map tints its own last turn (Viperia: 10) and puts the token back on 1")

    # Violight: 4 capture zone frames round the spire, no snap points on the spire, the steel table
    n = len(calls.spawned)
    g.refreshMaps("White")
    g.mapPick(player, "-1", row("Violight"))
    new = [calls.spawned[i] for i in range(n + 1, len(calls.spawned) + 1)]
    kinds = [s.data.Tags[1] for s in new if s.data.Tags[1] != "TurnToken"]
    lidx = json.loads((REPO / "arenas" / "index.json").read_text(encoding="utf-8"))["Violight"]
    check(kinds[0] == "Board3D" and new[0].data.CustomMesh.MeshURL.endswith(board("violight", "mesh"))
          and kinds.count("Zone") == 4 and len(kinds) == 6 and len(lidx["snaps"]) == 256 - 4
          and backdrop(new, "misc/violight-placeholder-v1.jpg"),
          "picking Violight: its board, 4 zone frames, snap points on every tile but the 4 of the spire, the steel table")

    # Chrysalia: its board, 3 capture zone frames and 2 traps
    n = len(calls.spawned)
    g.refreshMaps("White")
    g.mapPick(player, "-1", row("Chrysalia"))
    new = [calls.spawned[i] for i in range(n + 1, len(calls.spawned) + 1)]
    kinds = [s.data.Tags[1] for s in new if s.data.Tags[1] != "TurnToken"]
    check(kinds[0] == "Board3D" and new[0].data.CustomMesh.MeshURL.endswith(board("chrysalia", "mesh"))
          and kinds.count("Zone") == 3 and kinds.count("Trap") == 2 and len(kinds) == 7   # + the backdrop
          and backdrop(new, "misc/mulch-placeholder-v2.jpg"),
          "picking Chrysalia: its board, 3 zone frames, 2 traps (no ball bag), the mulch table")
    lua.execute(r"""
      trapObj = { tags = { "Trap", "ArenaPiece" }, menu = {} }
      trapObj.hasTag = function(t) return t == "Trap" or t == "ArenaPiece" end
      trapObj.clearContextMenu = function() trapObj.menu = {} end
      trapObj.addContextMenuItem = function(label, fn) trapObj.menu[#trapObj.menu + 1] = { label = label, fn = fn } end
      trapObj.setDescription = function(d) trapObj.desc = d end
      trapObj.destruct = function() trapObj.gone = true end
      onObjectSpawn(trapObj)
    """)
    tr = g.trapObj
    np_ = len(list(calls.printed.values()))
    tr.menu[1].fn("Red")
    check(tr.menu[1].label == "Spring trap" and tr.gone and len(list(calls.printed.values())) == np_,
          "right-click > Spring trap removes the trap, without a chat message")

    # Yaksha: a big 4x4 capture zone and two 2x2 ones, 6 tree tiles and 14 gift boxes that players move (not locked)
    n = len(calls.spawned)
    g.refreshMaps("White")
    g.mapPick(player, "-1", row("Yaksha"))
    new = [calls.spawned[i] for i in range(n + 1, len(calls.spawned) + 1)]
    kinds = [s.data.Tags[1] for s in new if s.data.Tags[1] != "TurnToken"]
    zones = [s for s in new if s.data.Tags[1] == "Zone"]
    free =[s for s in new if s.data.Tags[1] in ("Tree", "Gift")]
    check(kinds[0] == "Board3D" and new[0].data.CustomMesh.MeshURL.endswith(board("yaksha", "mesh"))
          and len(zones) == 3 and sum(z.data.CustomMesh.MeshURL.endswith("zoneframe4-raised60-v1.obj") for z in zones) == 1
          and kinds.count("Tree") == 6 and kinds.count("Gift") == 14 and all(not s.data.Locked for s in free)
          and all(s.data.Locked for s in new if s.data.Tags[1] in ("Board3D", "Zone")),
          "picking Yaksha: its board, a 4x4 (raised: drawn in on its flat top) and two 2x2 zone frames, 6 trees and 14 gifts that players can move")

    # Spectra: its board, 14 statues that players move (not locked), 4 flags, no snap points on the crypts
    n = len(calls.spawned)
    g.refreshMaps("White")
    g.mapPick(player, "-1", row("Spectra"))
    new = [calls.spawned[i] for i in range(n + 1, len(calls.spawned) + 1)]
    kinds = [s.data.Tags[1] for s in new if s.data.Tags[1] != "TurnToken"]
    statues = [s for s in new if s.data.Tags[1] == "Statue"]
    sidx = json.loads((REPO / "arenas" / "index.json").read_text(encoding="utf-8"))["Spectra"]
    check(kinds[0] == "Board3D" and new[0].data.CustomMesh.MeshURL.endswith(board("spectra", "mesh"))
          and len(statues) == 14 and all(not s.data.Locked for s in statues) and kinds.count("Flag") == 4
          and len(sidx["snaps"]) == 256 - 53 and backdrop(new, "misc/graveyard-placeholder-v1.jpg"),
          "picking Spectra: its board, 14 statues players can move, 4 flags, snap points on all but the 53 crypt tiles, the graveyard table")

    # Fontaine: its river's water on every river tile, 8 gates (posts and sluice block) starting open, 4 fountains
    n = len(calls.spawned)
    g.refreshMaps("White")
    g.mapPick(player, "-1", row("Fontaine"))
    new = [calls.spawned[i] for i in range(n + 1, len(calls.spawned) + 1)]
    kinds = [s.data.Tags[1] for s in new if s.data.Tags[1] != "TurnToken"]
    fidx = json.loads((REPO / "arenas" / "index.json").read_text(encoding="utf-8"))["Fontaine"]
    gates = [s for s in new if s.data.Tags[1] == "Gate"]
    check(kinds[0] == "Board3D" and new[0].data.CustomMesh.MeshURL.endswith(board("fontaine", "mesh"))
          and kinds.count("Water") == 56 and kinds.count("GateFrame") == 8 and kinds.count("Gate") == 8
          and kinds.count("Fountain") == 4 and kinds.count("Zone") == 3 and len(fidx["snaps"]) == 256 - 4
          and all(json.loads(s.data.Memo)["open"] for s in gates) and backdrop(new, "misc/valley-placeholder-v1.jpg"),
          "picking Fontaine: its board, the river's water, 8 gates (open), 4 fountains, 3 zones, the valley table")
    check(abs((json.loads(gates[0].data.Memo)["y"] - gates[0].position.y) - 1.16) < 1e-6,
          "an open gate's sluice block starts sunk into the river bed")

    # gates drain the river past them: an edge gate its whole branch (with its quarter of the middle), an inner
    # gate the part past it
    lua.execute(r"""
      for _, o in ipairs(objects) do if o.hasTag("ArenaPiece") then o.destroyed = true end end
      local function piece(tag, memo, y)
        local o = { tags = { tag, "ArenaPiece" }, guid = tag .. #objects, menu = {}, snaps = {}, ui = {}, pos = Vector(0, y, 0) }
        o.hasTag = function(t) return t == tag or t == "ArenaPiece" end
        o.memo = JSON.encode(memo)
        o.getPosition = function() return o.pos end
        o.setPositionSmooth = function(p) o.pos = p end
        o.getSnapPoints = function() return o.snaps end
        o.setSnapPoints = function(s) o.snaps = s end
        o.setDescription = function(d) o.desc = d end
        o.clearContextMenu = function() o.menu = {} end
        o.addContextMenuItem = function(label, fn) o.menu[#o.menu + 1] = { label = label, fn = fn } end
        o.UI = { setXml = function(x) o.ui.xml = x end, setCustomAssets = function(a) o.ui.assets = a end }
        objects[#objects + 1] = o
        onObjectSpawn(o)
        return o
      end
      fFrame = piece("GateFrame", { gate = 1, branch = 1, part = "edge" }, 0.41)
      fEdge = piece("Gate", { gate = 1, branch = 1, part = "edge", open = true, y = 0.41 }, 0.41 - 1.16)
      fInner = piece("Gate", { gate = 2, branch = 1, part = "inner", open = true, y = 0.41 }, 0.41 - 1.16)
      fOther = piece("Gate", { gate = 3, branch = 2, part = "edge", open = true, y = 0.41 }, 0.41 - 1.16)
      wEdge = piece("Water", { branch = 1, part = "edge", y = 1.03 }, 1.03)
      wInner = piece("Water", { branch = 1, part = "inner", y = 1.03 }, 1.03)
      wOther = piece("Water", { branch = 2, part = "inner", y = 1.03 }, 1.03)
    """)
    fr = g.fFrame
    check('onClick="Global/gateClicked"' in str(fr.ui.xml) and 'id="gate_1"' in str(fr.ui.xml)
          and [fr.menu[i].label for i in (1, 2)] == ["Open gate", "Close gate"] and fr.desc.startswith("Water gate."),
          "a gate's posts get the arrows button (for gate 1) and Open / Close gate")
    check(g.wEdge.interactable is False and g.fEdge.interactable is False and len(list(g.wEdge.snaps.values())) == 1,
          "the water and the sluice block can't be clicked; a water tile has a snap point")
    lua.execute('gateClicked(nil, nil, "gate_2")')
    up = lambda o: abs(o.pos.y - 1.03) < 1e-6
    check(abs(g.fInner.pos.y - 0.41) < 1e-6 and up(g.wEdge) and not up(g.wInner) and up(g.wOther),
          "closing an inner gate raises its block and drains only the river past it")
    lua.execute('fFrame.menu[2].fn("Red")')
    check(abs(g.fEdge.pos.y - 0.41) < 1e-6 and not up(g.wEdge) and not up(g.wInner) and up(g.wOther),
          "closing the edge gate (right-click) drains its whole branch; another branch keeps its water")
    lua.execute('gateClicked(nil, nil, "gate_1"); gateClicked(nil, nil, "gate_2")')
    check(abs(g.fEdge.pos.y - (0.41 - 1.16)) < 1e-6 and up(g.wEdge) and up(g.wInner),
          "opening them again sinks the blocks and fills the river")

    # Terrera Mountain: the centre and two side floors at three heights, 2 flags, a control zone frame on each board
    lua.execute('for _, o in ipairs(objects) do if o.hasTag("ArenaPiece") then o.destroyed = true end end')   # the gate stand-ins
    n = len(calls.spawned)
    g.refreshMaps("White")
    g.mapPick(player, "-1", row("Terrera Mountain"))
    new = [calls.spawned[i] for i in range(n + 1, len(calls.spawned) + 1)]
    kinds = [s.data.Tags[1] for s in new if s.data.Tags[1] != "TurnToken"]
    tidx = json.loads((REPO / "arenas" / "index.json").read_text(encoding="utf-8"))["Terrera Mountain"]
    zone_y = sorted(round(s.position.y - 0.961, 2) for s in new if s.data.Tags[1] == "Zone")
    heights = sorted({round(p[1], 2) for p in tidx["snaps"]})
    check(kinds[0] == "Board3D" and new[0].data.CustomMesh.MeshURL.endswith(board("terrera", "mesh"))
          and kinds.count("Flag") == 2 and kinds.count("Zone") == 3 and len(tidx["snaps"]) == 128 + 64 + 64
          and len(heights) == 3 and zone_y == [0.41, 1.38, 2.35] and backdrop(new, "misc/cave-placeholder-v1.jpg"),
          f"picking Terrera Mountain: its board (centre and two side floors at three heights {heights}), 2 flags, a zone "
          f"on each floor at its height {zone_y}, the cave table")

    # Nixtorm (once Snow): 18 tiles deep, so the table stretches front to back (its trims keep their width outside the board), the
    # snowfield covers the board's depth (a hair higher, over the trim), and the stands move back a tile with what's
    # on them; picking a 16-tile map puts it all back
    lua.execute(r"""
      for _, o in ipairs(objects) do if o.hasTag("ArenaPiece") then o.destroyed = true end end
      tableObj = { scale = Vector(1, 1, 1) }
      tableObj.getScale = function() return tableObj.scale end
      tableObj.setScale = function(v) tableObj.scale = Vector(v[1], v[2], v[3]) end
      tableObj.getBounds = function() return { size = Vector(110.3, 1, 75.246 * tableObj.scale.z) } end
      Tables.getTableObject = function() return tableObj end
      for _, st in ipairs({ southStand, northStand }) do   -- stands that can move (their frame moves with them)
        local pz, yaw = st.getPosition().z, st.getRotation().y
        st.getPosition = function() return Vector(0, 0.961, pz) end
        st.setPosition = function(v) pz = v[3] or v.z end
        st.positionToWorld = function(v)
          if yaw == 0 then return Vector(v.x, 0.961 + v.y, pz + v.z) end
          return Vector(-v.x, 0.961 + v.y, pz - v.z)
        end
        st.positionToLocal = function(v)
          if yaw == 0 then return Vector(v.x, v.y - 0.961, v.z - pz) end
          return Vector(-v.x, v.y - 0.961, pz - v.z)
        end
      end
      local function loose(name, pos, locked)
        local o = { tags = {}, pos = pos, locked = locked }
        o.getName = function() return name end
        o.getPosition = function() return o.pos end
        o.setPosition = function(v) o.pos = Vector(v[1], v[2], v[3]) end
        objects[#objects + 1] = o
        return o
      end
      onPedestal = loose("Lokix", Vector(-17.625, 3.8, -28.0))
      disc = loose("disc", Vector(-10.575, 3.68, 28.0), true)
      inHand = loose("card", Vector(3.5, 3.0, -30.0)); inHand.held_by_color = "Red"
      onBoard = loose("Pikachu", Vector(1.6, 1.4, -24.4))
      for _, o in ipairs({ onPedestal, disc, inHand, onBoard }) do o.hasTag = function() return false end end
    """)
    n = len(calls.spawned)
    g.refreshMaps("White")
    g.mapPick(player, "-1", row("Nixtorm"))
    new = [calls.spawned[i] for i in range(n + 1, len(calls.spawned) + 1)]
    kinds = [s.data.Tags[1] for s in new if s.data.Tags[1] != "TurnToken"]
    sidx = json.loads((REPO / "arenas" / "index.json").read_text(encoding="utf-8"))["Nixtorm"]
    panel = [s for s in new if s.data.Tags[1] == "ArenaBackdrop"]
    k = (58.4775 + 75.246 - 51.981) / 75.246
    stand_z = 58.4775 / 2 + 0.4095
    check(kinds[0] == "Board3D" and new[0].data.CustomMesh.MeshURL.endswith(board("snow", "mesh"))
          and kinds.count("Flag") == 4 and len(sidx["snaps"]) == 324 and abs(sidx["depth"] - 58.4775) < 1e-4
          and backdrop(new, "misc/snowfield-placeholder-v1.jpg"),
          "picking Nixtorm (once Snow): its 18x18 board, 4 flags, a snap point on every tile, the snowfield table")
    check(abs(g.tableObj.scale.z - k) < 1e-6 and len(panel) == 1 and abs(panel[0].data.Transform.scaleZ - 58.4775 / 51.981) < 1e-6
          and abs(panel[0].position[2] - 0.9625) < 1e-9,
          f"the table stretches {k:.4f}x front to back (the trims keep their width outside the board) and the snowfield is "
          f"stretched to the board's depth, a hair higher where it lies over the trim")
    zs = lambda: (g.southStand.getPosition().z, g.northStand.getPosition().z)
    sz, nz = zs()
    check(abs(sz + stand_z) < 1e-6 and abs(nz - stand_z) < 1e-6 and abs(g.onPedestal.pos.z - (-28.0 - (stand_z - 26.4))) < 1e-6
          and abs(g.disc.pos.z - (28.0 + stand_z - 26.4)) < 1e-6 and abs(g.inHand.pos.z + 30.0) < 1e-9
          and abs(g.onBoard.pos.z + 24.4) < 1e-9,
          f"the stands move back a tile to the usual gap from the board (z {nz:.3f}), taking the Pokemon on a pedestal and "
          f"the (locked) pedestal discs with them; a card in a hand and a Pokemon on the board stay put")
    lua.execute('for _, o in ipairs(objects) do if o.hasTag("ArenaPiece") then o.destroyed = true end end')
    g.mapPick(player, "-1", row("Spectra"))
    sz, nz = zs()
    spanel = [calls.spawned[i] for i in range(n + 1, len(calls.spawned) + 1) if calls.spawned[i].data.Tags[1] == "ArenaBackdrop"][-1]
    check(abs(g.tableObj.scale.z - 1) < 1e-9 and abs(sz + 26.4) < 1e-6 and abs(nz - 26.4) < 1e-6
          and abs(g.onPedestal.pos.z + 28.0) < 1e-6 and abs(g.disc.pos.z - 28.0) < 1e-6
          and spanel.data.Transform.scaleZ == 1 and abs(spanel.position[2] - 0.9615) < 1e-9,
          "picking a 16-tile map (Spectra) puts the table, the stands (and what's on them) and the panel back")
    lua.execute("for _, o in ipairs({ onPedestal, disc, inHand, onBoard }) do o.destroyed = true end")

    # Valora: 5 gear plates (3 numbered), 10 blockers (closed), 3 capture zones lifted onto the gear plates
    lua.execute('for _, o in ipairs(objects) do if o.hasTag("ArenaPiece") then o.destroyed = true end end')   # the gate stand-ins
    n = len(calls.spawned)
    g.refreshMaps("White")
    g.mapPick(player, "-1", row("Valora"))
    new = [calls.spawned[i] for i in range(n + 1, len(calls.spawned) + 1)]
    kinds = [s.data.Tags[1] for s in new if s.data.Tags[1] != "TurnToken"]
    vidx = json.loads((REPO / "arenas" / "index.json").read_text(encoding="utf-8"))["Valora"]
    gears = [json.loads(s.data.Memo) for s in new if s.data.Tags[1] == "Gear"]
    doors = [(s, json.loads(s.data.Memo)) for s in new if s.data.Tags[1] == "Door"]
    check(kinds[0] == "Board3D" and new[0].data.CustomMesh.MeshURL.endswith(board("valora", "mesh"))
          and len(gears) == 5 and sorted(m["gear"] for m in gears) == [0, 0, 1, 2, 3] and kinds.count("Zone") == 3
          and len(doors) == 10 and all(s.data.Locked and m["open"] is False and abs(m["x"] - s.position.x) < 1e-6
                                       and abs(m["z"] - s.position.z) < 1e-6 for s, m in doors)
          and len(vidx["snaps"]) == 256 - 32 - 66 and backdrop(new, "misc/foundry-placeholder-v1.jpg"),
          "picking Valora: its board, 5 gears (numbered 1-3 and two plain), 10 blockers that start closed, 3 zones, "
          "snap points on all but the walls and the gear tiles (the plates carry those), the foundry table")

    # a gear turns 270 degrees the way it points, carrying what stands on it round; a numbered gear's doors button
    # opens and closes its blockers (sliding into the wall beside them, or sinking)
    T = 3.24875
    lua.execute(r"""
      for _, o in ipairs(objects) do if o.hasTag("ArenaPiece") then o.destroyed = true end end
      local function obj(tags, memo, pos)
        local o = { tags = tags, guid = "v" .. #objects, menu = {}, snaps = {}, ui = {}, pos = pos, rot = Vector(0, 0, 0) }
        o.memo = memo and JSON.encode(memo) or ""
        o.getPosition = function() return o.pos end
        o.setPosition = function(p) o.pos = Vector(p[1] or p.x, p[2] or p.y, p[3] or p.z) end
        o.setPositionSmooth = function(p) o.pos = p end
        o.getRotation = function() return o.rot end
        o.setRotation = function(r) o.rot = Vector(r[1], r[2], r[3]) end
        o.setLock = function(l) o.locked = l; o.lockLog = (o.lockLog or "") .. tostring(l) .. " " end
        o.getSnapPoints = function() return o.snaps end
        o.setSnapPoints = function(s) o.snaps = s end
        o.setDescription = function(d) o.desc = d end
        o.clearContextMenu = function() o.menu = {} end
        o.addContextMenuItem = function(label, fn) o.menu[#o.menu + 1] = { label = label, fn = fn } end
        o.UI = { setXml = function(x) o.ui.xml = x end, setCustomAssets = function(a) o.ui.assets = a end }
        o.hasTag = function(t) for _, x in ipairs(o.tags) do if x == t then return true end end return false end
        o.getLock = function() return o.locked or false end
        objects[#objects + 1] = o
        return o
      end
      gearPlate = obj({ "Gear", "ArenaPiece" }, { gear = 2, size = 4, turn = "ccw", tile = 3.24875 }, Vector(10, 0.961, 20))
      gearPlate.locked = true
      smallGear = obj({ "Gear", "ArenaPiece" }, { gear = 0, size = 3, turn = "cw", tile = 3.24875 }, Vector(-10, 0.961, 0))
      smallGear.locked = true
      rider = obj({ "Pokemon" }, nil, Vector(10 + 1.5 * 3.24875, 1.03, 20 + 0.5 * 3.24875))
      rider.rot = Vector(0, 33, 0)
      offGear = obj({ "Pokemon" }, nil, Vector(10 + 2.5 * 3.24875, 1.03, 20))
      held = obj({ "Pokemon" }, nil, Vector(10, 1.5, 20)); held.held_by_color = "Red"
      doorA = obj({ "Door", "ArenaPiece" }, { door = 2, open = false, x = 1, y = 1.37, z = 8, sx = -3.24875, sy = 0, sz = 0 }, Vector(1, 1.37, 8))
      doorB = obj({ "Door", "ArenaPiece" }, { door = 3, open = false, x = 2, y = 1.37, z = 14, sx = 0, sy = -1.94, sz = 0 }, Vector(2, 1.37, 14))
      doorC = obj({ "Door", "ArenaPiece" }, { door = 1, open = false, x = 3, y = 1.37, z = 0, sx = 0, sy = 0, sz = 3.24875 }, Vector(3, 1.37, 0))
      for _, o in ipairs({ gearPlate, smallGear, doorA, doorB, doorC }) do onObjectSpawn(o) end
      getObjectFromGUID = function(guid) for _, o in ipairs(objects) do if o.guid == guid and not o.destroyed then return o end end end
    """)
    gp, sg = g.gearPlate, g.smallGear
    xml = str(gp.ui.xml)
    check(len(list(gp.snaps.values())) == 16 and len(list(sg.snaps.values())) == 9
          and f'id="gear_{gp.guid}"' in xml and 'onClick="Global/gearClicked"' in xml and 'id="doors_2"' in xml
          and 'onClick="Global/doorsClicked"' in xml and [a.name for a in gp.ui.assets.values()] == ["turnccw", "doors"]
          and [a.name for a in sg.ui.assets.values()] == ["turncw"] and 'doors_' not in str(sg.ui.xml)
          and [m.label for m in gp.menu.values()] == ["Turn gear", "Blockers 2 open/close"]
          and g.doorA.interactable is False,
          "a gear plate carries a snap point per tile and its turn button (+ the doors button and menu on a numbered "
          "gear); blockers can't be clicked")
    lua.execute(f'gearClicked(nil, nil, "gear_{gp.guid}")')
    r, off, h = g.rider, g.offGear, g.held
    # counter-clockwise seen from above, 270 degrees: an offset (dx, dz) ends at (dz, -dx)
    check(abs(r.pos.x - (10 + 0.5 * T)) < 1e-6 and abs(r.pos.z - (20 - 1.5 * T)) < 1e-6 and abs(r.pos.y - 1.03) < 1e-9
          and r.rot.y == 33 and r.locked is False and r.lockLog == "true false "
          and abs(gp.rot.y - 90) < 1e-6 and not g.turningGears[gp.guid],
          f"turning a counter-clockwise gear carries a Pokemon 270 degrees round it, facing kept, unlocked after "
          f"({r.pos.x:.3f}, {r.pos.z:.3f}; plate yaw {gp.rot.y:.1f})")
    check(abs(off.pos.x - (10 + 2.5 * T)) < 1e-9 and abs(h.pos.x - 10) < 1e-9 and h.lockLog is None,
          "a Pokemon off the gear, or held in a hand, stays where it is")
    lua.execute("smallRider = rider; rider.pos = Vector(-10, 1.03, 3.24875); turnGear(smallGear)")
    check(abs(r.pos.x - (-10 - T)) < 1e-6 and abs(r.pos.z - 0) < 1e-6 and abs(sg.rot.y - 270) < 1e-6,
          f"a clockwise gear turns the other way: from its far side to its left ({r.pos.x:.3f}, {r.pos.z:.3f})")
    lua.execute('doorsClicked(nil, nil, "doors_2")')
    dA, dB, dC = g.doorA, g.doorB, g.doorC
    check(abs(dA.pos.x - (1 - T)) < 1e-6 and json.loads(dA.memo)["open"] is True and abs(dB.pos.y - 1.37) < 1e-9
          and abs(dC.pos.z) < 1e-9,
          "the doors button opens its own blockers (sliding into the wall), not the others")
    lua.execute('doorsClicked(nil, nil, "doors_3"); gearPlate.menu[2].fn("Red")')
    check(abs(dA.pos.x - 1) < 1e-6 and json.loads(dA.memo)["open"] is False and abs(dB.pos.y - (1.37 - 1.94)) < 1e-6,
          "pressed again they close; a blocker with no wall beside it sinks into the floor")

    # Avia: 5 flags and 16 floating platforms on their first tiles (picked before Greenleaf: Avia is deeper than the
    # play area and stretches the table; Greenleaf puts it back for the stand checks further on)
    lua.execute('for _, o in ipairs(objects) do if o.hasTag("ArenaPiece") or o.hasTag("Pokemon") then o.destroyed = true end end')
    n = len(calls.spawned)
    g.refreshMaps("White")
    g.mapPick(player, "-1", row("Avia"))
    new = [calls.spawned[i] for i in range(n + 1, len(calls.spawned) + 1)]
    kinds = [s.data.Tags[1] for s in new if s.data.Tags[1] != "TurnToken"]
    aidx = json.loads((REPO / "arenas" / "index.json").read_text(encoding="utf-8"))["Avia"]
    plats = [(s, json.loads(s.data.Memo)) for s in new if s.data.Tags[1] == "Platform"]
    T = 3.24875
    first = next((m for s, m in plats if abs(s.position.x - 0.01 + 4 * T) < 1e-3 and abs(s.position.z + 0.01 - 6 * T) < 1e-3), None)
    check(kinds[0] == "Board3D" and new[0].data.CustomMesh.MeshURL.endswith(board("avia", "mesh"))
          and kinds.count("Flag") == 5 and len(plats) == 16
          and all(s.data.Nickname == "Floating platform" and s.data.Locked and m["at"] == 1 and len(m["route"]) == 2
                  and abs(m["y"] - s.position.y) < 1e-6 and abs(s.position.y - 0.961 - 3.3147) < 1e-3 for s, m in plats)
          and first is not None and all(abs(a - b) < 1e-3 for a, b in zip(first["route"][0] + first["route"][1], [T, 0, 0, T, 0, -T]))
          and sorted(m["arms"] for _, m in plats) == sorted(["ne", "nw", "se", "sw"] * 4) and first["arms"] == "sw"
          and all(s.data.CustomMesh.DiffuseURL.endswith("props/platform-v1.jpg") for s, _ in plats)
          and len(aidx["snaps"]) == 205 and aidx["turns"] == 10 and backdrop(new, "misc/clouds-placeholder-v1.jpg"),
          "picking Avia: its board, 5 flags, 16 floating platforms on their first tiles level with the low ground (the "
          "one at row 2 col 4 goes right then down: its arrow's arms point left and down from the bend), a snap point on every land tile, the clouds table, 10 turns")
    # Greenleaf: 4 flags, 4 traps, 3 flowers (each with its 3 spots), the grass bridge's two halves inside their hedges
    lua.execute('for _, o in ipairs(objects) do if o.hasTag("ArenaPiece") then o.destroyed = true end end')   # the stand-ins
    n = len(calls.spawned)
    g.refreshMaps("White")
    g.mapPick(player, "-1", row("Greenleaf"))
    new = [calls.spawned[i] for i in range(n + 1, len(calls.spawned) + 1)]
    kinds = [s.data.Tags[1] for s in new if s.data.Tags[1] != "TurnToken"]
    gidx = json.loads((REPO / "arenas" / "index.json").read_text(encoding="utf-8"))["Greenleaf"]
    flowers = {s.data.Nickname: json.loads(s.data.Memo) for s in new if s.data.Tags[1] == "Flower"}
    halves = [(s, json.loads(s.data.Memo)) for s in new if s.data.Tags[1] == "Bridge"]
    red = [[round(v, 3) for v in t] for t in flowers.get("Red flower", {}).get("targets", [])]
    check(kinds[0] == "Board3D" and new[0].data.CustomMesh.MeshURL.endswith(board("greenleaf", "mesh"))
          and kinds.count("Flag") == 4 and kinds.count("Trap") == 4 and sorted(flowers) == ["Blue flower", "Red flower", "Violet flower"]
          and all(len(m["targets"]) == 3 for m in flowers.values()) and len(halves) == 2
          and all(s.data.Nickname == "Grass bridge" and m["tiles"] == 5 and m["group"] == 1 and m["up"] is False
                  and abs(s.position.x - m["x"] - m["sx"]) < 1e-6 and abs(s.position.z - m["z"] - m["sz"]) < 1e-6
                  and abs(abs(m["sz"]) - 3.24875) < 1e-3 and abs(m["hy"] - 2 * 0.9677) < 1e-3 for s, m in halves)
          and sorted(m["lead"] for _, m in halves) == [False, True] and halves[0][1]["sz"] == -halves[1][1]["sz"]
          and len(gidx["snaps"]) == 256 - 53 - 10 - 3 and backdrop(new, "misc/garden-placeholder-v1.jpg"),
          "picking Greenleaf: its board, 4 flags, 4 traps, 3 flowers with 3 spots each, the grass bridge's two halves "
          "closed inside the hedges either side of the creek, snap points on all but the hedges, the creek and the "
          "flowers, the garden table")
    T = 3.24875
    want = [[-T, 0, -2 * T], [3 * T, 0, -2 * T], [3 * T, 0, 0]]
    check(len(red) == 3 and all(abs(a - b) < 2e-3 for t, w in zip(red, want) for a, b in zip(t, w)),
          f"the red flower's spots 1-3 are where the board paints them, from its tile ({red})")

    # the grass bridge: two halves that grow out of their hedges together (a Pokemon on either keeps both open), the
    # arrows on top of the lead half's hedge; a flower flings the Pokemon on it to a free spot at random, in an arc
    lua.execute(r"""
      for _, o in ipairs(objects) do if o.hasTag("ArenaPiece") then o.destroyed = true end end
      function standIn(tags, memo, pos)
        local o = { tags = tags, guid = "gl" .. #objects, menu = {}, snaps = {}, ui = {}, pos = pos, rot = Vector(0, 0, 0) }
        o.memo = memo and JSON.encode(memo) or ""
        o.getPosition = function() return o.pos end
        o.setPosition = function(p)
          o.pos = Vector(p[1] or p.x, p[2] or p.y, p[3] or p.z)
          o.top = math.max(o.top or -1e9, o.pos.y)
          o.moves = (o.moves or 0) + 1
        end
        o.setPositionSmooth = function(p) o.pos = p end
        o.positionToLocal = function(v) return Vector(v.x - o.pos.x, v.y - o.pos.y, v.z - o.pos.z) end
        o.positionToWorld = function(v) return Vector(o.pos.x + v.x, o.pos.y + v.y, o.pos.z + v.z) end
        o.getRotation = function() return o.rot end
        o.setLock = function(l) o.locked = l; o.lockLog = (o.lockLog or "") .. tostring(l) .. " " end
        o.getLock = function() return o.locked or false end
        o.getSnapPoints = function() return o.snaps end
        o.setSnapPoints = function(s) o.snaps = s end
        o.setDescription = function(d) o.desc = d end
        o.clearContextMenu = function() o.menu = {} end
        o.addContextMenuItem = function(label, fn) o.menu[#o.menu + 1] = { label = label, fn = fn } end
        o.UI = { setXml = function(x) o.ui.xml = x end, setCustomAssets = function(a) o.ui.assets = a end }
        o.hasTag = function(t) for _, x in ipairs(o.tags) do if x == t then return true end end return false end
        objects[#objects + 1] = o
        return o
      end
      getObjectFromGUID = function(guid) for _, o in ipairs(objects) do if o.guid == guid and not o.destroyed then return o end end end
      local T = 3.24875
      grassN = standIn({ "Bridge", "ArenaPiece" }, { up = false, x = 200, y = 1.3824, z = T / 2, sx = 0, sz = T, tiles = 5,
        tile = T, group = 1, lead = true, hy = 1.9354 }, Vector(200, 1.3824, 1.5 * T))
      grassS = standIn({ "Bridge", "ArenaPiece" }, { up = false, x = 200, y = 1.3824, z = -T / 2, sx = 0, sz = -T, tiles = 5,
        tile = T, group = 1, lead = false, hy = 1.9354 }, Vector(200, 1.3824, -1.5 * T))
      for _, o in ipairs({ grassN, grassS }) do o.locked = true; onObjectSpawn(o) end
    """)
    gn, gs = g.grassN, g.grassS
    at = lambda o, z: abs(o.pos.x - 200) < 1e-6 and abs(o.pos.y - 1.3824) < 1e-6 and abs(o.pos.z - z) < 1e-6
    check(len(list(gn.snaps.values())) == 0 and len(list(gs.snaps.values())) == 0
          and 'position="0 0 -196"' in str(gn.ui.xml) and 'onClick="Global/bridgeClicked"' in str(gn.ui.xml) and gs.ui.xml is None
          and [m.label for m in gs.menu.values()] == ["Open the bridge", "Close the bridge"] and str(gn.desc).startswith("Closed."),
          "closed, the grass halves have no snap points (none hidden in the hedges); the lead's arrows sit on top of its "
          "hedge; Open / Close in the menu")
    g.bridgeClicked(player)
    check(at(gn, T / 2) and at(gs, -T / 2) and gn.moves == 120 and gs.moves == 120 and not g.movingBridges[gn.guid]
          and len(list(gn.snaps.values())) == 5 and len(list(gs.snaps.values())) == 5 and 'position="0 325 -196"' in str(gn.ui.xml)
          and json.loads(gs.memo)["up"] and str(gs.desc).startswith("Open:"),
          f"its arrows grow both halves out of their hedges to meet over the creek, a little each frame ({gn.moves} "
          f"steps), with a snap point on each tile; the arrows stay on the hedge")
    lua.execute(r"""
      onGrass = standIn({ "Pokemon" }, nil, Vector(200 + 2 * 3.24875, 1.40, -3.24875 / 2))
    """)
    g.bridgeClicked(player)
    both_open = at(gn, T / 2) and at(gs, -T / 2)
    lua.execute("onGrass.destroyed = true")
    g.bridgeClicked(player)
    check(both_open and at(gn, 1.5 * T) and at(gs, -1.5 * T) and len(list(gn.snaps.values())) == 0
          and 'position="0 0 -196"' in str(gn.ui.xml) and not json.loads(gn.memo)["up"],
          "with a Pokemon on one half both stay open; once it's gone the arrows draw both back into their hedges")
    gs.menu[1].fn("Red")
    check(at(gn, T / 2) and at(gs, -T / 2), "right-click > Open the bridge on either half opens both")

    lua.execute(r"""
      flower = standIn({ "Flower", "ArenaPiece" }, { targets = { { 3.24875, 0, 0 }, { 0, 0, 3.24875 }, { -3.24875, 0.9677, 0 } },
        tile = 3.24875 }, Vector(100, 1.3824, 0))
      flower.locked = true
      onObjectSpawn(flower)
      flung = standIn({ "Pokemon" }, nil, Vector(100, 1.3824 + 0.06 + 0.01, 0))
      flung.rot = Vector(0, 77, 0)
      blockMon = standIn({ "Pokemon" }, nil, Vector(100 + 3.24875, 1.40, 0.4))
      gift = standIn({ "Gift" }, nil, Vector(100, 1.45, 3.24875 - 0.5))
      flingOk = flowerClicked(nil, nil, "fling_" .. flower.guid)
    """)
    fl, mon = g.flower, g.flung
    check(len(list(fl.snaps.values())) == 1 and abs(fl.snaps[1].position[2] - 0.08) < 1e-9
          and f'id="fling_{fl.guid}"' in str(fl.ui.xml) and 'onClick="Global/flowerClicked"' in str(fl.ui.xml)
          and fl.ui.assets[1].url.endswith("ui/icons/fling-v3.png") and [m.label for m in fl.menu.values()] == ["Fling Pokémon"]
          and str(fl.desc).startswith("Flower."),
          "a flower carries its tile's snap point, the fling button and menu, and its description")
    check(abs(mon.pos.x - (100 - T)) < 1e-6 and abs(mon.pos.z) < 1e-6 and abs(mon.pos.y - (1.3824 + 0.9677 + 0.01)) < 1e-6
          and mon.rot.y == 77 and mon.lockLog == "true false " and not g.flinging[fl.guid],
          f"its button throws the Pokemon on it to the one free spot (the others hold a Pokemon and a gift box), at the "
          f"same height above the ground, facing kept, unlocked after ({mon.pos.x:.3f}, {mon.pos.y:.3f}, {mon.pos.z:.3f})")
    check(mon.top > 1.3824 + 3.5, f"it flies there in an arc (top {mon.top:.2f}), no jump cut")
    lua.execute(r"""
      blockMon.destroyed = true; gift.destroyed = true
      landed = {}
      for i = 1, 40 do
        flung.pos = Vector(100, 1.3824 + 0.07, 0)
        flingFromFlower(flower)
        local k = string.format("%.2f,%.2f", flung.pos.x - 100, flung.pos.z)
        landed[k] = (landed[k] or 0) + 1
      end
    """)
    spots = sorted(dict(g.landed.items()))
    check(spots == ["-3.25,0.00", "0.00,3.25", "3.25,0.00"], f"with all three free, it lands on each of them at random ({spots})")
    lua.execute(r"""
      flung.pos = Vector(100, 1.3824 + 0.07, 0)
      s1 = standIn({ "Pokemon" }, nil, Vector(100 + 3.24875, 1.40, 0))
      s2 = standIn({ "Pokemon" }, nil, Vector(100, 1.40, 3.24875))
      s3 = standIn({ "Pokemon" }, nil, Vector(100 - 3.24875, 2.36, 0))
      allTaken = flingFromFlower(flower)
      s1.destroyed = true; s2.destroyed = true; s3.destroyed = true
      flung.pos = Vector(130, 1.40, 0)
      noneOn = flingFromFlower(flower)
      flung.destroyed = true
    """)
    check(g.allTaken is False and g.noneOn is False, "with all three spots taken, or nobody on the flower, nothing is thrown")

    # Avia's platforms: one glides along its L, round the bend, to the other end and back, carrying the Pokemon on it
    lua.execute(r"""
      for _, o in ipairs(objects) do if o.hasTag("ArenaPiece") then o.destroyed = true end end
      local T = 3.24875
      plat = standIn({ "Platform", "ArenaPiece" }, { route = { { T, 0, 0 }, { T, 0, -T } }, at = 1, x = 300, y = 4.28, z = 0,
        tile = T, arms = "sw" }, Vector(300, 4.28, 0))
      plat.locked = true
      onObjectSpawn(plat)
      trail, offL = {}, false
      local set = plat.setPosition
      plat.setPosition = function(p)
        set(p)
        trail[#trail + 1] = { plat.pos.x, plat.pos.z }
        -- along the L: first along x (z stays 0), then along -z (x stays 300 + T); never cutting the corner
        local x, z = plat.pos.x - 300, plat.pos.z
        if not ((math.abs(z) < 1e-9 and x <= T + 1e-9) or (math.abs(x - T) < 1e-9 and z <= 1e-9)) then offL = true end
      end
      onPlat = standIn({ "Pokemon" }, nil, Vector(300.3, 4.35, 0.2))
      onPlat.rot = Vector(0, 55, 0)
      besides = standIn({ "Pokemon" }, nil, Vector(300 - 3.24875, 4.35, 0))
      glideOk = platformClicked(nil, nil, "glide_" .. plat.guid)
    """)
    pl, rider, other = g.plat, g.onPlat, g.besides
    check(len(list(pl.snaps.values())) == 1 and abs(pl.snaps[1].position[2] - 0.02) < 1e-9
          and f'id="glide_{pl.guid}"' in str(pl.ui.xml) and 'onClick="Global/platformClicked"' in str(pl.ui.xml)
          and 'image="glide-sw"' in str(pl.ui.xml) and pl.ui.assets[1].url.endswith("ui/icons/glide-sw-v3.png")
          and [m.label for m in pl.menu.values()] == ["Move platform"]
          and str(pl.desc).startswith("Floating platform."),
          "a platform carries its tile's snap point, its button (an L icon the shape of its track), the menu and its "
          "description")
    check(abs(pl.pos.x - (300 + T)) < 1e-6 and abs(pl.pos.z + T) < 1e-6 and abs(pl.pos.y - 4.28) < 1e-9
          and json.loads(pl.memo)["at"] == 3 and pl.moves == 120 and not g.offL and not g.gliding[pl.guid]
          and abs(rider.pos.x - (300.3 + T)) < 1e-6 and abs(rider.pos.z - (0.2 - T)) < 1e-6 and abs(rider.pos.y - 4.35) < 1e-9
          and rider.rot.y == 55 and rider.lockLog == "true false " and abs(other.pos.x - (300 - T)) < 1e-9
          and other.lockLog is None,
          f"its button glides it along its rail, round the bend, to the far end ({pl.moves} steps), the Pokemon on it "
          f"carried along (facing kept, unlocked after), the one beside it left alone")
    lua.execute('trail = {}; plat.menu[1].fn("Red")')
    check(abs(pl.pos.x - 300) < 1e-6 and abs(pl.pos.z) < 1e-6 and json.loads(pl.memo)["at"] == 1 and not g.offL
          and abs(rider.pos.x - 300.3) < 1e-6 and abs(rider.pos.z - 0.2) < 1e-6,
          "pressed again (right-click > Move platform) it glides back the same way, round the bend, with its rider")
    lua.execute("plat.destroyed = true; onPlat.destroyed = true; besides.destroyed = true")

    # bridges: the arrows raise them all; dropping skips one with a Pokemon on it; right-click does just one
    lua.execute(r"""
      for _, o in ipairs(objects) do if o.hasTag("ArenaPiece") then o.destroyed = true end end   -- the stand-ins above
      testBridges = {}
      for i = 1, 3 do
        local b = { tags = { "Bridge", "ArenaPiece" }, guid = "br" .. i, menu = {}, snaps = {}, ui = {} }
        b.hasTag = function(t) return t == "Bridge" or t == "ArenaPiece" end
        b.memo = JSON.encode({ up = false, y = 4.276, tiles = (i == 1) and 1 or 2, tile = 3.24875 })
        b.pos = Vector(i * 10, 4.276 - 1.6, 0)
        b.getPosition = function() return b.pos end
        b.setPositionSmooth = function(p) b.pos = p end
        b.positionToLocal = function(v) return Vector(v.x - b.pos.x, v.y - b.pos.y, v.z - b.pos.z) end
        b.positionToWorld = function(v) return Vector(b.pos.x + v.x, b.pos.y + v.y, b.pos.z + v.z) end
        b.getSnapPoints = function() return b.snaps end
        b.setSnapPoints = function(s) b.snaps = s end
        b.setDescription = function(d) b.desc = d end
        b.clearContextMenu = function() b.menu = {} end
        b.addContextMenuItem = function(label, fn) b.menu[#b.menu + 1] = { label = label, fn = fn } end
        b.UI = { setXml = function(x) b.ui.xml = x end, setCustomAssets = function(a) b.ui.assets = a end }
        testBridges[i] = b
        objects[#objects + 1] = b
        onObjectSpawn(b)
      end
    """)
    tb = g.testBridges
    b2 = tb[2]
    check(len(list(b2.snaps.values())) == 2 and abs(b2.snaps[1].position[1] + 3.24875 / 2) < 1e-6 and not b2.snaps[1].rotation_snap
          and len(list(tb[1].snaps.values())) == 1, "a bridge gets a snap point on each of its tiles (position only)")
    check('onClick="Global/bridgeClicked"' in str(b2.ui.xml) and b2.ui.assets[1].url.endswith("ui/icons/updown-v3.png")
          and [b2.menu[i].label for i in (1, 2)] == ["Raise this bridge", "Drop this bridge"],
          "it gets the clear arrows button and the right-click menu")
    g.bridgeClicked(player)
    check(all(abs(b.pos.y - 4.276) < 1e-6 and json.loads(b.memo)["up"] for b in tb.values()),
          "clicking the arrows raises every bridge")
    lua.execute(r"""
      onBridge = { tags = { "Pokemon" }, memo = '{"pokemon":"Pikachu"}', getName = function() return "Pikachu" end }
      onBridge.hasTag = function(t) return t == "Pokemon" end
      onBridge.getPosition = function() return Vector(20 + 1.6, 4.276 + 0.1, 0.3) end
      objects[#objects + 1] = onBridge
    """)
    g.bridgeClicked(player)
    check(abs(tb[1].pos.y - (4.276 - 1.6)) < 1e-6 and abs(tb[2].pos.y - 4.276) < 1e-6 and abs(tb[3].pos.y - (4.276 - 1.6)) < 1e-6,
          "clicking again drops them, except the one Pikachu is standing on")
    g.bridgeClicked(player)
    check(all(json.loads(b.memo)["up"] for b in tb.values()), "the next click raises them all again")
    tb[3].menu[2].fn("Red")
    check(abs(tb[3].pos.y - (4.276 - 1.6)) < 1e-6 and abs(tb[1].pos.y - 4.276) < 1e-6, "right-click > Drop this bridge drops just that one")

    # portals: the die gives every portal a new partner at random (three pairs, each its own colour)
    lua.execute(r"""
      testPortals = {}
      for i = 1, 6 do
        local p = { tags = { "Portal", "ArenaPiece" }, guid = "pt" .. i, menu = {}, ui = {} }
        p.hasTag = function(t) return t == "Portal" or t == "ArenaPiece" end
        p.memo = JSON.encode({ pair = math.floor((i + 1) / 2) })
        p.setColorTint = function(c) p.tint = c end
        p.setDescription = function(d) p.desc = d end
        p.clearContextMenu = function() p.menu = {} end
        p.addContextMenuItem = function(label, fn) p.menu[#p.menu + 1] = { label = label, fn = fn } end
        p.UI = { setXml = function(x) p.ui.xml = x end, setCustomAssets = function(a) p.ui.assets = a end }
        testPortals[i] = p
        objects[#objects + 1] = p
        onObjectSpawn(p)
      end
    """)
    tp = g.testPortals
    check('onClick="Global/portalClicked"' in str(tp[1].ui.xml) and tp[1].ui.assets[1].url.endswith("ui/icons/die-v3.png")
          and "magenta portal" in str(tp[1].desc) and tp[1].menu[1].label == "Shuffle portals",
          "a portal gets its colour, the clear die button and a Shuffle menu")
    seen, ok = set(), True
    for _ in range(30):
        g.portalClicked(player)
        pr = [json.loads(p.memo)["pair"] for p in tp.values()]
        ok = ok and sorted(pr) == [1, 1, 2, 2, 3, 3] and all(
            (p.tint.r, p.tint.g, p.tint.b) == tuple(g.portalTint(json.loads(p.memo)["pair"])[k] for k in "rgb") for p in tp.values())
        seen.add(frozenset(frozenset(i for i, x in enumerate(pr) if x == k) for k in (1, 2, 3)))
    check(ok and len(seen) > 3,
          f"the die re-pairs all six at random: always three colour pairs ({len(seen)} different pairings in 30 shuffles)")

    # statuses: arm one, pick up a figure, check tint/description/memo; toggles and clearing
    lua.execute(r"""
      fig = { memo = "", tint = nil, desc = nil, type = "Figurine", name = "Figurine_Custom",
        hasTag = function(t) return t == "Pokemon" end, getLock = function() return false end,
        getName = function() return "Garchomp" end,
        setColorTint = function(c) fig.tint = c end, setDescription = function(d) fig.desc = d end }
      setmetatable(fig, { __index = function(t, k) return rawget(t, k) end })
      board_obj = { getLock = function() return true end, hasTag = function() return false end }
    """)
    fig = g.fig
    player.broadcast = lambda *a: None
    g.toolClick(player, "-1", "toolIcon_status")
    check(calls.attrs["status_White.active"] == "true", "swirl button opens the status panel")
    g.statusPick(player, "-1", "statusRes_White_burn")
    check(g.armed["White"] == "burn", "picking Burned arms it")
    check(calls.attrs["statusRes_White_burn.colors"] == "|".join(["#FF4421"] * 4)
          and calls.attrs["statusRes_White_burn.textColor"] == "#FFFFFF"
          and not calls.attrs["statusRes_White_poison.colors"].startswith(g.TYPE_COLORS.Poison)
          and calls.attrs["statusRes_White_poison.colors"].split("|")[2] == g.TYPE_COLORS.Poison
          and calls.attrs["statusRes_White_poison.textColor"] != "#FFFFFF"
          and calls.attrs["statusRes_White_clear.colors"] == g.CALC_OFF,
          "the status picked stays in full colour and the others go dark until it has been given")
    g.onObjectPickUp("White", g.board_obj)
    check(g.armed["White"] == "burn", "picking up a locked object (the board) doesn't use it")
    g.onObjectPickUp("White", fig)
    tint = fig.tint
    check(g.armed["White"] is None and tint.r > 0.9 and tint.b < 0.5, f"pick-up applies it: Fire-red tint ({tint.r:.2f}, {tint.g:.2f}, {tint.b:.2f})")
    first = lambda: fig.desc.split("\n")[0]   # (its attack follows the statuses)
    check(first() == "Status: Burned" and '"burn"' in fig.memo, f"description and memo record it ({first()})")
    g.statusPick(player, "-1", "statusRes_White_confused"); g.onObjectPickUp("White", fig)
    check(first() == "Status: Burned, Confused", "Confused stacks on Burned")
    g.statusPick(player, "-1", "statusRes_White_paralysis"); g.onObjectPickUp("White", fig)
    check(first() == "Status: Paralyzed, Confused", "a new main status replaces the old one")
    g.statusPick(player, "-1", "statusRes_White_poison"); g.onObjectPickUp("White", fig)
    pois = (fig.tint.r, fig.tint.g, fig.tint.b)
    g.statusPick(player, "-1", "statusRes_White_toxic"); g.onObjectPickUp("White", fig)
    tox = (fig.tint.r, fig.tint.g, fig.tint.b)
    mix = lambda hx, t: tuple(round((1 + (int(hx[i:i + 2], 16) / 255 - 1) * t) * 255) for i in (1, 3, 5))
    check(tuple(round(v * 255) for v in tox) == mix("#733B6B", 0.8) and tuple(round(v * 255) for v in pois) == mix("#A7569B", 0.45)
          and all(a < b for a, b in zip(tox, pois)),
          f"a badly poisoned Pokémon is tinted with its own darker purple (the button's), darker than a poisoned one ({tox})")
    g.statusPick(player, "-1", "statusRes_White_clear"); g.onObjectPickUp("White", fig)
    check("Status" not in fig.desc and fig.tint.r == 1 and fig.tint.b == 1, "Clear returns it to normal (no statuses, no tint)")
    check(calls.attrs["statusRes_White_burn.colors"].startswith("#FF4421|")
          and calls.attrs["statusRes_White_poison.colors"].startswith(g.TYPE_COLORS.Poison + "|")
          and calls.attrs["statusRes_White_poison.textColor"] == "#FFFFFF",
          "once given, every status is back in full colour")
    check(fig.desc.split("\n") == ["Dragon Rush (Dragon, Physical, Contact)", "Power 45 | Accuracy 85 | Diamond, Jumps 2",
                                   "this attack has a 20% chance to flinch targets"],
          f"a Pokémon's hover text is its attack from the sheet: name, type and class; power, accuracy and tiles; its text")
    g.statusPick(player, "-1", "statusRes_White_drowsy"); g.toolClick(player, "-1", "tool_dex")
    check(g.armed["White"] is None, "switching panels cancels a waiting status")

    # cards: search items and skills, click a result -> a one-card custom deck dropped into the player's hand
    g.toolClick(player, "-1", "tool_items")
    check(calls.attrs["items_White.active"] == "true" and calls.attrs["dex_White.active"] == "false", "potion icon opens item search")
    g.searchChanged(player, "sitrus", "itemsIn_White")
    check(calls.attrs["itemsRes_White_1.text"] == "Sitrus Berry", "'sitrus' finds Sitrus Berry")
    n = len(calls.spawned)
    g.searchPick(player, "-1", "itemsRes_White_1")
    card = calls.spawned[n + 1]
    deck = card.data.CustomDeck if card else None
    entry = deck and next(iter(deck.values()))
    check(card is not None and card.data.Name == "CardCustom" and card.data.Nickname == "Sitrus Berry"
          and "/cards/items/sitrus-berry-" in entry.FaceURL and "cards/back-items-v" in entry.BackURL
          and card.data.CardID == int(next(iter(deck.keys()))) * 100, "clicking it spawns the Sitrus Berry card")
    # a card in a slot rests 0.015 below its row's line and 0.048 down the slope (CARD_SEAT, measured in TTS)
    _a = __import__("math").radians(16.492)
    lift_y = -0.015 * __import__("math").cos(_a) - 0.048 * __import__("math").sin(_a)
    lift_z = -0.015 * __import__("math").sin(_a) + 0.048 * __import__("math").cos(_a)
    check(abs(card.position.x - (-18.8)) < 0.01 and abs(card.position.z - (-26.4 - 4.5856 - lift_z)) < 0.01
          and card.rotation.y == 270 and abs(card.rotation.z - 16.492) < 0.01 and card.data.SidewaysCard
          and (card.data.Transform.scaleX, card.data.Transform.scaleZ) == (1.5, 1.5),
          "the item card lies landscape in the first item slot on White's stand, tilted to the slope, scaled evenly (1.5)")
    check("1/2 hp" in card.data.Description, "the card's description is its effect")
    g.searchChanged(player, "belief", "skillsIn_White")
    g.searchPick(player, "-1", "skillsRes_White_1")
    sk = calls.spawned[n + 2]
    check(sk.data.Nickname == "Belief" and sk.data.Tags[1] == "WarriorSkill"
          and abs(sk.position.x - (-18.8)) < 0.01 and abs(sk.position.z - (-26.4 - 9.2648 - lift_z)) < 0.01,
          "the warrior skill card goes in the first skill slot (the bottom row)")
    g.searchChanged(player, "levitate", "abilitiesIn_White")
    g.searchPick(player, "-1", "abilitiesRes_White_1")
    ab = calls.spawned[n + 3]
    check(ab.data.Nickname == "Levitate" and ab.data.Tags[1] == "Ability" and "/cards/abilities/levitate-" in next(iter(ab.data.CustomDeck.values())).FaceURL
          and abs(ab.position.z - (-26.4 - 6.9252 - lift_z)) < 0.01,
          "the ability card goes in the first ability slot (the middle row, below the item)")
    n = n + 1
    g.searchPick(player, "-1", "itemsRes_White_1")
    check(len(calls.spawned) == n + 2, "a stale click on the other panel's rows does nothing")
    g.spawnCard("items", "Sitrus Berry", "White")
    check(abs(calls.spawned[n + 3].position.x - (-14.1)) < 0.01, "the next item card takes the next column")
    g.spawnCard("items", "Sitrus Berry", "Green")
    far = calls.spawned[n + 4]
    check(abs(far.position.x - 18.8) < 0.01 and abs(far.position.z - (26.4 + 4.5856 + lift_z)) < 0.01 and far.rotation.y == 450,
          "a far-side seat (Green) uses the far stand, starting from its own left")
    snaps = g.standSnapPoints(6)
    first = snaps[1].position
    check(len(snaps) == 18 and len(g.standSnapPoints(9)) == 27 and abs(first[2] - (2.2198 + lift_y)) < 1e-6
          and abs(first[3] - (-4.5856 - lift_z)) < 1e-6
          and abs(first[1] - (-17.625)) < 1e-9 and abs(g.standSnapPoints(9)[1].position[1] - (-18.8)) < 1e-9
          and not snaps[1].rotation_snap and snaps[1].rotation is None,
          "card snap points per stand: 3 rows of 6 (or 9), plain (no orientation), at the spot a card rests in")
    lua.execute(r"""
      dropped = stub({ type = "Card", tags = { "WarriorSkill" } })
      dropped.pos = southStand.positionToWorld(Vector(SLOTS[standSlots(southStand)][2] + 0.6, STAND.cards.skills.y + 0.5, STAND.cards.skills.z + 0.4))
      dropped.rot = Vector(0, 0, 0)
      dropped.getPosition = function() return dropped.pos end
      dropped.setPosition = function(v) dropped.pos = Vector(v[1] or v.x, v[2] or v.y, v[3] or v.z) end
      dropped.getRotation = function() return dropped.rot end
      onObjectDrop("White", dropped)
      onBoardCard = stub({ type = "Card", tags = { "Item" } })
      onBoardCard.pos = Vector(3, 1.5, -4)
      onBoardCard.getPosition = function() return onBoardCard.pos end
      onBoardCard.setPosition = function(v) onBoardCard.pos = Vector(v[1] or v.x, v[2] or v.y, v[3] or v.z) end
      onObjectDrop("White", onBoardCard)
    """)
    sn = g.southStand.snaps
    n_ = int(json.loads(g.southStand.memo or "{}").get("slots", 6))
    xs_ = {6: [-17.625, -10.575, -3.525, 3.525, 10.575, 17.625], 9: [-18.8, -14.1, -9.4, -4.7, 0, 4.7, 9.4, 14.1, 18.8]}[n_]
    check(len(sn) == n_ * 3 and all(not s.rotation_snap and s.rotation is None for s in sn.values())
          and abs(sn[2].position[2] - (1.5272 + lift_y)) < 1e-6,
          "a stand has 3 plain card snap points (no orientation) for each of its pedestals")
    dl = g.southStand.positionToLocal(g.dropped.pos)
    check(abs(dl.x - xs_[1]) < 1e-6 and abs(dl.y - (0.8345 + lift_y)) < 1e-6 and abs(dl.z - (-9.2648 - lift_z)) < 1e-6
          and g.dropped.rot.y == 270 and abs(g.dropped.rot.z - 16.492) < 1e-3
          and g.onBoardCard.pos.x == 3 and g.onBoardCard.pos.z == -4,
          "a card dropped a little off a slot is set square into its resting spot (where spawned cards lie); one dropped "
          "on the board is left alone")
    lua.execute("dropped.destroyed = true; onBoardCard.destroyed = true")
    g.spawnPokemon("Gengar", "Grey")
    check(abs(calls.spawned[n + 5].position.x - (-35)) < 0.01, "a spectator's Pokemon appears in the left strip")

    # full lists: shown to whoever has the panel open with an empty search box, hidden while typing or closed
    green = lua.table_from({"color": "Green"})
    g.toolClick(player, "-1", "tool_items")     # (it was open: this closes it)
    g.searchChanged(player, "", "itemsIn_White")
    g.toolClick(player, "-1", "tool_items")
    check(calls.attrs["itemsList.active"] == "true" and calls.attrs["itemsList.visibility"] == "White",
          "opening the item panel shows White the full item list")
    g.toolClick(green, "-1", "tool_items")
    check(calls.attrs["itemsList.visibility"] == "White|Green" and calls.attrs["itemsListCover.visibility"] == "White|Green",
          "Green opening it too adds Green to the list's viewers (and its cover's)")
    g.searchChanged(player, "sitrus", "itemsIn_White")
    check(calls.attrs["itemsList.visibility"] == "Green" and calls.attrs["itemsRes_White_1.active"] == "true",
          "typing hides the list for White only, and shows White's search results")
    check(calls.attrs["items_White.height"] == 86 + 10 * 32 + 20, f"the item panel keeps its full size while typing ({calls.attrs['items_White.height']})")
    g.searchChanged(player, "", "itemsIn_White")
    check(calls.attrs["itemsList.visibility"] == "White|Green", "clearing the search box brings the list back")
    g.closePanel(green); g.closePanel(player)
    check(calls.attrs["itemsList.active"] == "false" and calls.attrs["itemsListCover.active"] == "false", "closing both panels hides the list")

    # tucking the toolbar away: for the clicking player only, with their open panel
    everyone = "White|Brown|Red|Orange|Yellow|Green|Teal|Blue|Purple|Pink|Grey|Black"
    g.toolClick(player, "-1", "tool_items")
    g.toolClick(green, "-1", "tool_items")
    g.barCollapse(player)
    check(calls.attrs["toolbar.visibility"] == everyone.replace("White|", "") and calls.attrs["toolbar.active"] == "true"
          and calls.attrs["barTab.visibility"] == "White" and calls.attrs["barTab.active"] == "true"
          and calls.attrs["barTab.textColor"] == "#DCE1E5",
          "the strip hides the toolbar from White alone, who sees the tab instead")
    check(calls.attrs["items_White.active"] == "false" and calls.attrs["items_Green.active"] == "true"
          and calls.attrs["itemsList.visibility"] == "Green",
          "White's open panel goes with it; Green's stays")
    g.barCollapse(green)
    check(calls.attrs["barTab.visibility"] == "White|Green" and "Green" not in calls.attrs["toolbar.visibility"],
          "a second player tucking theirs away joins the tab's viewers")
    g.barExpand(player)
    check(calls.attrs["toolbar.visibility"] == everyone.replace("Green|", "") and calls.attrs["barTab.visibility"] == "Green",
          "the tab brings White's toolbar back; Green's stays away")
    g.barExpand(green)
    check(calls.attrs["toolbar.visibility"] == everyone and calls.attrs["toolbar.active"] == "true"
          and calls.attrs["barTab.active"] == "false",
          "with every toolbar out again the tab is switched off")
    i = list(g.listNames["items"].values()).index("Sitrus Berry") + 1
    n = len(calls.spawned)
    g.listPick(player, "-1", f"itemsAll_{i}")
    check(len(calls.spawned) == n + 1 and calls.spawned[n + 1].data.Nickname == "Sitrus Berry", "clicking Sitrus Berry in the list spawns it")

    # HP signs: each pedestal's sign shows the HP of its Pokemon; typing sets or changes it. A Pokemon taken off its
    # pedestal leaves a phantom there (and the sign keeps its HP); put on another pedestal, that one takes it over.
    lua.execute(r"""
      local keep = {}   -- clear the Pokemon spawned by earlier checks (one is on pedestal 1)
      for _, o in ipairs(objects) do if not (o.hasTag and o.hasTag("Pokemon")) then keep[#keep + 1] = o end end
      objects = keep
      pedestalUI = {}
      south = {}
      for _, p in ipairs(standPedestals(southStand)) do south[#south + 1] = p.obj end
      function mon(name, guid, ped)
        local m = stub({ memo = JSON.encode({ pokemon = name }), guid = guid, name = "Custom_Model", tags = { "Pokemon" } })
        m.pos = ped and (ped.getPosition() + Vector(0, 0.25, 0)) or Vector(0, 3.3, 0)
        m.getPosition = function() return m.pos end
        m.setPosition = function(v) m.pos = Vector(v[1] or v.x, v[2] or v.y, v[3] or v.z) end
        m.getName = function() return name end
        return m
      end
      hpFig = mon("Gengar", "abc123", south[1])
      refreshPedestals()
    """)
    h, gmax = g.hpFig, json.loads((REPO / "data" / "pokemon.json").read_text(encoding="utf-8"))["Gengar"]["hp"]
    peds = g.south

    def ui(i):
        root = ET.fromstring("<root>" + (peds[i].uiXml or "") + "</root>")
        return {e.get("id"): e for e in root.iter() if e.get("id")}, [p for p in root if p.tag == "Panel"], root

    ids, panels, root = ui(1)
    p1 = peds[1].guid
    f1 = ids[f"hpIn_{p1}_F"]
    check(len(panels) == 2 and json.loads(h.memo).get("hp") == gmax and f1.get("text") == str(gmax)
          and panels[0].get("active") == "true" and ui(2)[1][0].get("active") == "false"
          and json.loads(peds[1].memo)["mon"] == "abc123",
          f"pedestal 1's sign shows the Gengar on it ({gmax}/{gmax}), which is now its Pokemon; empty pedestals' signs are blank")
    check((panels[0].get("rotation"), panels[1].get("rotation")) == ("-90 0 0", "90 0 180")
          and panels[0].get("position") == "0 -3 -280" and panels[1].get("position") == "0 3 -280",
          "a label on each face of the sign floating above the pedestal, facing out")
    bench = ids.get(f"bench_{p1}")
    assets = {a.name: a.url for a in peds[1].assets.values()}
    check(bench is not None and bench.get("onClick") == "Global/benchClicked" and bench.get("position") == "120 -4 -280"
          and bench.get("rotation") == "-90 0 0" and bench.get("tooltip") is None
          and assets.get("bench", "").endswith("ui/icons/spectate-v3.png") and not any(k.startswith("ph_") for k in assets)
          and not any((e.get("image") or "").startswith("ph_") for e in root.iter("Image")),
          "while the stand holds 9, a bench button stands beside the sign, facing its player; no phantom while Gengar stands on it")

    def hp():
        return json.loads(h.memo)["hp"]
    lua.execute("""
      signSets = 0
      local set = south[1].UI.setXml
      south[1].UI.setXml = function(x) signSets = signSets + 1 set(x) end
    """)
    g.hpEdited(player, "-35", f"hpIn_{p1}_F")
    check(g.signSets == 1, f"an entry sets the sign again once, not three times: a second entry straight after is not cut short ({g.signSets})")
    check(f1.get("onValueChanged") == "Global/hpTyped" and f1.get("onMouseEnter") == "Global/hpEntered"
          and f1.get("onMouseExit") == "Global/hpLeft", "the sign's box reports the pointer coming and going and each keystroke")
    g.hpEntered(player, "", f"hpIn_{p1}_F")
    lua.execute("pedestalUI[south[1].guid].xml = nil; refreshPedestals()")
    check(g.signSets == 1, "a sign is not set again while the pointer is over its box (a click there would be dropped)")
    g.hpLeft(player, "", f"hpIn_{p1}_F")
    check(g.signSets == 2, "what was held back is done once the pointer leaves")
    g.hpLeft(player, "", f"hpIn_{p1}_F")
    check(g.signSets == 2, "leaving again does nothing more")
    g.hpEntered(player, "", f"hpIn_{p1}_F")
    g.hpTyped(player, "-", f"hpIn_{p1}_F")
    g.hpLeft(player, "", f"hpIn_{p1}_F")
    lua.execute("pedestalUI[south[1].guid].xml = nil; refreshPedestals()")
    check(g.signSets == 2, "while someone is typing in a sign it is not set again, wherever the pointer goes")
    check(hp() == gmax - 35 and ui(1)[0][f"hpIn_{p1}_B"].get("text") == str(gmax - 35),
          "typing -35 on the sign takes 35 HP from that Pokemon and updates both faces")
    g.hpEdited(player, "+500", f"hpIn_{p1}_B")
    check(hp() == gmax and g.signSets == 3 and ui(1)[0][f"hpIn_{p1}_F"].get("text") == str(gmax),
          "+500 heals only up to the max; the entry ending sets the sign again")
    g.hpEdited(player, "120/230", f"hpIn_{p1}_F")
    check(hp() == 120, "typing a number sets it (a trailing /max is ignored)")
    g.hpEdited(player, "0", f"hpIn_{p1}_F")
    check(hp() == 0 and ui(1)[0][f"hpIn_{p1}_F"].get("textColor") == "#FF6B6B", "0 HP turns the number red")
    g.hpEdited(player, "lots", f"hpIn_{p1}_F")
    check(hp() == 0 and ui(1)[0][f"hpIn_{p1}_F"].get("text") == "0", "something that isn't a number changes nothing")

    lua.execute("hpFig.pos = Vector(0, 3.3, 0); refreshPedestals()")   # deployed on the board
    ids, panels, root = ui(1)
    ph = [e for e in root.iter("Image") if e.get("image") == "ph_gengar"]
    assets = {a.name: a.url for a in peds[1].assets.values()}
    check(len(ph) == 1 and ph[0].get("rotation") == "-90 0 0" and ph[0].get("position") == "0 0 -138"
          and ph[0].get("raycastTarget") == "false" and assets.get("ph_gengar", "").endswith("figures/gengar.webp")
          and panels[0].get("active") == "true" and ids[f"hpIn_{p1}_F"].get("text") == "0"
          and json.loads(peds[1].memo)["mon"] == "abc123",
          "taken to the board, Gengar leaves a see-through phantom of its picture on its pedestal, and the sign keeps its HP")
    n = len(calls.spawned)
    g.spawnPokemon("Absol", "White")
    check(abs(calls.spawned[n + 1].position.x - (-14.1)) < 0.01, "a new Pokemon skips the phantom's pedestal")
    lua.execute("objects[#objects].destroyed = true")
    lua.execute("hpFig.pos = south[3].getPosition() + Vector(0, 0.25, 0); refreshPedestals()")   # onto pedestal 3
    check(ui(3)[1][0].get("active") == "true" and json.loads(peds[3].memo)["mon"] == "abc123"
          and "mon" not in json.loads(peds[1].memo) and ui(1)[1][0].get("active") == "false"
          and not any((e.get("image") or "").startswith("ph_") for e in ui(1)[2].iter("Image")),
          "put on another pedestal, that one takes it over (its sign shows the HP); the first is empty again")
    lua.execute("hpFig.pos = south[1].getPosition() + Vector(0, 0.25, 0); refreshPedestals()")
    lua.execute("other = mon('Abra', 'abra01', nil); hpFig.pos = Vector(0, 3.3, 0); refreshPedestals()")
    lua.execute("other.pos = south[1].getPosition() + Vector(0, 0.25, 0); refreshPedestals()")
    check(json.loads(peds[1].memo)["mon"] == "abra01", "another Pokemon put on a phantom's pedestal takes it over")
    lua.execute("other.destroyed = true; hpFig.pos = south[1].getPosition() + Vector(0, 0.25, 0); refreshPedestals()")
    lua.execute("hpFig.destroyed = true; refreshPedestals()")
    check("mon" not in json.loads(peds[1].memo) and ui(1)[1][0].get("active") == "false",
          "a pedestal whose Pokemon is deleted is empty again")

    # benching: the button sends a pedestal's Pokemon to its player's half of the spectator stand; once 3 of the 9
    # are sat out, their pedestals and cards go and the other 6 slide to the usual spacing with their Pokemon and cards
    lua.execute(r"""
      gen = mon("Gengar", "gen001", nil)
      gen.pos = Vector(5, 1.4, 5)   -- out on the board: benched from there
      south[1].memo = JSON.encode({ mon = "gen001" })
      abra = mon("Abra", "abra02", south[3])
      function card(x)
        local c = stub({ type = "Card", tags = { "Item" } })
        c.pos = southStand.positionToWorld(Vector(x, STAND.cards.items.y, STAND.cards.items.z))
        c.getPosition = function() return c.pos end
        c.setPosition = function(v) c.pos = Vector(v[1] or v.x, v[2] or v.y, v[3] or v.z) end
        return c
      end
      for _, o in ipairs(objects) do if o.type == "Card" then o.destroyed = true end end   -- the cards dealt earlier
      card3, card4 = card(-9.4), card(-4.7)
      genItem = card(-18.8)
      genSkill = card(-18.8)
      genSkill.tags = { "WarriorSkill" }
      genSkill.pos = southStand.positionToWorld(Vector(-18.8, STAND.cards.skills.y, STAND.cards.skills.z))
      refreshPedestals()
      benchClicked(nil, nil, "bench_" .. south[1].guid)
    """)
    gp, gi, gs = g.gen.pos, g.genItem.pos, g.genSkill.pos
    check(abs(gi.x - 39.65) < 1e-6 and abs(gi.z - (-12.5)) < 1e-6 and abs(gs.x - 39.65) < 1e-6 and abs(gs.z - (-12.5)) < 1e-6
          and abs(gs.y - (0.961 + 2.6 + 0.02)) < 1e-6 and abs(gi.y - (0.961 + 2.6 + 0.05)) < 1e-6
          and g.genItem.rot.y == 0 and g.genItem.locked is False
          and json.loads(g.gen.memo)["cards"] == [g.genSkill.guid, g.genItem.guid],
          "its cards fly along and lie stacked beside its seat (the skill below, the item on top), reading from the board side")
    check(abs(gp.x - 37.1) < 1e-6 and abs(gp.z - (-12.5)) < 1e-6 and abs(gp.y - (0.961 + 2.6 + 0.25 + 0.02)) < 1e-6
          and json.loads(g.south[1].memo).get("benched") and "mon" not in json.loads(g.south[1].memo)
          and g.gen.locked is False and not g.flying["gen001"] and f"bench_{p1}" not in (peds[1].uiXml or ""),
          "the bench button flies Gengar to the near half's first spectator seat (the player's end); its pedestal is sat out")
    lua.execute(r"""
      north = {}
      for _, p in ipairs(standPedestals(northStand)) do north[#north + 1] = p.obj end
      farMon = mon("Onix", "onix77", north[1])
      farMon.rot = Vector(0, 180, 0)   -- turned to its player, like everything on the far stand
      refreshPedestals()
      benchClicked(nil, nil, "bench_" .. north[1].guid)
    """)
    fp = g.farMon.pos
    check(g.gen.rot.y == 0 and g.farMon.rot.y == 0 and fp.z > 0 and abs(fp.x - 37.1) < 1e-6,
          "benched Pokemon of both players look at the board (yaw 0: a standee looks to its art's left, -x), "
          "not the far player's away from it")
    lua.execute('benchClicked(nil, nil, "bench_" .. south[2].guid)')   # an empty pedestal is just sat out
    check(json.loads(g.south[2].memo).get("benched") and len(list(g.pedsOf(g.southStand).values())) == 9,
          "an empty pedestal can be sat out too; with 2 out the stand still holds 9")
    lua.execute('benchClicked(nil, nil, "bench_" .. south[4].guid)')
    xs = list(g.pedsOf(g.southStand).values())
    six = [-17.625, -10.575, -3.525, 3.525, 10.575, 17.625]
    check(len(xs) == 6 and all(abs(a - b) < 1e-6 for a, b in zip(xs, six)) and g.south[1].destroyed and g.south[4].destroyed
          and g.card4.destroyed and not g.card3.destroyed and abs(g.card3.pos.x - (-17.625)) < 1e-6
          and not g.genItem.destroyed and abs(g.genItem.pos.x - 39.65) < 1e-6
          and abs(g.abra.pos.x - (-17.625)) < 1e-6 and json.loads(g.southStand.memo)["slots"] == 6
          and len(g.southStand.snaps) == 18 and not g.sliding[g.southStand.guid]
          and all("bench_" not in (p.uiXml or "") for p in (g.south[3], g.south[5])),
          "the third sat out: their pedestals go (and cards left in their columns; Gengar's stay with it); the other 6 "
          "slide to the usual spacing with Abra and its card")
    n = len(calls.spawned)
    g.spawnCard("items", "Sitrus Berry", "White")
    check(abs(calls.spawned[n + 1].position.x - (-10.575)) < 0.01, "cards now go in the 6 columns (the first is Abra's)")

    # a new map: the stands go back to 9 and everyone comes home (the benched to the free pedestals)
    lua.execute("resetStands()")
    xs = list(g.pedsOf(g.southStand).values())
    check(len(xs) == 9 and all(abs(a - b) < 1e-6 for a, b in zip(xs, nine)) and json.loads(g.southStand.memo)["slots"] == 9
          and len(g.southStand.snaps) == 27 and abs(g.abra.pos.x - (-9.4)) < 1e-6 and abs(g.card3.pos.x - (-9.4)) < 1e-6
          and abs(g.gen.pos.x - (-18.8)) < 1e-6 and abs(g.gen.pos.z - (-28.0)) < 1e-6
          and all("home" not in json.loads(p.obj.memo or "{}") for p in g.standPedestals(g.southStand).values())
          and "home" not in json.loads(g.gen.memo),
          "picking a map: the stand goes back to 9 just as it was: Abra (and its card) slides back to slot 3, the sat-out "
          "pedestals reappear in slots 1, 2 and 4, and Gengar flies home to slot 1")
    # (lift_y, lift_z: a slot's resting spot, from the spawning checks above)
    gi, gs = g.genItem.pos, g.genSkill.pos
    check(abs(gi.x - (-18.8)) < 1e-6 and abs(gi.z - (-26.4 - 4.5856 - lift_z)) < 0.01 and abs(gi.y - (0.961 + 2.2198 + lift_y)) < 0.01
          and abs(gs.x - (-18.8)) < 1e-6 and abs(gs.z - (-26.4 - 9.2648 - lift_z)) < 0.01 and g.genItem.rot.y == 270
          and "cards" not in json.loads(g.gen.memo),
          "and its cards fly back with it, each to its own row in its old column")

    # paste list: the sheet's TTS list cell (copied, it comes in quotes), a copied range of the sheet (tabs, the
    # sheet's column order) or a typed list; names however they're written; unknown ones in red. Spawn fills the
    # stand's slots in order (over whatever is there); Clear, clicked twice, takes the side's Pokemon and cards away.
    lua.execute(r"""
      for _, o in ipairs(objects) do if o.hasTag("Pokemon") or o.type == "Card" then o.destroyed = true end end
      pasteText = '"TTS Export\nAurorus | Weather Stone | Snow Warning | -\nIron Bundle | Dumbell | Quark Drive | Mighty Blow\n'
        .. 'tyranitar | TYRANITARITE | sand-stream | bustle\nPikachuu | Dumbel | Levitate | -\n"'
      pasted = parseTeamList(pasteText)
      oldOrder = parseTeamList("Iron Bundle | Dumbell | Mighty Blow | Quark Drive\nCharizard | - | Levitat | Brace4Impact")
      ranged = parseTeamList("Mighty Blow\tDumbell\tQuark Drive\tIron Bundle\n\tWeather Stone\tSnow Warning\tAurorus\n")
      typed = parseTeamList("My Friday team\r\nCharizard\r\n\r\n")
    """)
    rows = from_lua(g.pasted)
    check(len(rows) == 4 and rows[0] == {"dex": "Aurorus", "items": "Weather Stone", "abilities": "Snow Warning", "bad": {}}
          and rows[1] == {"dex": "Iron Bundle", "items": "Dumbell", "skills": "Mighty Blow", "abilities": "Quark Drive", "bad": {}}
          and rows[2] == {"dex": "Tyranitar", "items": "Tyranitarite", "skills": "Bustle", "abilities": "Sand Stream", "bad": {}},
          f"the sheet's list cell reads as its rows: the title and the quotes skipped, '-' an empty slot, names in any case ({rows[:3]})")
    check(rows[3].get("abilities") == "Levitate" and "dex" not in rows[3]
          and rows[3]["bad"] == [{"text": "Pikachuu", "pos": "dex"}, {"text": "Dumbel", "pos": "items"}],
          f"names in none of the lists are kept as unknown, with their column ({rows[3]})")
    old = from_lua(g.oldOrder)
    check(list(g.PASTE_FIELDS.values()) == ["dex", "items", "abilities", "skills"]
          and old[0] == {"dex": "Iron Bundle", "items": "Dumbell", "skills": "Mighty Blow", "abilities": "Quark Drive", "bad": {}}
          and old[1]["bad"] == [{"text": "Levitat", "pos": "abilities"}, {"text": "Brace4Impact", "pos": "skills"}],
          f"a row is Pokémon | Item | Ability | Warrior Skill (an unknown name is called by its column); a list in the "
          f"older order (the skill third) still reads, each name finding its own list ({old})")
    rows = from_lua(g.ranged)
    check(rows == [{"dex": "Iron Bundle", "items": "Dumbell", "skills": "Mighty Blow", "abilities": "Quark Drive", "bad": {}},
                   {"dex": "Aurorus", "items": "Weather Stone", "abilities": "Snow Warning", "bad": {}}],
          "a range copied from the sheet (tabs; Skill, Item, Ability, Pokemon) reads the same: each name finds its own list")
    check(from_lua(g.typed) == [{"dex": "Charizard", "bad": {}}], "a typed list: one Pokemon a line, a title line skipped")
    crlf = from_lua(g.parseTeamList('  "TTS Export\r\nAurorus | ""Weather Stone"" | Snow Warning | -\r\n"  '))
    check(crlf == [{"dex": "Aurorus", "items": "Weather Stone", "abilities": "Snow Warning", "bad": {}}],
          f"Windows line ends, spaces round the copied cell and its doubled quotes are all handled ({crlf})")
    reader = src[src.index("local function isSpace(b)"):src.index("-- A preview row:")]
    reader = reader[:reader.index("function parseTeamRow")] + reader[reader.index("function parseTeamList"):]
    check(not re.search(r"g?match\(|gsub\(|:find\([^)]*\)(?<!true\))", reader),
          "the pasted text is read with plain find/sub/byte only (TTS: 'pattern too complex' on a whole list)")

    g.searchChanged(player, "", "dexIn_White")   # nothing searched: no result rows
    g.pasteChanged(player, g.pasteText)
    v = calls["values"]
    check(v["pasteRow_White_1"] == "1   <b>Aurorus</b>\n       Weather Stone  ·  Snow Warning"
          and v["pasteRow_White_4"] == ('4   <textcolor color="#FF6B6B">Pikachuu?</textcolor>\n'
                                         '       Levitate  ·  <textcolor color="#FF6B6B">Dumbel?</textcolor>')
          and calls.attrs["pasteRow_White_4.active"] == "true" and calls.attrs["pasteRow_White_5.active"] == "false"
          and calls.attrs["dex_White.height"] == 86 + g.PASTE_EXTRA + 4 * 40,
          "the panel shows the 4 rows it read (each Pokemon over its cards, unknown names in red) and grows to fit them")
    g.searchChanged(player, "char", "dexIn_White")
    hits = len([i for i in range(1, 9) if calls.attrs[f"dexRes_White_{i}.active"] == "true"])
    check(hits > 0 and calls.attrs["dex_White.height"] == 86 + hits * 32 + g.PASTE_EXTRA + 4 * 40,
          f"searching as well: the panel holds the results ({hits}) and the paste list together")
    g.searchChanged(player, "", "dexIn_White")
    rows_xml = "".join(f"<Text>{v[f'pasteRow_White_{i}']}</Text>" for i in range(1, 10))
    ET.fromstring("<root>" + rows_xml + "</root>")   # TTS re-parses a Text's value as XML on every UI rebuild
    g.pasteChanged(player, "Absol | <Leftovers> & Co")
    check(v["pasteRow_White_1"] == '1   <b>Absol</b>\n       <textcolor color="#FF6B6B">Leftovers  Co?</textcolor>'
          and all(v[f"pasteRow_White_{i}"] == " " for i in range(2, 10)),
          "the rows stay valid XML (TTS's <textcolor>, no < > & from the typed text), and a shorter list blanks the rest")
    g.pasteChanged(player, g.pasteText)

    def spawned_since(n):
        return [calls.spawned[i] for i in range(n + 1, len(calls.spawned) + 1)]
    n = len(calls.spawned)
    g.pasteSpawn(player)
    new = spawned_since(n)
    mons = [(x.data.Nickname, round(x.position.x, 3), round(x.position.y, 3), round(x.position.z, 3), json.loads(x.data.Memo)["owner"])
            for x in new if x.data.Tags[1] == "Pokemon"]
    cards = {(x.data.Nickname, round(x.position.x, 3), round(x.position.z - (-26.4 - lift_z), 4), json.loads(x.data.Memo)["owner"])
             for x in new if x.data.Name == "CardCustom"}
    top = round(0.961 + 2.6 + 0.25 + 0.5, 3)
    check(mons == [("Aurorus", -18.8, top, -28.0, "White"), ("Iron Bundle", -14.1, top, -28.0, "White"),
                   ("Tyranitar", -9.4, top, -28.0, "White")],
          f"Spawn puts each row's Pokemon on its own pedestal, in order from the player's left ({mons})")
    check(cards == {("Weather Stone", -18.8, -4.5856, "White"), ("Snow Warning", -18.8, -6.9252, "White"),
                    ("Dumbell", -14.1, -4.5856, "White"), ("Mighty Blow", -14.1, -9.2648, "White"), ("Quark Drive", -14.1, -6.9252, "White"),
                    ("Tyranitarite", -9.4, -4.5856, "White"), ("Bustle", -9.4, -9.2648, "White"), ("Sand Stream", -9.4, -6.9252, "White"),
                    ("Levitate", -4.7, -6.9252, "White")},
          f"and its cards in that column, each in its row (row 4's Levitate too, though its Pokemon is unknown) ({sorted(cards)})")
    n = len(calls.spawned)
    g.pasteSpawn(player)
    check(len(calls.spawned) == n + 12, "Spawn again without Clear: the same again, on top of what's there")
    n = len(calls.spawned)
    g.pasteChanged(green, "Charizard | Sitrus Berry")
    g.pasteSpawn(green)
    far = spawned_since(n)
    check([(x.data.Nickname, round(x.position.x, 3), round(x.position.z, 3)) for x in far]
          == [("Charizard", 18.8, 28.0), ("Sitrus Berry", 18.8, round(26.4 + 4.5856 + lift_z, 3))],
          "a far-side player's list fills the far stand, from that player's left")

    lua.execute(r"""
      loose = mon("Abra", "abra77", standPedestals(southStand)[5].obj)   -- no owner, on a near pedestal
      redMon = mon("Onix", "onix01", nil)                                  -- Red's (the near side too), on the board
      redMon.memo = JSON.encode({ pokemon = "Onix", owner = "Red" })
      blueMon = mon("Absol", "absol1", nil)                                -- Blue's (the far side), on the board
      blueMon.memo = JSON.encode({ pokemon = "Absol", owner = "Blue" })
      pileCard = stub({ type = "Card", tags = { "Item" } })               -- a benched Pokemon's card by its seat
      pileCard.pos = seatCardSpot(spectatorSeats(southStand)[2], 1)
      pileCard.getPosition = function() return pileCard.pos end
      pileCard.getName = function() return "Leftovers" end
      function census()
        local m, c = {}, {}
        for _, o in ipairs(getAllObjects()) do
          if o.hasTag("Pokemon") then m[#m + 1] = o.getName() elseif o.type == "Card" then c[#c + 1] = o.getName() end
        end
        table.sort(m); table.sort(c)
        return { mons = m, cards = c }
      end
      before = census()
    """)
    g.pasteClear(player)
    after = from_lua(g.census())
    check(after == {"mons": ["Absol", "Charizard"], "cards": ["Sitrus Berry"]}
          and len(from_lua(g.before)["mons"]) > 2
          and len(list(g.pedsOf(g.southStand).values())) == 9
          and not any(json.loads(p.obj.memo or "{}").get("mon") or json.loads(p.obj.memo or "{}").get("benched")
                      for p in g.standPedestals(g.southStand).values()),
          f"one click on Clear clears the near side: White's and Red's Pokemon, the ownerless one on its pedestal, its cards "
          f"(and the one by its spectator seat); the far side's stay; 9 empty pedestals ({after})")

    # map changes mid-slide (the user's reports): the third sit-out starts the stand sliding to 6, and while it slides
    # a deeper map is picked (the table stretches, the stands move). Pokemon on the board are frozen before the board
    # goes; the stand's reset waits for its slide and then runs; pedestals end exactly in their slots at the stand's
    # new place; everyone flies home, benched ones with the cards still in their piles (a skill given away stays);
    # a Pokemon of no pedestal goes to its side's first free one. Phantoms of different Pokemon have different names.
    g.refreshMaps("White")
    lua.execute(r"""
      for _, o in ipairs(objects) do
        if o.hasTag and (o.hasTag("Pokemon") or o.type == "Card" or o.hasTag("ArenaPiece")) then o.destroyed = true end
      end
      realFrames, realTime = Wait.frames, Wait.time
      queue, timers = {}, {}
      function pump(n) for _ = 1, n do local q = queue; queue = {}; for _, f in ipairs(q) do f() end end end
      function pumpAll() local k = 0 while #queue > 0 and k < 5000 do pump(1) k = k + 1 end end
      south = {}
      for _, p in ipairs(standPedestals(southStand)) do south[#south + 1] = p.obj end
      gengar, abra, onix = mon("Gengar", "gen900", south[1]), mon("Golem", "abr900", south[2]), mon("Steelix", "onx900", south[3])
      function cardAt(tag, row, x)
        local c = stub({ type = "Card", tags = { tag } })
        c.pos = southStand.positionToWorld(Vector(x, STAND.cards[row].y, STAND.cards[row].z))
        c.getPosition = function() return c.pos end
        c.setPosition = function(v) c.pos = Vector(v[1] or v.x, v[2] or v.y, v[3] or v.z) end
        return c
      end
      gItem, gSkill = cardAt("Item", "items", SLOTS[9][1]), cardAt("WarriorSkill", "skills", SLOTS[9][1])
      aItem, aAbility = cardAt("Item", "items", SLOTS[9][2]), cardAt("Ability", "abilities", SLOTS[9][2])
      -- TTS merges a pile of cards into a deck as they settle: a deck stand-in that gives its cards back (the last one
      -- as its remainder, the deck gone)
      function makeDeck(cards, pos)
        local d = stub({ type = "Deck", tags = {} })
        d.pos, d.inner = pos, {}
        for _, c in ipairs(cards) do d.inner[#d.inner + 1] = { guid = c.guid, tags = c.tags }; c.destroyed = true end
        d.getPosition = function() return d.pos end
        d.getObjects = function() local out = {} for i, e in ipairs(d.inner) do out[i] = { guid = e.guid } end return out end
        local function card(e, at)
          local c = stub({ type = "Card", tags = e.tags, guid = e.guid })
          c.pos = at
          c.getPosition = function() return c.pos end
          c.setPosition = function(v) c.pos = Vector(v[1] or v.x, v[2] or v.y, v[3] or v.z) end
          return c
        end
        d.takeObject = function(t)
          local idx = nil
          for i, e in ipairs(d.inner) do if e.guid == t.guid then idx = i end end
          local c = card(table.remove(d.inner, idx), Vector(t.position[1], t.position[2], t.position[3]))
          if #d.inner == 1 then d.remainder = card(d.inner[1], d.pos); d.inner = {}; d.destroyed = true end
          if t.callback_function then t.callback_function(c) end
          return c
        end
        return d
      end
      refreshPedestals()
      benchClicked(nil, nil, "bench_" .. south[1].guid)   -- Gengar and its two cards to the spectator stand
      benchClicked(nil, nil, "bench_" .. south[2].guid)   -- Golem and its item and ability
      aItemGuid, aAbilityGuid = aItem.guid, aAbility.guid
      golemDeck = makeDeck({ aItem, aAbility }, seatCardSpot(getObjectFromGUID(JSON.decode(abra.memo).seat), 0))
      gSkill.pos = Vector(0, 1.5, 0)                      -- a player gives Gengar's skill to someone on the board
      onix.pos = Vector(5, 1.4, -5)                       -- Steelix deployed (its pedestal keeps it)
      abra.pos = abra.pos                                 -- (Golem stays on its seat)
      stray = mon("Absol", "abs900", nil); stray.pos = Vector(-5, 1.4, -8)
      stray.memo = JSON.encode({ pokemon = "Absol", owner = "White" })   -- White's, but no pedestal's
      farStray = mon("Charizard", "eev900", nil); farStray.pos = Vector(8, 1.4, 6)   -- nobody's, on the far half
      refreshPedestals()
      phantomNames = {}
      for _, p in ipairs(standPedestals(southStand)) do
        for _, a in ipairs(p.obj.assets or {}) do if a.name:sub(1, 3) == "ph_" then phantomNames[#phantomNames + 1] = a.name end end
      end
      Wait.frames = function(f) queue[#queue + 1] = f end   -- from here, frames and timers run when pumped
      Wait.time = function(f) timers[#timers + 1] = f end
      benchClicked(nil, nil, "bench_" .. south[4].guid)   -- the third sat out: the stand starts sliding to 6
      pump(20)
      midSlide = sliding[southStand.guid] == true
    """)
    check(g.midSlide and sorted(from_lua(g.phantomNames)) == ["ph_steelix"],
          "(set-up: Steelix's pedestal shows its phantom under Steelix's own name; the stand is mid-slide)")
    g.mapPick(player, "-1", row("Nixtorm"))
    froze = all(o.locked and g.frozen[o.guid] for o in (g.onix, g.stray)) and g.pendingReset[g.southStand.guid]
    lua.execute("pumpAll(); for _, f in ipairs(timers) do f() end; timers = {}")
    stand_z = 58.4775 / 2 + 0.4095
    peds = list(g.standPedestals(g.southStand).values())
    local_ = [g.southStand.positionToLocal(p.obj.getPosition()) for p in peds]
    check(froze, "picking a map freezes the Pokemon on the board where they are (the board goes), and a stand still "
                 "sliding is reset once its slide ends")
    check(abs(g.southStand.getPosition().z + stand_z) < 1e-6 and json.loads(g.southStand.memo)["slots"] == 9 and len(peds) == 9
          and all(abs(l.x - x) < 1e-6 and abs(l.y - 2.6) < 1e-6 and abs(l.z + 1.6) < 1e-6 for l, x in zip(local_, [-18.8, -14.1, -9.4, -4.7, 0, 4.7, 9.4, 14.1, 18.8]))
          and not g.sliding[g.southStand.guid] and not any(json.loads(p.obj.memo or "{}").get("benched") for p in peds),
          "the stand that was sliding when the map changed ends with its 9 pedestals exactly in their slots where the "
          "stand now is (no zigzag), nobody sat out")

    def on(mon, i):
        q, t = mon.getPosition(), peds[i - 1].obj.getPosition()
        return abs(q.x - t.x) < 1e-6 and abs(q.z - t.z) < 1e-6 and abs(q.y - (t.y + 0.27)) < 1e-6
    check(on(g.gengar, 1) and on(g.abra, 2) and on(g.onix, 3) and on(g.stray, 4)
          and not any(o.locked for o in (g.gengar, g.abra, g.onix, g.stray, g.farStray)) and not list(g.frozen.keys()),
          "everyone flies home and is let go: the benched to the slots they left, Steelix from the board to its own pedestal, "
          "White's Absol (no pedestal) to the first free one")
    gi = g.southStand.positionToLocal(g.gItem.getPosition())
    ai = g.southStand.positionToLocal(g.getObjectFromGUID(g.aItemGuid).getPosition())
    ab = g.southStand.positionToLocal(g.getObjectFromGUID(g.aAbilityGuid).getPosition())
    lift_y_, lift_z_ = lift_y, lift_z
    check(abs(gi.x + 18.8) < 1e-6 and abs(gi.y - (2.2198 + lift_y_)) < 1e-3 and abs(gi.z - (-4.5856 - lift_z_)) < 1e-3
          and abs(ai.x + 14.1) < 1e-6 and abs(ai.y - (2.2198 + lift_y_)) < 1e-3
          and abs(ab.x + 14.1) < 1e-6 and abs(ab.y - (1.5272 + lift_y_)) < 1e-3 and abs(ab.z - (-6.9252 - lift_z_)) < 1e-3
          and g.golemDeck.destroyed and g.gSkill.pos.x == 0 and g.gSkill.pos.z == 0
          and not any(k in json.loads(g.gengar.memo) for k in ("cards", "home", "seat")),
          "benched Pokemon's cards fly home with them to their columns, where the stand now is, also out of a pile "
          "TTS merged into a deck; the skill a player gave away stays where they put it")
    np_ = g.standPedestals(g.northStand)[1].obj.getPosition()
    fq = g.farStray.getPosition()
    check(abs(fq.x - np_.x) < 1e-6 and abs(fq.z - np_.z) < 1e-6,
          "a Pokemon of nobody's on the far half goes to the far stand's first free pedestal")
    lua.execute("Wait.frames, Wait.time = realFrames, realTime")
    g.mapPick(player, "-1", row("Greenleaf"))   # (16 tiles: the stands back where they were)
    lua.execute(r"""
      for _, o in ipairs(objects) do if o.hasTag and (o.hasTag("Pokemon") or o.type == "Card") then o.destroyed = true end end
      refreshPedestals()
      local s = standPedestals(southStand)
      a1, a2 = mon("Gengar", "gen901", nil), mon("Golem", "abr901", nil)
      s[1].obj.memo = JSON.encode({ mon = "gen901" }); s[2].obj.memo = JSON.encode({ mon = "abr901" })
      refreshPedestals()
      names = {}
      for i = 1, 2 do for _, a in ipairs(s[i].obj.assets or {}) do if a.name ~= "bench" then names[i] = a.name .. "=" .. a.url end end end
      xmlImg = {}
      for i = 1, 2 do xmlImg[i] = (s[i].obj.uiXml or ""):match('image="(ph_[^"]+)"') end
    """)
    nm, xi = from_lua(g.names), from_lua(g.xmlImg)
    check(nm[0].startswith("ph_gengar=") and nm[0].endswith("figures/gengar.webp") and nm[1].startswith("ph_golem=")
          and xi == ["ph_gengar", "ph_golem"],
          f"two Pokemon off their pedestals: each phantom has its own picture name, so they can't show each other ({xi})")
    lua.execute("for _, o in ipairs(objects) do if o.hasTag and o.hasTag('Pokemon') then o.destroyed = true end end; refreshPedestals()")

    # flags: a flag takes the colour of the last Pokemon put down on its tile (its owner's), keeps it when the Pokemon
    # leaves, and a left-click on it makes it neutral. Its pole stands in the tile's corner farthest from the centre.
    lua.execute(r"""
      for _, o in ipairs(objects) do if o.hasTag("ArenaPiece") or o.hasTag("Pokemon") then o.destroyed = true end end
      flagObj = { memo = "", guid = "fl1", pos = Vector(4.8838 + 1.24438, 1.38, 4.8638 + 1.24438) }   -- tile centre (4.8838, 4.8638)
      flagObj.hasTag = function(t) return t == "Flag" or t == "ArenaPiece" end
      flagObj.getPosition = function() return flagObj.pos end
      flagObj.setColorTint = function(c) flagObj.tint = c end
      flagObj.setDescription = function(d) flagObj.desc = d end
      objects[#objects + 1] = flagObj
      onObjectSpawn(flagObj)
      onObjectSpawn(board)   -- not a flag: no error
      function flagMon(name, owner, x, z)
        local m = { tags = { "Pokemon" }, pos = Vector(x, 1.4, z) }
        m.memo = JSON.encode({ pokemon = name, owner = owner, hp = 100, maxHp = 100 })
        m.hasTag = function(t) return t == "Pokemon" end
        m.getPosition = function() return m.pos end
        m.getName = function() return name end
        m.UI = { getXml = function() return "" end, setXml = function() end }
        objects[#objects + 1] = m
        return m
      end
      function clicker(color, hover) return { color = color, getHoverObject = function() return hover end } end
    """)
    f = g.flagObj
    check(f.desc.startswith("Flag. It takes the colour"), "a spawned flag says how it works")
    lua.execute('onObjectDrop("Red", flagMon("Gengar", "Red", 4.0, 5.9))')
    check(f.tint.r > 0.8 and f.tint.g < 0.2 and f.memo == "Red", "a Red Pokemon put down on the flag's tile: the flag turns red")
    lua.execute('onObjectDrop("Blue", flagMon("Onix", "Blue", 4.9, 2.2))')
    check(f.memo == "Red", "a Pokemon put down on the next tile doesn't touch it")
    lua.execute('gengar = flagMon("Absol", "Blue", 5.5, 4.5); onObjectDrop("Blue", gengar)')
    check(f.memo == "Blue" and f.tint.b == 1, "the last Pokemon put down there wins: Blue")
    lua.execute('gengar.pos = Vector(-9, 1.4, -9); onObjectDrop("Blue", gengar)')
    check(f.memo == "Blue", "it keeps the colour when that Pokemon moves away")
    lua.execute('boxed = onPlayerAction(clicker("Green", board), Player.Action.Select, { flagObj })')
    check(g.boxed is False and f.memo == "Blue", "a box selection that catches the flag doesn't clear it")
    lua.execute('clicked = onPlayerAction(clicker("Red", flagObj), Player.Action.Select, { flagObj })')
    check(g.clicked is False and f.memo == "" and f.tint.r == 0.6, "a left-click on it makes it neutral (and doesn't select it)")

    # capture zones: the frame takes the colour of whoever has more (not fainted) Pokemon in it; ties are neutral.
    # A Pokemon without an owner belongs to the first seated player to put it down.
    lua.execute(r"""
      for _, o in ipairs(objects) do if o.hasTag("ArenaPiece") or o.hasTag("Pokemon") then o.destroyed = true end end
      zoneObj = { tags = { "Zone", "ArenaPiece" }, guid = "zn1", memo = JSON.encode({ tiles = 2, tile = 3.24875 }) }
      zoneObj.hasTag = function(t) return t == "Zone" or t == "ArenaPiece" end
      zoneObj.pos = Vector(0, 1.38, 0)
      zoneObj.positionToLocal = function(v) return Vector(v.x - zoneObj.pos.x, v.y - zoneObj.pos.y, v.z - zoneObj.pos.z) end
      zoneObj.setColorTint = function(c) zoneObj.tint = c end
      zoneObj.setDescription = function(d) zoneObj.desc = d end
      objects[#objects + 1] = zoneObj
      function zoneMon(name, owner, x, z, hp)
        local m = { tags = { "Pokemon" }, pos = Vector(x, 1.4, z) }
        m.memo = JSON.encode({ pokemon = name, owner = owner, hp = hp or 100, maxHp = 100 })
        m.hasTag = function(t) return t == "Pokemon" end
        m.getPosition = function() return m.pos end
        m.getName = function() return name end
        m.UI = { getXml = function() return "" end, setXml = function() end }
        objects[#objects + 1] = m
        return m
      end
      onObjectSpawn(zoneObj)
    """)
    z = g.zoneObj
    check(z.desc.startswith("Capture zone.") and abs(z.tint.r - 0.6) < 1e-6, "an empty zone's frame is neutral")
    g.zoneMon("Gengar", "Red", -1.6, 1.6); g.zoneMon("Onix", "Red", 1.6, -1.6); b = g.zoneMon("Absol", "Blue", 1.6, 1.6)
    g.zoneMon("Eevee", "Blue", 5.0, 0)   # outside the zone
    g.refreshZones()
    check(z.tint.r > 0.8 and z.tint.b < 0.2 and json.loads(z.memo).get("holder") == "Red",
          "two Red Pokemon to one Blue: the frame turns red")
    lua.execute('zoneMon("Pidgey", "Blue", -1.6, -1.6); refreshZones()')
    check(abs(z.tint.r - 0.6) < 1e-6 and json.loads(z.memo).get("holder") is None, "two each: a tie, back to neutral")
    lua.execute('zoneMon("Rattata", "Blue", 0.5, 0.5, 0); refreshZones()')
    check(abs(z.tint.r - 0.6) < 1e-6, "a fainted Pokemon (0 HP) doesn't count")
    lua.execute('zoneMon("Zubat", "Blue", -0.5, 0.5); refreshZones()')
    check(z.tint.b == 1 and json.loads(z.memo).get("holder") == "Blue", "three Blue to two Red: blue")
    lua.execute(r"""
      stray = zoneMon("Mew", nil, 9, 9)
      onObjectDrop("Green", stray)
      onObjectDrop("Red", stray)
      onObjectDrop("Grey", zoneMon("Ditto", nil, 9, 9))
    """)
    check(json.loads(g.stray.memo).get("owner") == "Green", "an ownerless Pokemon belongs to the first seated player to put it down")

    # hand zones (8 tiny ones just past the table's edge, part of the saved table): when the table gets deeper they
    # move out with its near and far edges, and the cards a player held are put back into their hand
    lua.execute(r"""
      handObjs = {}
      local function hand(c, x, z)
        local h = { color = c, pos = Vector(x, 2.85, z) }
        h.getValue = function() return h.color end
        h.getPosition = function() return h.pos end
        h.setPosition = function(v) h.pos = Vector(v[1], v[2], v[3]) end
        handObjs[#handObjs + 1] = h
      end
      local ex, ez = 110.3 / 2 + 2.28, 75.3 / 2 + 2.28   -- past the edges of the table at its usual size
      hand("Red", -9.48, -ez); hand("White", 9.48, -ez); hand("Blue", -9.48, ez); hand("Green", 9.48, ez)
      hand("Orange", -ex, -9.48); hand("Yellow", -ex, 9.48); hand("Pink", ex, -9.48); hand("Purple", ex, 9.48)
      heldCard = { pos = Vector(-9.48, 3, -ez) }
      heldCard.setPosition = function(v) heldCard.pos = Vector(v[1], v[2], v[3]) end
      handHeld = { Red = { heldCard } }
      Hands = { getHands = function() return handObjs end }
      tableDepth = 75.3
      Tables.getTableObject = function() return { getBounds = function() return { size = Vector(110.3, 1, tableDepth) } end } end
    """)
    live = {h.color: h for h in g.handObjs.values()}
    check(not g.placeHandZones() and abs(live["Red"].pos.z + (75.3 / 2 + 2.28)) < 1e-6, "hand zones at the table's edge are left alone")
    lua.execute("tableDepth = 81.8")
    moved = g.placeHandZones()
    edge_z, edge_x = 81.8 / 2 + 2.28, 110.3 / 2 + 2.28
    red, blue, pink = live["Red"], live["Blue"], live["Pink"]
    check(moved and len(live) == 8 and abs(red.pos.z + edge_z) < 1e-6 and red.pos.x == -9.48 and red.pos.y == 2.85
          and abs(blue.pos.z - edge_z) < 1e-6 and abs(pink.pos.x - edge_x) < 1e-6 and pink.pos.z == -9.48,
          "a deeper table: the near and far hand zones move out to just past its edge, the side ones stay")
    hc = g.heldCard.pos
    check(abs(hc.x + 9.48) < 1e-6 and abs(hc.z + edge_z) < 1e-6, "a card Red was holding is put back into Red's moved hand")
    check(not g.placeHandZones(), "and they're left alone once they're there")

    # hidden zones for blind deployment (Pugilis: player 1 spawns on the near edge and the right edge, player 2 on
    # the far edge and the left edge, so the board is split corner to corner): the toolbar's button puts up the
    # clicking player's own zones (their half of the board, their team stand, their spectator seats) and drops them
    lua.execute(r"""
      for _, o in ipairs(objects) do   -- (bare stand-ins from earlier checks can't be destroyed by a map pick)
        if not o.destruct or not o.hasTag then o.destroyed = true end
      end
      beforeZones = #objects
      loadArena("Pugilis")
      local function bounds(cx, cy, cz, sx, sy, sz)
        return function() return { center = Vector(cx, cy, cz), size = Vector(sx, sy, sz) } end
      end
      southStand.getBounds = bounds(0, 2.261, -31.8, 42.3, 2.6, 10.8)   -- as measured in TTS
      northStand.getBounds = bounds(0, 2.261, 31.8, 42.3, 2.6, 10.8)
      spectatorStand().getBounds = bounds(37, 2.261, 0, 8, 2.6, 31)
      function spawnObject(t)
        local z = stub({ type = "Fog", tags = {}, pos = Vector(t.position[1], t.position[2], t.position[3]),
          scale = Vector(t.scale[1], t.scale[2], t.scale[3]) })
        z.getPosition = function() return z.pos end
        z.setValue = function(c) z.value = c end
        z.getValue = function() return z.value end
        z.addTag = function(tag) z.tags[#z.tags + 1] = tag end
        return z
      end
      function zoneBoxes(side)   -- { x0, x1, y0, y1, z0, z1, colour, tag } of each zone a side has up
        local out = {}
        for i, z in ipairs(hiddenZones(side)) do
          out[i] = { z.pos.x - z.scale.x / 2, z.pos.x + z.scale.x / 2, z.pos.y - z.scale.y / 2, z.pos.y + z.scale.y / 2,
            z.pos.z - z.scale.z / 2, z.pos.z + z.scale.z / 2, z.value, z.tags[1] or "" }
        end
        return out
      end
      toolClick(Player.White, "-1", "tool_hide")
    """)
    boxes = lambda side: [list(b.values()) for b in g.zoneBoxes(side).values()]
    inside = lambda bs, x, y, z: any(b[0] < x < b[1] and b[2] < y < b[3] and b[4] < z < b[5] for b in bs)
    area = lambda bs: sum((b[1] - b[0]) * (b[5] - b[4]) for b in bs)
    pidx = json.loads((REPO / "arenas" / "index.json").read_text(encoding="utf-8"))["Pugilis"]
    T, top = 3.24875, 0.961 + 2.3502   # a tile; the spawn tiles' tops on the table
    south, north = boxes("south"), boxes("north")
    half, rest = [b for b in south if b[7] == "Hideable"], [b for b in south if b[7] == ""]
    check(len(south) == 17 and not north and all(b[6] == "White" for b in south) and g.openPanel["White"] is None
          and len(half) == 15 and len(rest) == 2 and g.boardSplit(g.arenas["Pugilis"]) == 1,
          "the toolbar's hidden-zone button puts up the clicking player's own zones in their colour (no panel opens): "
          "on Pugilis 15 over their half of the board, split corner to corner, and 2 more")
    check(all(inside(half, x, top + 1, z) for x, _, z in pidx["spawns"]["1"])
          and not any(inside(south, x, top + 1, z) for x, _, z in pidx["spawns"]["2"])
          and inside(half, 4.87, 1.5, 1.62) and inside(half, 24.37, 4, -24.37) and not inside(south, 1.62, 4, 4.87)
          and not any(inside(south, v, 4, v) for v in (-24.37, -1.62, 1.62, 24.37))
          and abs(area(half) - 135 * T * T) < 0.01 and inside(half, 27.6, 4, 4.87) and inside(half, 27.6, 2, -24.37)
          and not inside(south, 30.9, 2, 4.87) and not inside(south, 27.6, 4, 24.37) and not inside(south, -27.6, 4, -24.37),
          "the board zones hide Pokemon only (they carry Pokemon's own tag for it, so flags stay in view) and cover the near player's half: every "
          "tile below the line from the near left corner to the far right one (120 tiles, all their spawn tiles, the "
          "pit's floor too), none above it, and not the 16 tiles the line runs through; along the board's right edge, "
          "which the half reaches, the wall stands one tile further out over the table (15 more tiles' worth)")
    check(inside(rest, 0, 3.6, -28) and inside(rest, 0, 2.4, -33) and inside(rest, -25, 1.2, -36) and not inside(south, -27, 2, -30)
          and inside(rest, 28, 2, -30) and not inside(south, 30.9, 2, -30)
          and inside(rest, 37.1, 3.6, -7.5) and inside(rest, 39.75, 3.58, -12.5) and not inside(south, 37.1, 3.57, -7.5)
          and not inside(south, 34.3, 3.8, -14) and not inside(south, 37.1, 4, 7.5)
          and inside(rest, 40.9, 4, -15.4) and not inside(south, 41.1, 4, -7.5) and not inside(south, 40, 4, -15.6)
          and not inside(south, 30.9, 2, -10) and not inside(south, 0, 3, 28),
          "the other two hide everything in them: the team stand's strip, as wide as the board and out to the half's wall "
          "on the right, and the three spectator "
          "seats with their card piles from just above the stand's top, flush with its outer edge and its end (not the stand, the turn track, the other half, "
          "or the table between)")
    lua.execute('toggleHidden("Green"); toggleHidden("Grey")')
    north = boxes("north")
    e = 1e-6   # (boxes that only share an edge are apart)
    apart = all(a[1] <= b[0] + e or b[1] <= a[0] + e or a[5] <= b[4] + e or b[5] <= a[4] + e or a[3] <= b[2] + e or b[3] <= a[2] + e
                for a in south for b in north)
    nhalf = [b for b in north if b[7] == "Hideable"]
    check(len(north) == 17 and all(b[6] == "Green" for b in north) and len(boxes("south")) == 17
          and all(inside(nhalf, x, top + 1, z) for x, _, z in pidx["spawns"]["2"]) and inside(nhalf, 1.62, 4, 4.87)
          and abs(area(nhalf) - 135 * T * T) < 0.01 and inside(nhalf, -27.6, 4, -4.87) and not inside(north, 27.6, 4, 24.37)
          and inside(north, -28, 2, 30) and inside(north, 0, 3.6, 28) and inside(north, 37.1, 3.6, 7.5)
          and not inside(north, 4.87, 4, 1.62) and apart,
          "the far player's own zones are the other half of the board (one tile out past its left edge), their stand and their "
          "seats, and never overlap the near player's; a spectator's click does nothing")
    check(g.hiddenOwner(g.Vector(0, 3, -30)) == "White" and g.hiddenOwner(g.Vector(-10, 5, 10)) == "Green"
          and g.hiddenOwner(g.Vector(1.62, 4, 1.62)) is None
          and sorted(g.othersThan("White").values()) == sorted(c for c in g.COLORS.values() if c not in ("White", "Black")),
          "a flight out of or into a hidden zone is shown to its owner only (hidden from every other seat and spectators)")
    lua.execute('toggleHidden("Red")')
    check(not boxes("south") and len(boxes("north")) == 17, "another click from that side takes its zones down, the other side's stay")
    lua.execute('loadArena("Violight"); toggleHidden("White")')
    vio = boxes("south")
    vhalf = [b for b in vio if b[7] == "Hideable"]
    check(not boxes("north") and len(vio) == 3 and len(vhalf) == 1 and g.boardSplit(g.arenas["Violight"]) == 0
          and abs(vhalf[0][0] + 25.98 + T) < 0.01 and abs(vhalf[0][1] - 26.0 - T) < 0.01
          and abs(vhalf[0][4] + 26.0) < 0.01 and abs(vhalf[0][5] + 0.01) < 0.01,
          "picking a map takes every hidden zone down; where both players spawn on their own half (Violight) the board "
          "is split straight across its middle: one box over the near half, a tile out past both side edges")
    lua.execute("for i = beforeZones + 1, #objects do objects[i].destroyed = true end")   # (this block's boards, flags, zones)

    # the turn-round button: the map on the table comes back turned half round (its pieces mirrored through its
    # middle), so the players swap being player 1 and player 2; again puts it back; hidden zones stay up
    full = json.loads((REPO / "arenas" / "index.json").read_text(encoding="utf-8"))
    lua.execute('beforeFlip = #objects; loadArena("Pugilis"); toggleHidden("White")')
    spawned_after = lambda n: [calls.spawned[i] for i in range(n + 1, len(calls.spawned) + 1)]
    flags_of = lambda new: sorted((round(s.position.x, 3), round(s.position.z, 3), s.rotation[2]) for s in new
                                  if s.data.Tags[1] == "Flag")
    want = sorted((round(0.01 + q["pos"][0], 3), round(-0.01 + q["pos"][2], 3), q["yaw"]) for q in full["Pugilis"]["pieces"])
    turned = sorted((round(0.01 - q["pos"][0], 3), round(-0.01 - q["pos"][2], 3), (q["yaw"] + 180) % 360)
                    for q in full["Pugilis"]["pieces"])
    n = len(calls.spawned)
    g.toolClick(player, "-1", "tool_flip")
    new = spawned_after(n)
    check(new[0].data.Tags[1] == "Board3D" and new[0].rotation[2] == 180 and g.boardFlipped() and flags_of(new) == turned
          and len(boxes("south")) == 17 and g.openPanel["White"] is None,
          "the turn-round button brings the same map back turned half round: the board at 180 degrees, each flag "
          "mirrored through the middle and turned with it (on Pugilis they land where the others were: the map "
          "is the same from both sides); the hidden zones stay up (no panel opens)")
    n = len(calls.spawned)
    g.toolClick(player, "-1", "toolIcon_flip")
    new = spawned_after(n)
    check(new[0].rotation[2] == 0 and not g.boardFlipped() and flags_of(new) == want,
          "another click puts it back the usual way round")

    def memos(arena, kind, flip):
        n = len(calls.spawned)
        g.loadArena(arena, None, None, flip)
        return [(s, json.loads(s.data.Memo)) for s in spawned_after(n) if s.data.Tags[1] == kind]
    nums = lambda text: [[float(v) for v in part.split(",")] for part in text.split(";") if part]
    neg = lambda rows: [[-r[0], r[1], -r[2]] for r in rows]
    close = lambda a, b: len(a) == len(b) and all(abs(x - y) < 1e-6 for p, q in zip(a, b) for x, y in zip(p, q))
    flowers = [q for q in full["Greenleaf"]["pieces"] if q["kind"] == "Flower"]
    got = memos("Greenleaf", "Flower", True)
    check(len(got) == 3 and all(close(m["targets"], neg(nums(q["targets"]))) and abs(s.position.x + q["pos"][0] - 0.01) < 1e-6
                                for (s, m), q in zip(got, flowers)),
          "turned round, a flower stands across the middle from its usual tile and flings the other way (Greenleaf)")
    plats = [q for q in full["Avia"]["pieces"] if q["kind"] == "Platform"]
    got = memos("Avia", "Platform", True)
    check(len(got) == 16 and all(close(m["route"], neg(nums(q["route"]))) and abs(m["x"] + q["pos"][0] - 0.01) < 1e-6
                                 and abs(m["z"] + q["pos"][2] + 0.01) < 1e-6 and m["arms"] == q["arms"]
                                 and s.rotation[2] == (q["yaw"] + 180) % 360 for (s, m), q in zip(got, plats)),
          "a floating platform starts across the middle and its track runs the other way; its arrow icon turns with it (Avia)")
    doors = [q for q in full["Valora"]["pieces"] if q["kind"] == "Door"]
    got = memos("Valora", "Door", True)
    check(len(got) == len(doors) > 0 and any(abs(q.get("sx", 0)) > 1 for q in doors)
          and all(abs(m["sx"] + q.get("sx", 0)) < 1e-3 and abs(m["sz"] + q.get("sz", 0)) < 1e-3   # (the text data keeps 4 decimals)
                  and abs(m["x"] + q["pos"][0] - 0.01) < 1e-6 for (s, m), q in zip(got, doors)),
          "a blocker slides open the other way (Valora)")
    # Yaksha has a board of its own for it: the surprise boxes stay by the spectator stand (the user's wish) and
    # trade passages, so its gift boxes come down exactly where they always are
    place = lambda new, kind: sorted((round(s.position.x, 3), round(s.position.z, 3)) for s in new if s.data.Tags[1] == kind)
    n = len(calls.spawned)
    g.loadArena("Yaksha")
    usual = spawned_after(n)
    n = len(calls.spawned)
    g.loadArena("Yaksha", None, None, True)
    new = spawned_after(n)
    yflip = full["Yaksha"]["flip"]
    check(new[0].rotation[2] == 180 and "board-flip-" in yflip["mesh"] and new[0].data.CustomMesh.MeshURL.endswith(yflip["mesh"])
          and new[0].data.CustomMesh.DiffuseURL.endswith(yflip["texture"])
          and usual[0].data.CustomMesh.MeshURL.endswith(board("yaksha", "mesh")) and len(yflip["snaps"]) == len(full["Yaksha"]["snaps"])
          and place(new, "Gift") == place(usual, "Gift") and len(place(new, "Gift")) == 14 and min(x for x, _ in place(new, "Gift")) > 30
          and place(new, "Tree") == sorted((round(0.02 - x, 3), round(-0.02 - z, 3)) for x, z in place(usual, "Tree")),
          "Yaksha turned round uses its own board (boxes on its other side, so they stay on the right): the 14 gift "
          "boxes come down where they always are, and the trees mirrored through the middle with the arena")
    n = len(calls.spawned)
    lua.execute('toggleHidden("White"); loadArena("Violight")')
    check(spawned_after(n)[0].rotation[2] == 0 and not g.boardFlipped() and not boxes("south"),
          "picking a map puts it the usual way round (and takes hidden zones down)")
    lua.execute("for i = beforeFlip + 1, #objects do objects[i].destroyed = true end")   # (this block's boards and pieces)

    # overlays on the tiles. Pugilis: floor (level 2) round two pits (0), joined only by stairs (1)
    lua.execute(r"""
      beforeOverlays = #objects
      loadArena("Pugilis")
      ob = currentBoard()
      og = boardGrid(ob)
      function spot(c, r)   -- the middle of a tile, on the table
        return Vector((c - 0.5 - og.cols / 2) * og.tile + BOARD_SPOT[1], 3, (og.rows / 2 - r + 0.5) * og.tile + BOARD_SPOT[3])
      end
      function has(list, c, r)
        for _, t in ipairs(list) do if t[1] == c and t[2] == r then return t[3] or true end end
        return false
      end
      near1, near2 = spreadFrom(og, 4, 7, 1), spreadFrom(og, 4, 7, 2)
      tc, tr = tileAt(ob, og, spot(4, 7))
      offc = tileAt(ob, og, Vector(40, 3, 0))
    """)
    og = g.og
    check((og.cols, og.rows) == (16, 16) and abs(og.tile - 3.24875) < 1e-4 and og.cells[1][1] is False
          and og.cells[5][5].level == 1 and og.cells[5][6].level == 0 and og.cells[5][4].level == 2
          and abs(og.cells[5][6].top - 0.4147) < 1e-3 and g.arenas["Spectra"].grid.cells[1][1] is not None
          and any(t and t.solid for row in g.arenas["Spectra"].grid.cells.values() for t in row.values())
          and g.arenas["Yaksha"].flip.grid.cols == 24,
          "each arena comes with its tiles: level and top, walls marked solid, no tile where there's none (and a "
          "turned board's own)")
    check((g.tc, g.tr) == (4, 7) and g.offc is None, "a spot on the table is over a tile (column, row), or off the board")
    check(len(g.near1) == 4 and not g.has(g.near1, 5, 7) and g.has(g.near1, 4, 8)
          and g.has(g.near2, 5, 8) and not g.has(g.near2, 5, 7) and not g.has(g.near2, 6, 7),
          "weather spreads through tile sides a level at a time: from the floor beside a pit it doesn't drop in, but "
          "goes down the stairs next to it")
    wplayer = lua.table_from({"color": "White"})
    g.toolClick(wplayer, "-1", "toolIcon_weather")
    wp = next(e for e in ET.fromstring("<root>" + calls.xml + "</root>").iter() if e.get("id") == "weather_White")
    kids = list(wp)   # the title, the headings, four rows of two, the removers, the range, the clear button, the spacer
    heads = [t.text for t in kids[1].iter("Text")]
    pairs = [[b.get("text") for b in k] for k in kids[2:6]]
    removers = [(b.get("id"), b.get("text"), b.get("onClick")) for b in kids[6]]
    check(calls.attrs["weather_White.active"] == "true" and wp.get("visibility") == "White" and len(kids) == 10
          and heads == ["WEATHER", "TERRAIN"]
          and pairs == [["Sun", "Electric"], ["Rain", "Grassy"], ["Snow", "Misty"], ["Sandstorm", "Psychic"]]
          and all(b.get("onClick") == "weatherPick" and b.get("textColor") == "#FFFFFF" for k in kids[2:6] for b in k)
          and kids[2][0].get("colors").startswith(g.TYPE_COLORS.Fire + "|") and kids[2][1].get("id") == "weatherRes_White_electric"
          and removers == [("weatherRes_White_noweather", "Remove Weather", "weatherPick"),
                           ("weatherRes_White_noterrain", "Remove Terrain", "weatherPick")]
          and [b.get("text") for b in kids[7].iter("Button")] == list("01234")
          and (kids[8].tag, kids[8].get("id"), kids[8].get("text"), kids[8].get("onClick"))
          == ("Button", "weatherClear_White", "Clear Weather/Terrain", "weatherClearAll")
          and int(wp.get("height")) == g.MAPS_BASE + 18 + 7 * 32,
          "the weather panel: the four weathers down the left and the four terrains down the right, each a button in "
          "its type's colour, Remove Weather and Remove Terrain under them, the range (0 to 4), and one long Clear "
          "Weather/Terrain at the bottom")
    g.weatherPick(wplayer, "-1", "weatherRes_White_rain")
    tb = list(g.ob.buttons.values())
    want = (round(4.5 * og.tile, 3), round(og.cells[7][4].top + 0.07, 3), round(1.5 * og.tile, 3))   # tile (4, 7): x mirrored
    check(calls.attrs["weatherRes_White_rain.colors"] == "|".join([g.TYPE_COLORS.Water] * 4)
          and not calls.attrs["weatherRes_White_sun.colors"].startswith(g.TYPE_COLORS.Fire)
          and calls.attrs["weatherRes_White_sun.textColor"] != "#FFFFFF"
          and calls.attrs["weatherRes_White_noweather.colors"] == g.ROW_COLORS
          and calls.attrs["weatherRange_White_2.textColor"] == g.ROW_LIT_TEXT
          and calls.attrs["weatherRange_White_1.colors"] == g.ROW_COLORS,
          "the weather picked stays in full colour and the others go dark; the range in use is lit")
    check(g.weatherArmed["White"] == "rain" and not g.ob.uiXml and "8DB8F7" in calls.attrs["weatherRange_White_2.colors"]
          and len(tb) == 196 and all(b.click_function == "tileClicked" and b.label == "" and list(b.color.values())[3] == 0
                                     and b.width == b.height == int((og.tile - 0.06) * 500) for b in tb)
          and any(tuple(round(v, 3) for v in b.position.values()) == want for b in tb),
          "picking Rain puts a clear 3D button on every tile's top (196 on Pugilis: nothing in the UI, which would stop "
          "the scroll wheel zooming); the range starts at 2")
    lua.execute(r"""
      clicker = { color = "White" }
      pointerSpot = spot(4, 7)
      tileClicked(ob, "Red", false)     -- a player with nothing picked: nothing
      tileClicked(ob, "White", true)    -- the right button: nothing
      otherClicks = ob.memo or ""
      tileClicked(ob, "White", false)
      wetMemo, wetLines = JSON.decode(ob.memo), ob.lines
    """)
    wet = g.wetMemo.weather
    line = g.wetLines[1]
    check(g.otherClicks == "" and g.onPlayerPing is None,
          "a tile's button does nothing for a player with no weather picked, nor on a right click; pings set nothing")
    check(len(wet) == 256 and wet.count("r") == len(g.near2) == len(g.wetLines) and wet[(7 - 1) * 16 + 4 - 1] == "r"
          and wet[(7 - 1) * 16 + 5 - 1] == "." and set(g.wetMemo.terrain) == {"."}
          and abs(line.thickness - (og.tile - 0.08)) < 1e-6 and line.square is True
          and [round(v, 3) for v in line.color.values()] == [round(0x2F / 255, 3), round(0x9B / 255, 3), round(0xFE / 255, 3), 0.6]
          and abs(line.points[1][2] - line.points[2][2]) < 1e-9 and abs(line.points[2][1] - line.points[1][1] - line.thickness) < 1e-6,
          f"with Rain picked, a left click on a tile sets rain on the tiles within 2 of the one under the pointer "
          f"({wet.count('r')}), kept in the board's memo and drawn as flat see-through squares in Water's colour")
    lua.execute(r"""
      weatherPick(clicker, "-1", "weatherRes_White_grassy")
      weatherRangePick(clicker, "-1", "weatherRange_White_0")
      tileClicked(ob, "White", false)
      bothMemo, bothLines = JSON.decode(ob.memo), #ob.lines
      stripeColors, stripeDiagonal = {}, 0
      for _, l in ipairs(ob.lines) do
        if l.thickness < 1 then
          stripeColors[#stripeColors + 1] = math.floor(l.color[1] * 255 + 0.5)
          local p, q = l.points[1], l.points[2]
          if math.abs((q[1] - p[1]) - (q[3] - p[3])) < 1e-6 and q[1] > p[1] then stripeDiagonal = stripeDiagonal + 1 end
        end
      end
    """)
    # 8 diagonal bands of 3 thin ribbons each; the two at the tile's corners have no length and are left out
    striped = [0x2F] * 2 + ([0x74] * 3 + [0x2F] * 3) * 3 + [0x74] * 2
    check(g.bothMemo.terrain.count("g") == 1 and g.bothMemo.weather == wet and g.bothLines == len(g.near2) - 1 + 22
          and list(g.stripeColors.values()) == striped and g.stripeDiagonal == 22,
          "grassy terrain on one tile (range 0) leaves its rain: the tile is striped diagonally in the two colours")
    lua.execute(r"""
      weatherPick(clicker, "-1", "weatherRes_White_noweather")
      weatherRangePick(clicker, "-1", "weatherRange_White_1")
      tileClicked(ob, "White", false)
      dryMemo = JSON.decode(ob.memo)
      weatherPick(clicker, "-1", "weatherRes_White_noterrain")
      weatherRangePick(clicker, "-1", "weatherRange_White_0")
      tileClicked(ob, "White", false)
      bareMemo = JSON.decode(ob.memo)
      weatherPick(clicker, "-1", "weatherRes_White_sun")
      mon = spawnPokemon("Charizard", "White")
      mon.setPosition(spot(8, 14)); mon.setRotation({ 0, 90, 0 })
      onObjectSpawn(mon)
      -- a left-click on a Pokémon (TTS asks whether it may be picked up): its tile gets it, and it stays put
      sunPick = onPlayerAction(clicker, Player.Action.PickUp, { mon })
      otherPick = onPlayerAction({ color = "Red" }, Player.Action.PickUp, { mon })   -- (nothing picked: picked up as usual)
      sunMemo = JSON.decode(ob.memo)
      weatherClearAll(clicker, "-2")   -- (not the left button: nothing)
      keptMemo = ob.memo
      weatherClearAll(clicker, "-1")
      clearedMemo, clearedLines = ob.memo, #ob.lines
      weatherPick({ color = "Red" }, "-1", "weatherRes_Red_snow")   -- a second player setting weather too
      toolClick(clicker, "-1", "tool_dex")
      sharedButtons = #ob.buttons
      afterPick = onPlayerAction(clicker, Player.Action.PickUp, { mon })
      weatherPick({ color = "Red" }, "-1", "weatherRes_Red_snow")   -- and done
      lastButtons = #ob.buttons
    """)
    at = lambda c, r: (r - 1) * 16 + c - 1
    check(g.dryMemo.weather.count("r") == len(g.near2) - len(g.near1) and g.dryMemo.terrain.count("g") == 1
          and g.bareMemo.terrain.count("g") == 0 and g.bareMemo.weather == g.dryMemo.weather,
          "Remove Weather and Remove Terrain are picked like a weather: a click takes that layer off the tiles in "
          "range and leaves the other layer and the tiles beyond")
    check(g.sunMemo.weather[at(8, 14)] == "s" and g.sunMemo.weather.count("s") == 1
          and g.sunPick is False and g.otherPick is True,
          "a left-click on a Pokémon sets the picked weather round its tile without picking it up (other players pick "
          "it up as usual)")
    check(g.keptMemo != "" and g.clearedMemo == "" and g.clearedLines == 0,
          "Clear Weather/Terrain takes everything off the board at once (a left click only)")
    check(g.weatherArmed["White"] is None and g.afterPick is True and g.sharedButtons == 196 and g.lastButtons == 0,
          "leaving the weather panel stops it: Pokémon can be picked up again, and the tiles' buttons go once no "
          "player has a weather picked")

    # a Pokémon: its attack in its hover text, and the tiles it reaches from the button on its base
    mon = g.mon
    mxml = ET.fromstring("<root>" + mon.uiXml + "</root>")
    mparts = list(mxml)
    press = list(mon.buttons.values())
    col = (REPO / "models" / "standee-collider-v1.obj").read_text(encoding="ascii")
    cv = [tuple(float(v) for v in l.split()[1:]) for l in col.splitlines() if l.startswith("v ")]
    collider_ok = (re.findall(r"^o (\w+)$", col, re.M) == ["base", "art"] and max(v[1] for v in cv[:48]) == 0.15
                   and max(abs(v[2]) for v in cv[48:]) == 0.04 and max(v[1] for v in cv) == 2.13)
    check(mon.desc.split("\n")[0] == "Flamethrower (Fire, Special)" and "Column 3" in mon.desc and "burned" in mon.desc
          and [e.tag for e in mparts] == ["Panel", "Image"] and all(e.get("raycastTarget") == "false" for e in mparts)
          and "onClick" not in mon.uiXml and "<Button" not in mon.uiXml
          and mparts[0].get("position") == "15 -42 -16" and mparts[0].get("width") == "34"
          and len(press) == 1 and press[0].click_function == "attackPressed" and press[0].width == 170
          and [round(v, 2) for v in press[0].position.values()] == [-0.15, 0.18, -0.42]
          and list(press[0].color.values())[3] == 0 and press[0].label == ""
          and max(math.hypot(0.15 + dx * 0.17, -0.42 + dz * 0.17) for dx in (-1, 1) for dz in (-1, 1)) < 0.7
          and collider_ok
          and mon.assets[1].url.endswith("ui/icons/attack-v3.png"),
          "a spawned Pokémon's hover text is its attack, and one small target lies on its base left of the arrow, wholly "
          "inside the rim: a picture that takes no clicks under a clear 3D button (as on Armada's ships: the scroll "
          "wheel still zooms over it); the standee's collider is two parts, so the base's top can be clicked")
    lua.execute(r"""
      mon.setPosition(spot(8, 14))
      attackPressed(mon, "White", true)   -- the right button: nothing
      rightClicked = mon.memo
      attackPressed(mon, "White", false)   -- facing the far side (its arrow: its own -x, at yaw 90)
      far, farLines, farMemo, farXml = attackTiles(ob, og, mon), ob.lines, mon.memo, mon.uiXml
      mon.setRotation({ 0, 0, 0 })   -- turned to its left: the watcher draws them again
      watchAttacks()
      left, leftLines = attackTiles(ob, og, mon), #ob.lines
      mon.setPosition(spot(4, 4)); mon.setRotation({ 0, 0, 0 })   -- by the edge: only the tiles that exist
      edge = attackTiles(ob, og, mon)
      mon.setPosition(spot(8, 14))
      mon.memo = JSON.encode({ pokemon = "Palafin Hero", attack = true })   -- a pattern with a move in it
      kick = attackTiles(ob, og, mon)
      mon.memo = JSON.encode({ pokemon = "Huntail", attack = true })   -- two tiles it may hit or land on
      redrawOverlays()
      either, eitherCount, eitherStrands, eitherDiagonal, eitherHalves = attackTiles(ob, og, mon), #ob.lines, 0, 0, 0
      for _, l in ipairs(ob.lines) do
        if #l.points == 2 and l.thickness < 0.5 then
          eitherStrands = eitherStrands + 1
          local p, q = l.points[1], l.points[2]
          if math.abs((q[1] - p[1]) - (q[3] - p[3])) < 1e-6 then eitherDiagonal = eitherDiagonal + 1 end
        elseif #l.points == 3 and not l.loop then
          eitherHalves = eitherHalves + 1
        end
      end
      mon.memo = JSON.encode({ pokemon = "Charizard", attack = true, seat = "x" })   -- benched
      watchAttacks()
      benchLines = #ob.lines
      mon.memo = JSON.encode({ pokemon = "Charizard", attack = true })
      toggleAttack(mon)
      offMemo, offLines, offXml = mon.memo, #ob.lines, mon.uiXml
      plain = spawnPokemon("Luvdisc", "White")
      onObjectSpawn(plain)
    """)
    frame = g.farLines[2]
    check('"attack"' not in g.rightClicked, "a right click on a Pokémon's target doesn't toggle the attack tiles")
    check([g.has(g.far, 8, r) for r in (13, 12, 11)] == ["1", "1", "1"] and len(g.far) == 3 and len(g.farLines) == 6
          and '"attack": true' in g.farMemo and g.ATTACK_BUTTON.on in g.farXml
          and frame.loop is True and len(frame.points) == 4 and abs(frame.points[1][2] - (og.cells[11][8].top + 0.05)) < 1e-6
          and [g.has(g.left, c, 14) for c in (7, 6, 5)] == ["1", "1", "1"] and g.leftLines == 6,
          "its button shows the tiles its attack reaches, ahead of the arrow on its base (Flamethrower: a column of 3), "
          "each a framed square on the tile's top; turned, they follow it")
    hl = g.stats["Palafin Hero"].move
    check(len(g.edge) == 1 and g.has(g.edge, 3, 4) == "1" and hl.pat is not None and "2" in hl.pat
          and sorted(t[3] for t in g.kick.values()) == sorted(ch for ch in hl.pat if ch != "0"),
          f"tiles off the board are left out, and a move's own steps come in their own colour ({hl.name}: {hl.cov})")
    jet = g.stats["Huntail"].move
    check(jet.pat == "040060060050000000" and sorted(t[3] for t in g.either.values()) == ["4", "5", "6", "6"]
          and g.eitherCount == 2 + 2 + 2 * (22 + 2) and g.eitherStrands == g.eitherDiagonal == 44 and g.eitherHalves == 4,
          f"a tile the Pokémon may either hit or land on is striped diagonally in the two optional colours, its frame "
          f"half in each ({jet.name}: {jet.cov})")
    check(g.benchLines == 0 and g.offLines == 0 and "attack" not in g.offMemo and g.ATTACK_BUTTON.off in g.offXml
          and (g.plain.uiXml or "") == "" and g.plain.desc.startswith(g.stats["Luvdisc"].move.name),
          "a benched Pokémon shows none; the button again takes them off; a Pokémon whose attack reaches no tile has "
          "no button")
    lua.execute("for i = beforeOverlays + 1, #objects do objects[i].destroyed = true end; attackers = {}")

    # weather and the arena pieces (the user's rules): it crosses a bridge only while the bridge is up, stays where
    # it was set when a platform (or a gear, or the river) moves, never goes through a wall (Viperia's walls, a
    # closed gate or blocker) or over a drop of more than a level (Pugilis's pit, above)
    lua.execute(r"""
      beforePieces = #objects
      function onMap(name)
        loadArena(name)
        for _, o in ipairs(objects) do   -- (the stand-ins for TTS's objects can't glide smoothly: they jump)
          if not o.setPositionSmooth then o.setPositionSmooth = function(p) o.setPosition(p) end end
        end
        pb = currentBoard()
        pg = boardGrid(pb)
        pb.memo = ""
        return pb, pg
      end
      function rainOn(c, r, range)   -- rain round a tile; the board's letters after
        weatherArmed.White, weatherRange.White = "rain", range
        pointerSpot = pb.positionToWorld(Vector((c - 0.5 - pg.cols / 2) * pg.tile, 5, (pg.rows / 2 - r + 0.5) * pg.tile))
        tileClicked(pb, "White", false)
        weatherArmed.White = nil
        return JSON.decode(pb.memo).weather
      end
      function drawnAt(c, r)   -- the height of the tint drawn on a tile (nil: none)
        local x, z = (c - 0.5 - pg.cols / 2) * pg.tile, (pg.rows / 2 - r + 0.5) * pg.tile
        for _, l in ipairs(pb.lines or {}) do
          local a, b = l.points[1], l.points[2]
          if math.abs((a[1] + b[1]) / 2 - x) < 0.01 and math.abs(a[3] - z) < 0.01 then return a[2] end
        end
      end
      function tagged(tag) local t = {} for _, o in ipairs(getAllObjects()) do if o.hasTag(tag) then t[#t + 1] = o end end return t end

      -- Greenleaf: the creek (one level below the lawn) only under the grass bridge, while it's open
      onMap("Greenleaf")
      creekShut = rainOn(4, 7, 2)
      toggleBridges()
      pb.memo = ""
      creekOpen = rainOn(4, 7, 2)
      creekOpenY = drawnAt(6, 7)
      toggleBridges()
      creekAfter, creekAfterY, lawnAfterY = JSON.decode(pb.memo).weather, drawnAt(6, 7), drawnAt(4, 7)

      -- Avia: onto a platform from the land beside it; it glides off and leaves its rain behind
      onMap("Avia")
      plat = nil
      for _, o in ipairs(tagged("Platform")) do
        local c, r = tileAt(pb, pg, o.getPosition())
        if c == 5 and r == 3 then plat = o end
      end
      weatherArmed.White = "rain"
      refreshTileButtons()
      aviaButtons = #pb.buttons
      weatherArmed.White = nil
      refreshTileButtons()
      platRain, platY = rainOn(4, 3, 1), drawnAt(5, 3)
      movePlatform(plat)
      platAfter, platAfterY = JSON.decode(pb.memo).weather, drawnAt(5, 3)
      endStop = { tileAt(pb, pg, plat.getPosition()) }
      endY = drawnAt(endStop[1], endStop[2])
      movePlatform(plat)   -- back: its rain is there again
      backY = drawnAt(5, 3)
      flipBoard()   -- turned round: the platform starts across the middle, the land beside it too
      for _, o in ipairs(objects) do
        if not o.setPositionSmooth then o.setPositionSmooth = function(p) o.setPosition(p) end end
      end
      pb = currentBoard()
      pg = boardGrid(pb)
      pb.memo = ""
      flipRain, flipY = rainOn(pg.cols - 3, pg.rows - 2, 1), drawnAt(pg.cols - 4, pg.rows - 2)

      -- Illusio: across a rope bridge only while it's up
      onMap("Illusio")
      ropeDown = rainOn(7, 4, 3)
      toggleBridges()
      pb.memo = ""
      ropeUp, ropeY = rainOn(7, 4, 3), drawnAt(7, 5)
      toggleBridges()
      ropeDropped = JSON.decode(pb.memo).weather

      -- Valora: a closed blocker is a wall; the gear plates carry the tint on their top
      onMap("Valora")
      shutDoor = rainOn(8, 4, 2)
      setDoorsOpen(3, true)
      pb.memo = ""
      openDoor = rainOn(8, 4, 2)
      gearRain, gearY = rainOn(12, 2, 0), drawnAt(12, 2)

      -- Fontaine: the river's rain lies on the water while it's full, on the bed once drained; a closed gate is a wall
      onMap("Fontaine")
      riverOpen, wetY = rainOn(1, 5, 1), drawnAt(1, 5)
      setGateOpen(1, false)
      dryY = drawnAt(1, 5)
      pb.memo = ""
      riverShut = rainOn(1, 5, 1)

      vg = arenas["Viperia"].grid
      viperia = spreadFrom(vg, 4, 4, 2)
    """)
    at = lambda grid, c, r: (r - 1) * grid.cols + c - 1
    lg = g.arenas["Greenleaf"].grid
    creek = [(c, r) for r in (7, 8) for c in range(5, 10)]
    lawn = lg.cells[7][4].top
    check(all(g.creekShut[at(lg, c, r)] == "." for c, r in creek)
          and g.creekOpen[at(lg, 5, 7)] == g.creekOpen[at(lg, 6, 7)] == g.creekOpen[at(lg, 5, 8)] == "r"
          and abs(g.creekOpenY - (lawn + 0.03)) < 1e-3
          and g.creekAfter[at(lg, 6, 7)] == "r" and g.creekAfterY is None and g.lawnAfterY is not None,
          "Greenleaf: rain doesn't go down into the creek while the grass bridge is closed; open, it crosses onto the "
          "bridge (drawn on the grass, level with the lawn); closed again, the bridge's tiles keep it unseen")
    ag = g.arenas["Avia"].grid
    aidx = json.loads((REPO / "arenas" / "index.json").read_text(encoding="utf-8"))["Avia"]
    tiles = sum(1 for row in aidx["grid"]["cells"] for t in row if t and len(t) < 3)
    deck = next(q for q in aidx["pieces"] if q["kind"] == "Platform")["pos"][1]
    check(g.plat is not None and g.platRain[at(ag, 5, 3)] == "r" and abs(g.platY - (deck + 0.03)) < 1e-3
          and g.platAfter[at(ag, 5, 3)] == "r" and g.platAfterY is None
          and g.endStop[1] is not None and (g.endStop[1], g.endStop[2]) != (5, 3) and g.endY is None
          and abs(g.backY - (deck + 0.03)) < 1e-3 and g.aviaButtons == tiles + 16
          and g.flipRain[at(ag, 13, 15)] == "r" and abs(g.flipY - (deck + 0.03)) < 1e-3,
          "Avia: rain reaches a floating platform from the land beside it (drawn on its deck); the platform glides off "
          "and leaves it where it was (the far stop has none); back, it shows again. The tiles' buttons include one "
          "on each platform; the same on the board turned round")
    ig = g.arenas["Illusio"].grid
    check(g.ropeDown[at(ig, 7, 7)] == "." and g.ropeDown[at(ig, 7, 5)] == "."
          and all(g.ropeUp[at(ig, 7, r)] == "r" for r in (5, 6, 7)) and g.ropeY is not None
          and g.ropeDropped[at(ig, 7, 5)] == "r",
          "Illusio: rain crosses a rope bridge to the next island only while the bridge is up")
    vg = g.arenas["Valora"].grid
    check(g.shutDoor[at(vg, 9, 4)] == "." and g.shutDoor[at(vg, 10, 4)] == "."
          and g.openDoor[at(vg, 9, 4)] == "r" and g.openDoor[at(vg, 10, 4)] == "r"
          and g.gearRain[at(vg, 12, 2)] == "r" and abs(g.gearY - (vg.cells[2][12].top + 0.05 + 0.03)) < 1e-3,
          "Valora: a closed blocker is a wall to the rain, an open one isn't; on a gear the tint lies on the plate")
    fg = g.arenas["Fontaine"].grid
    fidx = json.loads((REPO / "arenas" / "index.json").read_text(encoding="utf-8"))["Fontaine"]
    water = next(q for q in fidx["pieces"] if q["kind"] == "Water")["pos"][1]
    check(g.riverOpen[at(fg, 1, 4)] == "r" and g.riverShut[at(fg, 1, 4)] == "." and g.riverShut[at(fg, 1, 5)] == "r"
          and abs(g.wetY - (water + 0.03)) < 1e-3 and abs(g.dryY - (fg.cells[5][1].top + 0.03)) < 1e-3,
          "Fontaine: rain on the river lies on the water while it's full and on the bed once drained; a closed gate is "
          "a wall to it")
    vip = g.arenas["Viperia"].grid
    check(len(g.viperia) > 1 and all(not vip.cells[t[2]][t[1]].solid for t in g.viperia.values()),
          "Viperia: weather goes round the walls, never onto or through them")
    lua.execute("for i = beforePieces + 1, #objects do objects[i].destroyed = true end; weatherArmed = {}")

    # the damage calculator: the sheet's damageCalculator tab, one panel shared by everyone
    root = ET.fromstring("<root>" + calls.xml + "</root>")
    cp = [e for e in root.iter() if e.get("id") == "calc"]
    check(len(cp) == 1 and cp[0].get("active") == "false" and not any(e.get("id") == "calc_White" for e in root.iter())
          and cp[0] in list(next(e for e in root.iter() if e.get("id") == "dock"))
          and len(list(g.CALC_FIELDS.keys())) == 26
          and sorted(e.get("id")[7:] for e in cp[0].iter("InputField"))
          == sorted(k for k, f in g.CALC_FIELDS.items() if not (f.step or f.seg)) and len(list(cp[0].iter("InputField"))) == 17
          and sorted(e.get("id")[9:-2] for e in cp[0].iter("Button") if (e.get("id") or "").startswith("calcStep_"))
          == sorted(2 * [k for k, f in g.CALC_FIELDS.items() if f.step])
          and len([e for e in cp[0].iter("Button") if (e.get("id") or "").startswith("calcStep_")]) == 16
          and len([e for e in cp[0].iter("Button") if (e.get("id") or "").startswith("calcSeg_")]) == 3 + 3 + 4 + 4
          and len([e for e in cp[0].iter("Button") if (e.get("id") or "").startswith("calcSel_")]) == 3
          and len([e for e in cp[0].iter("Text") if (e.get("id") or "").startswith("calcStat_")]) == 10
          and len([e for e in cp[0].iter("Text") if (e.get("id") or "").startswith("calcType_")]) == 18,
          "the calculator is one panel (not one per player) in the dock, with something for each of the sheet's 26 "
          "inputs (17 typed, 8 moved with - and +, the rest and the crit and direction on rows of buttons, 3 types from "
          "a list), five more stats shown for each Pokémon and the defender's multiplier against all 18 types")
    # laid out by hand: everything inside the panel, and no two things on top of each other, in the panel and in
    # each of its cards (the lists that open under a box excepted: they are meant to cover what's below)
    def rects(parent):
        out = []
        for e in parent:
            if e.get("rectAlignment") == "UpperLeft" and e.get("offsetXY"):
                x, y = (float(n) for n in e.get("offsetXY").split())
                out.append((e, x, -y, float(e.get("width")), float(e.get("height"))))
        return out
    pw, ph = float(cp[0].get("width")), float(cp[0].get("height"))
    top = [r for r in rects(cp[0]) if not (r[0].get("id") or "").startswith(("calcSug_", "calcMenu_"))]
    outside = [r[0].get("id") for r in top if r[1] < 0 or r[2] < 0 or r[1] + r[3] > pw or r[2] + r[4] > ph]
    cells = [r for r in top if r[0].get("color") != g.CALC_LINE]
    overlap = [(a[0].get("id"), b[0].get("id")) for i, a in enumerate(cells) for b in cells[i + 1:]
               if a[1] < b[1] + b[3] and b[1] < a[1] + a[3] and a[2] < b[2] + b[4] and b[2] < a[2] + a[4]]
    popups = [r for r in rects(cp[0]) if (r[0].get("id") or "").startswith(("calcSug_", "calcMenu_"))]
    cards = [r for r in top if r[0].tag == "Panel" and len(r[0])]
    for card in cards:   # inside each card, placed from its corner
        inner = rects(card[0])
        outside += [r[0].get("id") or r[0].text for r in inner if r[1] < 0 or r[2] < 0 or r[1] + r[3] > card[3] or r[2] + r[4] > card[4]]
        overlap += [(a[0].get("id") or a[0].text, b[0].get("id") or b[0].text) for i, a in enumerate(inner) for b in inner[i + 1:]
                    if a[1] < b[1] + b[3] and b[1] < a[1] + a[3] and a[2] < b[2] + b[4] and b[2] < a[2] + a[4]]
    check(not outside and not overlap and len(cards) == 5 and len(popups) == 5
          and all(r[1] >= 0 and r[1] + r[3] <= pw and r[2] + r[4] <= ph for r in popups)
          and rects(cp[0]).index(popups[0]) > max(rects(cp[0]).index(r) for r in top),
          f"the calculator's five cards and what's in them lie inside the panel without overlapping; the 2 names' lists "
          f"and 3 type lists fit in it and come last (drawn over what's below) {outside[:3]} {overlap[:3]}")
    # every text box in the UI tall enough to show its text (TTS draws none at all in a box less than 15 taller than
    # its font: a 27-tall box hid 13-point text and showed 12): the box's own height, or its frame's, or its row's
    parents = {c: p for p in root.iter() for c in p}
    def box_height(e):
        while e is not None:
            for k in ("height", "preferredHeight"):
                v = e.get(k) or ""
                if v.isdigit():
                    return int(v)
            e = parents.get(e)
    short = [(e.get("id"), box_height(e), e.get("fontSize")) for e in root.iter("InputField")
             if box_height(e) is not None and int(e.get("fontSize") or 14) + 15 > box_height(e)]
    check(not short, f"every text box is tall enough to show its text (at least 15 taller than its font) {short[:3]}")
    check(all(e.get("placeholder") is not None for e in root.iter("InputField") if e.get("id")),
          "every text box has its own placeholder (TTS's default, \"Enter text...\", shows cut off in a small box)")
    lua.execute(r"""
      calcState = {}
      toolClick({ color = "White" }, "-1", "tool_calc")
      toolClick({ color = "Red" }, "-1", "tool_calc")
      bothSee = UI.getAttribute("calc", "visibility")
      calcEdited({ color = "Red" }, "tapu lele", "calcIn_att")
      calcEdited({ color = "White" }, "scrafty meg", "calcIn_def")
      sheet1 = { att = UI.getAttribute("calcIn_att", "text"), def = UI.getAttribute("calcIn_def", "text"),
        acc = UI.getAttribute("calcAcc", "text"), dmg = UI.getAttribute("calcDmg", "text"), hp = UI.getAttribute("calcHp", "text"),
        fai = UI.getAttribute("calcType_18", "text"), psy = UI.getAttribute("calcType_11", "text"),
        bug = UI.getAttribute("calcType_12", "text"), fig = UI.getAttribute("calcType_7", "text"),
        faiBg = UI.getAttribute("calcTypeBg_18", "color"), psyBg = UI.getAttribute("calcTypeBg_11", "color"),
        psyInk = UI.getAttribute("calcType_11", "color"), bugBg = UI.getAttribute("calcTypeBg_12", "color"),
        attP = UI.getAttribute("calcT_att_p", "text"), attPBg = UI.getAttribute("calcTBg_att_p", "color"),
        attM = UI.getAttribute("calcSel_mType", "text"), defP = UI.getAttribute("calcSel_pType", "text"),
        defS = UI.getAttribute("calcSel_sType", "text"), defSBg = UI.getAttribute("calcSelBg_sType", "color"),
        defM = UI.getAttribute("calcT_def_m", "text"),
        attMove = UI.getAttribute("calcMove_att", "text"), eff = UI.getAttribute("calcEff", "text"),
        effBg = UI.getAttribute("calcEffBg", "color"), hpMax = UI.getAttribute("calcHpMax", "text"),
        barLeft = UI.getAttribute("calcBarLeft", "width"), barLost = UI.getAttribute("calcBarLost", "width"),
        barLostAt = UI.getAttribute("calcBarLost", "offsetXY") }
      local shown = {}
      for _, id in ipairs({ "att_hp", "att_def", "att_rng", "att_eatk", "att_edef", "def_atk", "def_pwr", "def_acc",
        "def_eatk", "def_edef" }) do shown[#shown + 1] = UI.getAttribute("calcStat_" .. id, "text") end
      for _, key in ipairs({ "atkOvr", "aspdOvr", "accOvr", "pwrOvr", "defOvr", "dspdOvr", "evaOvr", "hpOvr" }) do
        shown[#shown + 1] = UI.getAttribute("calcIn_" .. key, "placeholder")
      end
      sheet1.shown = table.concat(shown, " ")
      calcEdited({ color = "Red" }, "200", "calcIn_atkOvr")
      typedOver = { UI.getAttribute("calcWell_atkOvr", "color"), UI.getAttribute("calcWell_defOvr", "color"),
        UI.getAttribute("calcIn_atkOvr", "placeholder") }
      calcEdited({ color = "Red" }, "", "calcIn_atkOvr")
      sheet2 = calcResult({ att = "Shaymin Sky", def = "Tyranitar" })
      sheet4 = calcResult({ att = "Tyranitar", def = "Latios", d20 = 20, dir = "Front", height = 0, walk = 0, dist = 0 })
      xAcc = calcResult({ att = "Lucario", def = "Tyranitar" }).acc
      toolClick({ color = "White" }, "-1", "tool_calc")   -- White closes it; Red still has it
      redOnly = UI.getAttribute("calc", "visibility")
    """)
    one = g.sheet1
    check(g.bothSee == "White|Red" and g.redOnly == "Red" and calls.attrs["calc.active"] == "true",
          "two players open it: both see the one panel; one closes it, the other still has it")
    check((one.att, one["def"], one.acc, one.dmg, one.hp) == ("Tapu Lele", "Scrafty Mega", "105", "90", "150")
          and (g.sheet2.acc, g.sheet2.dmg, g.sheet2.hp) == (98, 87, 223) and (g.sheet4.acc, g.sheet4.dmg, g.sheet4.hp) == (81, 63, 207),
          "typed names find their Pokémon, and the results are the sheet's own (calculators 1, 2 and 4 of the 2026-12-02 "
          "export: accuracy, damage, HP after)")
    check((one.fai, one.psy, one.bug, one.fig) == ("2.25", "0", "1", "1.5") and g.xAcc in ("x", "X")
          and (one.faiBg, one.psyBg, one.psyInk, one.bugBg) == ("#66C926", "#000000", "#9AA2A8", "#16191B"),
          "the defender's type multipliers are the sheet's TYPEMULT (Dark/Fighting: Fairy 2.25, Psychic 0, Bug 1, "
          "Fighting 1.5), green where it is hit harder, red where less, black where not at all; a move with no "
          "accuracy number shows it as the sheet has it")
    check((one.attP, one.attPBg, one.attM, one.defP, one.defS, one.defSBg, one.defM)
          == ("Psychic", g.TYPE_COLORS.Psychic, g.stats["Tapu Lele"].move.type, "Dark", "Fighting", g.TYPE_COLORS.Fighting,
              g.stats["Scrafty Mega"].move.type),
          "on the cards: each Pokémon's types and its move's type, in the types' colours")
    tl, sm = g.stats["Tapu Lele"], g.stats["Scrafty Mega"]
    num = lambda x: str(int(x))
    check(one.shown.split(" ") == [num(tl.hp), num(tl["def"]), num(tl.rng), num(tl.atk * float(tl.move.power)),
                                   num(tl.hp * tl["def"]), num(sm.atk), str(sm.move.power), str(sm.move.acc),
                                   num(sm.atk * float(sm.move.power)), num(sm.hp * sm["def"]),
                                   num(tl.atk), num(tl.spd), str(tl.move.acc), str(tl.move.power),
                                   num(sm["def"]), num(sm.spd), "1", num(sm.hp)]
          and one.attMove.startswith(tl.move.name) and tl.move["class"] in one.attMove
          and list(g.typedOver.values()) == [g.CALC_SET, g.CALC_WELL, num(tl.atk)],
          "each card shows its Pokémon's move and all its numbers: HP, ATK, DEF, SPD, PWR, ACC, eATK (ATK x PWR) and "
          "eDEF (HP x DEF); the four the attack uses stand in the boxes that replace them, and a box typed over is lit")
    check(tl.move.type == "Fairy" and one.eff == "Fairy  ×" + one.fai and one.effBg == one.faiBg
          and one.hpMax == "of " + num(sm.hp)
          and (one.barLeft, one.barLost, one.barLostAt)
          == (round(g.CALC_BAR * 150 / sm.hp), g.CALC_BAR - round(g.CALC_BAR * 150 / sm.hp),
              f"{round(g.CALC_BAR * 150 / sm.hp)} 0"),
          "the result shows the move's type against the defender, and an HP bar: what's left, then what the attack takes")

    # the formulas against a separate transcription of the sheet's cells, on many random inputs
    import random
    pk = json.loads((REPO / "data" / "pokemon.json").read_text(encoding="utf-8"))
    chart = {t: dict(zip(list(g.CALC_TYPES.values()), g.TYPE_CHART[t])) for t in g.CALC_TYPES.values()}
    def typemult(a, d1, d2):
        step = {"2": 2, "1": 1, "h": 0.5, "0": 0}
        m = step[chart[a][d1]] * (step[chart[a][d2]] if d2 else 1)
        return {4: 2.25, 2: 1.5, 1: 1, 0.5: 0.75, 0.25: 0.5625, 0: 0}[m]
    dirs = {"Front": (1, 0), "Side": (1.15, 5), "Side2x": (1.3, 10), "Side3x": (1.45, 15), "Side4x": (1.6, 20),
            "Rear": (1.25, 10), "Rear2x": (1.5, 20), "Rear3x": (1.75, 30), "Rear4x": (2, 40)}
    def sheet(s):
        A, D = pk[s["att"]], pk[s["def"]]
        blank = lambda k: s.get(k) is None
        st = lambda v: (2 + v) / 2 if v > 0 else 2 / (2 - v)
        st3 = lambda v: (3 + v) / 3 if v > 0 else 3 / (3 - v)
        g_ = lambda k: s.get(k) or 0
        C61 = math.trunc((A["spd"] if blank("aspdOvr") else s["aspdOvr"]) * st(g_("aspdStage")))
        E61 = float(A["move"]["power"]) if blank("pwrOvr") else s["pwrOvr"]
        G61 = math.trunc((D["spd"] if blank("dspdOvr") else s["dspdOvr"]) * st(g_("dspdStage")))
        I61 = D["hp"] if blank("hpOvr") else s["hpOvr"]
        B62 = 1 if (not blank("crit") and g_("atkStage") < 0) else st(g_("atkStage"))
        D62 = st3(g_("accStage"))
        F62 = 1 if (not blank("crit") and g_("defStage") > 0) else st(g_("defStage"))
        H62 = st3(g_("evaStage")) if blank("evaOvr") else s["evaOvr"]
        def prod(pre):
            vals = [s[pre + str(i)] for i in (1, 2, 3) if not blank(pre + str(i))]
            p = 1
            for v in vals: p *= v
            return p if vals and p > 0 else 1
        B64, F64 = prod("atkMisc"), prod("defMisc")
        D64 = math.trunc(float(A["move"]["acc"]) * D62 / H62)
        B66 = math.trunc((A["atk"] if blank("atkOvr") else s["atkOvr"]) * B62 * B64)
        D66 = math.trunc((C61 - G61) / 10)
        F66 = math.trunc((D["def"] if blank("defOvr") else s["defOvr"]) * F62 * F64)
        B68 = (1 if blank("dir") else dirs[s["dir"]][0]) + 0.15 * g_("height")
        D68 = 0 if blank("dir") else dirs[s["dir"]][1]
        B70 = (1.05 - 0.1 * s["dist"]) if g_("dist") > 0 else 1
        D70 = g_("height") * 5
        B72 = 1 if blank("d20") else (80 + s["d20"]) / 100
        B74 = 1 if blank("crit") else s["crit"]
        mt = s.get("mType") or A["move"]["type"]
        p1, p2 = s.get("pType") or D["types"][0], s.get("sType") or (D["types"][1] if len(D["types"]) > 1 else None)
        B76 = 1 if mt == "Neutral" else typemult(mt, p1, p2)
        B78 = 1 - 0.05 * (s["walk"] - 3) if g_("walk") > 3 else 1
        acc = s["accOvr"] if not blank("accOvr") else D64 + D66 + D68 + D70
        dmg = math.trunc(math.trunc(B66 * E61 / F66) * B68 * B70 * B72 * B74 * B76 * B78)
        return acc, dmg, I61 - dmg
    rng = random.Random(7)
    names = [n for n, v in pk.items() if v.get("move") and str(v["move"].get("power", "")).replace(".", "").isdigit()
             and str(v["move"].get("acc", "")).isdigit() and v["move"].get("type") in chart]
    types = list(g.CALC_TYPES.values())
    bad, cases = [], 400
    for k in range(cases):
        s = {"att": rng.choice(names), "def": rng.choice(names)}
        maybe = lambda p: rng.random() < p
        for key in ("atkStage", "aspdStage", "accStage", "defStage", "dspdStage", "evaStage"):
            if maybe(0.5): s[key] = rng.randint(-6, 6)
        for key in ("atkOvr", "aspdOvr", "defOvr", "dspdOvr", "pwrOvr"):
            if maybe(0.15): s[key] = rng.randint(20, 400)
        if maybe(0.1): s["evaOvr"] = rng.choice([0.5, 1.5, 2])
        if maybe(0.1): s["hpOvr"] = rng.randint(1, 300)
        if maybe(0.05): s["accOvr"] = rng.randint(30, 120)
        if maybe(0.4): s["crit"] = rng.choice([1.5, 2.25])
        if maybe(0.7): s["d20"] = rng.randint(1, 20)
        if maybe(0.6): s["dir"] = rng.choice(list(dirs))
        if maybe(0.5): s["height"] = rng.randint(-6, 6)
        if maybe(0.5): s["walk"] = rng.randint(0, 8)
        if maybe(0.5): s["dist"] = rng.randint(0, 3)
        for key in ("atkMisc1", "atkMisc2", "atkMisc3", "defMisc1", "defMisc2", "defMisc3"):
            if maybe(0.1): s[key] = rng.choice([0.5, 0.67, 1.2, 1.3, 1.5, 2, 0])
        if maybe(0.15): s["pType"] = rng.choice(types)
        if maybe(0.15): s["sType"] = rng.choice(types)
        if maybe(0.15): s["mType"] = rng.choice(types + ["Neutral"])
        want = sheet(s)
        r = g.calcResult(lua.table_from(s))
        got = (r.acc, r.dmg, r.hp)
        if any(abs(a - b) > 1e-9 for a, b in zip(got, want)):
            bad.append((s, got, want))
    check(not bad, f"on {cases} random inputs (stages, crits, overrides, direction, height, distances, the d20, extra "
                   f"multipliers, type overrides) the calculator gives what the sheet's formulas give"
                   + (f" ({len(bad)} differ, e.g. {bad[0]})" if bad else ""))

    lua.execute(r"""
      parsed = { calcParse("dist", "5"), calcParse("dist", "-1"), calcParse("height", "-9"), calcParse("atkStage", "9"),
        calcParse("d20", "0"), calcParse("atkStage", "abc"), calcParse("walk", "2.7"), calcParse("atkMisc1", "1,5"),
        calcParse("att", "zzzzzz") }
      calcState = { att = "Tapu Lele", def = "Scrafty Mega", aspdStage = 2, dspdOvr = 99, d20 = 15, crit = 1.5 }
      calcSwap(nil, "-1")
      swapped = { calcState.att, calcState.def, calcState.dspdStage, calcState.aspdOvr, calcState.d20 }
      swappedBox = UI.getAttribute("calcIn_att", "text")
      calcClear(nil, "-1")
      cleared = {}
      for k, v in pairs(calcState) do cleared[k] = v end
      -- the type chips: a list opens under the chip for the clicker alone; a choice changes it for everyone
      calcMenu({ color = "Red" }, "-1", "calcSel_pType")
      pMenu = { UI.getAttribute("calcMenu_pType", "active"), UI.getAttribute("calcMenu_pType", "visibility") }
      calcMenu({ color = "White" }, "-1", "calcSel_mType")
      calcMenu({ color = "Red" }, "-1", "calcSel_mType")   -- Red moves to the move's list: two see it, nobody the other
      mMenu = { UI.getAttribute("calcMenu_mType", "visibility"), UI.getAttribute("calcMenu_pType", "active") }
      calcOption({ color = "Red" }, "-1", "calcOpt_mType_20")
      afterChoice = UI.getAttribute("calcMenu_mType", "visibility")
      calcOption({ color = "White" }, "-1", "calcOpt_pType_3")
      types = { calcState.mType, calcState.pType, UI.getAttribute("calcSelBg_pType", "color"),
        UI.getAttribute("calcSel_pType", "textColor"), UI.getAttribute("calcSelBg_mType", "color"),
        UI.getAttribute("calcSelMark_pType", "color"), UI.getAttribute("calcSelMark_sType", "color") }
      calcOption({ color = "White" }, "-1", "calcOpt_pType_1")
      noType = { calcState.pType == nil, UI.getAttribute("calcSel_pType", "text"), UI.getAttribute("calcSelMark_pType", "color") }
      calcMenu({ color = "White" }, "-1", "calcSel_mType")   -- White closes it
      noMenus = UI.getAttribute("calcMenu_mType", "active")
      -- the rows of buttons: the direction's side and how many times, the crit, the distance
      calcSeg(nil, "-1", "calcSeg_times_3")   -- (from the front there is nothing to count)
      front = calcState.dir == nil
      calcSeg(nil, "-1", "calcSeg_face_3")
      calcSeg(nil, "-1", "calcSeg_times_3")
      rear3 = { calcState.dir, UI.getAttribute("calcSeg_face_3", "colors"), UI.getAttribute("calcSeg_face_1", "colors"),
        UI.getAttribute("calcSeg_times_3", "colors"), UI.getAttribute("calcSeg_times_1", "colors") }
      calcSeg(nil, "-1", "calcSeg_face_2")
      side3 = calcState.dir
      calcSeg(nil, "-1", "calcSeg_face_1")
      frontAgain = { calcState.dir == nil, UI.getAttribute("calcSeg_face_1", "colors"),
        UI.getAttribute("calcSeg_times_1", "textColor") }
      calcSeg(nil, "-1", "calcSeg_crit_3")
      calcSeg(nil, "-1", "calcSeg_dist_3")
      segs = { calcState.crit, calcState.dist, UI.getAttribute("calcSeg_crit_3", "colors"),
        UI.getAttribute("calcSeg_dist_3", "colors"), UI.getAttribute("calcSeg_dist_1", "colors") }
      calcSeg(nil, "-1", "calcSeg_crit_1")
      calcSeg(nil, "-1", "calcSeg_dist_1")
      calcSeg(nil, "-2", "calcSeg_crit_2")   -- (a right click: nothing)
      segsOff = { calcState.crit == nil, calcState.dist == nil, UI.getAttribute("calcSeg_crit_1", "colors") }
      -- the numbers moved with - and +: one at a time, within their limits; 0 is blank, as in the sheet
      for i = 1, 8 do calcStep(nil, "-1", "calcStep_atkStage_p") end
      calcStep(nil, "-1", "calcStep_defStage_m")
      calcStep(nil, "-1", "calcStep_walk_m")
      calcStep(nil, "-1", "calcStep_walk_p")
      calcStep(nil, "-1", "calcStep_walk_p")
      calcStep(nil, "-1", "calcStep_height_p")
      calcStep(nil, "-1", "calcStep_height_m")
      calcStep(nil, "-2", "calcStep_evaStage_p")   -- (a right click: nothing)
      steps = { calcState.atkStage, calcState.defStage, calcState.walk, calcState.height == nil, calcState.evaStage == nil,
        UI.getAttribute("calcVal_atkStage", "text"), UI.getAttribute("calcVal_atkStage", "color"),
        UI.getAttribute("calcVal_defStage", "text"), UI.getAttribute("calcVal_defStage", "color"),
        UI.getAttribute("calcVal_walk", "text"), UI.getAttribute("calcVal_height", "text"),
        UI.getAttribute("calcVal_height", "color") }
      calcClear(nil, "-1")
      -- typing a name: the matching Pokémon listed under the cell, to the typist only; a click on one picks it
      calcTyping({ color = "Red" }, "scraf", "calcIn_def")
      sug = { UI.getAttribute("calcSug_def", "active"), UI.getAttribute("calcSug_def", "visibility"),
        UI.getAttribute("calcSugRow_def_1", "text"), UI.getAttribute("calcSugRow_def_2", "text"),
        UI.getAttribute("calcSugCell_def_2", "active"), UI.getAttribute("calcSugCell_def_3", "active") }
      calcSuggestPick({ color = "Red" }, "-1", "calcSugRow_def_2")
      sugPicked = { calcState.def, UI.getAttribute("calcIn_def", "text"), UI.getAttribute("calcSug_def", "active") }
      calcTyping({ color = "White" }, "zzzzqq", "calcIn_att")
      noneFound = UI.getAttribute("calcSug_att", "active")
      calcTyping({ color = "White" }, "tyran", "calcIn_att")
      calcEdited({ color = "White" }, "tyran", "calcIn_att")   -- Enter, or leaving the cell: the list's first name
      typedEnter = { calcState.att, UI.getAttribute("calcSug_att", "active") }
      -- picking the defender from the table: a damaged Pokémon brings its HP
      target = spawnPokemon("Tyranitar", "Red")
      local st = figureState(target); st.hp = 120; target.memo = JSON.encode(st)
      calcPick({ color = "Red" }, "-1", "calcPick_def")
      pickWaiting = calcPicking.Red
      pickResult = onPlayerAction({ color = "Red" }, Player.Action.PickUp, { target })
      picked = { calcState.def, calcState.hpOvr, calcPicking.Red, UI.getAttribute("calcIn_def", "text"), UI.getAttribute("calcIn_hpOvr", "text") }
      toolClick({ color = "Red" }, "-1", "tool_calc")
      target.destroyed = true
    """)
    pr = g.parsed
    check([pr[i] for i in range(1, 9)] == [3, 0, -6, 6, 1, None, 2, 1.5] and pr[9] is None,
          "what's typed is read as the sheet's dropdowns allow: the attack's distance 0..3, height and stages -6..6, "
          "the d20 1..20, whole numbers where it wants them; nonsense is left blank")
    check(list(g.swapped.values()) == ["Scrafty Mega", "Tapu Lele", 2, 99, 15] and g.swappedBox == "Scrafty Mega"
          and dict(g.cleared) == {"att": "Scrafty Mega", "def": "Tapu Lele"},
          "Swap trades the attacker and defender with their SPD stage and override (as the sheet's does); Clear blanks "
          "everything but the two Pokémon")
    check(list(g.pMenu.values()) == ["true", "Red"] and list(g.mMenu.values()) == ["White|Red", "false"]
          and g.afterChoice == "White"
          and list(g.types.values()) == ["Neutral", "Fire", g.TYPE_COLORS.Fire, "#FFFFFF", "#D9D9D9", "#FFFFFF", "#00000000"]
          and list(g.noType.values()) == [True, g.stats["Tapu Lele"].types[1], "#00000000"] and g.noMenus == "false",
          "a type chip that can be changed (the defender's types, the attacker's move) opens its list under it, for the "
          "clicker only; a choice changes the chip for everyone (in the type's colour, underlined) and closes the "
          "list; None gives the Pokémon's own type back")
    check(g.front is True and list(g.rear3.values()) == ["Rear3x", g.CALC_ON, g.CALC_OFF, g.CALC_ON, g.CALC_OFF]
          and g.side3 == "Side3x" and list(g.frontAgain.values()) == [True, g.CALC_ON, g.CALC_NO_INK]
          and list(g.segs.values()) == [2.25, 2, g.CALC_ON, g.CALC_ON, g.CALC_OFF]
          and list(g.segsOff.values()) == [True, True, g.CALC_ON],
          "the direction (its side, and how many times: the sheet's Rear3x), the crit and the attack's distance are "
          "rows of buttons with the one that counts lit; the front has nothing to count; a right click does nothing")
    check(list(g.steps.values()) == [6, -1, 2, True, True, "+6", g.CALC_UP, "-1", g.CALC_DOWN, "2", "0", g.CALC_DIM],
          "the stages, the height difference and the distance walked go one down or up with - and +, within their "
          "limits (a stage stops at 6, the distance walked at 0), raised in green and lowered in red")
    sug = list(g.sug.values())
    check(sug[:2] == ["true", "Red"] and sug[2].startswith("Scrafty") and sug[3].startswith("Scrafty") and sug[4] == "true"
          and sug[5] == "false" and list(g.sugPicked.values()) == [sug[3], sug[3], "false"] and g.noneFound == "false"
          and list(g.typedEnter.values()) == ["Tyranitar", "false"],
          "typing a name lists the matching Pokémon under the cell (to the typist only); a click on one, or Enter for "
          "the first, puts it in the cell")
    check(g.pickWaiting == "def" and g.pickResult is False
          and list(g.picked.values())[:2] == ["Tyranitar", 120] and g.picked[4] == "Tyranitar" and g.picked[5] == "120"
          and g.picked[3] is None and g.calcViewers.Red is None,
          "Pick, then a left-click on a Pokémon on the table: it becomes the defender (not picked up), bringing its HP")

    # the filter search: the sheet's filterSearch tab, a panel lent to each player who opens it
    dbp = [e for e in root.iter() if (e.get("id") or "").startswith("db_")]
    one_db = dbp[0] if dbp else ET.Element("none")
    fields = [e.get("id") for e in one_db.iter("InputField")]
    masked = {f.get("id"): (m, f) for m in one_db.iter("Mask") for f in m.iter("InputField")}
    dock_now = next(e for e in root.iter() if e.get("id") == "dock")
    check(len(dbp) == g.DB_SLOTS == 4 and all(e.get("active") == "false" and e in list(dock_now) for e in dbp)
          and sorted(fields) == sorted(f"dbIn_1_{k}" for k in ["name", "move", "cov", "mtext", "ability", "atext", "hp", "atk",
                                                               "def", "spd", "bst", "rng", "pwr", "acc", "eatk", "edef"])
          and len([e for e in one_db.iter("Button") if (e.get("id") or "").startswith("dbSort_")]) == 11
          and len([e for e in one_db.iter("Button") if (e.get("id") or "").startswith("dbRow_")]) == g.DB_PAGE == 8
          and len([e for e in one_db.iter("Button") if (e.get("id") or "").startswith("dbOpt_")]) == 19,
          "the filter search is four like panels in the dock (lent to the players who open it), each with the sheet's "
          "16 typed filters, a heading that sorts for each of 11 columns, 8 rows and a list of Any + the 18 types")
    check(sorted(masked) == sorted(f"dbIn_1_{c[1]}" for c in g.DB_COLS.values()) and len(masked) == 10
          and all(float(f.get("width")) >= float(m.get("width")) + 18 for m, f in masked.values()),
          "each minimum's text box is wider than its well and cut off by it (a narrow text box shows one digit)")
    pw, ph = float(one_db.get("width")), float(one_db.get("height"))
    top = [r for r in rects(one_db) if not (r[0].get("id") or "").startswith("dbMenu_")]
    outside = [r[0].get("id") for r in top if r[1] < 0 or r[2] < 0 or r[1] + r[3] > pw or r[2] + r[4] > ph]
    overlap = [(a[0].get("id"), b[0].get("id")) for i, a in enumerate(top) for b in top[i + 1:]
               if a[1] < b[1] + b[3] and b[1] < a[1] + a[3] and a[2] < b[2] + b[4] and b[2] < a[2] + a[4]]
    cards = [r for r in top if r[0].tag == "Panel" and len(r[0])]
    for card in cards:
        inner = rects(card[0])
        outside += [r[0].get("id") or r[0].text for r in inner if r[1] < 0 or r[2] < 0 or r[1] + r[3] > card[3] or r[2] + r[4] > card[4]]
        overlap += [(a[0].get("id") or a[0].text, b[0].get("id") or b[0].text) for i, a in enumerate(inner) for b in inner[i + 1:]
                    if a[1] < b[1] + b[3] and b[1] < a[1] + a[3] and a[2] < b[2] + b[4] and b[2] < a[2] + a[4]]
    check(not outside and not overlap and len(cards) == 3 and list(one_db)[-1].get("id") == "dbMenu_1",
          f"its three cards and what's in them lie inside the panel without overlapping; the type list comes last "
          f"(drawn over them) {outside[:3]} {overlap[:3]}")

    # what it finds, against a separate reading of the sheet's FILTER formula over data/pokemon.json
    cardsj = json.loads((REPO / "cards" / "index.json").read_text(encoding="utf-8"))["abilities"]
    def isnum(x):
        try:
            float(x)
            return True
        except (TypeError, ValueError):
            return False
    refrows = []
    for n, e in pk.items():
        m = e.get("move") or {}
        pwr = float(m["power"]) if isnum(m.get("power")) else None
        acc = float(m["acc"]) if isnum(m.get("acc")) else None
        refrows.append({"name": n, "key": e.get("key", 100000), "hp": e["hp"], "atk": e["atk"], "def": e["def"],
                        "spd": e["spd"], "bst": e["hp"] + e["atk"] + e["def"] + e["spd"], "rng": e["rng"], "pwr": pwr,
                        "acc": acc, "eatk": e["atk"] * (pwr or 0), "edef": e["hp"] * e["def"], "types": e["types"],
                        "mtype": m.get("type"), "move": m.get("name", ""), "cov": m.get("cov", ""),
                        "class": m.get("class", ""), "mtext": m.get("text", ""), "abilities": e.get("abilities", [])})
    for r in refrows:
        r["lname"] = r["name"].lower()
    def reference(f, sort, desc):
        def ok(r):
            if f.get("type") and f["type"] not in r["types"]:
                return False
            if f.get("mtype") and r["mtype"] != f["mtype"]:
                return False
            if f.get("class") and f["class"] not in r["class"].lower():
                return False
            for k, text in (("name", r["name"]), ("move", r["move"]), ("cov", r["cov"]), ("mtext", r["mtext"])):
                if f.get(k) and f[k].lower() not in text.lower():
                    return False
            if f.get("ability") and not any(f["ability"].lower() in a.lower() for a in r["abilities"]):
                return False
            if f.get("atext") and not any(f["atext"].lower() in (cardsj[a]["effect"] or "").lower() for a in r["abilities"]):
                return False
            return all(r[k] is None or r[k] >= f[k] for k in ("hp", "atk", "def", "spd", "bst", "rng", "pwr", "acc", "eatk", "edef")
                       if f.get(k) is not None)
        hits = [r for r in refrows if ok(r)]
        hits.sort(key=lambda r: r["key"])
        with_v = [r for r in hits if r[sort] is not None]
        with_v.sort(key=lambda r: r[sort], reverse=desc)   # (stable: ties stay in Pokédex order)
        return [r["name"] for r in with_v] + [r["name"] for r in hits if r[sort] is None]
    rng = random.Random(7)
    words = ["poison", "previous turn", "burn", "1 tile", "row 3", "levit", "intim", "surrounding", "mega", "a", "stage"]
    wrong = []
    for trial in range(150):
        f = {}
        if rng.random() < 0.35: f["type"] = rng.choice(types)
        if rng.random() < 0.25: f["mtype"] = rng.choice(types)
        if rng.random() < 0.3: f["class"] = rng.choice(["physical", "physical, contact", "physical, noncontact", "special"])
        for k in ("name", "move", "cov", "mtext", "ability", "atext"):
            if rng.random() < 0.12: f[k] = rng.choice(words)
        for k, top_v in (("hp", 400), ("atk", 330), ("def", 300), ("spd", 300), ("bst", 1000), ("rng", 4), ("pwr", 60),
                         ("acc", 100), ("eatk", 15000), ("edef", 70000)):
            if rng.random() < 0.12: f[k] = rng.randint(1, top_v)
        sort = rng.choice(["lname", "hp", "atk", "def", "spd", "bst", "rng", "pwr", "acc", "eatk", "edef"])
        desc = rng.random() < 0.5
        got = [r.name for r in g.dbSearch(lua.table_from({"f": lua.table_from(f), "sort": sort, "desc": desc})).values()]
        if got != reference(f, sort, desc):
            wrong.append((f, sort, desc, len(got), len(reference(f, sort, desc))))
    check(not wrong and len(refrows) == 704,
          f"on 150 random searches (a type, the move's type, class, minimums, words in names and texts, any column either "
          f"way) the filter search lists what the sheet's FILTER and SORT would, ties in Pokédex order {wrong[:2]}")
    first = [r.name for r in g.dbSearch(lua.table_from({"f": lua.table_from({}), "sort": "bst", "desc": True})).values()]
    check(first[:3] == ["Slaking", "Beedrill Mega", "Meowstic Mega"] and len(first) == 704
          and len(list(g.dbSearch(lua.table_from({"f": lua.table_from({"rng": 4}), "sort": "bst", "desc": True})).values())) == 169,
          "with no filter it lists all 704 from the highest BST, as the sheet's tab opens (Slaking, Beedrill Mega, "
          "Meowstic Mega); 169 have a range of 4")
    lua.execute(r"""
      dbState = {}
      for _, c in ipairs({ "White", "Red", "Blue", "Green", "Pink" }) do toolClick({ color = c }, "-1", "tool_db") end
      lent = { dbSlotOf.White, dbSlotOf.Red, dbSlotOf.Blue, dbSlotOf.Green, dbSlotOf.Pink == nil,
        UI.getAttribute("db_1", "visibility"), UI.getAttribute("db_2", "visibility"), UI.getAttribute("db_2", "active") }
      toolClick({ color = "Blue" }, "-1", "tool_db")   -- Blue closes it: Pink can have that panel
      toolClick({ color = "Pink" }, "-1", "tool_db")
      toolClick({ color = "Pink" }, "-1", "tool_db")
      relent = { dbSlotOf.Blue == nil, dbSlotOf.Pink, UI.getAttribute("db_3", "visibility") }
      for _, c in ipairs({ "Green", "Pink" }) do toolClick({ color = c }, "-1", "tool_calc") end   -- another tool: it goes
      gone = { dbSlotOf.Green == nil, dbSlotOf.Pink == nil, UI.getAttribute("db_4", "active"), UI.getAttribute("db_3", "active") }
      -- White searches; Red's panel is its own
      opened = { UI.getAttribute("dbN_1_1", "text"), UI.getAttribute("dbCount_1", "text"), UI.getAttribute("dbDName_1", "text"),
        UI.getAttribute("dbSort_1_bst", "text"), UI.getAttribute("dbSort_1_bst", "colors"), UI.getAttribute("dbSort_1_hp", "text") }
      dbTyped({ color = "White" }, "4", "dbIn_1_rng")
      dbTyped({ color = "White" }, "levit", "dbIn_1_ability")
      dbTyped({ color = "Red" }, "999", "dbIn_1_hp")   -- (not Red's panel: nothing)
      dbTypeMenu({ color = "White" }, "-1", "dbSel_1_type")
      menu = { UI.getAttribute("dbMenu_1", "active"), UI.getAttribute("dbMenu_1", "offsetXY") == DB_MENU_AT.type }
      dbTypeOption({ color = "White" }, "-1", "dbOpt_1_15")   -- (Any, then the 18: the 15th is Ghost)
      dbSort({ color = "White" }, "-1", "dbSort_1_spd")
      found = { UI.getAttribute("dbCount_1", "text"), UI.getAttribute("dbN_1_1", "text"), UI.getAttribute("dbV_1_1_spd", "text"),
        UI.getAttribute("dbT1Bg_1_1", "color"), UI.getAttribute("dbAb_1_1", "text"), UI.getAttribute("dbSel_1_type", "text"),
        UI.getAttribute("dbSelBg_1_type", "color"), UI.getAttribute("dbMenu_1", "active"), UI.getAttribute("dbSort_1_spd", "text"),
        UI.getAttribute("dbSort_1_bst", "text"), UI.getAttribute("dbRowBg_1_8", "active"), dbState.White.f.rng,
        UI.getAttribute("dbN_2_1", "text"), dbState.Red.f.hp == nil }
      dbSort({ color = "White" }, "-1", "dbSort_1_spd")
      slowest = { UI.getAttribute("dbSort_1_spd", "text"), UI.getAttribute("dbN_1_1", "text") }
      dbClear({ color = "White" }, "-1", "dbClear_1")
      cleared = { UI.getAttribute("dbCount_1", "text"), UI.getAttribute("dbIn_1_rng", "text"), UI.getAttribute("dbSel_1_type", "text"),
        UI.getAttribute("dbSort_1_bst", "text") }
      -- pages, and the Pokémon clicked shown below
      dbPage({ color = "White" }, "-1", "dbPage_1_p")   -- (already the first)
      dbPage({ color = "White" }, "-1", "dbPage_1_n")
      page2 = { UI.getAttribute("dbCount_1", "text"), UI.getAttribute("dbDName_1", "text") == UI.getAttribute("dbN_1_1", "text") }
      dbTyped({ color = "White" }, "rhyperior", "dbIn_1_name")
      dbRowClick({ color = "White" }, "-1", "dbRow_1_1")
      dbTyped({ color = "White" }, "rhy", "dbIn_1_name")
      detail = { UI.getAttribute("dbCount_1", "text"), UI.getAttribute("dbDName_1", "text"), UI.getAttribute("dbDMove_1", "text"),
        UI.getAttribute("dbDText_1", "text"), UI.getAttribute("dbDA_1_1", "text"), UI.getAttribute("dbDAT_1_1", "text"),
        UI.getAttribute("dbDA_1_3", "text"), UI.getAttribute("dbDT3Bg_1", "color"), UI.getAttribute("dbRowBg_1_1", "color") }
      -- closed and opened again: the search is still theirs
      toolClick({ color = "White" }, "-1", "tool_db")
      toolClick({ color = "Red" }, "-1", "tool_db")
      toolClick({ color = "White" }, "-1", "tool_db")
      again = { dbSlotOf.White, UI.getAttribute("dbIn_1_name", "text"), UI.getAttribute("dbDName_1", "text") }
      toolClick({ color = "White" }, "-1", "tool_db")
    """)
    check(list(g.lent.values()) == [1, 2, 3, 4, True, "White", "Red", "true"] and list(g.relent.values()) == [True, 3, "Pink"]
          and list(g.gone.values()) == [True, True, "false", "false"],
          "each player who opens it is lent a panel of their own (only they see it); with all four out a fifth gets "
          "none until one is given back; another tool, or the icon again, gives it back")
    op, fd = list(g.opened.values()), list(g.found.values())
    ghosts = reference({"rng": 4, "ability": "levit", "type": "Ghost"}, "spd", True)
    check(op == ["Slaking", "1 – 8 of 704", "Slaking", "BST▼", g.CALC_ON, "HP"] and list(g.menu.values()) == ["true", True]
          and fd[:4] == [f"1 – {min(8, len(ghosts))} of {len(ghosts)}", ghosts[0], str(pk[ghosts[0]]["spd"]),
                         g.TYPE_COLORS[pk[ghosts[0]]["types"][0]]]
          and "Levitate" in fd[4] and fd[5:10] == ["Ghost", g.TYPE_COLORS.Ghost, "false", "SPD▼", "BST"]
          and fd[10] == ("true" if len(ghosts) >= 8 else "false") and fd[11:] == [4, "Slaking", True]
          and list(g.slowest.values()) == ["SPD▲", ghosts[-1]],
          "it opens on all 704 from the highest BST; typed filters, a type from the list and a heading clicked narrow "
          "and sort the list as they are set (the heading again: the other way round); another player's panel and "
          "search are untouched")
    rh = pk["Rhyperior"]
    dt = list(g.detail.values())
    check(list(g.cleared.values()) == ["1 – 8 of 704", "", "Any", "BST▼"] and list(g.page2.values()) == ["9 – 16 of 704", True]
          and dt[:2] == ["1 – 1 of 1", "Rhyperior"] and rh["move"]["name"] in dt[2] and "PWR " + rh["move"]["power"] in dt[2]
          and rh["move"]["cov"] in dt[2] and dt[3] == rh["move"]["text"] and dt[4] == rh["abilities"][0]
          and dt[5] == cardsj[rh["abilities"][0]]["effect"] and dt[6] == rh["abilities"][2]
          and dt[7] == g.TYPE_COLORS[rh["move"]["type"]] and dt[8] == g.DB_PICKED
          and list(g.again.values()) == [1, "rhy", "Rhyperior"],
          "Clear empties the filters; the arrows turn the pages; a Pokémon clicked is shown below with its move's "
          "text and its abilities' texts; closed and opened again, the search is as it was left")

    # the board isn't interactive; players can't delete or cut the stands or fixed map pieces (other things they can)
    lua.execute(r"""
      local function obj(tags)
        local o = { tags = tags }
        o.hasTag = function(t) for _, x in ipairs(o.tags) do if x == t then return true end end return false end
        return o
      end
      pBoard, pFlag, pStand, pCard, pTree = obj({ "Board3D" }), obj({ "Flag", "ArenaPiece" }), obj({ "Stand" }), obj({ "Item" }), obj({ "Tree", "ArenaPiece" })
      pPillar = obj({ "Pillar" })
      pStatue = obj({ "Statue", "ArenaPiece" })
      pFlower = obj({ "Flower", "ArenaPiece" })
      pBook = obj({ "Rulebook" })
      pieceSetup(pBoard)
      pieceSetup(pPillar)
      delFlag = onPlayerAction(nil, Player.Action.Delete, { pCard, pFlag })
      cutStand = onPlayerAction(nil, Player.Action.Cut, { pStand })
      delTree = onPlayerAction(nil, Player.Action.Delete, { pTree, pCard })
      pickCard = onPlayerAction(nil, Player.Action.PickUp, { pCard })
      pickTree = onPlayerAction(nil, Player.Action.PickUp, { pTree })
      delStatue = onPlayerAction(nil, Player.Action.Delete, { pStatue })
      pickStatue = onPlayerAction(nil, Player.Action.PickUp, { pStatue })
      delFlower = onPlayerAction(nil, Player.Action.Delete, { pFlower })
      pieceSetup(pBook)
      delBook = onPlayerAction(nil, Player.Action.Delete, { pBook })
      cutBook = onPlayerAction(nil, Player.Action.Cut, { pCard, pBook })
      pickBook = onPlayerAction(nil, Player.Action.Select, { pBook })
    """)
    check(g.pBoard.interactable is False and g.pPillar.interactable is False,
          "the board and the pillars can't be clicked, selected or deleted (not interactive)")
    check(g.delFlag is False and g.cutStand is False and g.delFlower is False,
          "deleting a flag or a flower, or cutting a stand, is refused")
    check(g.delStatue is False and g.pickStatue is True, "a statue can be picked up and moved, not deleted")
    check(g.delBook is False and g.cutBook is False and g.pickBook is True and g.pBook.interactable is not False,
          "a rulebook can't be deleted or cut, and stays clickable (its pages turn)")
    check(g.delTree is True and g.pickCard is True and g.pickTree is True,
          "a tree or a card can still be deleted; other actions aren't blocked")

    # saving: the downloads are saved as the text that came in (cheap), and a load without internet uses them.
    # TTS's Lua (MoonSharp) fails "pattern too complex" on patterns over text this size (real Lua doesn't), so the
    # reader of the saved text must not use patterns at all.
    reader = re.search(r"local function readSavedState\(saved\)(.*?)\nend\n", src, re.S).group(1)
    check(not re.search(r"g?match\(|gsub\(|:find\([^)]*\)(?<!true\))", reader),
          "the saved-text reader splits with plain find/sub (no Lua patterns on 280 KB of text)")
    saved = g.onSave()
    check(saved.startswith("PCTTS-STATE-1") and len(saved) > 100000 and "Charizard\t" in saved,
          f"the save holds the downloaded roster, cards and stats as text ({len(saved) // 1024} KB)")

    # the downloads are plain text (tools/fast_data.py; JSON took TTS ~15 s per 100 KB): read back, each is the
    # same table as its JSON (an empty field is nil), and the reader uses plain find/sub only
    fast = src[src.index("local function splitPlain"):src.index("function onLoad(saved)")]
    check(not re.search(r"g?match\(|gsub\(|:find\([^)]*\)(?<!true\))", fast),
          "the plain-text reader splits with plain find/sub only")

    def same(a, b):
        if isinstance(b, dict):
            b = {k: v for k, v in b.items() if v is not None and v != ""}   # empty = nil (the script reads card.effect or "")
            a = {k: v for k, v in a.items() if v != ""} if isinstance(a, dict) else a
            return isinstance(a, dict) and set(a) == set(b) and all(same(a[k], b[k]) for k in b)
        if isinstance(b, list):
            return isinstance(a, list) and len(a) == len(b) and all(same(x, y) for x, y in zip(a, b))
        if isinstance(b, float) or isinstance(a, float):
            return isinstance(a, (int, float)) and abs(a - b) < 1e-4
        return a == b
    for key, stem in (("roster", "figures/index"), ("cards", "cards/index"), ("stats", "data/pokemon"),
                      ("arenas", "arenas/index")):
        got = from_lua(g.readData(key, (REPO / f"{stem}.txt").read_text(encoding="utf-8")))
        want = json.loads((REPO / f"{stem}.json").read_text(encoding="utf-8"))
        if key == "arenas":   # a tile of the grid reads back as { level, top, solid }, no tile as false
            for e in [x for a in want.values() for x in (a, a.get("flip", {})) if "grid" in x]:
                e["grid"] = dict(e["grid"], cells=[[False if t is None else {"level": t[0], "top": t[1], "solid": len(t) > 2}
                                                    for t in row] for row in e["grid"]["cells"]])
        check(same(got, want), f"{stem}.txt reads back as the same table as {stem}.json")
    lua.execute(r"""
      WebRequest.get = function(url, cb) cb({ is_error = true, error = "offline" }) end
      catalog.dex = { index = {}, list = {}, keys = {} }
      stats = {}
    """)
    g.onLoad(saved)
    check(len(g.catalog.dex.list) == 704 and g.stats["Gengar"] is not None,
          "offline, a load falls back to the saved copies (roster, stats)")
    printed = [str(p) for p in calls.printed.values()]
    check(not printed, f"nothing was printed to the console ({printed[:3]})")

    print("\nall checks passed" if not failures else f"\n{len(failures)} check(s) failed")
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
