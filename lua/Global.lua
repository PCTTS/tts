--[[ PCTTS_MOD — Global script for the Pokemon Conquest tabletop mod.
Source: https://github.com/PCTTS/tts (lua/Global.lua). Edit there, not in TTS.

Toolbar (right edge, a third of the way down the screen), one panel open at a time, each player gets their own:
  * Pokéball: search the roster, click a result and that figure goes on your next free pedestal. Below the search,
              paste a team list (the sheet's TTS Export cell, or typed: one Pokémon a line, "Pokémon | Item |
              Ability | Warrior Skill"); Spawn puts row i's Pokémon on pedestal i of your stand and its cards in column i,
              Clear takes all of your side's Pokémon and cards away.
  * Potion:   scroll through (or search) the item cards, click one and it goes in the next free item slot.
  * Sparkle:  the same for Pokémon ability cards (the middle row of the stand).
  * Swords:   the same for warrior skill cards (the bottom row).
Team stands (tagged "Stand") sit on the two long sides: pedestals on top (9 for a whole team; once 3 have been
sent to the spectator stand with the bench button in front of their pedestals, the other 6 slide apart), an item,
an ability and a warrior skill card on the slope under each. Which stand is yours depends on your seat colour
(SEAT_SIDE). A Pokémon taken off its pedestal leaves a phantom of itself there; picking a map brings everyone back
to their stands (9 slots again). The spectator stand at the table's right end carries the turn track (1-15, the
arena's last turn in gold) and its Poké Ball token.
  * Swirl:    pick a status, then pick up a Pokémon to give it that status (it's tinted in the status's
              type colour). One main status at a time; Confused and Flinched can stack on top.
              "Clear" returns a Pokémon to normal.
  * Cloud:    weather and terrain on the board's tiles: pick one and how far it reaches, then left-click a tile, or
              a Pokémon (round its tile; it isn't picked up). Tinted squares in the type's colour; a tile with both
              a weather and a terrain is striped. Remove Weather / Remove Terrain are picked and clicked the same
              way and take that layer off the tiles in range; Clear Weather/Terrain empties the board at once.
              It spreads a tile at a time, never through walls or over a drop of more than a level; it crosses a
              bridge only while the bridge is up, and stays where it was set when a platform, gear or the like moves.
  * Burst:    the damage calculator (the sheet's damageCalculator tab), one shared by everyone: pick or type the
              attacker and the defender (each card shows the Pokémon's types, move and stats), set what applies to
              the attack; it shows the accuracy, the damage and the HP left.
  * Magnifying glass: the filter search (the sheet's filterSearch tab), each player their own: every Pokémon with
              its stats, move and abilities, filtered by type, minimum stats, the move's type, class and coverage,
              and words in the names and texts, sorted by any column.
  * Map:      pick which arena goes on the table (3D boards from arenas/index.json, with snap points and pieces).
Flags take the colour of the last Pokémon put down on their tile (left-click one to make it neutral); capture zones
take the colour of the player with more Pokémon in them.
Water gates (Fontaine): click the arrows on a gate (or right-click it) to open or close it; the river past it
drains or fills.
Gears (Valora): click the turning arrow on a gear (or right-click it) to turn it 270 degrees, carrying what stands
on it round; a numbered gear's doors button opens or closes its blockers.
Attack: a Pokémon's hover text is its attack from the sheet; the small target on its base, left of the arrow (or its
right-click menu) shows the tiles the attack reaches from where it stands, the way its arrow points.
HP: the sign above each pedestal shows "current/max" HP of its Pokémon (wherever it is); click the number and type 120 (set), -35 or +20.

The roster (figures/index.json) and the cards (cards/index.json) are downloaded from the PCTTS site when the
game loads, so new Pokémon and changed cards appear without editing the mod. The last copies are kept in the
save, so everything still works if the site can't be reached.
--]]

BASE_URL = "https://pctts.github.io/tts/"
ICONS = {
  pokeball = "ui/icons/pokeball-v3.png", map = "ui/icons/map-v3.png", status = "ui/icons/status-v3.png",
  item = "ui/icons/item-v3.png", skill = "ui/icons/skill-v3.png", ability = "ui/icons/ability-v3.png",
  hide = "ui/icons/hide-v3.png", flip = "ui/icons/flip-v3.png", weather = "ui/icons/weather-v3.png",
  calc = "ui/icons/impact-v3.png", search = "ui/icons/search-v3.png",
}
PIECE_ICONS = { die = "ui/icons/die-v3.png", updown = "ui/icons/updown-v3.png",   -- buttons on arena pieces
  turnccw = "ui/icons/turnccw-v3.png", turncw = "ui/icons/turncw-v3.png", doors = "ui/icons/doors-v3.png",
  fling = "ui/icons/fling-v3.png", bench = "ui/icons/spectate-v3.png",
  attack = "ui/icons/attack-v3.png",   -- on a Pokémon's base: show the tiles its attack reaches
  ["glide-ne"] = "ui/icons/glide-ne-v3.png", ["glide-nw"] = "ui/icons/glide-nw-v3.png",   -- a platform's L, by the
  ["glide-se"] = "ui/icons/glide-se-v3.png", ["glide-sw"] = "ui/icons/glide-sw-v3.png" }  -- arms from its bend
-- Toolbar geometry in UI units. Icons are drawn at 64 px, close to their on-screen size: TTS doesn't smooth
-- UI images it shrinks, so a much larger image looks jagged.
BAR_ICON, BAR_MARGIN, BAR_GAP = 32, 3, 6
-- The strip across the toolbar's top that tucks it away (an arrow pointing off the screen), and the tab left at the
-- screen's edge, where the strip was, that brings it back: the bar would otherwise cover the controls of a popped-out
-- PDF, which run down the same edge (the tab sits above them).
BAR_HANDLE = 16
TAB_W, TAB_H = 30, 24   -- (an 18 x 16 tab was too small to show its arrow or to hit)
TOOLS = {
  { kind = "dex", icon = "pokeball" },        -- Spawn a Pokémon
  { kind = "items", icon = "item" },          -- Item cards
  { kind = "abilities", icon = "ability" },   -- Pokémon ability cards
  { kind = "skills", icon = "skill" },        -- Warrior skill cards
  { kind = "status", icon = "status" },       -- Give a status
  { kind = "weather", icon = "weather" },     -- Set weather and terrain on the board's tiles
  { kind = "calc", icon = "calc", shared = true },   -- The damage calculator (one panel shared by everyone)
  { kind = "db", icon = "search", shared = true },   -- The filter search (a panel lent to each player who opens it)
  { kind = "maps", icon = "map" },            -- Choose the map
  { kind = "hide", icon = "hide", action = "toggleHidden" },   -- Hidden zones for blind deployment (no panel)
  { kind = "flip", icon = "flip", action = "flipBoard" },      -- Turn the map round: the players swap sides (no panel)
}
-- The toolbar and its panels sit in a frame covering the top two-thirds of the screen, the toolbar at the frame's
-- middle: a third of the way down the screen at any resolution. A panel's top stays level with the toolbar's.
HUD_HEIGHT = "66.667%"
-- Searchable catalogues behind the search panels.
SEARCH_KINDS = { "dex", "items", "abilities", "skills" }
CARD_KINDS = { "items", "abilities", "skills" }   -- the stand's card rows, top to bottom
-- Panels that also list every name to scroll through (shown while the search box is empty), LIST_ROWS rows tall.
LIST_KINDS = { items = true, skills = true, abilities = true }
LIST_ROWS = 10
CATALOGS = {
  dex = { title = "Pokémon" },
  items = { title = "Items",
    deckBase = 1000, tag = "Item" },
  skills = { title = "Warrior Skills",
    deckBase = 3000, tag = "WarriorSkill" },
  abilities = { title = "Abilities",
    deckBase = 5000, tag = "Ability" },
}
ROSTER_URL = BASE_URL .. "figures/index.txt"   -- (tools/fast_data.py, from the .json)
CARDS_URL = BASE_URL .. "cards/index.txt"
STATS_URL = BASE_URL .. "data/pokemon.txt"   -- every Pokémon's stats from the sheet (tools/build_stats.py)
ARENAS_URL = BASE_URL .. "arenas/index.txt"   -- the map picker's arenas (tools/build_arena_index.py)

-- Type colours, the same as the damage calculator sheets' type cells (their conditional formatting).
TYPE_COLORS = {
  Normal = "#ABAA95", Fire = "#FF4421", Water = "#2F9BFE", Electric = "#FFCC2E", Grass = "#74CE53", Ice = "#66CBFF",
  Fighting = "#B95742", Poison = "#A7569B", Ground = "#D9BD5A", Flying = "#859AFF", Psychic = "#FF5697", Bug = "#AABB21",
  Rock = "#B9AA69", Ghost = "#6667BA", Dragon = "#7767EB", Dark = "#765544", Steel = "#ABAABA", Fairy = "#EE99EE",
}
-- Statuses from the rules, each in the colour of the type that inflicts it. `strength` = how far the figure's tint
-- moves from white toward that colour (default STATUS_TINT). Volatile ones can stack on a main status. `color`:
-- its own colour where that isn't the type's (Badly poisoned: a darker purple than Poisoned), for its button in the
-- status panel and for the tint.
STATUS_TINT = 0.6
STATUSES = {
  { key = "burn", label = "Burned", type = "Fire", strength = 0.75 },
  { key = "paralysis", label = "Paralyzed", type = "Electric", strength = 0.75 },
  { key = "poison", label = "Poisoned", type = "Poison", strength = 0.45 },
  { key = "toxic", label = "Badly poisoned", type = "Poison", strength = 0.8, color = "#733B6B" },
  { key = "frostbite", label = "Frostbitten", type = "Ice", strength = 0.9 },
  { key = "drowsy", label = "Drowsy", type = "Normal", strength = 0.85 },
  { key = "confused", label = "Confused", type = "Psychic", volatile = true },
  { key = "flinched", label = "Flinched", type = "Dark", volatile = true },
}
STATUS_BY_KEY, STATUS_ROWS = {}, {}  -- rows: every status, then "clear"
for _, s in ipairs(STATUSES) do
  s.color = s.color or TYPE_COLORS[s.type]
  STATUS_BY_KEY[s.key] = s
  STATUS_ROWS[#STATUS_ROWS + 1] = s
end
STATUS_ROWS[#STATUS_ROWS + 1] = { key = "clear", label = "Clear", color = "#9E9E9E" }

STANDEE_MESH = "models/standee-v1.obj"  -- a Pokémon: art on a round base with a facing arrow (build_standee.py)
-- Its collider: the base and a thin slab for the art, two convex parts. (The mesh as its own collider became the
-- convex hull of the whole standee, a tent over the base: a button on the base couldn't be clicked.)
STANDEE_COLLIDER = "models/standee-collider-v1.obj"
FRONT_YAW = 0        -- added to the seat's rotation so the figure's front faces its player
RESULTS = 8          -- search results shown at once
MAX_MAPS = 16        -- rows in the map panel
-- The panels' buttons: dark with light text (TTS can reset a button's text colour when its text changes, so it is
-- set again then), blue with dark text for the one that counts; the boxes typed into are darker still.
ROW_TEXT, ROW_COLORS = "#DCE1E5", "#30363B|#3E464C|#4B555C|#30363B"
ROW_LIT_TEXT, ROW_LIT = "#0E141B", "#8DB8F7|#8DB8F7|#8DB8F7|#8DB8F7"
BOX_TEXT, BOX_COLORS = "#F2F4F5", "#0B0D0E|#0B0D0E|#0B0D0E|#0B0D0E"
ROW_STEP = 32        -- height of one result row plus spacing
SEARCH_BASE = 86     -- search panel height with no results (title, search box)
MAPS_BASE = 48       -- map and status panel height with no rows (title)
NO_SEAT_SPOT = { -35, 4, 22 }  -- where things appear for players without a seat: the strip left of the board
-- Which team stand each seat uses: the near (south, z < 0) or far (north) long side of the table.
SEAT_SIDE = { White = "south", Brown = "south", Red = "south", Orange = "south", Pink = "south",
  Green = "north", Teal = "north", Blue = "north", Yellow = "north", Purple = "north" }
-- Team stand geometry, in the stand's own frame (from tools/build_props.py, props/stand-v1.json): six columns,
-- each a pedestal on top with an item card, an ability card and a warrior skill card below it on the slope.
STAND = {
  x = { -17.625, -10.575, -3.525, 3.525, 10.575, 17.625 },
  pedestal = { y = 2.6, z = -1.6 },
  cards = { items = { y = 2.2198, z = -4.5856 },
            abilities = { y = 1.5272, z = -6.9252 },
            skills = { y = 0.8345, z = -9.2648 } },
  tilt = 16.492, length = 42.3,
  -- The card's scale. TTS shapes a one-card custom deck to its image, and the card images are 400 x 840 (narrower
  -- than TTS's standard card), so at scale 1 a card is 1.46 x 3.06: scaled evenly by 1.5 it's 2.19 x 4.59, short
  -- enough for three rows. (Scaling (1.0, 1.5) stretched the art 1.5x along the card.)
  cardScale = { 1.5, 1.5 },
}
-- The pedestal columns along a stand (its frame): a whole team of 9 packed close (the cards in their columns
-- almost touch), or the 6 that play at the stand's first spacing.
SLOTS = { [9] = { -18.8, -14.1, -9.4, -4.7, 0, 4.7, 9.4, 14.1, 18.8 }, [6] = STAND.x }
BENCH_SIZE = 3       -- how many of a team of 9 sit out
CARD_YAW = 270  -- cards lie landscape: turned a quarter so the name reads left-to-right for the stand's player
PEDESTAL_TOP = 0.25  -- a pedestal's height above the stand top
COLORS = { "White", "Brown", "Red", "Orange", "Yellow", "Green", "Teal", "Blue", "Purple", "Pink", "Grey", "Black" }

catalog = {}         -- kind -> { index = name -> data, list = sorted search entries, keys = name -> deck id }
for _, k in ipairs(SEARCH_KINDS) do catalog[k] = { index = {}, list = {}, keys = {}, lookup = {} } end
roster = catalog.dex.index
cardBacks = {}       -- kind -> back image path
stats = {}           -- Pokémon name -> { hp, atk, def, spd, rng, types, move } (data/pokemon.json)
arenas = {}          -- arena name -> { mesh, texture, table, depth, snaps, pieces, grid } (arenas/index.json)
openPanel, searchHits, mapRows, spawnCount = {}, {}, {}, {}
barHidden = {}   -- colour -> true while that player has the toolbar tucked away
armed = {}           -- [colour] = status key waiting for that player to pick up a Pokémon
weatherArmed, weatherRange = {}, {}   -- [colour] = the weather that player is setting, and how many tiles it reaches
attackers = {}       -- [guid] = true for each Pokémon showing its attack tiles
attackDrawn = ""     -- a signature of the attack tiles as last drawn (who stands where, facing which way)
queries = {}         -- [colour .. kind] = what that player last typed in that search box
listViewers = { items = {}, skills = {}, abilities = {} }  -- [kind][colour] = true while that player sees the full list
listNames, builtLists = {}, {}             -- names in each full list as built, and a signature of them

----------------------------------------------------------------------------------------------------
-- Save / load
----------------------------------------------------------------------------------------------------
-- The downloads (roster, cards, stats, arenas) are kept as the text that came in and saved as that text: TTS saves
-- the game every few seconds for rewind, and turning these tables back into JSON took over a second each time
-- (the stutter). Each is read once per load: the fresh download, or the saved copy if the site can't be reached.
-- They come as plain text, one record per line (tools/fast_data.py): TTS's Lua decodes JSON at about 7 KB a
-- second, so the JSON versions froze every load and rewind for close to a minute.
DATA = {
  { key = "roster", url = ROSTER_URL, use = function(t) setCatalog("dex", t) end },
  { key = "cards", url = CARDS_URL, use = function(t) setCards(t); dbReload() end },
  { key = "stats", url = STATS_URL,
    use = function(t) stats = t; refreshPedestals(); refreshFigures(); refreshCalc(true); dbReload() end },
  { key = "arenas", url = ARENAS_URL, use = function(t) arenas = t; Wait.time(fitTableToBoard, 1) end },
}
STATE_MARK, STATE_SEP = "PCTTS-STATE-1", "\n\30\n"   -- a raw \30 (record separator) can't appear in JSON text
rawData, savedState = {}, ""

local function rememberData(key, text)
  rawData[key] = text
  local parts = { STATE_MARK }
  for _, d in ipairs(DATA) do parts[#parts + 1] = d.key .. "=" .. (rawData[d.key] or "") end
  savedState = table.concat(parts, STATE_SEP)
end

local function readSavedState(saved)
  local texts = {}
  if saved and saved:sub(1, #STATE_MARK) == STATE_MARK then
    -- split with plain find/sub: TTS's Lua gives up on patterns over text this size ("pattern too complex")
    local pos = #STATE_MARK + 1
    while pos <= #saved do
      local s, e = saved:find(STATE_SEP, pos, true)
      local part = saved:sub(pos, (s or #saved + 1) - 1)
      local eq = part:find("=", 1, true)
      if eq and eq > 1 and eq < #part then texts[part:sub(1, eq - 1)] = part:sub(eq + 1) end
      if not s then break end
      pos = e + 1
    end
  end
  return texts
end

-- Plain-text data (tools/fast_data.py): split with plain find/sub only (no Lua patterns on big text).
local function splitPlain(s, sep)
  local out, i = {}, 1
  while true do
    local j = s:find(sep, i, true)
    if not j then
      out[#out + 1] = s:sub(i)
      return out
    end
    out[#out + 1] = s:sub(i, j - 1)
    i = j + #sep
  end
end

local function orNil(s) return s ~= "" and s or nil end

local function numbers(s, sep)
  local out = {}
  for i, v in ipairs(splitPlain(s, sep or ",")) do out[i] = tonumber(v) end
  return out
end

DATA_HEAD = "PCTTS-DATA-1 "
READERS = {
  roster = function(rows)
    local t = {}
    for _, f in ipairs(rows) do
      t[f[1]] = { front = orNil(f[2]), back = orNil(f[3]), standee = orNil(f[4]), source = orNil(f[5]) }
    end
    return t
  end,
  cards = function(rows)
    local t = { backs = {}, abilities = {}, items = {}, skills = {} }
    for _, f in ipairs(rows) do
      if f[1] == "back" then
        t.backs[f[2]] = f[3]
      elseif f[1] == "card" and t[f[2]] then
        t[f[2]][f[3]] = { class = orNil(f[4]), group = orNil(f[5]), face = orNil(f[6]), effect = orNil(f[7]) }
      end
    end
    return t
  end,
  stats = function(rows)
    local t = {}
    for _, f in ipairs(rows) do
      t[f[1]] = { hp = tonumber(f[2]), atk = tonumber(f[3]), def = tonumber(f[4]), spd = tonumber(f[5]),
        rng = tonumber(f[6]), types = splitPlain(f[7] or "", ",") }
      if orNil(f[8]) then   -- its attack (pat: the tiles it reaches, 18 digits: attackTiles)
        t[f[1]].move = { name = f[8], type = orNil(f[9]), power = orNil(f[10]), acc = orNil(f[11]), cov = orNil(f[12]),
          class = orNil(f[13]), pat = orNil(f[14]), text = orNil(f[15]) }
      end
      t[f[1]].abilities = orNil(f[16] or "") and splitPlain(f[16], "|") or {}   -- the abilities it can have (names)
      t[f[1]].key = tonumber(f[17] or "")   -- its place in Pokédex order (the sheet's Sort Key)
    end
    return t
  end,
  arenas = function(rows)
    local t, cur = {}, nil
    local NUM = { yaw = true, material = true, pair = true, tile = true, tiles = true, gate = true, branch = true,
      gear = true, size = true, door = true, sx = true, sy = true, sz = true, group = true, hy = true }
    for _, f in ipairs(rows) do
      if f[1] == "arena" then
        cur = { mesh = f[3], texture = f[4], table = f[5] or "", depth = tonumber(f[6] or ""), turns = tonumber(f[7] or ""),
          width = tonumber(f[8] or ""), snaps = {}, spawns = {}, pieces = {} }
        t[f[2]] = cur
      elseif f[1] == "spawns" and cur and (f[3] or "") ~= "" then   -- a player's spawn tiles (player "1" or "2")
        local tiles = {}
        for i, p in ipairs(splitPlain(f[3], ";")) do tiles[i] = numbers(p) end
        cur.spawns[f[2]] = tiles
      elseif f[1] == "snaps" and cur and (f[2] or "") ~= "" then
        for i, p in ipairs(splitPlain(f[2], ";")) do cur.snaps[i] = numbers(p) end
      elseif f[1] == "flip" and cur then   -- its own board for when the map is turned half round (loadArena)
        cur.flip = { mesh = f[2], texture = f[3], snaps = {}, pieces = {} }
      elseif f[1] == "fsnaps" and cur and cur.flip and (f[2] or "") ~= "" then
        for i, p in ipairs(splitPlain(f[2], ";")) do cur.flip.snaps[i] = numbers(p) end
      elseif (f[1] == "grid" or (f[1] == "fgrid" and cur and cur.flip)) and cur then   -- the arena tile by tile
        local g = { cols = tonumber(f[2]), rows = tonumber(f[3]), tile = tonumber(f[4]), cells = {} }
        for r, row in ipairs(splitPlain(f[5] or "", ";")) do
          g.cells[r] = {}
          for c, cell in ipairs(splitPlain(row, ",")) do   -- "" = no tile, else level:top, x first for a solid tile
            local solid = cell:sub(1, 1) == "x"
            local at = cell:find(":", 1, true)
            g.cells[r][c] = at and { level = tonumber(cell:sub(solid and 2 or 1, at - 1)), top = tonumber(cell:sub(at + 1)),
              solid = solid } or false
          end
        end
        if f[1] == "fgrid" then cur.flip.grid = g else cur.grid = g end
      elseif (f[1] == "piece" or (f[1] == "fpiece" and cur and cur.flip)) and cur then
        local p = {}
        for k = 2, #f do
          local eq = f[k]:find("=", 1, true)
          local key, v = f[k]:sub(1, eq - 1), f[k]:sub(eq + 1)
          if key == "pos" then p.pos = numbers(v)
          elseif v == "true" or v == "false" then p[key] = (v == "true")
          elseif NUM[key] then p[key] = tonumber(v)
          else p[key] = v end
        end
        local into = f[1] == "fpiece" and cur.flip.pieces or cur.pieces
        into[#into + 1] = p
      end
    end
    return t
  end,
}

-- A download (or its saved copy) as a table (nil if it isn't our plain-text format).
function readData(key, text)
  if text:sub(1, #DATA_HEAD) ~= DATA_HEAD then return nil end
  local rows = {}
  for i, line in ipairs(splitPlain(text, "\n")) do
    if i > 1 and line ~= "" then rows[#rows + 1] = splitPlain(line, "\t") end
  end
  return READERS[key](rows)
end

function onLoad(saved)
  local ok, texts = pcall(readSavedState, saved)
  if not ok then texts = {} end   -- a bad saved copy must never stop the load: the downloads still come in
  for key, text in pairs(texts) do rememberData(key, text) end
  for _, d in ipairs(DATA) do
    WebRequest.get(d.url, function(req)
      local text = (not req.is_error and req.text and req.text ~= "") and req.text or nil
      local fresh = text ~= nil
      if not fresh then text = rawData[d.key] end   -- offline: the saved copy
      local ok, data = false, nil
      if text then ok, data = pcall(readData, d.key, text) end
      if ok and type(data) == "table" and next(data) then
        if fresh then rememberData(d.key, text) end
        d.use(data)
      end
      if d.key == "cards" then buildUI() end   -- once, as soon as the card lists can go in it
    end)
  end
  math.randomseed(os.time())
  for _, obj in ipairs(getAllObjects()) do pieceSetup(obj) end   -- context menus aren't saved with the game
  -- once the objects have finished loading (their own saved UI can replace ours): the pedestals' signs, the
  -- buttons on portals and bridges
  Wait.time(function()
    for _, obj in ipairs(getAllObjects()) do
      if obj.hasTag("Portal") or obj.hasTag("Bridge") or obj.hasTag("Zone") or obj.hasTag("Trap")
        or obj.hasTag("GateFrame") or obj.hasTag("Gate") or obj.hasTag("Water") or obj.hasTag("Gear") or obj.hasTag("Door")
        or obj.hasTag("Flower") or obj.hasTag("Pedestal") or obj.hasTag("SpectatorStand")
        or obj.hasTag("Platform") or obj.hasTag("ArenaBackdrop") or obj.hasTag("Board3D") or obj.hasTag("Pillar")
        or obj.hasTag("Pokemon") then
        pieceSetup(obj)
      end
    end
    pedestalUI = {}      -- the pedestals' saved UI may have replaced ours
    refreshPedestals()
  end, 2)
end

-- The board, its backdrop and the pillars aren't interactive at all (pieceSetup). The team stands and the map's fixed
-- pieces still need clicks (HP signs, flags, buttons), so players just can't delete or cut them; the map picker
-- replaces them by script, which isn't a player action. The same goes for the two rulebooks standing on the table's
-- rim (TTS's own PDF objects, part of the saved table: their pages are turned by clicking).
PROTECTED_TAGS = { "Stand", "Flag", "Portal", "Bridge", "Zone", "Bell", "BellStand", "GateFrame", "Gate", "Water",
  "Fountain", "Statue", "Gear", "Door", "Flower", "Pedestal", "SpectatorStand", "Platform", "Rulebook" }

function onPlayerAction(player, action, targets)
  if action == Player.Action.PickUp and player and calcPicking[player.color] and targets and #targets == 1
    and targets[1].hasTag("Pokemon") then
    -- picking a Pokémon for the damage calculator: a left-click on one puts it there instead of picking it up
    calcFromFigure(player.color, targets[1])
    return false
  end
  if action == Player.Action.PickUp and player and weatherArmed[player.color] and targets and #targets == 1
    and targets[1].hasTag("Pokemon") then
    -- with a weather picked, a left-click on a Pokémon sets it round the Pokémon's tile instead of picking it up
    weatherAt(player.color, targets[1].getPosition())
    return false
  end
  if action == Player.Action.Select or action == Player.Action.PickUp then
    -- a left-click on a (locked) flag arrives as a selection (or a pick-up): it makes the flag neutral instead
    local obj = targets and #targets == 1 and targets[1]
    if obj and obj.hasTag("Flag") then
      flagClicked(obj, player)
      return false
    end
    return true
  end
  if action ~= Player.Action.Delete and action ~= Player.Action.Cut then return true end
  for _, obj in ipairs(targets or {}) do
    for _, tag in ipairs(PROTECTED_TAGS) do
      if obj.hasTag(tag) then return false end
    end
  end
  return true
end

-- Hand zones: eight tiny ones just past the table's edge (so cards on the team stands never fall into a hand, and
-- pieces dragged near the edge don't catch on them), one pair on each side; they are kept only because they set each
-- seat's spacebar camera (from where they stand: "out" past the edge, at height y). They are part of the saved
-- table (0.1 a side); the script only moves them when the table's depth changes, to stay just past its edge.
HAND_SIZE = { y = 2.85, out = 2.28 }
HAND_LAYOUT = {   -- side: near (-z), far (+z), left (-x), right (+x); at: offset along that side
  { c = "Red", side = "near", at = -9.48 }, { c = "White", side = "near", at = 9.48 },
  { c = "Blue", side = "far", at = -9.48 }, { c = "Green", side = "far", at = 9.48 },
  { c = "Orange", side = "left", at = -9.48 }, { c = "Yellow", side = "left", at = 9.48 },
  { c = "Pink", side = "right", at = -9.48 }, { c = "Purple", side = "right", at = 9.48 },
}

-- Where each hand zone goes: { c, x, z, yaw }, from the table's size.
function handTargets()
  local ok, b = pcall(function() return Tables.getTableObject().getBounds() end)
  if not ok or not b then return nil end
  local hx, hz, out = b.size.x / 2, b.size.z / 2, {}
  local off = HAND_SIZE.out
  for _, h in ipairs(HAND_LAYOUT) do
    local t = { c = h.c }
    if h.side == "near" then t.x, t.z = h.at, -(hz + off)
    elseif h.side == "far" then t.x, t.z = h.at, hz + off
    elseif h.side == "left" then t.x, t.z = -(hx + off), h.at
    else t.x, t.z = hx + off, h.at end
    out[#out + 1] = t
  end
  return out
end

-- Move the hand zones to the table's edge if they aren't there (returns true if it moved any).
function placeHandZones()
  if not (Hands and Hands.getHands) then return false end
  local targets = handTargets()
  if not targets then return false end
  local byColor, moves = {}, {}
  for _, h in ipairs(Hands.getHands()) do byColor[h.getValue() or ""] = h end
  for _, t in ipairs(targets) do
    local h = byColor[t.c]
    if h then
      local p = h.getPosition()
      if math.abs(p.x - t.x) > 0.1 or math.abs(p.z - t.z) > 0.1 then moves[#moves + 1] = { hand = h, t = t } end
    end
  end
  if #moves == 0 then return false end
  -- a zone that moves drops what it holds: note its player's cards first and give them back after
  for _, m in ipairs(moves) do
    local ok, objs = pcall(function() return Player[m.t.c].getHandObjects() end)
    m.held = ok and objs or {}
    m.hand.setPosition({ m.t.x, HAND_SIZE.y, m.t.z })
  end
  Wait.frames(function()   -- into the hand's new place: a card dropped in a hand zone joins that hand
    for _, m in ipairs(moves) do
      for _, obj in ipairs(m.held) do
        obj.setPosition({ m.t.x, HAND_SIZE.y, m.t.z })   -- the zone's centre: it's too small to spread them out
      end
    end
  end, 10)
  return true
end

function onSave()
  return savedState
end

----------------------------------------------------------------------------------------------------
-- Catalogues and search
----------------------------------------------------------------------------------------------------
local function norm(s)
  s = s:lower():gsub("é", "e"):gsub("♀", "f"):gsub("♂", "m")
  return (s:gsub("[^%w]", ""))
end

function setCatalog(kind, index)
  local list, keys, lookup = {}, {}, {}
  for name in pairs(index) do
    local words = {}
    for w in name:gmatch("[^%s%-%(%)]+") do words[#words + 1] = norm(w) end
    list[#list + 1] = { name = name, key = norm(name), words = words }
  end
  table.sort(list, function(a, b) return a.name < b.name end)
  for i, e in ipairs(list) do
    keys[e.name] = (CATALOGS[kind].deckBase or 0) + i
    lookup[e.key] = lookup[e.key] or e.name   -- a name however it's written (case, spaces, punctuation)
  end
  catalog[kind] = { index = index, list = list, keys = keys, lookup = lookup }
  if kind == "dex" then roster = index end
  -- the scrolling lists are part of the UI: rebuild it if this catalogue's names changed since it was built
  if LIST_KINDS[kind] and builtLists[kind] and builtLists[kind] ~= listSignature(kind) then buildUI() end
end

function listSignature(kind)
  local names = {}
  for i, e in ipairs(catalog[kind].list) do names[i] = e.name end
  return table.concat(names, "\n")
end

function setCards(data)
  cardBacks = data.backs or {}
  if data.items then setCatalog("items", data.items) end
  if data.skills then setCatalog("skills", data.skills) end
  if data.abilities then setCatalog("abilities", data.abilities) end
end

-- Best matches for a typed query: whole-name prefix first, then a word prefix, then anywhere; shorter names first.
function search(kind, query, limit)
  local q = norm(query or "")
  if q == "" then return {}, {} end
  local hits = {}
  for _, e in ipairs(catalog[kind].list) do
    local score = false  -- must be initialised: TTS's Lua (MoonSharp) can leave a bare `local x` holding a stale value
    if e.key:sub(1, #q) == q then
      score = 0
    else
      for _, w in ipairs(e.words) do
        if w:sub(1, #q) == q then score = 1; break end
      end
      if not score and e.key:find(q, 1, true) then score = 2 end
    end
    if score then hits[#hits + 1] = { score = score, name = e.name, exact = (e.key == q) } end
  end
  table.sort(hits, function(a, b)
    if a.exact ~= b.exact then return a.exact end
    if a.score ~= b.score then return a.score < b.score end
    if #a.name ~= #b.name then return #a.name < #b.name end
    return a.name < b.name
  end)
  local names = {}
  for i = 1, math.min(limit, #hits) do names[i] = hits[i].name end
  return names, hits
end

function searchRoster(query, limit)
  return search("dex", query, limit)
end

----------------------------------------------------------------------------------------------------
-- Spawning
----------------------------------------------------------------------------------------------------
-- The team stand on this player's side (tagged "Stand"; the near one has z < 0), or nil.
function standFor(color)
  local side = SEAT_SIDE[color]
  if not side then return nil end
  for _, o in ipairs(getAllObjects()) do
    if o.hasTag("Stand") and ((o.getPosition().z < 0) == (side == "south")) then return o end
  end
end

local function near(a, b, r)
  return (a.x - b.x) ^ 2 + (a.z - b.z) ^ 2 < r * r
end

-- Is anything of this sort already sitting on the given spot?
local function taken(spot, isCard)
  for _, o in ipairs(getAllObjects()) do
    local wanted = false
    if isCard then wanted = o.type == "Card" else wanted = o.hasTag("Pokemon") or o.type == "Figurine" end
    if wanted and near(o.getPosition(), spot, 1.0) then return true end
  end
  return false
end

-- How far "off the slope" is, in the stand's frame: the slope's normal (it rises toward the board, +z).
local function slopeLift(d)
  local a = math.rad(STAND.tilt)
  return d * math.cos(a), -d * math.sin(a)  -- (y, z)
end

-- Where a card rests in a slot (column x, row kind), in the stand's frame: just where a spawned card settles
-- (measured in TTS: 0.015 below the row's line and 0.048 down the slope).
CARD_SEAT = { off = -0.015, along = -0.048 }
function seatLocal(x, kind)
  local a, c = math.rad(STAND.tilt), STAND.cards[kind]
  return Vector(x, c.y + CARD_SEAT.off * math.cos(a) + CARD_SEAT.along * math.sin(a),
    c.z - CARD_SEAT.off * math.sin(a) + CARD_SEAT.along * math.cos(a))
end

-- The stand's card snap points (one per card slot, n columns): plain ones (position only, no orientation), each
-- at its slot's resting spot, so the preview shows where the card will lie.
function standSnapPoints(n)
  local snaps = {}
  for _, x in ipairs(SLOTS[n or 6]) do
    for _, kind in ipairs(CARD_KINDS) do
      local p = seatLocal(x, kind)
      snaps[#snaps + 1] = { position = { p.x, p.y, p.z } }
    end
  end
  return snaps
end

-- Card rotation on the slope: a quarter turn (landscape), tilted to the slope's angle.
function cardRotation(stand)
  local tilt = STAND.tilt * (CARD_YAW == 270 and 1 or -1)
  return Vector(0, stand.getRotation().y + CARD_YAW, tilt)
end

-- First free spot on the player's stand, columns from the player's left. kind: "dex" (a pedestal with no Pokémon of
-- its own, not sat out) or a card kind (not in a sat-out column).
function freeSpot(color, kind)
  local stand = standFor(color)
  if not stand then return nil end
  local peds = standPedestals(stand)
  if kind == "dex" then
    for _, p in ipairs(peds) do
      local st = pedestalState(p.obj)
      local spot = p.obj.getPosition() + Vector(0, PEDESTAL_TOP, 0)
      if not st.benched and not pedestalMon(p.obj, st) and not taken(spot, false) then return spot, stand end
    end
  else
    local benched = {}
    for i, p in ipairs(peds) do benched[i] = pedestalState(p.obj).benched end
    for i, x in ipairs(SLOTS[standSlots(stand)]) do
      local spot = stand.positionToWorld(Vector(x, STAND.cards[kind].y, STAND.cards[kind].z))
      if not benched[i] and not taken(spot, true) then return spot, stand end
    end
  end
  -- all full: past the stand's right-hand end (from its player's side)
  return stand.positionToWorld(Vector(STAND.length / 2 + 3, 3, -5)), stand, true
end

-- at (optional): { spot = where it goes, stand = whose } instead of the next free pedestal (a pasted list).
function spawnPokemon(name, color, at)
  local files = roster[name]
  if not (files and files.standee) then return nil end
  local spot, stand
  if at then spot, stand = at.spot, at.stand else spot, stand = freeSpot(color or "Grey", "dex") end
  local pos = spot and Vector(spot.x, spot.y + 0.5, spot.z) or Vector(NO_SEAT_SPOT[1], NO_SEAT_SPOT[2], NO_SEAT_SPOT[3])
  local yaw = (stand and stand.getRotation().y or 0) + FRONT_YAW  -- front faces the stand's player
  local data = {
    Transform = { posX = 0, posY = 0, posZ = 0, rotX = 0, rotY = 0, rotZ = 0, scaleX = 1, scaleY = 1, scaleZ = 1 },
    Nickname = name,
    Tags = { "Pokemon", HIDDEN.only },   -- (the second: what a hidden zone over the board hides)
    Memo = JSON.encode({ pokemon = name, hp = maxHp(name), maxHp = maxHp(name), owner = teamColor(color) }),
    -- the standee: the art on a round base whose arrow points the way the Pokémon faces (the art's left);
    -- a tint (statuses) recolours all of it
    Name = "Custom_Model",
    ColorDiffuse = { r = 1, g = 1, b = 1 },
    CustomMesh = { MeshURL = BASE_URL .. STANDEE_MESH, DiffuseURL = BASE_URL .. files.standee, NormalURL = "",
      ColliderURL = BASE_URL .. STANDEE_COLLIDER, Convex = true, MaterialIndex = 3, TypeIndex = 1, CastShadows = true },  -- matte (cardboard): plastic glare washed out the base
  }
  return spawnObjectData({ data = data, position = pos, rotation = Vector(0, yaw, 0) })
end

-- A single landscape card (its own one-card deck sheet) on the next free slot of the player's stand:
-- items in the top row, abilities in the middle, warrior skills at the bottom. The effect is its hover description.
-- at (optional): { spot = the slot on the slope, stand = whose } instead of the next free one (a pasted list). The
-- memo keeps whose side it was spawned for, so Clear finds it anywhere.
function spawnCard(kind, name, color, at)
  local card, key = catalog[kind].index[name], catalog[kind].keys[name]
  if not (card and key and cardBacks[kind]) then return nil end
  local deck = {}
  deck[tostring(key)] = { FaceURL = BASE_URL .. card.face, BackURL = BASE_URL .. cardBacks[kind], NumWidth = 1, NumHeight = 1,
    BackIsHidden = true, UniqueBack = false, Type = 0 }
  local spot, stand, full
  if at then spot, stand = at.spot, at.stand else spot, stand, full = freeSpot(color or "Grey", kind) end
  local pos, rot
  if spot and not full then
    pos, rot = stand.positionToWorld(seatLocal(stand.positionToLocal(spot).x, kind)), cardRotation(stand)
  else
    pos = spot and Vector(spot.x, spot.y + 1, spot.z) or Vector(NO_SEAT_SPOT[1], NO_SEAT_SPOT[2], NO_SEAT_SPOT[3])
    rot = Vector(0, (stand and stand.getRotation().y or 0) + CARD_YAW, 0)
  end
  local kx, kz = STAND.cardScale[1], STAND.cardScale[2]
  return spawnObjectData({
    data = {
      Name = "CardCustom",
      Transform = { posX = 0, posY = 0, posZ = 0, rotX = 0, rotY = 0, rotZ = 0, scaleX = kx, scaleY = 1, scaleZ = kz },
      Nickname = name,
      Description = card.effect or "",
      Tags = { CATALOGS[kind].tag },
      Memo = teamColor(color) and JSON.encode({ owner = teamColor(color) }) or nil,
      CardID = key * 100,
      CustomDeck = deck,
      SidewaysCard = true,
    },
    position = pos,
    rotation = rot,
  })
end

function spawnFrom(kind, name, color)
  if kind == "dex" then return spawnPokemon(name, color) end
  return spawnCard(kind, name, color)
end

----------------------------------------------------------------------------------------------------
-- Maps: the arenas in arenas/index.json (tools/build_arena_index.py), each a 3D board (tag "Board3D") with a
-- snap point over every tile (position only), its pieces (flags…) and the table image around it.
----------------------------------------------------------------------------------------------------
BOARD_SPOT = { 0.01, 0.961, -0.01 }   -- where a board sits: on the table, no rotation
-- An arena's surroundings are shown on a flat panel over the table's play area (props/backdrop-v1.obj), not as the
-- table's own image: changing that reloads the table, and TTS then puts back its default hand zones, which reach over
-- the team stands and pull in the cards on them.
BACKDROP = { mesh = "props/backdrop-v1.obj", pos = { 0.0092, 0.9615, -0.0071 } }
BOARD_SHADER = { SpecularColor = { r = 1, g = 1, b = 1 }, SpecularIntensity = 0, SpecularSharpness = 2, FresnelStrength = 0 }

function currentBoard()
  for _, o in ipairs(getAllObjects()) do
    if o.hasTag("Board3D") then return o end
  end
end

-- The arena name a board on the table stands for (its name).
function boardArena(board)
  return board and board.getName()
end

-- { {name="Pugilis", current=true}, ... } sorted by name
function mapList()
  local board, list = currentBoard(), {}
  for name in pairs(arenas) do
    list[#list + 1] = { name = name, current = board ~= nil and boardArena(board) == name }
  end
  table.sort(list, function(a, b) return a.name < b.name end)
  return list
end

-- Put an arena on the table: the old board and its pieces go, the new board comes with its snap points and
-- pieces, and the table gets the arena's image. (entry and base: a preview from local files, tools only.)
-- flip: the board comes turned half round with its pieces, so player 1's side is the far one (flipBoard). An arena
-- may have a board of its own for that (a.flip: its files, snap points and pieces): Yaksha's, where the surprise
-- boxes must stay by the spectator stand, so on that board they are on the other side with each other's passages.
function loadArena(name, entry, base, flip)
  local a = entry or arenas[name]
  if not a then return false end
  base = base or BASE_URL
  local b = flip and a.flip or a   -- the board that goes down
  local old = currentBoard()
  local same = old ~= nil and boardArena(old) == name   -- the same map again (turned round): the hidden zones still fit
  for _, o in ipairs(getAllObjects()) do
    if o.hasTag("Board3D") or o.hasTag("ArenaPiece") then o.destruct() end
  end
  if not same then
    for _, z in ipairs(hiddenZones()) do z.destruct() end   -- (they were laid out for the old board)
  end
  local snaps = {}
  for i, p in ipairs(b.snaps) do
    snaps[i] = { position = { p[1], p[2], p[3] }, rotation = { 0, 0, 0 }, rotation_snap = false }
  end
  local spot = Vector(BOARD_SPOT[1], BOARD_SPOT[2], BOARD_SPOT[3])
  spawnObjectData({
    data = {
      Name = "Custom_Model", Nickname = name, Tags = { "Board3D" }, Locked = true,
      Transform = { posX = 0, posY = 0, posZ = 0, rotX = 0, rotY = 0, rotZ = 0, scaleX = 1, scaleY = 1, scaleZ = 1 },
      CustomMesh = { MeshURL = base .. b.mesh, DiffuseURL = base .. b.texture, NormalURL = "",
        ColliderURL = base .. b.mesh, Convex = false, MaterialIndex = 3, TypeIndex = 0, CastShadows = true,
        CustomShader = BOARD_SHADER },
    },
    position = spot, rotation = { 0, flip and 180 or 0, 0 },   -- (its snap points are its own: they turn with it)
    callback_function = function(board)
      board.setSnapPoints(snaps)
      board.interactable = false
      refreshTileButtons()   -- (for a player setting weather as the map changes)
    end,
  })
  for _, p in ipairs(b.pieces or {}) do spawnArenaPiece(p, spot, base, flip) end
  if a.table and a.table ~= "" then setBackdrop(base .. a.table, base, tableLayout(a.depth)) end
  setTableDepth(a.depth)
  setTurnTrack(a.turns)
  return true
end

function currentBackdrop()
  for _, o in ipairs(getAllObjects()) do
    if o.hasTag("ArenaBackdrop") then return o end
  end
end

----------------------------------------------------------------------------------------------------
-- The table follows the board's depth. A board deeper than the usual play area (Nixtorm: 18 tiles) gets the table
-- stretched front to back just enough that its near and far trims stay their usual width outside the board: the
-- map's picture is stretched to the board's depth and lies over the trim's inner part (a hair higher: the trim
-- sits a little above the play area), and the team stands move back to the usual gap from the board, with
-- everything resting on them (Pokémon, cards, the pedestal discs). Any other board puts the table and stands back.
-- A table's scale may not be kept in a save, so it's applied again once the arena list has loaded.
----------------------------------------------------------------------------------------------------
TABLE_DEPTH = 75.246      -- the custom table front to back at scale 1 (measured in TTS)
PLAY_DEPTH = 51.981       -- its play area front to back (= the backdrop panel at scale 1, and 16 tiles)
STAND_GAP = 0.4095        -- a team stand's inner edge sits this far outside the play area (z 26.4)
STAND_DEPTH = 10.8        -- a team stand front to back
BACKDROP_LIFT = 0.9625    -- the panel's height when it lies over part of the trim (the trim's top is 0.9612)

-- The table's stretch, the panel's and the stands' distance from the middle for a board `depth` deep.
function tableLayout(depth)
  local d = math.max(depth or PLAY_DEPTH, PLAY_DEPTH)
  return { scale = (d + TABLE_DEPTH - PLAY_DEPTH) / TABLE_DEPTH, panel = d / PLAY_DEPTH, stand = d / 2 + STAND_GAP }
end

local function backdropY(lay)
  return lay.panel > 1.0001 and BACKDROP_LIFT or BACKDROP.pos[2]
end

local function fitBackdrop(panel, lay)
  if math.abs(panel.getScale().z - lay.panel) > 1e-4 then panel.setScale({ 1, 1, lay.panel }) end
  local p = panel.getPosition()
  if math.abs(p.y - backdropY(lay)) > 1e-5 then panel.setPosition({ p.x, backdropY(lay), p.z }) end
end

-- What rests on a team stand: anything over its footprint, except what's in a hand and the fixed pieces.
local function standRiders(stand)
  local p, out = stand.getPosition(), {}
  local sgn = p.z < 0 and -1 or 1
  for _, o in ipairs(getAllObjects()) do
    if o ~= stand and not o.held_by_color and not (o.hasTag("Stand") or o.hasTag("Board3D") or o.hasTag("ArenaPiece")
        or o.hasTag("ArenaBackdrop") or o.hasTag("Pillar")) then
      local q = o.getPosition()
      local into = (q.z - p.z) * sgn   -- how far in behind the stand's inner edge
      if math.abs(q.x - p.x) <= STAND.length / 2 + 0.2 and into >= -0.1 and into <= STAND_DEPTH + 0.1 and q.y > p.y - 0.5 then
        out[#out + 1] = o
      end
    end
  end
  return out
end

-- Stretch (or restore) the table for a board `depth` deep, move the stands (and what's on them) to suit, fit the
-- backdrop panel, and put the hand zones at the table's new edges.
function setTableDepth(depth)
  local lay = tableLayout(depth)
  local ok, tbl = pcall(function() return Tables.getTableObject() end)
  if ok and tbl and tbl.setScale and math.abs(tbl.getScale().z - lay.scale) > 1e-4 then tbl.setScale({ 1, 1, lay.scale }) end
  for _, stand in ipairs(getAllObjects()) do
    if stand.hasTag("Stand") then
      local p = stand.getPosition()
      local dz = (p.z < 0 and -lay.stand or lay.stand) - p.z
      if math.abs(dz) > 0.005 then
        for _, o in ipairs(standRiders(stand)) do
          local q = o.getPosition()
          o.setPosition({ q.x, q.y, q.z + dz })
        end
        stand.setPosition({ p.x, p.y, p.z + dz })
      end
    end
  end
  local panel = currentBackdrop()
  if panel then fitBackdrop(panel, lay) end
  Wait.frames(placeHandZones, 2)   -- once the table's new size shows in its bounds
end

-- After a load: the table's stretch for the board on it.
function fitTableToBoard()
  for _, o in ipairs(getAllObjects()) do
    if o.hasTag("Board3D") then
      local a = arenas[boardArena(o)]
      if a then setTableDepth(a.depth) end
      return
    end
  end
end

-- Show an image round the board on the backdrop panel (kept if it already shows it), sized for the board (lay:
-- tableLayout). Locked and not clickable.
function setBackdrop(image, base, lay)
  lay = lay or tableLayout()
  local old = currentBackdrop()
  if old then
    if (old.getCustomObject() or {}).diffuse == image then
      fitBackdrop(old, lay)
      return old
    end
    old.destruct()
  end
  return spawnObjectData({
    data = {
      Name = "Custom_Model", Nickname = "", Tags = { "ArenaBackdrop" }, Locked = true,
      Transform = { posX = 0, posY = 0, posZ = 0, rotX = 0, rotY = 0, rotZ = 0, scaleX = 1, scaleY = 1, scaleZ = lay.panel },
      CustomMesh = { MeshURL = base .. BACKDROP.mesh, DiffuseURL = image, NormalURL = "", ColliderURL = base .. BACKDROP.mesh,
        Convex = false, MaterialIndex = 3, TypeIndex = 0, CastShadows = false, CustomShader = BOARD_SHADER },
    },
    position = { BACKDROP.pos[1], backdropY(lay), BACKDROP.pos[3] }, rotation = { 0, 0, 0 },
    callback_function = function(obj) obj.interactable = false end,
  })
end

-- One arena piece from the index (pos: in the board's frame; origin: where the board sits), locked.
-- Flags start neutral, portals in their starting pair's colour, bridges dropped (closed); pieceSetup gives
-- them their buttons and menus.
function spawnArenaPiece(p, origin, base, flip)
  local k = flip and -1 or 1   -- on a board turned half round: its place and everything it remembers from there
  local data = {
    Name = "Custom_Model", Nickname = p.name, Description = p.desc or "", Tags = { p.kind, "ArenaPiece" },
    Locked = not p.free, ColorDiffuse = { r = 1, g = 1, b = 1 }, Memo = "",   -- free pieces (trees, gifts): players move them
    Transform = { posX = 0, posY = 0, posZ = 0, rotX = 0, rotY = 0, rotZ = 0, scaleX = 1, scaleY = 1, scaleZ = 1 },
    CustomMesh = { MeshURL = base .. p.mesh, DiffuseURL = base .. p.diffuse, NormalURL = "",
      ColliderURL = base .. p.collider, Convex = p.convex, MaterialIndex = p.material, TypeIndex = 0,
      CastShadows = true },
  }
  local pos = origin + Vector(k * p.pos[1], p.pos[2], k * p.pos[3])
  if p.kind == "Flag" then
    data.ColorDiffuse, data.Description = NEUTRAL, FLAG_DESC
  elseif p.kind == "Portal" then
    data.ColorDiffuse, data.Memo = portalTint(p.pair or 1), JSON.encode({ pair = p.pair or 1 })
  elseif p.kind == "Zone" then
    data.ColorDiffuse, data.Memo = NEUTRAL, JSON.encode({ tiles = p.tiles or 2, tile = p.tile or BOARD_TILE })
  elseif p.kind == "Bridge" and (p.sx or p.sz) then   -- a grass half starts closed, inside its hedge
    data.Memo = JSON.encode({ up = false, x = pos.x, y = pos.y, z = pos.z, sx = k * (p.sx or 0), sz = k * (p.sz or 0),
      tiles = p.tiles or 1, tile = p.tile or BOARD_TILE, group = p.group, lead = p.lead, hy = p.hy })
    pos = Vector(pos.x + k * (p.sx or 0), pos.y, pos.z + k * (p.sz or 0))
  elseif p.kind == "Bridge" then   -- rope bridges start dropped, hanging below the islands
    data.Memo = JSON.encode({ up = false, y = pos.y, tiles = p.tiles or 1, tile = p.tile or BOARD_TILE })
    pos = Vector(pos.x, pos.y - BRIDGE_DROP, pos.z)
  elseif p.kind == "Flower" then   -- its spots: "dx,dy,dz;..." from its tile top to theirs
    local targets = {}
    for _, s in ipairs(splitPlain(p.targets or "", ";")) do
      if s ~= "" then
        local t = numbers(s)
        targets[#targets + 1] = { k * (t[1] or 0), t[2] or 0, k * (t[3] or 0) }
      end
    end
    data.Memo = JSON.encode({ targets = targets, tile = p.tile or BOARD_TILE })
  elseif p.kind == "Platform" then   -- starts on its first tile; its route: "dx,dy,dz;..." from there to the others
    local route = {}
    for _, s in ipairs(splitPlain(p.route or "", ";")) do
      if s ~= "" then
        local t = numbers(s)
        route[#route + 1] = { k * (t[1] or 0), t[2] or 0, k * (t[3] or 0) }
      end
    end
    data.Memo = JSON.encode({ route = route, at = 1, x = pos.x, y = pos.y, z = pos.z, tile = p.tile or BOARD_TILE,
      arms = p.arms })
  elseif p.kind == "Gate" then   -- gates start open: the sluice block sunk into the river bed
    data.Memo = JSON.encode({ gate = p.gate, branch = p.branch, part = p.part, open = true, y = pos.y })
    pos = Vector(pos.x, pos.y - GATE_DROP, pos.z)
  elseif p.kind == "GateFrame" then
    data.Memo, data.Description = JSON.encode({ gate = p.gate, branch = p.branch, part = p.part }), GATE_DESC
  elseif p.kind == "Water" then
    data.Memo = JSON.encode({ branch = p.branch, part = p.part, y = pos.y })
    data.CustomMesh.CastShadows = false
  elseif p.kind == "Gear" then
    data.Memo = JSON.encode({ gear = p.gear or 0, size = p.size or 4, turn = p.turn or "ccw", tile = p.tile or BOARD_TILE })
  elseif p.kind == "Door" then   -- blockers start closed, filling their tile; the memo keeps that spot
    data.Memo = JSON.encode({ door = p.door, open = false, x = pos.x, y = pos.y, z = pos.z,
      sx = k * (p.sx or 0), sy = p.sy or 0, sz = k * (p.sz or 0) })
  end
  return spawnObjectData({ data = data, position = pos, rotation = { 0, ((p.yaw or 0) + (flip and 180 or 0)) % 360, 0 },
    callback_function = function(obj) pieceSetup(obj) end })
end

----------------------------------------------------------------------------------------------------
-- Hidden zones for blind deployment (the toolbar's crossed-out eye): a click puts up the clicking player's own
-- zones, in their seat colour, and another takes them down. They are TTS's ordinary hidden zones (what's inside is
-- hidden from everyone but that colour), laid out from the table as it is (the user's design):
--   their half of the board: the board is split in two where the spawn tiles are, straight across its middle if
--     that keeps each player's spawn tiles on their own side, else corner to corner (Pugilis: the near player's are
--     on the near and right edges), followed tile by tile with a box a row. A tile the line runs through the middle
--     of is nobody's. Where a half reaches the board's left or right edge it goes one tile further out over the
--     table (the user's wish), and the stand's zone lines up with it. These zones hide Pokémon only, so the board's flags and other pieces stay in view: TTS lets
--     a tagged zone act only on objects with one of its tags, and they carry the tag every Pokémon is spawned with
--     for this (not "Pokemon" itself: the script would take the zones for Pokémon);
--   their team stand, as wide as the board, with all that's on it (the stand too);
--   their three seats on the spectator stand with the card piles beside them, from just above its top, so the
--     stand and its turn track stay in view; flush with the stand's outer edge and its end.
----------------------------------------------------------------------------------------------------
HIDDEN = { mark = "BlindZone ",   -- a zone's memo: this and its side
  only = "Hideable",  -- the tag of the zones over the board, and of every Pokémon
  top = 10,        -- how high the zones reach (world y): over a Pokémon held above the spectator stand
  floor = 0.9,     -- a zone on the table starts just under its surface (0.96)
  seatLift = 0.015, -- and one over the spectator stand this far above its top: clear of the stand (0.004 still caught
                    -- it, 0.01 doesn't) yet into a single card lying on it (0.027 thick; missed from 0.03 up)
  margin = 0.6 }   -- round the stands
SIDE_PLAYER = { south = "1", north = "2" }   -- whose spawn tiles a side's are: the near player is player 1

-- How the board is split between the two sides: tilt 0 = straight across its middle, 1 = corner to corner with the
-- near side's half at the bottom right, -1 = at the bottom left. The first that has every spawn tile on its own
-- player's side (0 if none does).
function boardSplit(a)
  local near, far = (a.spawns or {})[SIDE_PLAYER.south] or {}, (a.spawns or {})[SIDE_PLAYER.north] or {}
  local W, D = a.width or PLAY_DEPTH, a.depth or PLAY_DEPTH
  for _, tilt in ipairs({ 0, 1, -1 }) do
    local clean = true
    for _, p in ipairs(near) do clean = clean and (tilt * p[1] / W - p[3] / D > 0.01) end
    for _, p in ipairs(far) do clean = clean and (tilt * p[1] / W - p[3] / D < -0.01) end
    if clean then return tilt end
  end
  return 0
end

-- The boxes of a side's hidden zones, each { x0, x1, y0, z0, z1, tag (if it only hides what has that tag) }, up to
-- HIDDEN.top.
function hiddenBoxes(side)
  local s = side == "south" and -1 or 1   -- the side's direction along z
  local board, stand = currentBoard(), nil
  for _, o in ipairs(getAllObjects()) do
    if o.hasTag("Stand") and (o.getPosition().z < 0) == (s < 0) then stand = o end
  end
  local a = board and arenas[boardArena(board)]
  if not (stand and a) then return {} end
  local M, T = HIDDEN.margin, BOARD_TILE
  local bp, sb = board.getPosition(), stand.getBounds()
  local W, D = a.width or PLAY_DEPTH, a.depth or PLAY_DEPTH
  local boxes = {}

  -- their half of the board, a box for each run of rows that take the same tiles; a row that reaches the board's
  -- left or right edge goes a tile further out (not into the spectator stand)
  local tilt, cols, rows = boardSplit(a), math.floor(W / T + 0.5), math.floor(D / T + 0.5)
  local spect = spectatorStand()
  local pb = spect and spect.getBounds()
  local far = W / 2 + T
  if pb and pb.center.x - pb.size.x / 2 - bp.x > W / 2 then far = math.min(far, pb.center.x - pb.size.x / 2 - bp.x - 0.1) end
  local lo, hi = 0, 0   -- how far left and right the half's boxes reach (from the board's middle)
  local run = nil   -- { first tile's x0, last tile's x1, z0, z1 } of the rows gathered so far
  local function flush()
    if run then boxes[#boxes + 1] = { bp.x + run[1], bp.x + run[2], HIDDEN.floor, bp.z + run[3], bp.z + run[4], HIDDEN.only } end
    run = nil
  end
  for r = 0, rows - 1 do
    local z = (rows / 2 - r - 0.5) * T
    local x0, x1 = nil, nil
    for c = 0, cols - 1 do
      local x = (c + 0.5 - cols / 2) * T
      if s * (z / D - tilt * x / W) > 0.01 then   -- this side's tile
        x0, x1 = x0 or (x - T / 2), x + T / 2
      end
    end
    if x0 and x0 < -W / 2 + 0.001 then x0 = -W / 2 - T end
    if x1 and x1 > W / 2 - 0.001 then x1 = far end
    if x0 then lo, hi = math.min(lo, x0), math.max(hi, x1) end
    if run and x0 and math.abs(run[1] - x0) < 0.001 and math.abs(run[2] - x1) < 0.001 then
      run[3] = z - T / 2
    else
      flush()
      if x0 then run = { x0, x1, z - T / 2, z + T / 2 } end
    end
  end
  flush()

  -- their team stand: from the board's edge to past the stand, as wide as the board (or the stand, if wider) and
  -- out to where their half of the board reaches
  local wide = math.max(W / 2, sb.size.x / 2 + M)
  local out = math.abs(sb.center.z) + sb.size.z / 2 + M
  local z0, z1 = bp.z + s * D / 2, s * out
  boxes[#boxes + 1] = { math.min(sb.center.x - wide, bp.x + lo), math.max(sb.center.x + wide, bp.x + hi), HIDDEN.floor,
    math.min(z0, z1), math.max(z0, z1) }

  -- their seats on the spectator stand and the card piles beside them (the turn track stays in view)
  if pb then
    local e = pb.center.z + s * pb.size.z / 2
    boxes[#boxes + 1] = { pb.center.x - 1.5, pb.center.x + pb.size.x / 2, pb.center.y + pb.size.y / 2 + HIDDEN.seatLift,   -- (flush with the stand's outer edge)
      math.min(pb.center.z, e), math.max(pb.center.z, e) }
  end
  return boxes
end

-- The hidden zones a side has up.
function hiddenZones(side)
  local zones = {}
  for _, o in ipairs(getAllObjects()) do
    local memo = o.memo or ""
    if memo:sub(1, #HIDDEN.mark) == HIDDEN.mark and (side == nil or memo == HIDDEN.mark .. side) then
      zones[#zones + 1] = o
    end
  end
  return zones
end

-- The toolbar's button: the player's own zones go up (in their colour), or come down if their side has any.
function toggleHidden(color)
  local side = SEAT_SIDE[color]
  if not side then return false end
  local zones = hiddenZones(side)
  if #zones > 0 then
    for _, z in ipairs(zones) do z.destruct() end
    return true
  end
  for _, b in ipairs(hiddenBoxes(side)) do
    local zone = spawnObject({ type = "FogOfWarTrigger",
      position = { (b[1] + b[2]) / 2, (b[3] + HIDDEN.top) / 2, (b[4] + b[5]) / 2 }, rotation = { 0, 0, 0 },
      scale = { b[2] - b[1], HIDDEN.top - b[3], b[5] - b[4] } })
    zone.setValue(color)
    zone.memo = HIDDEN.mark .. side
    if b[6] then zone.addTag(b[6]) end
  end
  return true
end

-- The colour whose hidden zone a spot is in (nil if none).
function hiddenOwner(pos)
  for _, z in ipairs(hiddenZones()) do
    local c, k = z.getPosition(), z.getScale()
    if math.abs(pos.x - c.x) <= k.x / 2 and math.abs(pos.z - c.z) <= k.z / 2 and pos.y >= c.y - k.y / 2 - 0.5 then
      return z.getValue()
    end
  end
  return nil
end

-- Every seat but one (and the spectators): who a thing flying out of or into that colour's hidden zone is hidden from.
function othersThan(color)
  local others = { "Grey" }
  for _, c in ipairs(COLORS) do
    if c ~= color and c ~= "Grey" and c ~= "Black" then others[#others + 1] = c end
  end
  return others
end

----------------------------------------------------------------------------------------------------
-- Interface: toolbar on the right, one panel per player colour (each visible only to that colour)
----------------------------------------------------------------------------------------------------
local function barSize()
  return BAR_ICON + 2 * BAR_MARGIN, BAR_HANDLE + #TOOLS * BAR_ICON + (#TOOLS - 1) * BAR_GAP + 2 * BAR_MARGIN
end

-- Each tool: an invisible button (hover highlight, click) with the icon on top, placed by hand so the
-- border around the icons is exactly BAR_MARGIN (TTS pads icons inside buttons). Above them the strip that tucks
-- the bar away; the bar is raised by half the strip so the icons stay a third of the way down the screen. After
-- the bar, the tab that brings it back, at the screen's edge where the strip was (shown only to players who tucked
-- their bar away: refreshBar).
local function toolbarXml()
  local w, h = barSize()
  local items = { string.format('<Button id="barHide" class="bar" rectAlignment="UpperCenter" width="%d" height="%d" '
    .. 'onClick="barCollapse" text="►" fontSize="9" textColor="#DCE1E5"/>', w, BAR_HANDLE) }
  for i, t in ipairs(TOOLS) do
    local y = -(BAR_HANDLE + BAR_MARGIN + (i - 1) * (BAR_ICON + BAR_GAP))
    local place = string.format('rectAlignment="UpperCenter" offsetXY="0 %d" width="%d" height="%d" onClick="toolClick"',
      y, BAR_ICON, BAR_ICON)
    items[#items + 1] = string.format('<Button id="tool_%s" class="bar" %s/>', t.kind, place)
    items[#items + 1] = string.format('<Image id="toolIcon_%s" class="barIcon" image="%s" %s/>', t.kind, t.icon, place)
  end
  return string.format('<Panel id="toolbar" rectAlignment="MiddleRight" offsetXY="0 %d" width="%d" height="%d" '
    .. 'color="#000000E6" outline="#303030" outlineSize="1 1">\n  %s\n</Panel>\n', BAR_HANDLE / 2, w, h,
    table.concat(items, "\n  "))
    .. string.format('<Button id="barTab" active="false" rectAlignment="MiddleRight" offsetXY="0 %d" width="%d" '
    .. 'height="%d" onClick="barExpand" text="◄" fontSize="12" textColor="#DCE1E5" '
    .. 'colors="#000000E6|#303030|#505050|#000000E6"/>\n', (BAR_HANDLE + h - TAB_H) / 2, TAB_W, TAB_H)   -- its top
    -- level with the bar's
end

PANEL_W, PANEL_PAD = 290, 8
LIST_TOP = 78   -- a search panel's first result row, below its top: padding, title, search box and gaps
LIST_BAR = 20   -- room at a full list's right for its scrollbar, which lies over the list
LIST_HBAR = 20  -- TTS always gives a scroll list a sideways scrollbar along its bottom, even with nothing to scroll:
                -- the list is this much taller and a strip in the panel's colour covers the bar

-- Panels hang from a "dock": an empty box the toolbar's height, just left of it. Each panel is anchored to the
-- dock's top-right corner (rectAlignment UpperRight), so it grows downward and its top stays level with the
-- toolbar's whatever its height. (A panel centred on the toolbar with pivot "1 1" jumped when its height changed:
-- TTS re-applies the alignment's own pivot.)
local function dockXml()
  local w, h = barSize()
  return string.format('<Panel id="dock" rectAlignment="MiddleRight" offsetXY="%d %d" width="%d" height="%d" '
    .. 'color="#00000000" raycastTarget="false">\n', -(w + 4), BAR_HANDLE / 2, PANEL_W, h)
end

local function panelXml(kind, c, title, height, body)
  return string.format([[
<VerticalLayout id="%s_%s" visibility="%s" active="false" rectAlignment="UpperRight" width="%d" height="%d"
       color="#141414F2" outline="#303030" outlineSize="1 1" padding="%d %d %d %d" spacing="4"
       childForceExpandHeight="false" childForceExpandWidth="true">
  <HorizontalLayout preferredHeight="28" flexibleHeight="0" childForceExpandWidth="false" spacing="4">
    <Text class="title" flexibleWidth="1">%s</Text>
    %s
  </HorizontalLayout>
  %s
  <Panel flexibleHeight="1"/>
</VerticalLayout>
]], kind, c, c, PANEL_W, height, PANEL_PAD, PANEL_PAD, PANEL_PAD, PANEL_PAD, title,
    '<Button class="close" preferredWidth="28" onClick="closePanel" text="X"/>', body)
end

local function xmlText(s)
  return (s:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;"))
end

-- Every name of a card kind in one scrolling list, built once and shown (via its visibility) to the players
-- whose panel for that kind is open with an empty search box. It sits where those panels' result rows go.
local function listXml(kind)
  local names, rows = {}, {}
  for i, e in ipairs(catalog[kind].list) do
    names[i] = e.name
    rows[i] = string.format('<Button id="%sAll_%d" class="row" onClick="listPick" text="%s"/>', kind, i, xmlText(e.name))
  end
  listNames[kind], builtLists[kind] = names, listSignature(kind)
  local height = LIST_ROWS * ROW_STEP - 4 + LIST_HBAR
  return string.format([[
<VerticalScrollView id="%sList" active="false" rectAlignment="UpperRight" offsetXY="%d %d" width="%d" height="%d"
       color="#00000000" scrollSensitivity="%d" movementType="Clamped" horizontal="false" vertical="true"
       horizontalScrollbarVisibility="AutoHide" verticalScrollbarVisibility="AutoHide"
       scrollbarBackgroundColor="#00000060" scrollbarColors="#5A5A5A|#7A7A7A|#9A9A9A|#5A5A5A">
  <VerticalLayout id="%sListBody" height="%d" spacing="4" padding="0 %d 0 0"
       childForceExpandHeight="false" childForceExpandWidth="true">
  %s
  </VerticalLayout>
</VerticalScrollView>
<Panel id="%sListCover" active="false" rectAlignment="UpperRight" offsetXY="%d %d" width="%d" height="%d"
       color="#181818"/>  <!-- the panel's colour as it shows on screen -->
]], kind, -PANEL_PAD, -LIST_TOP, PANEL_W - 2 * PANEL_PAD, height, ROW_STEP * 2,
    kind, math.max(1, #rows * ROW_STEP - 4), LIST_BAR, table.concat(rows, "\n  "),
    kind, -PANEL_PAD + 1, -(LIST_TOP + height - LIST_HBAR), PANEL_W - 2 * PANEL_PAD + 2, LIST_HBAR)
end

function buildUI()
  local assets = {}
  for name, path in pairs(ICONS) do assets[#assets + 1] = { name = name, url = BASE_URL .. path } end
  UI.setCustomAssets(assets)
  openPanel, armed, queries, pastes, dexShown = {}, {}, {}, {}, {}
  barHidden = {}
  weatherArmed, weatherRange = {}, {}
  calcViewers, calcPicking, calcMenus, calcSuggest = {}, {}, {}, {}
  dbSlotOf, dbSlotUser, dbCache, dbMenu = {}, {}, {}, {}
  listViewers = { items = {}, skills = {}, abilities = {} }

  local xml = { string.format([[
<Defaults>
  <Button class="bar" colors="#00000000|#FFFFFF26|#FFFFFF4D|#00000000"/>
  <Image class="barIcon" raycastTarget="false" preserveAspect="true"/>
  <Button class="row" fontSize="15" textAlignment="MiddleLeft" padding="10 0 0 0" textColor="%s"
          colors="%s" preferredHeight="28" flexibleHeight="0"/>
  <Button class="close" fontSize="14" textColor="#FFFFFF" colors="#2a2a2a|#c0392b|#962d22|#2a2a2a"/>
  <Text class="title" fontSize="16" fontStyle="Bold" color="#FFFFFF" alignment="MiddleLeft"/>
  <Text class="label" fontSize="10" fontStyle="Bold" color="#87919A" alignment="MiddleLeft"/>
  <InputField class="search" fontSize="16" preferredHeight="34" flexibleHeight="0" characterLimit="40"
          textColor="%s" colors="%s" selectionColor="#8DB8F766"/>
</Defaults>
]], ROW_TEXT, ROW_COLORS, BOX_TEXT, BOX_COLORS), string.format('<Panel id="hud" rectAlignment="UpperRight" width="100%%" height="%s" color="#00000000" raycastTarget="false">\n',
    HUD_HEIGHT), toolbarXml(), dockXml() }
  for _, c in ipairs(COLORS) do
    for _, kind in ipairs(SEARCH_KINDS) do
      local cat = CATALOGS[kind]
      local rows = {
        string.format('<InputField id="%sIn_%s" class="search" placeholder="Type a name..." onValueChanged="searchChanged"/>', kind, c),
      }
      for i = 1, RESULTS do
        rows[#rows + 1] = string.format('<Button id="%sRes_%s_%d" class="row" active="false" onClick="searchPick" text=" "/>', kind, c, i)
      end
      if kind == "dex" then rows[#rows + 1] = pasteBody(c) end   -- the paste list, below the search results
      xml[#xml + 1] = panelXml(kind, c, cat.title, panelHeight(kind, 0, c), table.concat(rows, "\n  "))
    end

    local rows = {}
    for i = 1, MAX_MAPS do
      rows[#rows + 1] = string.format('<Button id="mapRes_%s_%d" class="row" active="false" onClick="mapPick" text=" "/>', c, i)
    end
    xml[#xml + 1] = panelXml("maps", c, "Maps", MAPS_BASE, table.concat(rows, "\n  "))

    xml[#xml + 1] = panelXml("status", c, "Status", statusHeight(), statusBody(c))

    xml[#xml + 1] = panelXml("weather", c, "Weather and Terrain", weatherHeight(), weatherBody(c))
  end
  for _, kind in ipairs(SEARCH_KINDS) do
    if LIST_KINDS[kind] then xml[#xml + 1] = listXml(kind) end   -- after the panels, so drawn on top of them
  end
  xml[#xml + 1] = calcXml()   -- the damage calculator: one panel for everyone
  for s = 1, DB_SLOTS do xml[#xml + 1] = dbXml(s) end   -- the filter search: panels lent to the players who open it
  xml[#xml + 1] = "</Panel>\n</Panel>\n"   -- closes the dock, then the frame
  UI.setXml(table.concat(xml))
end

-- A search panel's height with n result rows. Panels with a full list stay one size: the list's. The Pokéball's
-- panel also holds player c's paste list below its results.
function panelHeight(kind, n, c)
  if LIST_KINDS[kind] then return SEARCH_BASE + LIST_ROWS * ROW_STEP + LIST_HBAR end
  if kind == "dex" then return SEARCH_BASE + n * ROW_STEP + pasteHeight(c) end
  return SEARCH_BASE + n * ROW_STEP
end

-- Show or hide a card kind's full list for one player (it's one list, made visible to each player who needs it).
function setListShown(c, kind, on)
  if not LIST_KINDS[kind] or (listViewers[kind][c] or false) == on then return end
  listViewers[kind][c] = on or nil
  local viewers = {}
  for _, col in ipairs(COLORS) do
    if listViewers[kind][col] then viewers[#viewers + 1] = col end
  end
  for _, id in ipairs({ kind .. "List", kind .. "ListCover" }) do
    if #viewers > 0 then UI.setAttribute(id, "visibility", table.concat(viewers, "|")) end
    UI.setAttribute(id, "active", #viewers > 0 and "true" or "false")
  end
end

local function show(c, kind)
  for _, t in ipairs(TOOLS) do
    if not t.action and not t.shared then UI.setAttribute(t.kind .. "_" .. c, "active", (t.kind == kind) and "true" or "false") end
  end
  setCalcShown(c, kind == "calc")
  setDbShown(c, kind == "db")
  for lk in pairs(LIST_KINDS) do   -- the full list shows while its panel is open and nothing is typed
    setListShown(c, lk, lk == kind and (queries[c .. lk] or "") == "")
  end
  openPanel[c] = kind
  if kind ~= "status" and armed[c] then  -- closing the status panel cancels a waiting status
    armed[c] = nil
    refreshStatus(c)
  end
  if kind ~= "weather" and weatherArmed[c] then   -- and the weather panel: the weather being set
    weatherArmed[c] = nil
    refreshWeather(c)
    refreshTileButtons()
  end
end

function closePanel(player)
  show(player.color, nil)
end

-- The toolbar is one element for everyone, so tucking it away is a matter of who sees it: the players who have it
-- out see the bar, the others the tab that brings it back. (An element seen by nobody is switched off: an empty
-- visibility would mean everyone.)
local function refreshBar()
  local out, away = {}, {}
  for _, col in ipairs(COLORS) do
    if barHidden[col] then away[#away + 1] = col else out[#out + 1] = col end
  end
  for id, who in pairs({ toolbar = out, barTab = away }) do
    if #who > 0 then UI.setAttribute(id, "visibility", table.concat(who, "|")) end
    UI.setAttribute(id, "active", #who > 0 and "true" or "false")
  end
  -- the tab starts switched off, and a button's text colour set while it is off is lost (its arrow came up black
  -- on black): set again once it shows
  if #away > 0 then UI.setAttribute("barTab", "textColor", "#DCE1E5") end
end

-- The strip at the toolbar's top: the clicking player's bar goes away, with any panel they had open.
function barCollapse(player)
  barHidden[player.color] = true
  show(player.color, nil)
  refreshBar()
end

-- The tab at the screen's edge: their bar comes back.
function barExpand(player)
  barHidden[player.color] = nil
  refreshBar()
end

-- Every toolbar icon calls this; the element id says which tool ("tool_items", "toolIcon_items", ...).
function toolClick(player, _, id)
  local c, kind = player.color, id:match("^tool%a*_(%a+)$")
  for _, t in ipairs(TOOLS) do   -- a tool without a panel just acts
    if t.kind == kind and t.action then return _G[t.action](c) end
  end
  if openPanel[c] == kind then return show(c, nil) end
  if kind == "maps" then refreshMaps(c) end
  show(c, kind)
  if kind == "status" then refreshStatus(c) end
  if kind == "weather" then refreshWeather(c) end
end

function searchChanged(player, value, id)
  local c, kind = player.color, id:match("^(%a+)In_")
  value = value or ""
  queries[c .. kind] = value
  local names = search(kind, value, RESULTS)
  searchHits[c] = { kind = kind, names = names }
  for i = 1, RESULTS do
    local rid = kind .. "Res_" .. c .. "_" .. i
    -- shown first: a text colour set on a hidden row in the same frame as its text is lost (it came up black)
    UI.setAttribute(rid, "active", names[i] and "true" or "false")
    if names[i] then
      UI.setAttribute(rid, "text", names[i])
      UI.setAttribute(rid, "textColor", ROW_TEXT)
    end
  end
  if kind == "dex" then dexShown[c] = #names end
  UI.setAttribute(kind .. "_" .. c, "height", panelHeight(kind, #names, c))
  setListShown(c, kind, value == "" and openPanel[c] == kind)
end

local function placed(kind, c, name)
  if name then spawnFrom(kind, name, c) end
end

function searchPick(player, _, id)
  local c = player.color
  local kind, i = id:match("^(%a+)Res_%a+_(%d+)$")
  local hits = searchHits[c]
  placed(kind, c, hits and hits.kind == kind and hits.names[tonumber(i)])
end

-- A row of a full list ("itemsAll_12"): the 12th name of the list as it was built.
function listPick(player, _, id)
  local kind, i = id:match("^(%a+)All_(%d+)$")
  placed(kind, player.color, listNames[kind] and listNames[kind][tonumber(i)])
end

function refreshMaps(c)
  local list = mapList()
  mapRows[c] = list
  for i = 1, MAX_MAPS do
    local id, m = "mapRes_" .. c .. "_" .. i, list[i]
    UI.setAttribute(id, "active", m and "true" or "false")   -- (first: see searchChanged)
    if m then
      UI.setAttribute(id, "text", m.name)
      UI.setAttribute(id, "colors", m.current and ROW_LIT or ROW_COLORS)
      UI.setAttribute(id, "textColor", m.current and ROW_LIT_TEXT or ROW_TEXT)
    end
  end
  UI.setAttribute("maps_" .. c, "height", MAPS_BASE + math.min(#list, MAX_MAPS) * ROW_STEP)
end

function mapPick(player, _, id)
  local c = player.color
  local m = mapRows[c] and mapRows[c][tonumber(id:match("_(%d+)$"))]
  if not m or m.current then return end
  freezeBoardPokemon()
  if not loadArena(m.name) then return end
  resetStands()
  Wait.frames(function()
    for _, other in ipairs(COLORS) do
      if openPanel[other] == "maps" then refreshMaps(other) end
    end
  end, 5)
end

-- Is the board on the table turned half round (player 1's side the far one)?
function boardFlipped(board)
  board = board or currentBoard()
  return board ~= nil and math.abs(board.getRotation().y - 180) < 1
end

-- The toolbar's turn-round button: the map on the table comes back turned half round (or the usual way round again),
-- so the two players swap being player 1 and player 2 without changing seats. Like a map pick, it's a fresh board:
-- its pieces start over and everyone goes home to their stand. Hidden zones stay up.
function flipBoard()
  local board = currentBoard()
  local name = board and boardArena(board)
  if not (name and arenas[name]) then return false end
  local flip = not boardFlipped(board)
  freezeBoardPokemon()
  if not loadArena(name, nil, nil, flip) then return false end
  resetStands()
  return true
end

----------------------------------------------------------------------------------------------------
-- Statuses: pick one in the panel, then pick up a Pokémon. Stored in the figure's memo, shown as a tint.
----------------------------------------------------------------------------------------------------
local function hexRGB(hex)
  return tonumber(hex:sub(2, 3), 16) / 255, tonumber(hex:sub(4, 5), 16) / 255, tonumber(hex:sub(6, 7), 16) / 255
end

-- Colour `t` of the way from hex a to hex b.
local function mixHex(a, b, t)
  local r1, g1, b1 = hexRGB(a)
  local r2, g2, b2 = hexRGB(b)
  local function ch(x, y) return math.floor((x + (y - x) * t) * 255 + 0.5) end
  return string.format("#%02X%02X%02X", ch(r1, r2), ch(g1, g2), ch(b1, b2))
end

-- A button that is picked from several (a status, a weather): (colours, text colour). With a colour of its own (its
-- type's) it is that colour with white text, like a type's chip, and once one is picked the others go dark until it
-- has been used; without one it is a plain button, lit while picked.
function pickButton(hex, key, picked)
  if not hex then
    if picked == key then return ROW_LIT, ROW_LIT_TEXT end
    return ROW_COLORS, ROW_TEXT
  end
  if picked and picked ~= key then
    local dark = mixHex("#1F2326", hex, 0.3)
    return table.concat({ dark, mixHex("#1F2326", hex, 0.6), hex, dark }, "|"), "#AEB5BB"
  end
  if picked then return table.concat({ hex, hex, hex, hex }, "|"), "#FFFFFF" end
  return table.concat({ hex, mixHex(hex, "#FFFFFF", 0.25), mixHex(hex, "#FFFFFF", 0.4), hex }, "|"), "#FFFFFF"
end

-- Such a button's XML, in a panel's layout.
function pickButtonXml(id, label, onClick, hex)
  local colors, ink = pickButton(hex, "", nil)
  return string.format('<Button id="%s" class="row" onClick="%s" text="%s" fontSize="14" fontStyle="Bold" '
    .. 'textAlignment="MiddleCenter" padding="0 0 0 0" textColor="%s" colors="%s"/>', id, onClick, label, ink, colors)
end

-- A status's button in the status panel: its type's colour; Clear is a plain one.
function statusButton(s, picked)
  return pickButton(s.key ~= "clear" and s.color or nil, s.key, picked)
end

-- The status panel's buttons for one player: the statuses two to a row, then Clear across.
function statusBody(c)
  local function button(s)
    return pickButtonXml("statusRes_" .. c .. "_" .. s.key, s.label, "statusPick", s.key ~= "clear" and s.color or nil)
  end
  local rows = {}
  for i = 1, #STATUSES, 2 do
    rows[#rows + 1] = '<HorizontalLayout preferredHeight="28" flexibleHeight="0" spacing="4" childForceExpandWidth="true">'
      .. button(STATUSES[i]) .. (STATUSES[i + 1] and button(STATUSES[i + 1]) or "") .. '</HorizontalLayout>'
  end
  rows[#rows + 1] = button(STATUS_ROWS[#STATUS_ROWS])   -- (Clear)
  return table.concat(rows, "\n  ")
end

function statusHeight()
  return MAPS_BASE + (math.ceil(#STATUSES / 2) + 1) * ROW_STEP
end

function refreshStatus(c)
  for _, s in ipairs(STATUS_ROWS) do
    local colors, ink = statusButton(s, armed[c])
    UI.setAttribute("statusRes_" .. c .. "_" .. s.key, "colors", colors)
    UI.setAttribute("statusRes_" .. c .. "_" .. s.key, "textColor", ink)
  end
end

function statusPick(player, _, id)
  local c = player.color
  local key = id:match("^statusRes_%a+_(%a+)$")
  armed[c] = (armed[c] ~= key) and key or nil
  refreshStatus(c)
  if armed[c] then
    local what = key == "clear" and "return it to normal" or ("make it " .. STATUS_BY_KEY[key].label:lower())
    player.broadcast("Pick up a Pokémon to " .. what .. ".", { 0.9, 0.9, 0.9 })
  end
end

local function isFigure(obj)
  if not obj or obj.getLock() then return false end
  return obj.hasTag("Pokemon") or obj.type == "Figurine" or (obj.name or ""):find("Figurine_Custom", 1, true) ~= nil
end

-- Per-figure state lives in its memo as JSON: { pokemon = name, status = key|nil, confused = true|nil, flinched = true|nil }
function figureState(obj)
  local ok, st = pcall(JSON.decode, obj.memo or "")
  if not ok or type(st) ~= "table" then st = {} end
  st.pokemon = st.pokemon or obj.getName()
  return st
end

function paintFigure(obj, st)
  local key = st.status or (st.confused and "confused") or (st.flinched and "flinched") or nil
  local def = key and STATUS_BY_KEY[key]
  local r, g, b = 1, 1, 1
  if def then r, g, b = hexRGB(mixHex("#FFFFFF", def.color, def.strength or STATUS_TINT)) end
  obj.setColorTint({ r = r, g = g, b = b })
  obj.setDescription(figureText(st))   -- its statuses, then its attack
end

function applyStatus(obj, key)
  local st, def = figureState(obj), STATUS_BY_KEY[key]
  if key == "clear" then
    st.status, st.confused, st.flinched = nil, nil, nil
  elseif def.volatile then
    st[key] = (not st[key]) or nil   -- toggles
  else
    st.status = (st.status ~= key) and key or nil  -- replaces the main status, or removes it if it's the same
  end
  obj.memo = JSON.encode(st)
  paintFigure(obj, st)
end

function onObjectPickUp(color, obj)
  if obj.hasTag("Pokemon") then   -- lifted off its pedestal or out of a zone: the sign empties, the zone recounts
    Wait.time(refreshPedestals, 0.3)
    Wait.time(refreshZones, 0.3)
  end
  if weatherArmed[color] and obj.hasTag("Pokemon") then weatherAt(color, obj.getPosition()) end   -- round its tile
  local key = armed[color]
  if not key or not isFigure(obj) then return end
  armed[color] = nil
  applyStatus(obj, key)
  refreshStatus(color)
end

----------------------------------------------------------------------------------------------------
-- Arena pieces (tools/place_pieces.py puts them on the board): bells, and flags that show who holds them.
-- A flag takes the colour of the last Pokémon put down on its tile (its owner's seat colour) and keeps it until
-- another one is put down there; a left-click makes it neutral again. Its cloth is white, so its tint is the
-- holder's colour; its memo keeps the holder's seat colour.
----------------------------------------------------------------------------------------------------
local function piecesTagged(tag)
  local list = {}
  for _, o in ipairs(getAllObjects()) do
    if o.hasTag(tag) then list[#list + 1] = o end
  end
  table.sort(list, function(a, b) return a.guid < b.guid end)
  return list
end

NEUTRAL = { r = 0.6, g = 0.58, b = 0.54 }   -- an unclaimed flag or capture zone
FLAG_DESC = "Flag. It takes the colour of the last Pokémon put down on its tile; left-click it to make it neutral."
FLAG_INSET = 0.38   -- tools/place_pieces.py: a flag's pole stands this far from the two edges of its tile's corner

-- color = the seat colour that now holds the flag (nil = neutral)
function setFlagHolder(obj, color)
  obj.setColorTint(color and Color.fromString(color) or NEUTRAL)
  obj.memo = color or ""
end

-- The flag whose tile a position is on, if any. A flag stands in the corner of its tile farthest from the board's
-- centre, so its tile's centre is half a tile (less the inset) back toward the centre.
function flagAt(pos)
  local back = BOARD_TILE / 2 - FLAG_INSET
  for _, flag in ipairs(piecesTagged("Flag")) do
    local f = flag.getPosition()
    local cx = f.x - (f.x >= BOARD_SPOT[1] and back or -back)
    local cz = f.z - (f.z >= BOARD_SPOT[3] and back or -back)
    if math.abs(pos.x - cx) < BOARD_TILE / 2 and math.abs(pos.z - cz) < BOARD_TILE / 2 and math.abs(pos.y - f.y) < 3 then
      return flag
    end
  end
end

-- A Pokémon put down: the flag on its tile (if any) takes its owner's colour.
function flagTaken(obj)
  local flag = obj and flagAt(obj.getPosition())
  local owner = flag and figureState(obj).owner
  if owner then setFlagHolder(flag, owner) end
end

local lastClear = {}   -- flag guid -> when it was last cleared (one click can arrive as a selection and a pick-up)
function flagClicked(flag, player)
  local hover = player and player.getHoverObject and player.getHoverObject()
  if hover and hover ~= flag then return end   -- a box selection, not a click on it
  local now = os.clock()
  if lastClear[flag.guid] and now - lastClear[flag.guid] < 0.4 then return end
  lastClear[flag.guid] = now
  setFlagHolder(flag, nil)
end

local function memoTable(obj)
  local ok, t = pcall(JSON.decode, obj.memo or "")
  return (ok and type(t) == "table") and t or {}
end

-- A clear button lying on a piece (object UI: 100 units = 1 world unit, canvas y = the object's z, -z = up),
-- with an icon that reads the same from either side of the table. No hover text on buttons (the user's call).
local function pieceButtonXml(id, x, z, y, onClick, icon)
  return string.format([[
<Button id="%s" position="%d %d %d" width="56" height="56" onClick="Global/%s"
  colors="#00000040|#FFFFFF66|#FFFFFF99|#00000040"/>
<Image image="%s" position="%d %d %d" width="46" height="46" raycastTarget="false" color="#FFFFFFE0" preserveAspect="true"/>
]], id, math.floor(x * 100 + 0.5), math.floor(z * 100 + 0.5), math.floor(-y * 100 + 0.5), onClick,
    icon, math.floor(x * 100 + 0.5), math.floor(z * 100 + 0.5), math.floor(-y * 100 - 0.5))
end

----------------------------------------------------------------------------------------------------
-- Portals (Illusio): round tiles in pairs, each pair one colour. The die on any portal shuffles them: every
-- portal gets a new partner at random (any two can end up paired) and the colours show the new pairs.
----------------------------------------------------------------------------------------------------
PORTAL_COLORS = { { name = "magenta", hex = "#E94FF0" }, { name = "cyan", hex = "#2BD3F2" }, { name = "gold", hex = "#FFC22E" } }
PORTAL_BUTTON = { x = 0.74, z = -0.74, y = 0.06 }   -- off the middle, where a Pokémon's base doesn't cover it

function portalTint(pair)
  local r, g, b = hexRGB(PORTAL_COLORS[pair].hex)
  return { r = r, g = g, b = b }
end

function setPortalPair(obj, pair)
  obj.memo = JSON.encode({ pair = pair })
  obj.setColorTint(portalTint(pair))
  obj.setDescription("A " .. PORTAL_COLORS[pair].name .. " portal. A Pokémon that ends its turn here comes out next to "
    .. "the other " .. PORTAL_COLORS[pair].name .. " portal (unless a Pokémon is on it). Click the die to shuffle "
    .. "the portals.")
end

function shufflePortals()
  local portals = piecesTagged("Portal")
  if #portals < 2 then return end
  local order = {}
  for i = 1, #portals do order[i] = i end
  for i = #order, 2, -1 do
    local j = math.random(i)
    order[i], order[j] = order[j], order[i]
  end
  for k, i in ipairs(order) do setPortalPair(portals[i], math.floor((k + 1) / 2)) end
end

function portalClicked()
  shufflePortals()
end

----------------------------------------------------------------------------------------------------
-- Rope bridges (Illusio): flat plank decks over the sky between islands, carrying their own snap points. Up =
-- level with the islands (crossable); dropped = hanging below them (closed). They start dropped. The arrows on
-- any bridge raise them all, or drop them all, except that a bridge with a Pokémon on it stays up (the rules:
-- it doesn't close until the next time they all do). Right-click a bridge to raise or drop just that one.
-- Greenleaf's grass bridge goes by the same rule. It's two halves (a "group"), a mat of grass along each hedge
-- beside the creek: open, they've grown out of their hedges over the water to meet in the middle; closed, they're
-- drawn back inside the hedges. They start closed and move together, slowly (seen growing); a Pokémon on either
-- half keeps both open. The first half ("lead") carries the arrows, on top of its hedge, where they stay put
-- (a closed half is hidden in its hedge, so nothing on the half itself could be clicked); snap points only while
-- open (none hidden in the hedge).
-- Memo: rope { up, y = its height when up, tiles, tile }; grass half { up, x, y, z (where it lies open), sx, sz
-- (the move from there into its hedge), tiles, tile, group, lead, hy (the hedge's top above the mat's) }.
----------------------------------------------------------------------------------------------------
BOARD_TILE = 3.24875
BRIDGE_DROP = 1.6
BRIDGE_BUTTON = { z = 1.0, y = 0.02 }   -- beside the middle of the deck, clear of a Pokémon's base
GRASS_GROW_TIME, GRASS_GROW_FRAMES = 2.0, 120   -- a grass half grows out or draws back this slowly (game clock;
                                                -- frames without one, in the offline tests)
movingBridges = {}   -- grass half guid -> the move under way (a newer one takes over)

function bridgeState(obj)
  local st = memoTable(obj)
  st.tiles, st.tile = st.tiles or 1, st.tile or BOARD_TILE
  return st
end

local function grassBridge(st)
  return st.sx ~= nil or st.sz ~= nil
end

function bridgeSnaps(st)
  local snaps = {}
  for i = 1, st.tiles do
    snaps[i] = { position = { (i - (st.tiles + 1) / 2) * st.tile, 0.02, 0 }, rotation = { 0, 0, 0 }, rotation_snap = false }
  end
  return snaps
end

-- The Pokémon standing on a bridge, or nil.
function pokemonOnBridge(bridge)
  local st = bridgeState(bridge)
  local half = st.tiles * st.tile / 2
  for _, obj in ipairs(getAllObjects()) do
    if obj.hasTag("Pokemon") then
      local p = bridge.positionToLocal(obj.getPosition())
      if math.abs(p.x) <= half + 0.2 and math.abs(p.z) <= 1.6 and p.y > -0.5 and p.y < 3 then return obj end
    end
  end
end

function bridgeDescription(up, st)
  if st and grassBridge(st) then
    return (up and "Open: grown over the creek; Pokémon can cross it." or "Closed.") .. " It opens or closes every "
      .. "second turn: click the arrows on the hedge beside it. With a Pokémon on it, it stays open until the next time."
  end
  return (up and "Up: Pokémon can cross it." or "Dropped: closed.") .. " The bridges go up or down together every "
    .. "second turn: click the arrows on any bridge. One with a Pokémon on it stays up until the next time. "
    .. "Right-click it to raise or drop just this one."
end

-- A grass half's snap points (open only), description, and on the lead half the arrows on top of its hedge: the
-- same spot open or closed (the lead is never turned, so its own frame is the world's).
function grassBridgeUI(obj, st)
  st = st or bridgeState(obj)
  obj.setSnapPoints(st.up and bridgeSnaps(st) or {})
  obj.setDescription(bridgeDescription(st.up, st))
  if st.lead then
    local bx, bz = st.up and (st.sx or 0) or 0, st.up and (st.sz or 0) or 0
    obj.UI.setCustomAssets({ { name = "updown", url = BASE_URL .. PIECE_ICONS.updown } })
    obj.UI.setXml(pieceButtonXml("bridgeArrows", bx, bz, (st.hy or 0) + 0.02, "bridgeClicked",
      "updown"))
  end
end

-- Move a grass half to `to` a little each frame, eased, so it's seen growing out of its hedge or drawing back;
-- then `done`.
local function growGrass(obj, to, done)
  local p0, token = obj.getPosition(), {}
  movingBridges[obj.guid] = token
  local clock = Time and Time.time and function() return Time.time end
  local k, t0 = 0, clock and clock()
  local function step()
    if obj == nil or movingBridges[obj.guid] ~= token then return end   -- gone (map changed), or moving again
    k = k + 1
    local t = math.min(1, clock and (clock() - t0) / GRASS_GROW_TIME or k / GRASS_GROW_FRAMES)
    local e = t * t * (3 - 2 * t)
    obj.setPosition({ p0.x + (to.x - p0.x) * e, p0.y + (to.y - p0.y) * e, p0.z + (to.z - p0.z) * e })
    if t < 1 then
      Wait.frames(step, 1)
    else
      movingBridges[obj.guid] = nil
      if done then done() end
    end
  end
  step()
end

function setBridgeUp(obj, up)
  local st = bridgeState(obj)
  if (st.up and true or false) == up then return false end
  st.up = up
  obj.memo = JSON.encode(st)
  if grassBridge(st) and st.x then
    if st.lead then obj.UI.setXml("") end   -- the arrows come back on the hedge once it has moved
    obj.setSnapPoints({})
    local to = up and Vector(st.x, st.y, st.z) or Vector(st.x + (st.sx or 0), st.y, st.z + (st.sz or 0))
    growGrass(obj, to, function()
      grassBridgeUI(obj)
      if up then surfacesChanged() end
    end)
    if not up then surfacesChanged() end   -- (what is set on it stays over the creek, unseen, till it opens again)
    return true
  end
  local p = obj.getPosition()
  if st.y then obj.setPositionSmooth(Vector(p.x, up and st.y or st.y - BRIDGE_DROP, p.z), false, false) end
  obj.setDescription(bridgeDescription(up, st))
  surfacesChanged(up and SURFACE_SETTLE or nil)
  return true
end

-- Raise them all if any is down; otherwise drop them all except the ones with a Pokémon on them (a grass bridge:
-- both halves stay if either has one).
function toggleBridges()
  local bridges, anyDown, held = piecesTagged("Bridge"), false, {}
  if #bridges == 0 then return end
  for _, b in ipairs(bridges) do
    local st = bridgeState(b)
    if not st.up then anyDown = true end
    if not anyDown and pokemonOnBridge(b) then held[st.group or b.guid] = true end
  end
  for _, b in ipairs(bridges) do
    if anyDown or not held[bridgeState(b).group or b.guid] then setBridgeUp(b, anyDown) end
  end
end

-- Open or close a grass bridge (both halves) from either half's menu.
function setBridgeGroupUp(obj, up)
  local g = bridgeState(obj).group
  for _, b in ipairs(piecesTagged("Bridge")) do
    if b == obj or (g and bridgeState(b).group == g) then setBridgeUp(b, up) end
  end
end

function bridgeClicked()
  toggleBridges()
end

----------------------------------------------------------------------------------------------------
-- Capture zones (Ingis): a frame around each zone takes the colour of the player with more Pokémon inside it
-- (fainted ones don't count); a tie or an empty zone is neutral. It updates whenever a Pokémon is put down,
-- picked up, removed or faints, so at the end of a turn it shows who captures the zone.
-- A Pokémon belongs to the player whose toolbar spawned it, or else the first seated player to put it down
-- (its memo's owner).
----------------------------------------------------------------------------------------------------
ZONE_DESC = "Capture zone. At the end of each turn the player with more Pokémon in it captures it (a tie: neither). "
  .. "The frame shows who that is right now."

-- The team a seat colour plays for (nil for spectators and the game master).
function teamColor(color)
  if not color or color == "Grey" or color == "Black" then return nil end
  for _, c in ipairs(COLORS) do
    if c == color then return color end
  end
end

-- Give an ownerless Pokémon to the seated player putting it down.
function claimPokemon(obj, color)
  local team = teamColor(color)
  if not team then return end
  local st = figureState(obj)
  if st.owner then return end
  st.owner = team
  obj.memo = JSON.encode(st)
end

-- The owner with the most Pokémon (not fainted) inside a zone, or nil on a tie / none.
function zoneLeader(zone)
  local st = memoTable(zone)
  local half = (st.tiles or 2) * (st.tile or BOARD_TILE) / 2
  local counts = {}
  for _, obj in ipairs(getAllObjects()) do
    if obj.hasTag("Pokemon") then
      local p = zone.positionToLocal(obj.getPosition())
      if math.abs(p.x) < half and math.abs(p.z) < half and p.y > -0.5 and p.y < 3 then
        local f = figureState(obj)
        if f.owner and (f.hp == nil or f.hp > 0) then counts[f.owner] = (counts[f.owner] or 0) + 1 end
      end
    end
  end
  local best, n, tie = nil, 0, false
  for owner, k in pairs(counts) do
    if k > n then best, n, tie = owner, k, false elseif k == n then tie = true end
  end
  if tie then return nil end
  return best
end

function refreshZones()
  for _, zone in ipairs(piecesTagged("Zone")) do
    local st = memoTable(zone)
    local leader = zoneLeader(zone)
    if leader ~= st.holder then
      st.holder = leader
      zone.memo = JSON.encode(st)
    end
    zone.setColorTint(leader and Color.fromString(leader) or NEUTRAL)
  end
end

----------------------------------------------------------------------------------------------------
-- Water gates (Fontaine): a river runs in from each corner past an edge gate, on past an inner gate, and into
-- the middle, where the four branches meet round the island. A gate is four stone posts (GateFrame: its button
-- and menu) and a sluice block (Gate) that rises between them to close it. Closing an edge gate drains its whole
-- branch (with that branch's quarter of the middle); closing an inner gate drains the river past it. Each river
-- tile's water is a slab (Water), sunk out of sight while dry. Gates start open. Memos: { gate, branch, part,
-- open (Gate), y = its height when up (Gate, Water) }.
----------------------------------------------------------------------------------------------------
GATE_DROP = 1.16        -- an open gate's block sinks this far: below the river bed
WATER_DROP = 0.75       -- dry water sinks this far: below the river bed
GATE_BUTTON = { x = 1.29, z = -1.29, y = 1.57 }   -- on top of a corner post
GATE_DESC = "Water gate. Click the arrows (or right-click) to open or close it; closing it drains the river past it."

-- Which gates are open: branch -> part -> open.
function gatesOpen()
  local open = {}
  for _, gate in ipairs(piecesTagged("Gate")) do
    local st = memoTable(gate)
    if st.branch then
      open[st.branch] = open[st.branch] or {}
      open[st.branch][st.part] = st.open ~= false
    end
  end
  return open
end

-- Whether a river tile (a Water's memo) has water: while the gates upstream of it are open.
function waterWet(st, open)
  local branch = open[st.branch] or {}
  return branch.edge ~= false and (st.part == "edge" or branch.inner ~= false)
end

-- Every Water tile up (wet) or sunk (dry); weather on the river is drawn on the water, or on the bed once it's gone.
function refreshWater()
  local open = gatesOpen()
  for _, water in ipairs(piecesTagged("Water")) do
    local st = memoTable(water)
    local wet = waterWet(st, open)
    if st.y then
      local p = water.getPosition()
      local y = wet and st.y or st.y - WATER_DROP
      if math.abs(p.y - y) > 0.01 then water.setPositionSmooth(Vector(p.x, y, p.z), false, false) end
    end
  end
  surfacesChanged(SURFACE_SETTLE)
end

function setGateOpen(n, open)
  for _, gate in ipairs(piecesTagged("Gate")) do
    local st = memoTable(gate)
    if st.gate == n and (st.open ~= false) ~= open then
      st.open = open
      gate.memo = JSON.encode(st)
      local p = gate.getPosition()
      if st.y then gate.setPositionSmooth(Vector(p.x, open and st.y - GATE_DROP or st.y, p.z), false, false) end
    end
  end
  refreshWater()
end

function toggleGate(n)
  for _, gate in ipairs(piecesTagged("Gate")) do
    local st = memoTable(gate)
    if st.gate == n then return setGateOpen(n, st.open == false) end
  end
end

-- The arrows on a gate's post: its id is "gate_<number>".
function gateClicked(_, _, id)
  local n = tonumber(tostring(id or ""):sub(6))
  if n then toggleGate(n) end
end

----------------------------------------------------------------------------------------------------
-- Gears and blockers (Valora). A gear is a steel plate (Gear) lying on its tiles: its button (or right-click > Turn
-- gear) turns it 270 degrees the way its arrows point, carrying whatever stands on it round with it (Pokémon keep
-- the way they face; nothing is teleported: the plate and its riders sweep round together). A numbered gear (1-3)
-- also has a doors button that opens or closes its blockers (Door): steel blocks that slide into the wall beside
-- them, or sink into the floor where there's no wall. Blockers start closed.
-- Memos: Gear { gear (0: unnumbered), size, turn ("ccw"/"cw" seen from above), tile }; Door { door, open,
-- x, y, z (where it stands closed), sx, sy, sz (the move that opens it) }.
----------------------------------------------------------------------------------------------------
GEAR_TURN_TIME = 2.5     -- seconds a turn takes (timed by the game clock: the frame rate varies a lot)
GEAR_TURN_FRAMES = 150   -- without a game clock (offline tests), this many frames instead
GEAR_T = 0.05            -- tools/build_pieces.py: a gear plate's thickness
GEAR_BUTTON_IN = 0.55    -- its buttons sit this far in from two of its edges, in opposite corner tiles
turningGears = {}        -- gear guid -> true while it turns

function gearState(obj)
  local st = memoTable(obj)
  st.size, st.tile, st.turn, st.gear = st.size or 4, st.tile or BOARD_TILE, st.turn or "ccw", st.gear or 0
  return st
end

-- A snap point on every tile of the plate (the board has none under it).
function gearSnaps(st)
  local snaps, h = {}, (st.size - 1) / 2
  for i = 0, st.size - 1 do
    for j = 0, st.size - 1 do
      snaps[#snaps + 1] = { position = { (i - h) * st.tile, GEAR_T + 0.02, (j - h) * st.tile }, rotation = { 0, 0, 0 },
        rotation_snap = false }
    end
  end
  return snaps
end

-- What rides on a gear: anything loose (Pokémon, gift boxes) resting over its tiles and not in someone's hand.
function gearRiders(plate, st)
  local c, half, riders = plate.getPosition(), st.size * st.tile / 2, {}
  for _, o in ipairs(getAllObjects()) do
    if o ~= plate and not o.getLock() and not o.held_by_color then
      local p = o.getPosition()
      if math.abs(p.x - c.x) < half and math.abs(p.z - c.z) < half and p.y > c.y - 0.5 and p.y < c.y + 5 then
        riders[#riders + 1] = { obj = o, dx = p.x - c.x, dz = p.z - c.z, y = p.y }
      end
    end
  end
  return riders
end

-- Turn a gear 270 degrees the way its arrows point, a little each frame, its riders swept round with it (held still
-- meanwhile: locked, so physics doesn't drop them, and unlocked again at the end). Seen from above with player 1's
-- side at the bottom, "ccw" is counter-clockwise; in TTS a positive yaw turns clockwise.
function turnGear(plate)
  if not plate or turningGears[plate.guid] then return false end
  local st = gearState(plate)
  local c, riders, yaw0 = plate.getPosition(), gearRiders(plate, st), plate.getRotation().y
  local sign = st.turn == "cw" and -1 or 1
  turningGears[plate.guid] = true
  for _, r in ipairs(riders) do r.obj.setLock(true) end
  local clock = Time and Time.time and function() return Time.time end
  local k, t0 = 0, clock and clock()
  local function step()
    k = k + 1
    local t = math.min(1, clock and (clock() - t0) / GEAR_TURN_TIME or k / GEAR_TURN_FRAMES)
    local a = sign * math.rad(270) * t * t * (3 - 2 * t)   -- eased in and out
    local ca, sa = math.cos(a), math.sin(a)
    plate.setRotation({ 0, (yaw0 - math.deg(a)) % 360, 0 })
    for _, r in ipairs(riders) do
      r.obj.setPosition({ c.x + r.dx * ca - r.dz * sa, r.y, c.z + r.dx * sa + r.dz * ca })
    end
    if t < 1 then
      Wait.frames(step, 1)
    else
      for _, r in ipairs(riders) do r.obj.setLock(false) end
      turningGears[plate.guid] = nil
    end
  end
  step()
  return true
end

function setDoorsOpen(n, open)
  for _, door in ipairs(piecesTagged("Door")) do
    local st = memoTable(door)
    if st.door == n and (st.open == true) ~= open then
      st.open = open
      door.memo = JSON.encode(st)
      if st.x then
        local to = Vector(st.x, st.y, st.z)
        if open then to = Vector(st.x + (st.sx or 0), st.y + (st.sy or 0), st.z + (st.sz or 0)) end
        door.setPositionSmooth(to, false, false)
      end
    end
  end
  surfacesChanged()   -- a closed blocker is a wall to weather
end

function toggleDoors(n)
  for _, door in ipairs(piecesTagged("Door")) do
    local st = memoTable(door)
    if st.door == n then return setDoorsOpen(n, st.open ~= true) end
  end
end

-- A gear's buttons: "gear_<its guid>" turns it, "doors_<number>" opens or closes that number's blockers.
function gearClicked(_, _, id)
  local plate = getObjectFromGUID(tostring(id or ""):sub(6))
  if plate then turnGear(plate) end
end

function doorsClicked(_, _, id)
  local n = tonumber(tostring(id or ""):sub(7))
  if n then toggleDoors(n) end
end

----------------------------------------------------------------------------------------------------
-- Flowers (Greenleaf): a flat bloom lying on its tile. Its button (or right-click > Fling Pokémon) throws the Pokémon
-- standing on it to one of the flower's numbered spots at random, in an arc you can watch (it keeps the way it
-- faces). A spot something stands on is left out; with all of them taken nothing happens (the rules).
-- Its memo: { targets = { {dx, dy, dz}, ... } (from its tile top to each spot's), tile }.
----------------------------------------------------------------------------------------------------
FLOWER_T = 0.06                         -- tools/build_pieces.py: the bloom's thickness
FLOWER_BUTTON = { x = 0.86, z = -0.86 }   -- on a petal, clear of a Pokémon's base
FLING_TIME, FLING_FRAMES = 1.2, 72      -- seconds a throw takes (game clock); frames without one (offline tests)
FLING_PEAK = 3.5                        -- how high the arc goes (plus a quarter of the distance)
FLOWER_DESC = "Flower. A Pokémon that ends its turn here is flung to one of its three numbered spots at random (not "
  .. "one that's taken), keeping its facing. Click the arrows on it to fling."
flinging = {}                           -- flower guid -> true while it throws

function flowerState(obj)
  local st = memoTable(obj)
  st.targets, st.tile = st.targets or {}, st.tile or BOARD_TILE
  return st
end

local function overTile(o, x, y, z, half)
  local p = o.getPosition()
  return math.abs(p.x - x) < half and math.abs(p.z - z) < half and p.y > y - 0.5 and p.y < y + 5
end

-- The Pokémon standing on a flower (not one in someone's hand), or nil.
function pokemonOnFlower(flower)
  local c, half = flower.getPosition(), flowerState(flower).tile / 2
  for _, o in ipairs(getAllObjects()) do
    if o.hasTag("Pokemon") and not o.held_by_color and overTile(o, c.x, c.y, c.z, half) then return o end
  end
end

-- A flower's spots with nothing on them (a Pokémon, or anything loose), as the tops of their tiles.
function freeFlowerSpots(flower, thrown)
  local c, st = flower.getPosition(), flowerState(flower)
  local half, free = st.tile / 2 - 0.05, {}
  for _, t in ipairs(st.targets) do
    local x, y, z = c.x + (t[1] or 0), c.y + (t[2] or 0), c.z + (t[3] or 0)
    local taken = false
    for _, o in ipairs(getAllObjects()) do
      if o ~= thrown and o ~= flower and (o.hasTag("Pokemon") or not o.getLock()) and overTile(o, x, y, z, half) then
        taken = true
      end
    end
    if not taken then free[#free + 1] = Vector(x, y, z) end
  end
  return free
end

-- Throw the Pokémon on a flower to one of its free spots: along an arc, a little each frame (locked meanwhile so
-- physics leaves it alone), landing at the same height above the ground as it stood on the flower.
function flingFromFlower(flower)
  if not flower or flinging[flower.guid] then return false end
  local mon = pokemonOnFlower(flower)
  if not mon then return false end
  local spots = freeFlowerSpots(flower, mon)
  if #spots == 0 then return false end
  local to = spots[math.random(#spots)]
  local from = mon.getPosition()
  local lift = math.max(0, from.y - (flower.getPosition().y + FLOWER_T))
  local dest = Vector(to.x, to.y + lift, to.z)
  local dx, dz = dest.x - from.x, dest.z - from.z
  local peak = FLING_PEAK + 0.25 * math.sqrt(dx * dx + dz * dz)
  local wasLocked = mon.getLock()
  flinging[flower.guid] = true
  mon.setLock(true)
  local clock = Time and Time.time and function() return Time.time end
  local k, t0 = 0, clock and clock()
  local function step()
    k = k + 1
    local t = math.min(1, clock and (clock() - t0) / FLING_TIME or k / FLING_FRAMES)
    mon.setPosition({ from.x + dx * t, from.y + (dest.y - from.y) * t + 4 * peak * t * (1 - t), from.z + dz * t })
    if t < 1 then
      Wait.frames(step, 1)
    else
      mon.setLock(wasLocked)
      flinging[flower.guid] = nil
      flagTaken(mon)
    end
  end
  step()
  return true
end

-- A flower's button: its id is "fling_<its guid>".
function flowerClicked(_, _, id)
  local flower = getObjectFromGUID(tostring(id or ""):sub(7))
  if flower then flingFromFlower(flower) end
end

----------------------------------------------------------------------------------------------------
-- Floating platforms (Avia): a wooden deck in the sky, level with the land, moving along an L. Its button (an L arrow
-- the shape of its track) or right-click > Move platform glides it along its track, round the bend, to the other
-- end, carrying whatever stands on it (Pokémon keep the way they face); the next time it goes back. Its memo:
-- { route = { {dx, dy, dz}, ... } (the bend and the far end, from its first tile), x, y, z (its first tile),
-- at = 1 (there) or #route + 1 (at the far end), tile, arms (its L's arms from the bend, "ne" ...: the icon) }.
----------------------------------------------------------------------------------------------------
PLATFORM_GLIDE_TIME, PLATFORM_GLIDE_FRAMES = 2.0, 120   -- seconds a move takes (game clock); frames without one
PLATFORM_BUTTON = { x = 1.12, z = -1.12, y = 0.01 }      -- in a corner of the deck, clear of a Pokémon's base
PLATFORM_DESC = "Floating platform. When a Pokémon ends its move on it, it glides along its track to the other end, "
  .. "taking the Pokémon with it. Click the arrow on it to move it."
gliding = {}                                            -- platform guid -> true while it moves

function platformState(obj)
  local st = memoTable(obj)
  st.route, st.tile, st.at = st.route or {}, st.tile or BOARD_TILE, st.at or 1
  return st
end

-- Its stops in order: its first tile, then the route's (world positions of the deck's top).
function platformStops(st)
  local stops = { Vector(st.x, st.y, st.z) }
  for _, r in ipairs(st.route) do
    stops[#stops + 1] = Vector(st.x + (r[1] or 0), st.y + (r[2] or 0), st.z + (r[3] or 0))
  end
  return stops
end

-- What rides on a platform: anything loose (Pokémon, gift boxes) over its deck and not in someone's hand.
function platformRiders(plat, st)
  local c, half, riders = plat.getPosition(), st.tile / 2, {}
  for _, o in ipairs(getAllObjects()) do
    if o ~= plat and not o.getLock() and not o.held_by_color then
      local p = o.getPosition()
      if math.abs(p.x - c.x) < half and math.abs(p.z - c.z) < half and p.y > c.y - 0.5 and p.y < c.y + 5 then
        riders[#riders + 1] = { obj = o, dx = p.x - c.x, dy = p.y - c.y, dz = p.z - c.z }
      end
    end
  end
  return riders
end

-- Glide a platform to the other end of its route, a little each frame (eased in and out over the whole way, round
-- the bend), its riders with it (locked meanwhile so physics doesn't drop them, unlocked at the end).
function movePlatform(plat)
  if not plat or gliding[plat.guid] then return false end
  local st = platformState(plat)
  if not st.x or #st.route == 0 then return false end
  local stops, path = platformStops(st), {}
  local back = st.at > 1
  for i = 1, #stops do path[i] = stops[back and #stops + 1 - i or i] end
  path[1] = plat.getPosition()   -- from where it actually is
  local legs, total = {}, 0
  for i = 2, #path do
    local a, b = path[i - 1], path[i]
    legs[i] = math.sqrt((b.x - a.x) ^ 2 + (b.y - a.y) ^ 2 + (b.z - a.z) ^ 2)
    total = total + legs[i]
  end
  local riders = platformRiders(plat, st)
  gliding[plat.guid] = true
  for _, r in ipairs(riders) do r.obj.setLock(true) end
  local clock = Time and Time.time and function() return Time.time end
  local k, t0 = 0, clock and clock()
  local function finish()
    for _, r in ipairs(riders) do
      if r.obj ~= nil then r.obj.setLock(false) end
    end
    gliding[plat.guid] = nil
  end
  local function step()
    if plat == nil then   -- gone (the map changed)
      finish()
      return
    end
    k = k + 1
    local t = math.min(1, clock and (clock() - t0) / PLATFORM_GLIDE_TIME or k / PLATFORM_GLIDE_FRAMES)
    local s = total * t * t * (3 - 2 * t)
    local i = 2
    while i < #path and s > legs[i] do
      s = s - legs[i]
      i = i + 1
    end
    local a, b = path[i - 1], path[i]
    local f = legs[i] > 0 and math.min(1, s / legs[i]) or 1
    local x, y, z = a.x + (b.x - a.x) * f, a.y + (b.y - a.y) * f, a.z + (b.z - a.z) * f
    plat.setPosition({ x, y, z })
    for _, r in ipairs(riders) do
      if r.obj ~= nil then r.obj.setPosition({ x + r.dx, y + r.dy, z + r.dz }) end
    end
    if t < 1 then
      Wait.frames(step, 1)
    else
      st.at = back and 1 or #stops
      plat.memo = JSON.encode(st)
      finish()
      surfacesChanged()   -- (the weather where it was stays there; where it is now shows on it)
    end
  end
  step()
  return true
end

-- A platform's button: its id is "glide_<its guid>".
function platformClicked(_, _, id)
  local plat = getObjectFromGUID(tostring(id or ""):sub(7))
  if plat then movePlatform(plat) end
end

----------------------------------------------------------------------------------------------------
-- Traps (Chrysalia): a trap piece on its tile; once it has caught a Pokémon, right-click > Spring trap removes it.
----------------------------------------------------------------------------------------------------
TRAP_DESC = "Trap. A Pokémon that ends its turn here finishes its activation and skips its next one; then the trap "
  .. "is used up (right-click > Spring trap removes it)."

-- Buttons, menus and snap points for an arena piece (after it spawns, and again on load: none of it is reliably
-- kept by a save).
function pieceSetup(obj)
  if not obj then return end
  if obj.hasTag("ArenaBackdrop") or obj.hasTag("Board3D") or obj.hasTag("Pillar") then   -- unselectable
    obj.interactable = false
    return
  end
  if obj.hasTag("Pokemon") then   -- its hover text, and the attack button on its base
    pokemonSetup(obj)
    return
  end
  if obj.hasTag("SpectatorStand") then   -- its turn track's gold last turn
    showLastTurn(obj)
    return
  end
  if obj.hasTag("Pedestal") then   -- a Pokémon dropped near snaps onto its middle
    if #(obj.getSnapPoints() or {}) ~= 1 then obj.setSnapPoints({ { position = { 0, PEDESTAL_TOP, 0 }, rotation_snap = false } }) end
    return
  end
  if obj.hasTag("Flag") then
    obj.setDescription(FLAG_DESC)
  elseif obj.hasTag("Portal") then
    local pair = memoTable(obj).pair or 1
    setPortalPair(obj, PORTAL_COLORS[pair] and pair or 1)
    obj.UI.setCustomAssets({ { name = "die", url = BASE_URL .. PIECE_ICONS.die } })
    obj.UI.setXml(pieceButtonXml("portalDie", PORTAL_BUTTON.x, PORTAL_BUTTON.z, PORTAL_BUTTON.y, "portalClicked",
      "die"))
    obj.clearContextMenu()
    obj.addContextMenuItem("Shuffle portals", function(color) shufflePortals(color) end)
  elseif obj.hasTag("Trap") then
    obj.setDescription(TRAP_DESC)
    obj.clearContextMenu()
    obj.addContextMenuItem("Spring trap", function()
      obj.destruct()
      Wait.frames(function() surfacesChanged() end, 1)   -- (weather drawn on it goes down onto its tile)
    end)
  elseif obj.hasTag("Zone") then
    obj.setDescription(ZONE_DESC)
    Wait.frames(refreshZones, 1)
  elseif obj.hasTag("Bridge") then
    local st = bridgeState(obj)
    obj.clearContextMenu()
    if grassBridge(st) then   -- a grass half (only seen, and so right-clicked, while it's open)
      grassBridgeUI(obj, st)
      obj.addContextMenuItem("Open the bridge", function() setBridgeGroupUp(obj, true) end)
      obj.addContextMenuItem("Close the bridge", function() setBridgeGroupUp(obj, false) end)
    else
      if #(obj.getSnapPoints() or {}) ~= st.tiles then obj.setSnapPoints(bridgeSnaps(st)) end
      obj.setDescription(bridgeDescription(st.up))
      obj.UI.setCustomAssets({ { name = "updown", url = BASE_URL .. PIECE_ICONS.updown } })
      obj.UI.setXml(pieceButtonXml("bridgeArrows", 0, BRIDGE_BUTTON.z, BRIDGE_BUTTON.y, "bridgeClicked",
        "updown"))
      obj.addContextMenuItem("Raise this bridge", function() setBridgeUp(obj, true) end)
      obj.addContextMenuItem("Drop this bridge", function() setBridgeUp(obj, false) end)
    end
  elseif obj.hasTag("GateFrame") then
    local n = memoTable(obj).gate or 0
    obj.setDescription(GATE_DESC)
    obj.UI.setCustomAssets({ { name = "updown", url = BASE_URL .. PIECE_ICONS.updown } })
    obj.UI.setXml(pieceButtonXml("gate_" .. n, GATE_BUTTON.x, GATE_BUTTON.z, GATE_BUTTON.y, "gateClicked",
      "updown"))
    obj.clearContextMenu()
    obj.addContextMenuItem("Open gate", function() setGateOpen(n, true) end)
    obj.addContextMenuItem("Close gate", function() setGateOpen(n, false) end)
  elseif obj.hasTag("Gate") then
    obj.interactable = false   -- opened and closed through its posts
  elseif obj.hasTag("Gear") then
    local st = gearState(obj)
    if #(obj.getSnapPoints() or {}) ~= st.size * st.size then obj.setSnapPoints(gearSnaps(st)) end
    local icon, h = st.turn == "cw" and "turncw" or "turnccw", st.size * st.tile / 2 - GEAR_BUTTON_IN
    local assets = { { name = icon, url = BASE_URL .. PIECE_ICONS[icon] } }
    local xml = pieceButtonXml("gear_" .. obj.guid, h, -h, GEAR_T + 0.01, "gearClicked", icon)
    obj.clearContextMenu()
    obj.addContextMenuItem("Turn gear", function() turnGear(obj) end)
    if st.gear > 0 then
      assets[2] = { name = "doors", url = BASE_URL .. PIECE_ICONS.doors }
      xml = xml .. pieceButtonXml("doors_" .. st.gear, -h, h, GEAR_T + 0.01, "doorsClicked",
        "doors")
      obj.addContextMenuItem("Blockers " .. st.gear .. " open/close", function() toggleDoors(st.gear) end)
    end
    obj.UI.setCustomAssets(assets)
    obj.UI.setXml(xml)
  elseif obj.hasTag("Flower") then
    if #(obj.getSnapPoints() or {}) ~= 1 then   -- the tile's snap point, on the bloom
      obj.setSnapPoints({ { position = { 0, FLOWER_T + 0.02, 0 }, rotation = { 0, 0, 0 }, rotation_snap = false } })
    end
    obj.setDescription(FLOWER_DESC)
    obj.UI.setCustomAssets({ { name = "fling", url = BASE_URL .. PIECE_ICONS.fling } })
    obj.UI.setXml(pieceButtonXml("fling_" .. obj.guid, FLOWER_BUTTON.x, FLOWER_BUTTON.z, FLOWER_T + 0.01, "flowerClicked",
      "fling"))
    obj.clearContextMenu()
    obj.addContextMenuItem("Fling Pokémon", function() flingFromFlower(obj) end)
  elseif obj.hasTag("Platform") then
    if #(obj.getSnapPoints() or {}) ~= 1 then   -- its tile's snap point, on the deck
      obj.setSnapPoints({ { position = { 0, 0.02, 0 }, rotation = { 0, 0, 0 }, rotation_snap = false } })
    end
    obj.setDescription(PLATFORM_DESC)
    local icon = "glide-" .. (platformState(obj).arms or "ne")
    if not PIECE_ICONS[icon] then icon = "glide-ne" end
    obj.UI.setCustomAssets({ { name = icon, url = BASE_URL .. PIECE_ICONS[icon] } })
    obj.UI.setXml(pieceButtonXml("glide_" .. obj.guid, PLATFORM_BUTTON.x, PLATFORM_BUTTON.z, PLATFORM_BUTTON.y,
      "platformClicked", icon))
    obj.clearContextMenu()
    obj.addContextMenuItem("Move platform", function() movePlatform(obj) end)
  elseif obj.hasTag("Door") then
    obj.interactable = false   -- opened and closed from its gear
  elseif obj.hasTag("Water") then
    obj.interactable = false   -- part of the board; a Pokémon can stand on it
    if #(obj.getSnapPoints() or {}) ~= 1 then
      obj.setSnapPoints({ { position = { 0, 0, 0 }, rotation_snap = false } })
    end
  end
end

function onObjectSpawn(obj)
  pieceSetup(obj)
  if obj.hasTag("Pokemon") then
    Wait.time(refreshPedestals, 1.5)   -- once it has landed
  elseif obj.hasTag("Pedestal") then
    Wait.time(refreshPedestals, 0.5)
  end
end

----------------------------------------------------------------------------------------------------
-- Pedestals and HP signs. A team stand's pedestals are objects of their own (tag "Pedestal", props/pedestal-v1.obj: a
-- round pedestal with a black sign floating above it), so a stand can hold a whole team of 9 and then slide to 6
-- (below). A Pokémon put on a pedestal becomes that pedestal's (the pedestal's memo keeps its guid): taken off to
-- the board, it leaves a phantom behind, its picture faintly on the pedestal (object UI: nothing to bump into), and
-- the sign keeps showing its HP; put back, the phantom goes. Another Pokémon put on the pedestal takes it over.
-- The sign shows "Y/X" on each face: TTS draws an object's UI in a fixed order regardless of which part is nearer,
-- but solid geometry hides UI behind it, so each side of the table reads its own label the right way round.
-- Click the number and type 120 to set it, -35 to take damage or +20 to heal (kept between 0 and its max).
-- Current and max HP live in the Pokémon's memo (it keeps them when it moves); the max comes from the sheet.
----------------------------------------------------------------------------------------------------
PEDESTAL = { mesh = "props/pedestal-v1.obj", plain = "props/pedestal-plain-v1.obj",
  collider = "props/pedestal-collider-v1.obj", tex = "props/pedestal-v1.jpg" }
SIGN = { y = 2.8, face = 0.03 }   -- a pedestal's sign: its centre above the pedestal's bottom (build_props.py PED_SIGN_Y)
PHANTOM = { y = 1.38, size = 200, color = "#FFFFFF8C" }   -- the picture: its centre above the pedestal's bottom, its size
BENCH_BUTTON = { x = 1.2, size = 50 }   -- beside the sign (on its player's side), level with it
HP_COLOR, HP_FAINTED = "#FFFFFF", "#FF6B6B"
PEDESTAL_REACH = 1.5 -- a Pokémon this close (sideways) to a pedestal's centre, and resting on it, counts as on it
pedestalUI = {}      -- pedestal guid -> { assets, xml } it shows (set again only when they change)
-- Setting a pedestal's UI again makes its sign's boxes anew, which drops whoever is typing in one (their entry was
-- cut short: the user met it just after moving a Pokémon, when its sign is set again twice for its pictures). So a
-- sign is left alone while the pointer is over one of its boxes, and from a keystroke in one until the entry ends;
-- either way for at most HP_TYPING seconds. What was held back is done when the pointer leaves or the entry ends.
hpTyping = {}        -- pedestal guid -> { t = when the pointer came or a key was last typed, key = a key was typed,
                     --                    late = its sign is waiting to be set again }
HP_TYPING = 20
local function hpClock()
  return (Time and Time.time) or os.clock()
end
function typingOn(ped)
  local s = hpTyping[ped.guid]
  if s and hpClock() - s.t < HP_TYPING then
    s.late = true
    return true
  end
  return false
end
flying = {}          -- Pokémon guid -> true while it flies to or from the spectator stand
seatTaken = {}       -- spectator pedestal guid -> true while a Pokémon flies to it
sliding = {}         -- team stand guid -> true while its pedestals slide
pendingReset = {}    -- team stand guid -> true: a map was picked while it slid; its reset runs once the slide ends
bound = {}           -- team pedestal guid -> the guid of the Pokémon flying home to it
frozen = {}          -- Pokémon guid -> the map change that locked it on the board, until it flies home

function maxHp(name)
  local s = stats[name]
  return s and tonumber(s.hp) and math.floor(tonumber(s.hp)) or nil
end

-- A Pokémon's state with hp/maxHp filled in (and saved to its memo if they were missing or out of range).
function hpState(obj)
  local st = figureState(obj)
  local max = maxHp(st.pokemon) or (st.maxHp and math.floor(st.maxHp))
  if not max then return st end
  local hp = math.max(0, math.min(max, math.floor(st.hp or max)))
  if st.hp ~= hp or st.maxHp ~= max then
    st.hp, st.maxHp = hp, max
    obj.memo = JSON.encode(st)
  end
  return st
end

local function teamStands()
  local out = {}
  for _, o in ipairs(getAllObjects()) do
    if o.hasTag("Stand") then out[#out + 1] = o end
  end
  return out
end

-- Is this position on a stand's top where its pedestals stand? (and where, in the stand's frame)
local function onStandTop(stand, pos)
  local lp = stand.positionToLocal(pos)
  return math.abs(lp.x) <= STAND.length / 2 and math.abs(lp.z - STAND.pedestal.z) < 1
    and math.abs(lp.y - STAND.pedestal.y) < 0.6, lp
end

-- A team stand's pedestals from its player's left: { { obj = pedestal, x = along the stand (its frame) } }.
function standPedestals(stand)
  local out = {}
  for _, o in ipairs(getAllObjects()) do
    if o.hasTag("Pedestal") then
      local on, lp = onStandTop(stand, o.getPosition())
      if on then out[#out + 1] = { obj = o, x = lp.x } end
    end
  end
  table.sort(out, function(a, b) return a.x < b.x end)
  return out
end

-- (Each lookup below ends with an explicit "return nil": in TTS's Lua a function that just ends returns a "void"
-- that breaks when stored in a table.)
function pedestalStand(ped)
  for _, s in ipairs(teamStands()) do
    if onStandTop(s, ped.getPosition()) then return s end
  end
  return nil
end

-- How many pedestals a team stand has: 9 (a whole team) or 6 (the ones that play).
function standSlots(stand)
  local n = memoTable(stand).slots
  return (n == 9 or n == 6) and n or 6
end

-- The Pokémon resting on a pedestal (not in a hand, not flying), or nil.
function restingOn(ped, mons)
  local top = ped.getPosition() + Vector(0, PEDESTAL_TOP, 0)
  for _, o in ipairs(mons or getAllObjects()) do
    if o.hasTag("Pokemon") and not o.held_by_color and not flying[o.guid] then
      local p = o.getPosition()
      if near(p, top, PEDESTAL_REACH) and math.abs(p.y - top.y) < 1 then return o end
    end
  end
  return nil
end

-- A pedestal's memo: { mon = its Pokémon's guid, benched = sat out (a team stand's), spect = the spectator stand's }.
function pedestalState(ped)
  return memoTable(ped)
end

-- The Pokémon a pedestal belongs to, wherever it is now, or nil.
function pedestalMon(ped, st)
  st = st or memoTable(ped)
  local mon = st.mon and getObjectFromGUID(st.mon)
  if mon and mon.hasTag("Pokemon") then return mon end
  return nil
end

-- One face's label (an input box under 50 high hides its text). Object UI: 100 units = 1 world unit, x = x (not
-- mirrored), the UI's +y is the object's +z and -z is up.
local function signLabelXml(ped, side, rotation, z, st)
  local hp, max = st and st.hp, st and st.maxHp
  return string.format([[
<Panel position="0 %d %d" rotation="%s" width="170" height="50" color="#000000C8" active="%s">
  <InputField id="hpIn_%s_%s" onEndEdit="Global/hpEdited" onValueChanged="Global/hpTyped" onMouseEnter="Global/hpEntered"
    onMouseExit="Global/hpLeft" text="%d" rectAlignment="MiddleLeft" offsetXY="9 0" width="84" height="50"
    fontSize="26" textColor="%s" textAlignment="MiddleRight" characterLimit="8"
    colors="#00000000|#FFFFFF22|#FFFFFF33|#00000000"/>
  <Text rectAlignment="MiddleRight" width="85" height="50" fontSize="26" color="#FFFFFF" alignment="MiddleLeft">/%d</Text>
</Panel>
]], math.floor(z * 100 + 0.5), math.floor(-SIGN.y * 100 + 0.5), rotation, hp and "true" or "false", ped.guid, side,
    hp or 0, (hp or 1) > 0 and HP_COLOR or HP_FAINTED, max or 0)
end

-- The phantom: the Pokémon's picture standing on the pedestal, see-through, facing the pedestal's player (seen
-- mirrored from behind, like a standee).
local function phantomXml(name)
  return string.format([[<Image image="%s" position="0 0 %d" rotation="-90 0 0" width="%d" height="%d" color="%s" raycastTarget="false"/>
]], name, math.floor(-PHANTOM.y * 100 + 0.5), PHANTOM.size, PHANTOM.size, PHANTOM.color)
end

-- A phantom picture's asset name, one per picture ("ph_charizard" for figures/charizard.webp). TTS shares object UI
-- asset names between objects: with one name ("phantom") for every pedestal, all the phantoms showed whichever
-- picture was set last (every one at once when the whole team was deployed), and flashed others as they changed.
function phantomName(path)
  local i = 0
  while true do
    local j = path:find("/", i + 1, true)
    if not j then break end
    i = j
  end
  local stem = path:sub(i + 1)
  local dot = stem:find(".", 1, true)
  if dot then stem = stem:sub(1, dot - 1) end
  return "ph_" .. stem
end

-- The bench button: standing beside the sign, facing the pedestal's player.
local function benchButtonXml(ped)
  local s, x, y = BENCH_BUTTON.size, math.floor(BENCH_BUTTON.x * 100 + 0.5), math.floor(-SIGN.y * 100 + 0.5)
  local z = math.floor(-SIGN.face * 100 + 0.5) - 1
  return string.format([[
<Button id="bench_%s" position="%d %d %d" rotation="-90 0 0" width="%d" height="%d" onClick="Global/benchClicked"
  colors="#000000B0|#FFFFFF66|#FFFFFF99|#000000B0"/>
<Image image="bench" position="%d %d %d" rotation="-90 0 0" width="%d" height="%d" raycastTarget="false" color="#FFFFFFE0" preserveAspect="true"/>
]], ped.guid, x, z, y, s, s, x, z - 1, y, s - 10, s - 10)
end

-- A team pedestal's UI: the sign, the phantom while its Pokémon is away, the bench button while its stand holds 9.
function updatePedestal(ped, st, mon, resting, stand)
  if typingOn(ped) then return end   -- (hpEdited refreshes it when the entry ends)
  local hp = mon and hpState(mon)
  if hp and not hp.maxHp then hp = nil end
  local parts = { signLabelXml(ped, "F", "-90 0 0", -SIGN.face, hp), signLabelXml(ped, "B", "90 0 180", SIGN.face, hp) }
  local link, pic = nil, nil
  if mon and resting ~= mon then
    local files = roster[figureState(mon).pokemon] or roster[mon.getName()]
    if files and files.front then
      link, pic = BASE_URL .. files.front, phantomName(files.front)
      parts[#parts + 1] = phantomXml(pic)
    end
  end
  local bench = stand ~= nil and standSlots(stand) == 9 and not st.benched and not sliding[stand.guid]
  if bench then parts[#parts + 1] = benchButtonXml(ped) end
  local ui, xml, assets = pedestalUI[ped.guid] or {}, table.concat(parts), (bench and "bench" or "") .. "|" .. (link or "")
  local fresh = ui.assets ~= assets
  if fresh then
    local list = {}
    if bench then list[#list + 1] = { name = "bench", url = BASE_URL .. PIECE_ICONS.bench } end
    if link then list[#list + 1] = { name = pic, url = link } end
    ped.UI.setCustomAssets(list)
    ui.assets, ui.xml = assets, nil
  end
  if ui.xml ~= xml then
    ped.UI.setXml(xml)
    ui.xml = xml
  end
  pedestalUI[ped.guid] = ui
  if fresh then   -- an image that was still downloading shows blank until the UI is set again
    for _, delay in ipairs({ 1, 3 }) do
      Wait.time(function()
        if ped ~= nil and pedestalUI[ped.guid] == ui and ui.xml == xml and not typingOn(ped) then ped.UI.setXml(xml) end
      end, delay)
    end
  end
end

-- Who belongs to which pedestal, and every team pedestal's sign, phantom and button. A Pokémon resting on a pedestal
-- is that pedestal's (and no other's); a pedestal whose Pokémon is gone is empty again.
function refreshPedestals()
  local peds, mons, stands = {}, {}, teamStands()
  for _, o in ipairs(getAllObjects()) do
    if o.hasTag("Pedestal") then
      if not memoTable(o).spect then peds[#peds + 1] = o end
    elseif o.hasTag("Pokemon") then
      mons[#mons + 1] = o
    end
  end
  local states, rest, dirty = {}, {}, {}
  for i, ped in ipairs(peds) do
    states[i], rest[i] = memoTable(ped), restingOn(ped, mons)
  end
  for i in ipairs(peds) do
    local mon = rest[i]
    if mon and states[i].mon ~= mon.guid then
      for j in ipairs(peds) do
        if j ~= i and states[j].mon == mon.guid then states[j].mon, dirty[j] = nil, true end
      end
      states[i].mon, states[i].benched, dirty[i] = mon.guid, nil, true   -- put back on a sat-out pedestal: it plays again
    end
  end
  for i, ped in ipairs(peds) do
    local st = states[i]
    local mon = pedestalMon(ped, st)
    if st.mon and not mon then st.mon, dirty[i] = nil, true end
    if dirty[i] then ped.memo = JSON.encode(st) end
    local stand
    for _, s in ipairs(stands) do
      if onStandTop(s, ped.getPosition()) then stand = s end
    end
    if stand and rest[i] then restoreCards(rest[i], ped, stand) end
    updatePedestal(ped, st, mon, rest[i], stand)
  end
end

-- A new pedestal (a team stand's with its sign, or a plain one for the spectator stand), locked.
function spawnPedestal(pos, yaw, plain, memo)
  return spawnObjectData({
    data = {
      Name = "Custom_Model", Nickname = "", Tags = { "Pedestal" }, Locked = true, Memo = memo or "",
      Transform = { posX = 0, posY = 0, posZ = 0, rotX = 0, rotY = 0, rotZ = 0, scaleX = 1, scaleY = 1, scaleZ = 1 },
      CustomMesh = { MeshURL = BASE_URL .. (plain and PEDESTAL.plain or PEDESTAL.mesh), DiffuseURL = BASE_URL .. PEDESTAL.tex,
        NormalURL = "", ColliderURL = BASE_URL .. PEDESTAL.collider, Convex = true, MaterialIndex = 3, TypeIndex = 0,
        CastShadows = true },
    },
    position = pos, rotation = { 0, yaw, 0 },
  })
end

local function slotSpot(stand, x)
  return stand.positionToWorld(Vector(x, STAND.pedestal.y, STAND.pedestal.z))
end

-- Cards on a stand's slope in the column around x (the stand's frame), within `half` of it.
function columnCards(stand, x, half)
  local out = {}
  for _, o in ipairs(getAllObjects()) do
    if o.type == "Card" and not o.held_by_color and not flying[o.guid] then
      local lp = stand.positionToLocal(o.getPosition())
      if math.abs(lp.x - x) < half and lp.z < STAND.pedestal.z - 1.2 and lp.z > -STAND_DEPTH - 0.5 and lp.y > -0.5
          and lp.y < STAND.pedestal.y + 1 then
        out[#out + 1] = o
      end
    end
  end
  return out
end

----------------------------------------------------------------------------------------------------
-- The spectator stand (tag "SpectatorStand", props/spectators-v3) at the table's right end, clear of every board
-- (between Yaksha's gift boxes), as tall as the team stands: along its board side the turn track (below), along its
-- middle 6 plain pedestals evenly spaced, each player's 3 on their own half, and beside each (the outer side) its
-- Pokémon's cards, stacked. A team of 9
-- sends 3 there with the bench buttons, each with the cards from its column; a Pokémon put back on its sat-out
-- pedestal plays again (its cards follow). Once 3 have been sent, the stand's other 6 pedestals slide to the usual
-- spacing, taking their Pokémon and cards (an empty pedestal sat out goes with any cards left in its column).
-- Picking a map makes it 9 again just as it was: the 6 slide back to their own slots (each pedestal remembers its
-- slot of the 9, memo "home"), the sat-out pedestals come back where they were, and everyone comes home with their
-- cards, the benched to the slot they left (the Pokémon's memo "home"), so the team's order is as before.
-- The stand, its 6 pedestals and the turn token are part of the saved table, like the team stands and their
-- pedestals: the script doesn't make them (only a team stand's sat-out pedestals, and a new token, on a map pick).
----------------------------------------------------------------------------------------------------
SPECTATORS = { pos = { 37.0, 0.961, 0 }, yaw = 180,
  top = 2.6,
  z = { 12.5, 7.5, 2.5 },    -- seat i: z = -z[i] on the near half, +z[i] on the far half (each player's end first)
  seatX = 0.1, cardX = 2.65, -- across the stand (from its middle, toward the table's end): the pedestals, the card stacks
  cardYaw = 0,                -- the stacked cards lie along the stand, reading from the board side
  -- Every benched Pokémon, whichever player's, looks at the board: a standee looks to its art's left (its base
  -- arrow), which at yaw 0 is -x, toward the board from the table's right end. (Turned like its own team stand,
  -- the far player's looked away from the board.)
  monYaw = 0 }
SLIDE_TIME, SLIDE_FRAMES = 1.0, 60
ARC_TIME, ARC_FRAMES, ARC_PEAK = 1.2, 72, 3.0

function spectatorStand()
  for _, o in ipairs(getAllObjects()) do
    if o.hasTag("SpectatorStand") then return o end
  end
  return nil
end

-- Where a spectator seat's cards stack: beside its pedestal, on the stand's outer side (i = 0 at the bottom).
function seatCardSpot(seat, i)
  local p = seat.getPosition()
  return Vector(p.x + SPECTATORS.cardX - SPECTATORS.seatX, p.y + 0.02 + 0.03 * i, p.z)
end

-- The spectator pedestals on a team stand's half, its player's end first.
function spectatorSeats(stand)
  local near_ = stand.getPosition().z < 0
  local out = {}
  for _, o in ipairs(getAllObjects()) do
    if o.hasTag("Pedestal") and memoTable(o).spect and (o.getPosition().z < 0) == near_ then out[#out + 1] = o end
  end
  table.sort(out, function(a, b) return math.abs(a.getPosition().z) > math.abs(b.getPosition().z) end)
  return out
end

-- Move objects along a stand together over SLIDE_TIME (locked meanwhile), then done(). moves: { { obj, from = Vector,
-- to = Vector } } in the stand's own frame, so they keep up with the stand if it moves meanwhile (a new map
-- stretching the table): with world positions, a slide running then left pedestals out of line.
local function slideAll(stand, moves, done)
  for _, m in ipairs(moves) do
    m.locked = m.obj.getLock()
    m.obj.setLock(true)
  end
  local clock = Time and Time.time and function() return Time.time end
  local k, t0 = 0, clock and clock()
  local function step()
    k = k + 1
    local t = math.min(1, clock and (clock() - t0) / SLIDE_TIME or k / SLIDE_FRAMES)
    local e = t * t * (3 - 2 * t)
    for _, m in ipairs(moves) do
      if m.obj ~= nil and stand ~= nil then m.obj.setPosition(stand.positionToWorld(m.from + (m.to - m.from) * e)) end
    end
    if t < 1 then
      Wait.frames(step, 1)
    else
      for _, m in ipairs(moves) do
        if m.obj ~= nil then
          m.obj.setLock(m.locked)
          if m.obj.type == "Card" then seatSoon(m.obj) end   -- (TTS lets a card slip a little as it's unlocked)
        end
      end
      if done then done() end
    end
  end
  step()
end

-- Fly a Pokémon (or a card) along an arc to dest (locked meanwhile, turned to rot if given), then done(). dest is a
-- position, or a function giving it: asked again every frame, so the flight follows a pedestal that moves meanwhile.
-- A Pokémon a map change froze on the board is unlocked when it lands.
local function arcTo(obj, dest, rot, done)
  local from = obj.getPosition()
  local where = type(dest) == "function" and dest or function() return dest end
  local last = where()
  local function target()
    local ok, v = pcall(where)
    if ok and v then last = v end
    return last
  end
  local peak = ARC_PEAK + 0.1 * math.sqrt((last.x - from.x) ^ 2 + (last.z - from.z) ^ 2)
  local wasLocked = obj.getLock() and not frozen[obj.guid]
  flying[obj.guid] = true
  obj.setLock(true)
  if rot then obj.setRotation(rot) end
  local owner = hiddenOwner(from) or hiddenOwner(last)   -- out of or into a hidden zone: only its owner sees the flight
  if owner then obj.setInvisibleTo(othersThan(owner)) end
  local clock = Time and Time.time and function() return Time.time end
  local k, t0 = 0, clock and clock()
  local function step()
    if obj == nil then return end
    k = k + 1
    local t = math.min(1, clock and (clock() - t0) / ARC_TIME or k / ARC_FRAMES)
    local d = target()
    obj.setPosition({ from.x + (d.x - from.x) * t, from.y + (d.y - from.y) * t + 4 * peak * t * (1 - t),
      from.z + (d.z - from.z) * t })
    if t < 1 then
      Wait.frames(step, 1)
    else
      if owner then obj.setInvisibleTo({}) end
      obj.setLock(wasLocked)
      flying[obj.guid], frozen[obj.guid] = nil, nil
      if done then done() end
    end
  end
  step()
end

-- Each pedestal of a stand with what rides along when it slides (the Pokémon resting on it, the cards in its
-- column), in the stand's frame: the pedestal to exactly its new slot, its riders by the same amount.
local function slideMoves(stand, peds, xs, half)
  local moves = {}
  for i, p in ipairs(peds) do
    local x = xs[i]
    if x then
      local from = stand.positionToLocal(p.obj.getPosition())
      local to = Vector(x, STAND.pedestal.y, STAND.pedestal.z)
      moves[#moves + 1] = { obj = p.obj, from = from, to = to }
      local riders = columnCards(stand, p.x, half)
      riders[#riders + 1] = restingOn(p.obj)
      for _, o in ipairs(riders) do
        local lf = stand.positionToLocal(o.getPosition())
        moves[#moves + 1] = { obj = o, from = lf, to = lf + (to - from) }
      end
    end
  end
  return moves
end

-- A stand's pedestals exactly in their slots, each with the Pokémon resting on it (one knocked out of line goes
-- back). Its team pedestals are the ones on its side of the table, off the spectator stand, sorted along it.
function straightenStand(stand)
  if sliding[stand.guid] then return end
  local xs, near_ = SLOTS[standSlots(stand)], stand.getPosition().z < 0
  local peds = {}
  for _, o in ipairs(getAllObjects()) do
    if o.hasTag("Pedestal") and not memoTable(o).spect and (o.getPosition().z < 0) == near_ then
      local lp = stand.positionToLocal(o.getPosition())
      if math.abs(lp.x) <= STAND.length / 2 + 1 and lp.z > -STAND_DEPTH - 1 and lp.z < 4 then
        peds[#peds + 1] = { obj = o, x = lp.x }
      end
    end
  end
  table.sort(peds, function(a, b) return a.x < b.x end)
  for i, p in ipairs(peds) do
    local best = xs[i]
    if #peds ~= #xs then   -- (not one per slot: each to its nearest)
      best = xs[1]
      for _, x in ipairs(xs) do
        if math.abs(x - p.x) < math.abs(best - p.x) then best = x end
      end
    end
    if best then
      local want = slotSpot(stand, best)
      local d = want - p.obj.getPosition()
      if math.abs(d.x) + math.abs(d.y) + math.abs(d.z) > 0.01 then
        local mon = restingOn(p.obj)
        p.obj.setPosition(want)
        if mon and not mon.getLock() then
          local q = mon.getPosition()
          mon.setPosition({ q.x + d.x, q.y + d.y, q.z + d.z })
        end
      end
    end
  end
end

-- A slide has ended: a reset asked for meanwhile (a map picked) runs now.
local function afterSlide(stand)
  if pendingReset[stand.guid] then
    pendingReset[stand.guid] = nil
    expandStand(stand, function() returnTeam(stand) end)
  end
end

-- Which slot (1-9) of a stand's 9 a pedestal stands in (the nearest).
function slotIndex(stand, ped)
  local x = stand.positionToLocal(ped.getPosition()).x
  local best, bd = 1, nil
  for i, sx in ipairs(SLOTS[9]) do
    if not bd or math.abs(sx - x) < bd then best, bd = i, math.abs(sx - x) end
  end
  return best
end

function benchedCount(stand)
  local n = 0
  for _, p in ipairs(standPedestals(stand)) do
    if memoTable(p.obj).benched then n = n + 1 end
  end
  return n
end

-- Once 3 of a team of 9 are sat out: their pedestals and cards go, the other 6 slide to the usual spacing.
function compactStand(stand)
  if sliding[stand.guid] or standSlots(stand) ~= 9 then return false end
  local peds, keep, out = standPedestals(stand), {}, {}
  for _, p in ipairs(peds) do
    if memoTable(p.obj).benched then out[#out + 1] = p else keep[#keep + 1] = p end
  end
  if #out < BENCH_SIZE or #keep ~= #SLOTS[6] then return false end
  local half = (SLOTS[9][2] - SLOTS[9][1]) / 2
  for _, p in ipairs(keep) do   -- each remembers its slot of the 9, to go back to it
    local ps = memoTable(p.obj)
    ps.home = slotIndex(stand, p.obj)
    p.obj.memo = JSON.encode(ps)
  end
  for _, p in ipairs(out) do
    for _, c in ipairs(columnCards(stand, p.x, half)) do c.destruct() end
    p.obj.destruct()
  end
  local st = memoTable(stand)
  st.slots = 6
  stand.memo = JSON.encode(st)
  sliding[stand.guid] = true
  refreshPedestals()   -- the bench buttons go
  slideAll(stand, slideMoves(stand, keep, SLOTS[6], half), function()
    stand.setSnapPoints(standSnapPoints(6))
    sliding[stand.guid] = nil
    refreshPedestals()
    afterSlide(stand)
  end)
  return true
end

-- Send a pedestal's Pokémon to its player's half of the spectator stand (an empty pedestal is just sat out).
function benchFrom(ped)
  local stand = ped and pedestalStand(ped)
  if not stand or standSlots(stand) ~= 9 or sliding[stand.guid] then return false end
  local st = memoTable(ped)
  if st.benched then return false end
  local mon = pedestalMon(ped, st) or restingOn(ped)
  local seat
  if mon then
    for _, s in ipairs(spectatorSeats(stand)) do
      if not seat and not seatTaken[s.guid] and not restingOn(s) then seat = s end
    end
    if not seat then return false end
  end
  st.benched, st.mon = true, nil
  ped.memo = JSON.encode(st)
  local function after()
    if benchedCount(stand) >= BENCH_SIZE then compactStand(stand) else refreshPedestals() end
  end
  if mon then
    seatTaken[seat.guid] = true
    local x = stand.positionToLocal(ped.getPosition()).x
    local cards = columnCards(stand, x, (SLOTS[9][2] - SLOTS[9][1]) / 2)
    table.sort(cards, function(a, b) return stand.positionToLocal(a.getPosition()).y < stand.positionToLocal(b.getPosition()).y end)
    local fst, guids = figureState(mon), {}
    for i, c in ipairs(cards) do   -- the bottom row's card at the bottom of the stack, the item on top
      guids[i] = c.guid
      arcTo(c, seatCardSpot(seat, i - 1), { 0, SPECTATORS.cardYaw, 0 })
    end
    fst.cards = #guids > 0 and guids or nil
    fst.home, fst.seat = slotIndex(stand, ped), seat.guid
    mon.memo = JSON.encode(fst)
    arcTo(mon, seat.getPosition() + Vector(0, PEDESTAL_TOP + 0.02, 0), { 0, SPECTATORS.monYaw + FRONT_YAW, 0 }, function()
      seatTaken[seat.guid] = nil
      after()
    end)
    refreshPedestals()
  else
    after()
  end
  return true
end

-- A pedestal's bench button: its id is "bench_<pedestal guid>".
function benchClicked(_, _, id)
  local ped = getObjectFromGUID(tostring(id or ""):sub(7))
  if ped then benchFrom(ped) end
end

-- A stand back to 9 pedestals (sliding its 6 along and adding 3), then done(); with 9 already, nobody is sat out.
function expandStand(stand, done)
  if sliding[stand.guid] then return false end
  straightenStand(stand)
  local peds = standPedestals(stand)
  if standSlots(stand) == 9 then
    for _, p in ipairs(peds) do
      local ps = memoTable(p.obj)
      if ps.benched then
        ps.benched = nil
        p.obj.memo = JSON.encode(ps)
      end
    end
    if done then done() end
    return true
  end
  local st = memoTable(stand)
  st.slots = 9
  stand.memo = JSON.encode(st)
  local homes, used, xs = {}, {}, {}
  for i, p in ipairs(peds) do
    local h = memoTable(p.obj).home
    if h and SLOTS[9][h] and not used[h] then homes[i], used[h] = h, true end
  end
  local nextSlot = 1
  for i in ipairs(peds) do   -- (a pedestal that doesn't know its slot: the first free one)
    if not homes[i] then
      while used[nextSlot] do nextSlot = nextSlot + 1 end
      homes[i], used[nextSlot] = nextSlot, true
    end
    xs[i] = SLOTS[9][homes[i]]
  end
  sliding[stand.guid] = true
  slideAll(stand, slideMoves(stand, peds, xs, (SLOTS[6][2] - SLOTS[6][1]) / 2), function()
    for i, x in ipairs(SLOTS[9]) do
      if not used[i] then spawnPedestal(slotSpot(stand, x), stand.getRotation().y) end
    end
    for _, p in ipairs(peds) do
      local ps = memoTable(p.obj)
      if ps.home then
        ps.home = nil
        p.obj.memo = JSON.encode(ps)
      end
    end
    stand.setSnapPoints(standSnapPoints(9))
    sliding[stand.guid] = nil
    refreshPedestals()
    if done then done() end
    afterSlide(stand)
  end)
  return true
end

-- The play area between the stands, right of the pillars: where the board is. (The spectator stand is in it too: what
-- rests on its pedestals isn't on the board.)
BOARD_AREA = { xMin = -32, xMax = 44 }

-- Is this Pokémon on the board: in the play area, resting on no pedestal, not in a hand or flying?
local function onBoard(o, peds)
  if o.held_by_color or flying[o.guid] then return false end
  local p, edge = o.getPosition(), 26.4
  for _, s in ipairs(teamStands()) do edge = math.min(edge, math.abs(s.getPosition().z)) end
  if math.abs(p.z) >= edge or p.x <= BOARD_AREA.xMin or p.x >= BOARD_AREA.xMax then return false end
  for _, ped in ipairs(peds) do
    if restingOn(ped, { o }) then return false end
  end
  return true
end

-- A map change: every Pokémon on the board is locked where it is before the board goes (the new one takes a moment
-- to load, and its ground may be higher or lower), until it flies home. Any not sent home within a few seconds is
-- let go again.
function freezeBoardPokemon()
  local peds, token = piecesTagged("Pedestal"), {}
  for _, o in ipairs(getAllObjects()) do
    if o.hasTag("Pokemon") and not o.getLock() and onBoard(o, peds) then
      frozen[o.guid] = token
      o.setLock(true)
    end
  end
  Wait.time(function()
    for guid, t in pairs(frozen) do
      if t == token and not flying[guid] then
        frozen[guid] = nil
        local o = getObjectFromGUID(guid)
        if o then o.setLock(false) end
      end
    end
  end, 8)
end

-- A stand's side's Pokémon on the board that belong to no pedestal (its owner's side, or for one without an owner,
-- the half of the table it's on).
local function strayPokemon(stand)
  local peds, linked, out = piecesTagged("Pedestal"), {}, {}
  for _, ped in ipairs(peds) do
    local g = memoTable(ped).mon
    if g then linked[g] = true end
  end
  local near_ = stand.getPosition().z < 0
  for _, o in ipairs(getAllObjects()) do
    if o.hasTag("Pokemon") and not linked[o.guid] and onBoard(o, peds) then
      local owner = memoTable(o).owner
      local side = owner and SEAT_SIDE[owner]
      local south = side and side == "south" or (not side and o.getPosition().z < 0)
      if south == near_ then out[#out + 1] = o end
    end
  end
  return out
end

-- Is this (a card, or the deck a pile became) in a pile by one of these spectator seats?
local function inPile(o, seats)
  local p = o.getPosition()
  for _, s in ipairs(seats) do
    local spot = seatCardSpot(s, 0)
    if near(p, spot, 1.2) and math.abs(p.y - spot.y) < 1.5 then return true end
  end
  return false
end

-- Take these cards (guids) out of a deck, each to done(card). When one card is left, TTS lets it out as a card of
-- its own (the deck's remainder) and the deck goes.
local function takeFromDeck(deck, guids, done)
  for _, g in ipairs(guids) do
    if deck == nil then return end
    local rem = deck.remainder
    if rem ~= nil then
      if rem.guid == g then done(rem) end
      return
    end
    local p = deck.getPosition()
    deck.takeObject({ guid = g, position = { p.x, p.y + 1, p.z }, smooth = false, callback_function = done })
  end
end

-- Everyone back to a stand: each Pokémon to its own pedestal; the ones on its player's half of the spectator stand
-- to the slot they left (or, if that's taken, the first free one), their cards flying with them; and any other
-- Pokémon of that side on the board (one whose pedestal is gone) to the first free pedestal, or past the stand's
-- end if none is free. Every flight aims at its pedestal as it is now, so a stand moved meanwhile still gets them.
function returnTeam(stand)
  local rot = { 0, stand.getRotation().y + FRONT_YAW, 0 }
  local function fly(mon, ped)
    bound[ped.guid] = mon.guid
    arcTo(mon, function() return ped.getPosition() + Vector(0, PEDESTAL_TOP + 0.02, 0) end, rot, function()
      if bound[ped.guid] == mon.guid then bound[ped.guid] = nil end
      refreshPedestals()
    end)
  end
  local free = {}
  for _, p in ipairs(standPedestals(stand)) do
    local st = memoTable(p.obj)
    local mon, resting = pedestalMon(p.obj, st), restingOn(p.obj)
    if mon and resting ~= mon and not flying[mon.guid] then
      fly(mon, p.obj)
    elseif not mon and not resting and not bound[p.obj.guid] then
      free[#free + 1] = p.obj
    end
  end
  local taken = {}
  local function take(home)   -- a free pedestal: the one in slot `home` if that's free, else the first
    local to = nil
    for _, f in ipairs(free) do
      if not to and not taken[f.guid] and home and slotIndex(stand, f) == home then to = f end
    end
    for _, f in ipairs(free) do
      if not to and not taken[f.guid] then to = f end
    end
    if to then taken[to.guid] = true end
    return to
  end
  for _, seat in ipairs(spectatorSeats(stand)) do
    local mon = restingOn(seat)
    if mon then
      local to = take(memoTable(mon).home)
      if to then
        restoreCards(mon, to, stand)   -- its cards fly with it
        fly(mon, to)
      end
    end
  end
  for _, mon in ipairs(strayPokemon(stand)) do
    local to = take(nil)
    if to then
      fly(mon, to)
    else
      arcTo(mon, stand.positionToWorld(Vector(STAND.length / 2 + 3, 3, -5)), rot)
    end
  end
end

-- A benched Pokémon back on a team pedestal (put there, or flying there): the cards still in its pile by its seat
-- fly to that pedestal's column, each to its own row (following the pedestal if it moves). TTS merges a pile into a
-- deck as its cards settle on each other: they're taken out of it. A card a player has taken from the pile since
-- stays where they put it.
function restoreCards(mon, ped, stand)
  local st = memoTable(mon)
  if type(st.cards) ~= "table" and not st.home and not st.seat then return end
  local wanted, order = {}, type(st.cards) == "table" and st.cards or {}
  for _, g in ipairs(order) do wanted[g] = true end
  local seat = st.seat and getObjectFromGUID(st.seat)
  local seats = seat and { seat } or spectatorSeats(stand)   -- (its seat is gone: its side's seats)
  st.cards, st.home, st.seat = nil, nil, nil
  mon.memo = JSON.encode(st)
  local rot = cardRotation(stand)
  local function home(c)
    local kind = nil
    for _, k in ipairs(CARD_KINDS) do
      if c.hasTag(CATALOGS[k].tag) then kind = k end
    end
    if kind then
      arcTo(c, function()
        return stand.positionToWorld(seatLocal(stand.positionToLocal(ped.getPosition()).x, kind))
      end, rot, function() seatSoon(c) end)
    end
  end
  for _, g in ipairs(order) do
    local c = getObjectFromGUID(g)
    if c and c.type == "Card" and not c.held_by_color and inPile(c, seats) then home(c) end
  end
  for _, deck in ipairs(getAllObjects()) do
    if deck.type == "Deck" and not deck.held_by_color and inPile(deck, seats) then
      local inside = {}
      for _, e in ipairs(deck.getObjects() or {}) do
        if wanted[e.guid] then inside[#inside + 1] = e.guid end
      end
      if #inside > 0 then takeFromDeck(deck, inside, home) end
    end
  end
end

-- A new map: both stands back to 9 with their whole teams. A stand still sliding (a bench, or the last map change)
-- does it as soon as the slide ends.
function resetStands()
  for _, stand in ipairs(teamStands()) do
    if sliding[stand.guid] then
      pendingReset[stand.guid] = true
    else
      expandStand(stand, function() returnTeam(stand) end)
    end
  end
end

----------------------------------------------------------------------------------------------------
-- The turn track along the spectator stand's board side: slots 1-15 (1 at the far end: the left, seen from the
-- board), the arena's last turn in gold (object UI over its slot, its number on it; the stand's memo keeps the
-- arena's turn count),
-- and a token (tag "TurnToken", a Poké Ball, its white half toward the board) that snaps to the slots. A new map
-- tints its last turn and puts the token back on 1.
----------------------------------------------------------------------------------------------------
TURN_TRACK = { x = 2.7, slot = 2.0, turns = 15,   -- the slots in the stand's own frame: across at x, 1 at -z
  token = "props/turntoken-v2.obj", tokenTex = "props/turntoken-v2.jpg",
  gold = "#E8C462", goldSize = 156, ink = "#3A2212" }   -- the last turn's slot: gold, its size (UI units), the number's colour

-- A slot's middle along the stand (its own frame).
local function slotZ(i)
  return (2 * i - TURN_TRACK.turns - 1) * TURN_TRACK.slot / 2
end

-- The arena's last turn (the stand's memo's turn count) in gold: a gold square over its slot with its number, turned
-- to read from the board side like the slots' own numbers.
function showLastTurn(stand)
  local n = math.max(1, math.min(TURN_TRACK.turns, math.floor(memoTable(stand).turns or 10)))
  stand.UI.setXml(string.format([[<Panel position="%d %d %d" width="%d" height="%d" color="%s" raycastTarget="false">
  <Text rotation="0 0 90" fontSize="100" fontStyle="Bold" color="%s">%d</Text>
</Panel>]], math.floor(TURN_TRACK.x * 100 + 0.5), math.floor(slotZ(n) * 100 + 0.5),
    math.floor(-(SPECTATORS.top + 0.01) * 100 + 0.5), TURN_TRACK.goldSize, TURN_TRACK.goldSize, TURN_TRACK.gold, TURN_TRACK.ink, n))
end

-- Where the token sits on turn 1 (in the world: the stand is turned round).
local function firstTurnSpot()
  local c, k = SPECTATORS.pos, SPECTATORS.yaw == 180 and -1 or 1
  return Vector(c[1] + k * TURN_TRACK.x, c[2] + SPECTATORS.top + 0.1, c[3] + k * slotZ(1))
end

local function spawnToken()
  spawnObjectData({
    data = {
      Name = "Custom_Model", Nickname = "Turn", Tags = { "TurnToken" },
      Transform = { posX = 0, posY = 0, posZ = 0, rotX = 0, rotY = 0, rotZ = 0, scaleX = 1, scaleY = 1, scaleZ = 1 },
      CustomMesh = { MeshURL = BASE_URL .. TURN_TRACK.token, DiffuseURL = BASE_URL .. TURN_TRACK.tokenTex, NormalURL = "",
        ColliderURL = BASE_URL .. TURN_TRACK.token, Convex = true, MaterialIndex = 3, TypeIndex = 0, CastShadows = true },
    },
    position = firstTurnSpot(), rotation = { 0, 0, 0 },
  })
end

-- A new map: its last turn in gold, the token back on 1 (a new one if it's gone).
function setTurnTrack(turns)
  local stand = spectatorStand()
  if stand then
    local st = memoTable(stand)
    st.turns = turns or 10
    stand.memo = JSON.encode(st)
    showLastTurn(stand)
  end
  local token
  for _, o in ipairs(getAllObjects()) do
    if o.hasTag("TurnToken") then
      if token then o.destruct() else token = o end
    end
  end
  if token then
    token.setPosition(firstTurnSpot())
    token.setRotation({ 0, 0, 0 })
  else
    spawnToken()
  end
end

-- Pokémon put down, picked up or removed: the signs, zones and flags follow (after it has settled or left).
function onObjectDrop(color, obj)
  if obj.hasTag("Pokemon") then
    claimPokemon(obj, color)
    Wait.time(refreshPedestals, 0.5)
    Wait.time(refreshZones, 0.5)
    Wait.time(function() flagTaken(obj) end, 0.5)
  elseif obj.type == "Card" then
    seatSoon(obj, 0.4)   -- dropped in a stand's slot: set square into it
  end
end

function onObjectDestroy(obj)
  if obj.hasTag("Pokemon") then
    Wait.frames(refreshPedestals, 2)
    Wait.frames(refreshZones, 2)
  end
end

-- What a typed entry makes the HP: "120" sets it, "-35" / "+20" change it; nil if it isn't a number.
function parseHp(text, current, max)
  local s = (text or ""):gsub("%s", ""):gsub("/.*$", "")
  local sign, n = s:match("^([%+%-]?)(%d+)$")
  if not n then return nil end
  local v = tonumber(n)
  if sign == "-" then v = current - v elseif sign == "+" then v = current + v end
  return math.max(0, math.min(max, v))
end

-- The pointer came over a sign's box, or a key was typed in it: the sign is left as it is (typingOn) until the
-- pointer leaves without a key having been typed, or the entry ends.
function hpEntered(player, value, id)
  local guid = id:match("^hpIn_(%w+)_%a$")
  if guid and not (hpTyping[guid] and hpTyping[guid].key) then hpTyping[guid] = { t = hpClock() } end
end

function hpTyped(player, value, id)
  local guid = id:match("^hpIn_(%w+)_%a$")
  if guid then hpTyping[guid] = { t = hpClock(), key = true, late = hpTyping[guid] and hpTyping[guid].late } end
end

function hpLeft(player, value, id)
  local guid = id:match("^hpIn_(%w+)_%a$")
  local s = guid and hpTyping[guid]
  if not s or s.key then return end   -- (someone typing keeps their box wherever the pointer goes)
  hpTyping[guid] = nil
  if s.late then   -- its sign was held back meanwhile: set now
    if pedestalUI[guid] then pedestalUI[guid].xml = nil end
    refreshPedestals()
  end
end

-- A sign's number was edited ("hpIn_<pedestal guid>_<side>"): change the HP of that pedestal's Pokémon.
function hpEdited(player, value, id)
  local guid = id:match("^hpIn_(%w+)_%a$")
  local ped = guid and getObjectFromGUID(guid)
  if not ped then return end
  local mon = pedestalMon(ped)
  if mon then
    local st = hpState(mon)
    if st.maxHp then
      local old = st.hp
      local new = parseHp(value, old, st.maxHp)
      if new and new ~= old then
        st.hp = new
        mon.memo = JSON.encode(st)
      end
    end
  end
  hpTyping[ped.guid] = nil
  -- the sign is set again: it shows the result, or puts back the number if the entry wasn't one. Only its XML is
  -- forgotten: forgetting its pictures too had the sign set twice more over the next 3 seconds (updatePedestal),
  -- which cut short a second entry typed straight after the first.
  if pedestalUI[ped.guid] then pedestalUI[ped.guid].xml = nil end
  refreshPedestals()
  refreshZones()               -- a fainted Pokémon no longer holds a zone
end

----------------------------------------------------------------------------------------------------
-- Paste list (in the Pokéball's panel, below the search): a pasted team list fills the player's stand: row i's
-- Pokémon on pedestal i, its item, warrior skill and ability cards in column i (from the player's left). The sheet's
-- TTS list cell gives one ("TTS Export", then "Pokémon | Item | Ability | Warrior Skill" a row, "-" for an empty
-- slot); a copied range of the sheet (tab-separated, any column order) and a typed list work too: each name is looked
-- up in the roster and the three card lists (they share no names), its column only breaking a tie. A line with no
-- separator that isn't a Pokémon is a title and is skipped. The panel shows what it read, names it doesn't know in red.
-- Spawn doesn't clear first: what's there stays, and new things may land on it. Clear takes away everything of the
-- player's side: their Pokémon wherever they are, the cards on their stand and their half of the
-- spectator stand (and cards spawned for them anywhere), and their stand goes back to 9 empty pedestals.
----------------------------------------------------------------------------------------------------
PASTE_FIELDS = { "dex", "items", "abilities", "skills" }   -- a row's columns: Pokémon | Item | Ability | Warrior Skill
PASTE_INPUT_H = 110      -- the text box's height
PASTE_ROW_H = 40         -- a preview row (the Pokémon, its cards below) with the gap after it
PASTE_EXTRA = PASTE_INPUT_H + 4 + 34 + 4 + 8   -- what it adds to the Pokéball's panel with no rows: box, buttons
-- (and a little spare: the layout squeezes every row a few pixels if it's exactly full, and TTS then cuts off a
-- row's second line)
PASTE_BAD = "#FF6B6B"    -- a name that's in none of the lists
-- What the empty box shows: what it is for, then a team as it should be written (real names, short enough for a line)
PASTE_HINT = "Paste a team list...\ne.g.,\nGengar | Focus Sash | Levitate | Adrenaline\n"
  .. "Garchomp | Rocky Helmet | Parry | -\nBlastoise | - | Torrent | Faith"
pastes = {}              -- [colour] = the rows that player's pasted text reads as
dexShown = {}            -- [colour] = how many search results that player's Pokéball panel shows

-- The paste list's height in player c's Pokéball panel: the box, the buttons and a row for each Pokémon read.
function pasteHeight(c)
  return PASTE_EXTRA + math.min(#((c and pastes[c]) or {}), #SLOTS[9]) * PASTE_ROW_H
end

-- Its part of the panel: the text box, a preview row for each Pokémon read, then Spawn and Clear at the bottom.
-- The text box sits in a frame of its own: on its own in the layout, TTS sizes a text box to the text in it, so a
-- long list grew the box and squeezed the buttons and rows below it. The buttons and rows have a minimum height,
-- and a row's text may overflow its box (it never squeezes to one line).
function pasteBody(c)
  local parts = {
    string.format('<Panel preferredHeight="%d" minHeight="%d" flexibleHeight="0">'
      .. '<InputField id="pasteIn_%s" onValueChanged="pasteChanged" lineType="MultiLineNewline" width="100%%" height="100%%" '
      .. 'fontSize="13" characterLimit="0" placeholder="%s" textColor="%s" colors="%s" '
      .. 'selectionColor="#8DB8F766"/></Panel>', PASTE_INPUT_H, PASTE_INPUT_H, c,
      (xmlText(PASTE_HINT):gsub("\n", "&#xA;")), BOX_TEXT, BOX_COLORS),
  }
  for i = 1, #SLOTS[9] do
    parts[#parts + 1] = string.format('<Text id="pasteRow_%s_%d" active="false" preferredHeight="%d" minHeight="%d" '
      .. 'flexibleHeight="0" fontSize="13" color="#DCE1E5" alignment="UpperLeft" verticalOverflow="Overflow"> </Text>',
      c, i, PASTE_ROW_H - 4, PASTE_ROW_H - 4)
  end
  parts[#parts + 1] = string.format('<HorizontalLayout preferredHeight="34" minHeight="34" flexibleHeight="0" spacing="6">'
    .. '<Button id="pasteSpawn_%s" onClick="pasteSpawn" text="Spawn" fontSize="15" fontStyle="Bold" textColor="%s" '
    .. 'colors="#8DB8F7|#A6C8FA|#6FA3F0|#8DB8F7"/>'
    .. '<Button id="pasteClear_%s" onClick="pasteClear" text="Clear" fontSize="15" textColor="%s" colors="%s"/>'
    .. '</HorizontalLayout>', c, ROW_LIT_TEXT, c, ROW_TEXT, ROW_COLORS)
  return table.concat(parts, "\n  ")
end

-- Pasted text is read with plain find/sub/byte only: TTS's Lua (MoonSharp) fails "pattern too complex" on Lua
-- patterns over text this long (a whole team list from the sheet did).
local function isSpace(b) return b == 32 or (b >= 9 and b <= 13) end

local function trimmed(s)
  local i, j = 1, #s
  while i <= j and isSpace(s:byte(i)) do i = i + 1 end
  while j >= i and isSpace(s:byte(j)) do j = j - 1 end
  return s:sub(i, j)
end

-- One row's fields (a line split at "|" or tabs) -> { dex =, items =, skills =, abilities = (names as the lists spell
-- them), bad = { { text =, pos = its column's kind } } }, or nil if the line is empty. Names only one list knows go
-- first; a name more than one knows goes to its own column's list if that's free.
function parseTeamRow(fields)
  local row, bad, entries = {}, {}, {}
  for i, f in ipairs(fields) do
    local s = trimmed(f)
    local key = norm(s)
    if key ~= "" then   -- (an empty cell, or "-": nothing in that slot)
      local hits = {}
      for _, kind in ipairs(PASTE_FIELDS) do
        local name = (catalog[kind].lookup or {})[key]
        if name then hits[#hits + 1] = { kind = kind, name = name } end
      end
      entries[#entries + 1] = { text = s, pos = PASTE_FIELDS[i], hits = hits, done = false }
    end
  end
  if #entries == 0 then return nil end
  for pass = 1, 2 do
    for _, e in ipairs(entries) do
      if not e.done and (pass == 2 or #e.hits == 1) then
        e.done = true
        local pick = nil
        for _, h in ipairs(e.hits) do
          if not row[h.kind] and (not pick or h.kind == e.pos) then pick = h end
        end
        if pick then row[pick.kind] = pick.name else bad[#bad + 1] = { text = e.text, pos = e.pos } end
      end
    end
  end
  row.bad = bad
  return row
end

-- A pasted list -> its rows, in order (only the first 9 fit a stand).
function parseTeamList(text)
  text = trimmed(table.concat(splitPlain(tostring(text or ""), "\r"), ""))   -- (Windows line ends: \r\n)
  if #text >= 2 and text:sub(1, 1) == '"' and text:sub(-1) == '"' then
    -- a cell copied from the sheet comes in quotes, its own quotes doubled
    text = table.concat(splitPlain(text:sub(2, -2), '""'), '"')
  end
  local rows = {}
  for _, line in ipairs(splitPlain(text, "\n")) do
    local sep = (line:find("|", 1, true) and "|") or (line:find("\t", 1, true) and "\t") or nil
    local row = parseTeamRow(sep and splitPlain(line, sep) or { line })
    if row and not sep and not row.dex and #row.bad > 0 then row = nil end   -- a title ("TTS Export")
    if row then rows[#rows + 1] = row end
  end
  return rows
end

-- A preview row: "3   Tyranitar" over its cards; names none of the lists know in red with a "?". TTS keeps a Text's
-- value inside the panel's XML and parses it again whenever the UI is rebuilt, so the row must stay valid XML: TTS's
-- own <textcolor> tag (Unity's <color=#...> broke every later rebuild), and no < > & from what was typed.
function pasteRowText(i, row)
  local function red(s)
    return '<textcolor color="' .. PASTE_BAD .. '">' .. s:gsub("[<>&]", "") .. "?</textcolor>"
  end
  local head, cards = row.dex and ("<b>" .. row.dex .. "</b>") or nil, {}
  for _, kind in ipairs(CARD_KINDS) do
    if row[kind] then cards[#cards + 1] = row[kind] end
  end
  for _, b in ipairs(row.bad) do
    if not head and b.pos == "dex" then head = red(b.text) else cards[#cards + 1] = red(b.text) end
  end
  return i .. "   " .. (head or "-") .. "\n       " .. (#cards > 0 and table.concat(cards, "  ·  ") or "-")
end

function showPaste(c)
  local rows = pastes[c] or {}
  local n = math.min(#rows, #SLOTS[9])
  for i = 1, #SLOTS[9] do
    local id = "pasteRow_" .. c .. "_" .. i
    UI.setValue(id, i <= n and pasteRowText(i, rows[i]) or " ")   -- (a hidden row keeps nothing old in the XML)
    UI.setAttribute(id, "active", i <= n and "true" or "false")
  end
  UI.setAttribute("dex_" .. c, "height", panelHeight("dex", dexShown[c] or 0, c))
end

function pasteChanged(player, value)
  pastes[player.color] = parseTeamList(value)
  showPaste(player.color)
end

-- The rows on a player's stand: back to 9 pedestals first (nobody sat out), then each row's Pokémon and cards in
-- its slot, whatever is there already.
function spawnTeam(color, rows)
  local stand = standFor(color)
  if not stand or sliding[stand.guid] or not rows or #rows == 0 then return false end
  return expandStand(stand, function()
    for i, x in ipairs(SLOTS[9]) do
      local row = rows[i]
      if row then
        if row.dex then
          spawnPokemon(row.dex, color, { spot = slotSpot(stand, x) + Vector(0, PEDESTAL_TOP, 0), stand = stand })
        end
        for _, kind in ipairs(CARD_KINDS) do
          if row[kind] then
            local c = STAND.cards[kind]
            spawnCard(kind, row[kind], color, { spot = stand.positionToWorld(Vector(x, c.y, c.z)), stand = stand })
          end
        end
      end
    end
  end)
end

function pasteSpawn(player)
  spawnTeam(player.color, pastes[player.color])
end

-- Is this (a card or a stack of them) on a stand's card slope?
local function onSlope(stand, o)
  local lp = stand.positionToLocal(o.getPosition())
  return math.abs(lp.x) <= STAND.length / 2 + 1 and lp.z < STAND.pedestal.z - 1.2 and lp.z > -STAND_DEPTH - 0.5
    and lp.y > -0.5 and lp.y < STAND.pedestal.y + 1
end

-- Everything of a player's side off the table: their Pokémon (wherever they are, and any without an owner on their
-- pedestals or spectator seats), the cards on their stand and their half of the spectator stand, and cards spawned
-- for their side anywhere. Their stand goes back to 9 empty pedestals.
function clearTeam(color)
  local side, stand = SEAT_SIDE[color], standFor(color)
  if not side or not stand or sliding[stand.guid] then return false end
  local seats = spectatorSeats(stand)
  local resting = {}
  for _, p in ipairs(standPedestals(stand)) do
    local m = restingOn(p.obj)
    if m then resting[m.guid] = true end
  end
  for _, s in ipairs(seats) do
    local m = restingOn(s)
    if m then resting[m.guid] = true end
  end
  local function ours(owner) return owner ~= nil and SEAT_SIDE[owner] == side end
  local function bySeat(o)
    local p = o.getPosition()
    for _, s in ipairs(seats) do
      local spot = seatCardSpot(s, 0)
      if near(p, spot, 1.2) and math.abs(p.y - spot.y) < 1.5 then return true end
    end
    return false
  end
  local gone = {}
  for _, o in ipairs(getAllObjects()) do
    if o.hasTag("Pokemon") then
      local owner = memoTable(o).owner
      if ours(owner) or (owner == nil and resting[o.guid]) then gone[#gone + 1] = o end
    elseif o.type == "Card" or o.type == "Deck" then
      if onSlope(stand, o) or bySeat(o) or (o.type == "Card" and ours(memoTable(o).owner)) then gone[#gone + 1] = o end
    end
  end
  for _, o in ipairs(gone) do
    flying[o.guid] = nil
    o.destruct()
  end
  Wait.frames(function()   -- once they're gone (TTS removes them at the end of the frame)
    expandStand(stand, function()
      refreshPedestals()
      refreshZones()
    end)
  end, 2)
  return true
end

-- Clear: everything of the player's side goes, at once.
function pasteClear(player)
  clearTeam(player.color)
end

----------------------------------------------------------------------------------------------------
-- Card seats: a card in a stand's slot rests in one exact spot (seatLocal), square to the slope. A card moved there
-- by the script (a flight or a slide: TTS lets it slip a little when it's unlocked again) or dropped there by a
-- player is set into that spot once it's down, in the column and row it's nearest.
----------------------------------------------------------------------------------------------------
-- The stand, column and row a card lies in (its nearest), or nil.
function cardSlot(card)
  for _, stand in ipairs(teamStands()) do
    if onSlope(stand, card) then
      local lp = stand.positionToLocal(card.getPosition())
      local x, kind = nil, nil
      for _, sx in ipairs(SLOTS[standSlots(stand)]) do
        if math.abs(sx - lp.x) < 1.6 then x = sx end
      end
      for _, k in ipairs(CARD_KINDS) do
        if math.abs(STAND.cards[k].z - lp.z) < 1.2 then kind = k end
      end
      if x and kind then return stand, x, kind end
    end
  end
  return nil
end

function seatCard(card)
  if card == nil or card.type ~= "Card" or card.held_by_color or flying[card.guid] or card.getLock() then return end
  local stand, x, kind = cardSlot(card)
  if not stand or sliding[stand.guid] then return end
  card.setRotation(cardRotation(stand))
  card.setPosition(stand.positionToWorld(seatLocal(x, kind)))
end

function seatSoon(card, delay)
  Wait.time(function() seatCard(card) end, delay or 0.5)
end

----------------------------------------------------------------------------------------------------
-- Overlays on the board's tiles: weather and terrain, and the tiles a Pokémon's attack reaches.
-- Everything is drawn with vector lines on the board itself (a line as thick as it is long is a flat see-through
-- square, at its tile's own height): nothing to bump into, the board keeps them when the game is saved, and they go
-- with the board when another map is picked. The arena's tiles come from the index ("grid": tools/build_arena_index.py).
--
-- Weather and terrain: a tile holds one of each (the rules), each a tint in its type's colour; a tile with both is
-- striped in the two. Set by hand from the toolbar's weather panel: pick one and how far it reaches, then left-click
-- a tile or a Pokémon (its tile). It spreads tile to tile through the sides, at most one level up or down a step,
-- never through a wall or over a gap, so weather set in a pit stays there unless stairs lead out. What's set is
-- kept in the board's memo: { weather = "..s.", terrain = "..g." }, a letter per tile, row by row from the far side.
-- Weather belongs to the place, not to what stands there (the user's rule): the pieces that carry a standing spot
-- (boardSurfaces) only decide where it can be and how high it is drawn. A bridge's tiles count only while it is up,
-- so weather crosses it then and no other time; a floating platform counts only at the stop it is at, and leaves
-- its weather behind when it glides off (shown again whenever something stands there); a gear turning, the river
-- filling or draining, change only the height it is drawn at; a closed gate or blocker is a wall.
--
-- Attack tiles: the target on a Pokémon's base, left of its arrow (or its right-click menu) shows the tiles its attack
-- reaches from where it stands and the way it faces (its base's arrow, to the nearest quarter turn), in the colours
-- of the sheet's move grid: attack, move, push, optional attack, optional move. They follow the Pokémon as it is
-- carried and turned. The figure's memo keeps `attack = true` while they show.
----------------------------------------------------------------------------------------------------
WEATHERS = {
  { key = "sun", label = "Sun", type = "Fire", layer = "weather", char = "s" },
  { key = "rain", label = "Rain", type = "Water", layer = "weather", char = "r" },
  { key = "snow", label = "Snow", type = "Ice", layer = "weather", char = "n" },
  { key = "sand", label = "Sandstorm", type = "Rock", layer = "weather", char = "d" },
  { key = "electric", label = "Electric terrain", type = "Electric", layer = "terrain", char = "e" },
  { key = "grassy", label = "Grassy terrain", type = "Grass", layer = "terrain", char = "g" },
  { key = "misty", label = "Misty terrain", type = "Fairy", layer = "terrain", char = "m" },
  { key = "psychic", label = "Psychic terrain", type = "Psychic", layer = "terrain", char = "p" },
  -- picked and clicked like the others: they take their layer off the tiles in range (Cloud Nine, Cloud in a Jar...)
  { key = "noweather", label = "Remove Weather", layer = "weather", char = ".", remove = true },
  { key = "noterrain", label = "Remove Terrain", layer = "terrain", char = ".", remove = true },
}
WEATHER_BY_KEY, WEATHER_BY_CHAR = {}, {}
for _, w in ipairs(WEATHERS) do
  w.color = w.type and TYPE_COLORS[w.type] or "#9E9E9E"
  WEATHER_BY_KEY[w.key] = w
  if w.type then WEATHER_BY_CHAR[w.char] = w end
end
WEATHER_RANGES = { 0, 1, 2, 3, 4 }   -- how far from the clicked tile (0 = that tile only)
WEATHER_RANGE = 2                    -- most abilities, stones and seeds: within 2
SPREAD_STEPS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }   -- a tile's neighbours: its four sides
OVERLAY = { lift = 0.03, inset = 0.04, alpha = 0.6,                     -- weather and terrain tints
  stripes = 8, strands = 3,   -- two things on one tile: diagonal bands, each drawn as that many thin ribbons
  attackLift = 0.05, frame = 0.2, fill = 0.38, edge = 0.95 }            -- attack tiles: a filled frame
ATTACK_COLORS = { ["1"] = "#3DDC84", ["2"] = "#4C8DFF", ["3"] = "#FF5A52", ["4"] = "#FFD43B", ["5"] = "#A77BFF" }
ATTACK_EITHER = "6"   -- a tile it may attack or land on: striped in the colours of "4" and "5"
NOT_LEFT = { ["-2"] = true, ["-3"] = true }   -- a UI element's onClick value for the right and the middle mouse button
-- The target lies on the base beside the arrow, on the Pokémon's left as it faces (the half of the base in front of
-- the art), wholly inside the base's rim and clear of the arrow. It can be clicked there because the standee's
-- collider leaves the base's top open (STANDEE_COLLIDER); on a Pokémon spawned before that, only the menu works.
-- What is seen is a picture (object UI that takes no clicks); what is clicked is one of TTS's own 3D buttons over
-- it, clear, as on Armada's ship bases: any UI element that takes clicks stops the scroll wheel zooming while the
-- pointer is over it, a 3D button doesn't. `press` is the 3D button's size in its own units (500 to a world unit).
ATTACK_BUTTON = { x = 0.15, z = -0.42, y = 0.16, size = 34, icon = 28, press = 170,
  off = "#00000059", on = "#3DDC84D9" }

PIECE_DECK = { Flower = FLOWER_T, Portal = 0.05, Trap = 0.06 }   -- flat pieces lying on a tile, and how thick
                                                                  -- (tools/build_pieces.py: a Pokémon stands on them)
SURFACE_SETTLE = 1   -- seconds a bridge or the river takes to get where it is going (setPositionSmooth)

-- The tiles of the arena whose board this is (the board's own when it lies turned half round): { cols, rows, tile,
-- cells[row][col] = { level, top, solid } or false }, or nil before the arena list has come in.
function boardGrid(board)
  local a = board and arenas[boardArena(board)]
  if not a then return nil end
  return (boardFlipped(board) and a.flip and a.flip.grid) or a.grid
end

-- Which tile a spot on the table is over: column and row (from 1; row 1 is the board's far side), or nil.
function tileAt(board, grid, pos)
  local p = board.positionToLocal(pos)
  local c = math.floor(p.x / grid.tile + grid.cols / 2) + 1
  local r = math.floor(grid.rows / 2 - p.z / grid.tile) + 1
  if c < 1 or c > grid.cols or r < 1 or r > grid.rows then return nil end
  return c, r
end

local function tileOf(grid, c, r)
  local row = grid.cells[r]
  return row and row[c] or nil
end

-- The level a standing spot at a height in the board's frame is on (a bridge or platform over a gap has no tile to
-- say). A level is tools/build_board.py's LEVEL_H at its tile size; the board's level 0 is the highest a tile's top
-- less its level comes to (sunk tiles, the pools, come lower).
local function levelAt(grid, top)
  if not grid.base then
    local step, base = 0.7 * grid.tile / 2.35, nil
    for r = 1, grid.rows do
      for c = 1, grid.cols do
        local t = tileOf(grid, c, r)
        if t and (not base or t.top - t.level * step > base) then base = t.top - t.level * step end
      end
    end
    grid.step, grid.base = step, base or 0
  end
  return math.floor((top - grid.base) / grid.step + 0.5)
end

-- What stands on the board's cells now, where an arena piece makes it differ from the board's own tile: cell index ->
-- { level, top, solid }, or false where nothing can stand (a bridge that is down). Up bridges and the platforms at
-- their stops are decks at their own height; gear plates, flowers, portals, traps and the river's water while it is
-- full lie on their tile and keep its level (the river is always low ground: the rules); a closed water gate or
-- blocker is a wall (solid obstacles: the rules). Pieces that move are found where their memos say they are or will
-- be, so a platform gliding still counts at the stop it left until it gets to the other.
function boardSurfaces(board, grid)
  local surf, rank = {}, {}
  local function put(pos, value, k)
    local c, r = tileAt(board, grid, pos)
    if not c then return end
    local i = (r - 1) * grid.cols + c
    if (rank[i] or 0) > k then return end   -- a wall beats a deck, a deck beats a gap
    local t = tileOf(grid, c, r)
    if value == "wall" then
      if not t then return end
      value = { level = t.level, top = t.top, solid = true }
    elseif value then   -- a deck at that world height
      local top = board.positionToLocal(Vector(pos.x, value.y, pos.z)).y
      value = { level = (value.own and t) and t.level or levelAt(grid, top), top = top, solid = t and t.solid or false }
    end
    surf[i], rank[i] = value, k
  end
  local open = gatesOpen()
  for _, o in ipairs(getAllObjects()) do
    if o.hasTag("Platform") then
      local st = platformState(o)
      if st.x then
        local stops = platformStops(st)
        local p = stops[st.at] or stops[1]
        put(p, { y = p.y }, 2)
      end
    elseif o.hasTag("Bridge") then   -- a rope bridge stays where it is (up or down); a grass half lies open at x, y, z
      local st, here = bridgeState(o), o.getPosition()
      local ax, ay, az = st.x or here.x, st.y or here.y, st.z or here.z
      for k = 1, st.tiles do
        local w = o.positionToWorld(Vector((k - (st.tiles + 1) / 2) * st.tile, 0, 0))
        local p = Vector(ax + w.x - here.x, ay, az + w.z - here.z)
        if st.up then put(p, { y = ay }, 2) else put(p, false, 1) end
      end
    elseif o.hasTag("Gear") then   -- a square plate: it covers the same tiles however far it has turned
      local st, c = gearState(o), o.getPosition()
      local h = (st.size - 1) / 2
      for a = 0, st.size - 1 do
        for b = 0, st.size - 1 do
          put(Vector(c.x + (a - h) * st.tile, c.y, c.z + (b - h) * st.tile), { y = c.y + GEAR_T, own = true }, 2)
        end
      end
    elseif o.hasTag("Water") then
      local st = memoTable(o)
      if st.y and waterWet(st, open) then put(o.getPosition(), { y = st.y, own = true }, 2) end
    elseif o.hasTag("Gate") then
      if memoTable(o).open == false then put(o.getPosition(), "wall", 3) end
    elseif o.hasTag("Door") then
      local st = memoTable(o)
      if st.open ~= true then put(st.x and Vector(st.x, st.y, st.z) or o.getPosition(), "wall", 3) end
    else
      for tag, t in pairs(PIECE_DECK) do
        if o.hasTag(tag) then
          local p = o.getPosition()
          put(p, { y = p.y + t, own = true }, 2)
        end
      end
    end
  end
  return surf
end

-- What can be stood on at a cell: boardSurfaces' answer if it has one, else the board's own tile (nil: nothing).
local function cellAt(grid, surf, c, r)
  if c < 1 or c > grid.cols or r < 1 or r > grid.rows then return nil end
  local s = surf and surf[(r - 1) * grid.cols + c]
  if s ~= nil then return s or nil end
  return tileOf(grid, c, r) or nil
end

-- The tiles within `range` steps of a tile, as weather spreads: side to side, a level at a time, round walls and
-- gaps, onto and across the pieces that carry a standing spot as they are now (surf: boardSurfaces; nil = the
-- board's tiles alone). { {col, row}, ... }, the starting tile first (if it is one a Pokémon can stand on).
function spreadFrom(grid, c0, r0, range, surf)
  local out, seen, frontier = {}, { [(r0 - 1) * grid.cols + c0] = true }, { { c0, r0 } }
  local start = cellAt(grid, surf, c0, r0)
  if start and not start.solid then out[1] = { c0, r0 } end
  for _ = 1, range do
    local nxt = {}
    for _, at in ipairs(frontier) do
      local from = cellAt(grid, surf, at[1], at[2])
      for _, d in ipairs(SPREAD_STEPS) do
        local c, r = at[1] + d[1], at[2] + d[2]
        local t = cellAt(grid, surf, c, r)
        local i = (r - 1) * grid.cols + c
        -- (from a spot with nothing to stand on, a Pokémon held over a gap, it reaches what is beside it)
        if t and not t.solid and not seen[i] and (not from or math.abs(t.level - from.level) <= 1) then
          seen[i] = true
          out[#out + 1] = { c, r }
          nxt[#nxt + 1] = { c, r }
        end
      end
    end
    frontier = nxt
  end
  return out
end

-- What's set on the board's tiles: the letters of each layer, one per tile ("." = nothing).
function overlayState(board, grid)
  local m, n, st = memoTable(board), grid.cols * grid.rows, {}
  for _, layer in ipairs({ "weather", "terrain" }) do
    local s, t = m[layer], {}
    for i = 1, n do
      t[i] = (type(s) == "string" and #s == n) and s:sub(i, i) or "."
    end
    st[layer] = t
  end
  return st
end

-- Set a weather or terrain on the tiles within `range` of a tile, over whatever was there on that layer (a "remove"
-- empties that layer there).
function setOverlay(board, grid, key, c, r, range)
  local def = WEATHER_BY_KEY[key]
  if not def then return false end
  local st = overlayState(board, grid)
  for _, at in ipairs(spreadFrom(grid, c, r, range, boardSurfaces(board, grid))) do
    st[def.layer][(at[2] - 1) * grid.cols + at[1]] = def.char
  end
  board.memo = JSON.encode({ weather = table.concat(st.weather), terrain = table.concat(st.terrain) })
  redrawOverlays()
  return true
end

-- Take every weather and terrain off the board.
function clearOverlays()
  local board = currentBoard()
  if not board then return end
  board.memo = ""
  redrawOverlays()
end

local function rgba(hex, alpha)
  local r, g, b = hexRGB(hex)
  return { r, g, b, alpha }
end

-- A flat band on a tile's top: across the whole tile from x1 to x2 (the board's own frame), `width` front to back.
local function band(lines, x1, x2, y, z, width, color)
  lines[#lines + 1] = { points = { { x1, y, z }, { x2, y, z } }, color = color, thickness = width,
    rotation = { 0, 0, 0 }, square = true }
end

-- Diagonal stripes of two colours over a tile's top (a square of side `size` centred on x, z in the board's own
-- frame): OVERLAY.stripes bands across the tile's diagonal, colorA first. A ribbon's ends are cut square, so a
-- wide one would leave deep notches along the tile's edges: each band is OVERLAY.strands thin ribbons, each
-- pulled in by half its width so that its corners stay on the tile.
local function stripes(lines, x, y, z, size, colorA, colorB)
  local total = OVERLAY.stripes * OVERLAY.strands
  local half, width = size / 2, size * math.sqrt(2) / total
  local pull = width / (2 * math.sqrt(2))
  for k = 1, total do
    local c = -size + (k - 0.5) * 2 * size / total   -- the ribbon's centre line: z = x + c about the centre
    local x1, x2 = math.max(-half, -half - c) + pull, math.min(half, half - c) - pull
    if x2 - x1 > 0.001 then
      lines[#lines + 1] = { points = { { x + x1, y, z + x1 + c }, { x + x2, y, z + x2 + c } },
        color = (math.floor((k - 1) / OVERLAY.strands) % 2 == 0) and colorA or colorB, thickness = width,
        rotation = { 0, 0, 0 }, square = true }
    end
  end
end

local function tileCentre(grid, c, r)
  return (c - 0.5 - grid.cols / 2) * grid.tile, (grid.rows / 2 - r + 0.5) * grid.tile
end

-- (a place with nothing to stand on just now, or walled up, keeps what was set there, unseen)
local function weatherLines(board, grid, lines, surf)
  local st = overlayState(board, grid)
  local size = grid.tile - 2 * OVERLAY.inset
  for r = 1, grid.rows do
    for c = 1, grid.cols do
      local i = (r - 1) * grid.cols + c
      local w, t, tile = WEATHER_BY_CHAR[st.weather[i]], WEATHER_BY_CHAR[st.terrain[i]], cellAt(grid, surf, c, r)
      if tile and not tile.solid and (w or t) then
        local x, z = tileCentre(grid, c, r)
        local y = tile.top + OVERLAY.lift
        if w and t then   -- both: diagonal stripes, the weather's colour first
          stripes(lines, x, y, z, size, rgba(w.color, OVERLAY.alpha), rgba(t.color, OVERLAY.alpha))
        else
          band(lines, x - size / 2, x + size / 2, y, z, size, rgba((w or t).color, OVERLAY.alpha))
        end
      end
    end
  end
end

-- A Pokémon's attack: its move from the sheet (stats), or nil.
function moveOf(name)
  local s = stats[name]
  return s and s.move or nil
end

-- The tiles a Pokémon's attack reaches from where it is: { {col, row, code, top}, ... } with the sheet's codes ("1"
-- attack, "2" move, "3" push, "4" optional attack, "5" optional move, "6" a tile it may either attack or land on:
-- tools/build_stats.py works those out) and the height of what stands there (surf:
-- boardSurfaces, as for weather), and a signature of its tile and facing. The pattern is the sheet's 6 rows of 3:
-- four rows ahead of the Pokémon, its own row (it stands in the middle), and one behind.
function attackTiles(board, grid, obj, surf)
  local st = figureState(obj)
  local m = moveOf(st.pokemon)
  if not (m and m.pat) or st.seat then return {}, "" end   -- (benched: it isn't on the board)
  local pos = obj.getPosition()
  local c0, r0 = tileAt(board, grid, pos)
  if not c0 then return {}, "" end
  -- the way it faces, in the board's frame: the arrow on its base points to its own -x
  local a, b = board.positionToLocal(pos), board.positionToLocal(obj.positionToWorld(Vector(-1, 0, 0)))
  local dx, dz = b.x - a.x, b.z - a.z
  local fc, fr = 0, 0   -- one tile ahead: columns, rows (row 1 is the far side: the board's +z)
  if math.abs(dx) >= math.abs(dz) then fc = dx >= 0 and 1 or -1 else fr = dz >= 0 and -1 or 1 end
  local rc, rr = -fr, fc   -- one tile to its right
  local out = {}
  for i = 1, #m.pat do
    local code = m.pat:sub(i, i)
    if code ~= "0" then
      local ahead, side = 4 - math.floor((i - 1) / 3), (i - 1) % 3 - 1
      local c, r = c0 + ahead * fc + side * rc, r0 + ahead * fr + side * rr
      local tile = cellAt(grid, surf, c, r)
      if tile and not tile.solid then out[#out + 1] = { c, r, code, tile.top } end
    end
  end
  return out, c0 .. "," .. r0 .. "," .. fc .. "," .. fr
end

-- The attack tiles of every Pokémon showing them; returns a signature of what was drawn (who stands where, facing
-- which way), so the watcher redraws only when one of them has moved.
local function attackLines(board, grid, lines, surf)
  local sig, size = { board.guid }, grid.tile - 2 * OVERLAY.inset
  local half = size / 2 - OVERLAY.frame / 2
  for guid in pairs(attackers) do
    local obj = getObjectFromGUID(guid)
    if not obj then
      attackers[guid] = nil
    else
      local tiles, where = attackTiles(board, grid, obj, surf)
      sig[#sig + 1] = guid .. ":" .. where
      for _, t in ipairs(tiles) do
        local color = ATTACK_COLORS[t[3]] or ATTACK_COLORS["1"]
        local x, z = tileCentre(grid, t[1], t[2])
        local y = t[4] + OVERLAY.attackLift
        if t[3] == ATTACK_EITHER then   -- striped, and the frame half in each colour
          local a, b = ATTACK_COLORS["4"], ATTACK_COLORS["5"]
          stripes(lines, x, y, z, size, rgba(a, OVERLAY.fill), rgba(b, OVERLAY.fill))
          lines[#lines + 1] = { points = { { x - half, y, z - half }, { x + half, y, z - half },
            { x + half, y, z + half } }, color = rgba(a, OVERLAY.edge), thickness = OVERLAY.frame,
            rotation = { 0, 0, 0 }, square = true }
          lines[#lines + 1] = { points = { { x + half, y, z + half }, { x - half, y, z + half },
            { x - half, y, z - half } }, color = rgba(b, OVERLAY.edge), thickness = OVERLAY.frame,
            rotation = { 0, 0, 0 }, square = true }
        else
          band(lines, x - size / 2, x + size / 2, y, z, size, rgba(color, OVERLAY.fill))
          lines[#lines + 1] = { points = { { x - half, y, z - half }, { x + half, y, z - half },
            { x + half, y, z + half }, { x - half, y, z + half } }, color = rgba(color, OVERLAY.edge),
            thickness = OVERLAY.frame, rotation = { 0, 0, 0 }, loop = true, square = true }
        end
      end
    end
  end
  table.sort(sig)
  return table.concat(sig, "|")
end

function redrawOverlays()
  local board = currentBoard()
  local grid = board and boardGrid(board)
  if not grid then return end
  local lines, surf = {}, boardSurfaces(board, grid)
  weatherLines(board, grid, lines, surf)
  attackDrawn = attackLines(board, grid, lines, surf)
  board.setVectorLines(lines)
end

-- A piece that carries a standing spot or blocks one has moved, or is on its way (`delay`: once it is there): a
-- platform glided, a bridge went up or down, the river filled or drained, blockers opened or closed. The overlays
-- are drawn again and the tiles' buttons, if they are up, laid out again.
function surfacesChanged(delay)
  if delay then
    Wait.time(function() surfacesChanged() end, delay)
    return
  end
  redrawOverlays()
  refreshTileButtons(true)
end

-- While any Pokémon shows its attack tiles: a few times a second, see whether one of them has moved or turned
-- (carried, dropped, flung, benched, gone) or the board has changed, and draw again if so.
function watchAttacks()
  if attackWatch then return end
  attackWatch = Wait.time(function()
    local board = currentBoard()
    local grid = board and boardGrid(board)
    if not grid then return end
    local sig = { board.guid }
    for guid in pairs(attackers) do
      local obj = getObjectFromGUID(guid)
      if obj then
        local _, where = attackTiles(board, grid, obj)
        sig[#sig + 1] = guid .. ":" .. where
      else
        sig[#sig + 1] = guid .. ":gone"
      end
    end
    table.sort(sig)
    if table.concat(sig, "|") ~= attackDrawn then redrawOverlays() end
    if not next(attackers) and attackWatch then
      Wait.stop(attackWatch)
      attackWatch = nil
    end
  end, 0.25, -1)
end

local function attackButtonXml(on)
  local B = ATTACK_BUTTON
  local x, z = math.floor(B.x * 100 + 0.5), math.floor(B.z * 100 + 0.5)
  return string.format('<Panel position="%d %d %d" width="%d" height="%d" raycastTarget="false" color="%s"/>\n'
    .. '<Image image="attack" position="%d %d %d" width="%d" height="%d" raycastTarget="false" color="#FFFFFFE6" preserveAspect="true"/>\n',
    x, z, math.floor(-B.y * 100 + 0.5), B.size, B.size, on and B.on or B.off,
    x, z, math.floor(-B.y * 100 - 0.5), B.icon, B.icon)
end

-- The clear 3D button over the picture (a 3D button's x runs the other way from the object's own).
local function attackButton(obj)
  local B = ATTACK_BUTTON
  obj.clearButtons()
  obj.createButton({ click_function = "attackPressed", function_owner = Global, label = "",
    position = { -B.x, B.y + 0.02, B.z }, rotation = { 0, 180, 0 }, width = B.press, height = B.press, font_size = 10,
    color = { 0, 0, 0, 0 }, font_color = { 0, 0, 0, 0 }, hover_color = { 1, 1, 1, 0.3 }, press_color = { 1, 1, 1, 0.5 } })
end

-- What a figure's hover text says: its statuses, then its attack from the sheet.
function figureText(st)
  local lines, labels = {}, {}
  if st.status and STATUS_BY_KEY[st.status] then labels[#labels + 1] = STATUS_BY_KEY[st.status].label end
  if st.confused then labels[#labels + 1] = "Confused" end
  if st.flinched then labels[#labels + 1] = "Flinched" end
  if #labels > 0 then lines[#lines + 1] = "Status: " .. table.concat(labels, ", ") end
  local m = moveOf(st.pokemon)
  if m then
    local kind = {}
    if m.type then kind[#kind + 1] = m.type end
    if m.class then kind[#kind + 1] = m.class end
    lines[#lines + 1] = m.name .. (#kind > 0 and (" (" .. table.concat(kind, ", ") .. ")") or "")
    local nums = {}
    if m.power then nums[#nums + 1] = "Power " .. m.power end
    if m.acc then nums[#nums + 1] = "Accuracy " .. m.acc end
    if m.cov then nums[#nums + 1] = m.cov end
    if #nums > 0 then lines[#lines + 1] = table.concat(nums, " | ") end
    if m.text then lines[#lines + 1] = m.text end
  end
  return table.concat(lines, "\n")
end

-- A Pokémon's tint and hover text, the attack button on its base and its menu entry (after it spawns, on load, and
-- when the sheet's data comes in: TTS keeps none of the buttons and menus).
function pokemonSetup(obj)
  local st = figureState(obj)
  paintFigure(obj, st)
  local m = moveOf(st.pokemon)
  obj.clearContextMenu()
  obj.clearButtons()
  if m and m.pat then
    obj.UI.setCustomAssets({ { name = "attack", url = BASE_URL .. PIECE_ICONS.attack } })
    obj.UI.setXml(attackButtonXml(st.attack))
    attackButton(obj)
    obj.addContextMenuItem("Attack tiles", function() toggleAttack(obj) end)
    if st.attack then
      attackers[obj.guid] = true
      watchAttacks()
    end
  end
end

function refreshFigures()
  for _, obj in ipairs(getAllObjects()) do
    if obj.hasTag("Pokemon") then pokemonSetup(obj) end
  end
end

function toggleAttack(obj)
  local st = figureState(obj)
  local m = moveOf(st.pokemon)
  if not (m and m.pat) then return end
  st.attack = (not st.attack) or nil
  obj.memo = JSON.encode(st)
  obj.UI.setXml(attackButtonXml(st.attack))
  attackers[obj.guid] = st.attack
  redrawOverlays()
  if st.attack then watchAttacks() end
end

-- A click on a Pokémon's target (a 3D button tells its object, who clicked, and whether it was the right button).
function attackPressed(obj, _, rightButton)
  if obj and not rightButton then toggleAttack(obj) end
end

----------------------------------------------------------------------------------------------------
-- The weather panel: pick a weather or terrain (or a remover) and how far it reaches, then left-click a tile. While
-- any player has one picked, every tile carries a clear 3D button on its top (TTS's own createButton buttons, as on
-- Armada's ship bases: unlike any UI element over the board they leave the scroll wheel to the camera); a click on
-- one sets the picked thing round the tile under that player's pointer. They are for everyone and seen by no one, so
-- a click from a player with nothing picked does nothing. A Pokémon covers its tile's button: a left-click on it
-- sets the weather round its tile instead of picking it up (onPlayerAction).
----------------------------------------------------------------------------------------------------
-- The panel's buttons for one player: the weathers down the left and the terrains down the right, each in its
-- type's colour, the two removers under their own column, then how far they all reach, and a clear for the board.
function weatherBody(c)
  local cols, removers = { weather = {}, terrain = {} }, {}
  for _, w in ipairs(WEATHERS) do
    local label = w.label:gsub(" terrain$", "")   -- (they stand under "TERRAIN")
    local xml = pickButtonXml("weatherRes_" .. c .. "_" .. w.key, label, "weatherPick", not w.remove and w.color or nil)
    if w.remove then removers[#removers + 1] = xml else table.insert(cols[w.layer], xml) end
  end
  local function pair(a, b, height)
    return string.format('<HorizontalLayout preferredHeight="%d" flexibleHeight="0" spacing="4" childForceExpandWidth="true">',
      height or 28) .. a .. b .. '</HorizontalLayout>'
  end
  local rows = { pair('<Text class="label">WEATHER</Text>', '<Text class="label">TERRAIN</Text>', 14) }
  for i = 1, math.max(#cols.weather, #cols.terrain) do
    rows[#rows + 1] = pair(cols.weather[i] or "<Panel/>", cols.terrain[i] or "<Panel/>")
  end
  rows[#rows + 1] = pair(removers[1], removers[2])
  local ranges = { '<Text class="label" preferredWidth="62" flexibleWidth="0">RANGE</Text>' }
  for _, n in ipairs(WEATHER_RANGES) do
    local on = n == WEATHER_RANGE
    ranges[#ranges + 1] = string.format('<Button id="weatherRange_%s_%d" class="row" flexibleWidth="1" padding="0 0 0 0" '
      .. 'textAlignment="MiddleCenter" onClick="weatherRangePick" text="%d" textColor="%s" colors="%s"/>', c, n, n,
      on and ROW_LIT_TEXT or ROW_TEXT, on and ROW_LIT or ROW_COLORS)
  end
  rows[#rows + 1] = '<HorizontalLayout preferredHeight="28" flexibleHeight="0" spacing="4" childForceExpandWidth="false">'
    .. table.concat(ranges) .. '</HorizontalLayout>'
  rows[#rows + 1] = string.format('<Button id="weatherClear_%s" class="row" onClick="weatherClearAll" '
    .. 'textAlignment="MiddleCenter" padding="0 0 0 0" text="Clear Weather/Terrain"/>', c)
  return table.concat(rows, "\n  ")
end

function weatherHeight()   -- the headings, four rows of two, the removers, the range, the clear button
  return MAPS_BASE + 18 + 7 * ROW_STEP
end

function refreshWeather(c)
  for _, w in ipairs(WEATHERS) do
    local colors, ink = pickButton(not w.remove and w.color or nil, w.key, weatherArmed[c])
    UI.setAttribute("weatherRes_" .. c .. "_" .. w.key, "colors", colors)
    UI.setAttribute("weatherRes_" .. c .. "_" .. w.key, "textColor", ink)
  end
  local range = weatherRange[c] or WEATHER_RANGE
  for _, n in ipairs(WEATHER_RANGES) do
    UI.setAttribute("weatherRange_" .. c .. "_" .. n, "colors", n == range and ROW_LIT or ROW_COLORS)
    UI.setAttribute("weatherRange_" .. c .. "_" .. n, "textColor", n == range and ROW_LIT_TEXT or ROW_TEXT)
  end
end

function weatherPick(player, _, id)
  local c = player.color
  local key = id:match("^weatherRes_%a+_(%a+)$")
  weatherArmed[c] = (weatherArmed[c] ~= key) and key or nil
  refreshWeather(c)
  refreshTileButtons()
end

function weatherRangePick(player, _, id)
  local c = player.color
  weatherRange[c] = tonumber(id:match("_(%d+)$")) or WEATHER_RANGE
  refreshWeather(c)
end

-- The panel's long button: every weather and terrain off the board at once.
function weatherClearAll(_, button)
  if NOT_LEFT[button] then return end
  clearOverlays()
end

-- The tiles' clear buttons: up while any player has a weather picked, gone otherwise. One for every tile a Pokémon
-- can stand on now (a deck over a gap too), at its own height just over anything drawn on it (a 3D button's x runs
-- the other way from the board's own, and its size is 500 to a world unit). `again`: lay them out afresh (what can
-- be stood on has changed).
TILE_BUTTON = { lift = 0.07, inset = 0.03, hover = { 1, 1, 1, 0.16 }, press = { 1, 1, 1, 0.3 } }
function refreshTileButtons(again)
  local board = currentBoard()
  if not board then return end
  local wanted = false
  for _, col in ipairs(COLORS) do
    if weatherArmed[col] then wanted = true end
  end
  local have = #(board.getButtons() or {}) > 0
  if not wanted then
    if have then board.clearButtons() end
    return
  end
  local grid = (again or not have) and boardGrid(board) or nil
  if not grid then return end
  if have then board.clearButtons() end
  local size, surf = math.floor((grid.tile - 2 * TILE_BUTTON.inset) * 500), boardSurfaces(board, grid)
  for r = 1, grid.rows do
    for c = 1, grid.cols do
      local t = cellAt(grid, surf, c, r)
      if t and not t.solid then
        local x, z = tileCentre(grid, c, r)
        board.createButton({ click_function = "tileClicked", function_owner = Global, label = "",
          position = { -x, t.top + TILE_BUTTON.lift, z }, rotation = { 0, 180, 0 }, width = size, height = size,
          font_size = 10, color = { 0, 0, 0, 0 }, font_color = { 0, 0, 0, 0 }, hover_color = TILE_BUTTON.hover,
          press_color = TILE_BUTTON.press })
      end
    end
  end
end

-- A click on a tile's button (a 3D button tells its object, who clicked, and whether it was the right button).
function tileClicked(_, color, rightButton)
  if rightButton or not weatherArmed[color] then return end
  local ok, pos = pcall(function() return Player[color].getPointerPosition() end)
  if ok and pos then weatherAt(color, pos) end
end

-- Set the player's picked weather round a spot on the table (if it's over the board).
function weatherAt(color, pos)
  local key = weatherArmed[color]
  local board = key and currentBoard()
  local grid = board and boardGrid(board)
  if not grid then return false end
  local c, r = tileAt(board, grid, pos)
  if not c then return false end
  return setOverlay(board, grid, key, c, r, weatherRange[color] or WEATHER_RANGE)
end


----------------------------------------------------------------------------------------------------
-- The damage calculator (the toolbar's burst cut by a blade): the sheet's damageCalculator tab, one for the whole table.
-- Everyone who opens it sees and edits the same one (a single panel, shown to each player who has it open, like the
-- card lists). It works everything out exactly as the sheet's formulas do, but is laid out as cards, not cells:
--   The attacker's and the defender's cards. The Pokémon is typed (any part of a name: the matching Pokémon are
--     listed under the box, to the typist only) or picked: Pick inside the name box, then a left-click on a
--     Pokémon on the table (it isn't picked up; a defender brings its HP along when it has taken damage). The card
--     shows its types, its move and all its numbers: HP, ATK, DEF, SPD, the move's PWR and ACC, eATK (ATK x PWR) and
--     eDEF (HP x DEF). The four the attack uses (ATK, SPD, ACC, PWR for the attacker; DEF, SPD, EVS, HP for the
--     defender) stand in boxes: type over one to replace it (the sheet's base stat overrides; ACC typed is the final
--     accuracy, EVS the evasion multiplier, HP the defender's HP now), and step its stage (-6..6) under it. The
--     defender's type chips and the attacker's move chip open a list to change the type ("Neutral" = no type
--     multiplier). Each card has up to three extra multipliers (ATK for the attacker, DEF for the defender).
--   The attack: the side it comes from (front, side or rear, 1x..4x), the crit (1.5 or 2.25: it also ignores the
--     attacker's lowered ATK and the defender's raised DEF), the attack's distance (0..3), the height difference,
--     the d20 damage roll (1..20 = 81..100%) and the distance walked before it (past 3 tiles, 5% less a tile).
--   The result: accuracy, damage (with the move's type against the defender) and the defender's HP after it, on a
--     bar; and the defender's multiplier against each type.
----------------------------------------------------------------------------------------------------
CALC_TYPES = { "Normal", "Fire", "Water", "Electric", "Grass", "Ice", "Fighting", "Poison", "Ground", "Flying", "Psychic",
  "Bug", "Rock", "Ghost", "Dragon", "Dark", "Steel", "Fairy" }
-- The sheet's typeChart: for each attacking type, a letter per defending type in CALC_TYPES' order, in the original
-- games' terms: 2 = super effective, 1 = neutral, h = resisted, 0 = immune.
TYPE_CHART = {
  Normal = "111111111111h011h1", Fire = "1hh122111112h1h121", Water = "12h1h111211121h111",
  Electric = "112hh111021111h111", Grass = "1h21h11h2h1h21h1h1", Ice = "1hh12h1122111121h1",
  Fighting = "2111121h1hhh20122h", Poison = "1111211hh111hh1102", Ground = "1212h112101h211121",
  Flying = "111h21211112h111h1", Psychic = "1111112211h11110h1", Bug = "1h1121hh1h211h12hh",
  Rock = "121112h1h2121111h1", Ghost = "011111111121121h11", Dragon = "1111111111111121h0",
  Dark = "111111h11121121h1h", Steel = "1hhh121111112111h2", Fairy = "1h11112h11111122h1",
}
TYPE_STEP = { ["2"] = 2, ["1"] = 1, h = 0.5, ["0"] = 0 }
-- The two types' effects multiply as in the original games (2 x 0.5 = 1), then become this game's multipliers (the
-- sheet's Old/New table, its TYPEMULT).
TYPE_MULT = { [4] = 2.25, [2] = 1.5, [1] = 1, [0.5] = 0.75, [0.25] = 0.5625, [0] = 0 }
TYPE_INDEX = {}
for i, t in ipairs(CALC_TYPES) do TYPE_INDEX[t] = i end
-- The sheet's directionsDB: damage multiplier and accuracy bonus.
DIRECTIONS = { Front = { 1, 0 }, Side = { 1.15, 5 }, Side2x = { 1.3, 10 }, Side3x = { 1.45, 15 }, Side4x = { 1.6, 20 },
  Rear = { 1.25, 10 }, Rear2x = { 1.5, 20 }, Rear3x = { 1.75, 30 }, Rear4x = { 2, 40 } }

-- The calculator's numbers (the sheet's cells): what each takes. int: whole numbers only; lo/hi: limits. Most are
-- typed; step: moved one at a time with − and + (signed: shown with its sign, green raised and red lowered);
-- seg: chosen from a row of buttons.
CALC_FIELDS = {
  atkStage = { int = true, lo = -6, hi = 6, step = true, signed = true },
  aspdStage = { int = true, lo = -6, hi = 6, step = true, signed = true },
  accStage = { int = true, lo = -6, hi = 6, step = true, signed = true },
  defStage = { int = true, lo = -6, hi = 6, step = true, signed = true },
  dspdStage = { int = true, lo = -6, hi = 6, step = true, signed = true },
  evaStage = { int = true, lo = -6, hi = 6, step = true, signed = true },
  atkOvr = { lo = 0 }, aspdOvr = { lo = 0 }, accOvr = {}, pwrOvr = { lo = 0 },
  defOvr = { lo = 0 }, dspdOvr = { lo = 0 }, evaOvr = { lo = 0 }, hpOvr = {},
  d20 = { int = true, lo = 1, hi = 20 },
  height = { int = true, lo = -6, hi = 6, step = true, signed = true },
  walk = { int = true, lo = 0, hi = 99, step = true },
  dist = { int = true, lo = 0, hi = 3, seg = true },
  atkMisc1 = {}, atkMisc2 = {}, atkMisc3 = {}, defMisc1 = {}, defMisc2 = {}, defMisc3 = {},
  att = { mon = true }, def = { mon = true },
}
-- The type overrides, chosen from a list ("None" = the Pokémon's or the move's own type).
local function typeOptions(neutral)
  local list = { { label = "None" } }
  for _, t in ipairs(CALC_TYPES) do list[#list + 1] = { value = t, label = t } end
  if neutral then list[#list + 1] = { value = "Neutral", label = "Neutral" } end
  return list
end
CALC_MENUS = {
  pType = { cols = 3, options = typeOptions() }, sType = { cols = 3, options = typeOptions() },
  mType = { cols = 3, options = typeOptions(true) },
}
CALC_MENU_ORDER = { "pType", "sType", "mType" }
-- The choices made with a row of buttons, one lit: the crit, the side attacked from and how many times its bonus
-- counts (the sheet's Side2x, Rear3x...), the attack's distance.
CALC_SEGS = {
  crit = { { label = "None" }, { value = 1.5, label = "1.5×" }, { value = 2.25, label = "2.25×" } },
  face = { { value = "Front", label = "Front" }, { value = "Side", label = "Side" }, { value = "Rear", label = "Rear" } },
  times = { { value = 1, label = "1×" }, { value = 2, label = "2×" }, { value = 3, label = "3×" }, { value = 4, label = "4×" } },
  dist = { { value = 0, label = "0" }, { value = 1, label = "1" }, { value = 2, label = "2" }, { value = 3, label = "3" } },
}
-- A direction's two parts (its side and how many times), and back to the sheet's name for it.
DIR_PARTS = { Front = { "Front", 1 } }
for _, face in ipairs({ "Side", "Rear" }) do
  for n = 1, 4 do DIR_PARTS[face .. (n > 1 and (n .. "x") or "")] = { face, n } end
end
local function dirName(face, n)
  if face == "Front" then return nil end   -- (blank: the sheet's Front)
  return face .. (n > 1 and (n .. "x") or "")
end
-- Each Pokémon's card: the four numbers the attack uses (label, the box that replaces it, its stage), then the
-- rest of its stats, only shown (label, which).
CALC_CARDS = {
  att = { title = "ATTACKER",
    live = { { "ATK", "atkOvr", "atkStage" }, { "SPD", "aspdOvr", "aspdStage" }, { "ACC", "accOvr", "accStage" },
      { "PWR", "pwrOvr" } },
    shown = { { "HP", "hp" }, { "DEF", "def" }, { "RNG", "rng" }, { "eATK", "eatk" }, { "eDEF", "edef" } },
    misc = "atkMisc" },
  def = { title = "DEFENDER",
    live = { { "DEF", "defOvr", "defStage" }, { "SPD", "dspdOvr", "dspdStage" }, { "EVS", "evaOvr", "evaStage" },
      { "HP", "hpOvr" } },
    shown = { { "ATK", "atk" }, { "PWR", "pwr" }, { "ACC", "acc" }, { "eATK", "eatk" }, { "eDEF", "edef" } },
    misc = "defMisc" },
}
-- Colours: the cards on the panel, the dark boxes typed into, text (bright, soft, dim), the attacker's and the
-- defender's accents, a raised and a lowered stage, a Pokémon knocked out; the type multipliers' cells (fill, text).
CALC_CARD, CALC_WELL, CALC_INK, CALC_SOFT, CALC_DIM = "#1F2326", "#0B0D0E", "#F2F4F5", "#C3C9CE", "#87919A"
CALC_SET = "#1D3554"   -- the box of a number typed over the Pokémon's own
CALC_ATT, CALC_DEF, CALC_UP, CALC_DOWN, CALC_RED = "#F2784F", "#5BA8F5", "#7BD66A", "#FF6E63", "#FF5449"
CALC_LINE = "#000000"
CALC_MULT_COLORS = { [0] = { "#000000", "#9AA2A8" }, [0.5625] = { "#6B1712", "#FFD9D5" }, [0.75] = { "#A32A21", "#FFFFFF" },
  [1] = { "#16191B", "#87919A" }, [1.5] = { "#3C8A1C", "#FFFFFF" }, [2.25] = { "#66C926", "#0C1A05" } }
CALC_FLAT = "#00000000|#FFFFFF30|#FFFFFF55|#00000000"   -- a button over a chip: see-through, lit under the pointer
CALC_CLEAR = "#00000000|#00000000|#00000000|#00000000"   -- a text box with no box of its own
CALC_ON, CALC_OFF = "#8DB8F7|#8DB8F7|#8DB8F7|#8DB8F7", "#30363B|#3E464C|#4B555C|#30363B"   -- a button, lit or not
CALC_ON_INK, CALC_OFF_INK, CALC_NO_INK = "#0E141B", "#DCE1E5", "#5A626A"
CALC_BAR = 170   -- the HP bar's length
-- Sizes: the panel's width inside its padding, the lists' rows, a type in a type list. (A text box shows nothing
-- at all unless it is at least 15 taller than its font.)
CALC_W, CALC_MENU_ROW, CALC_TYPE_OPTION = 460, 24, 66
CALC_SUGGEST = 6   -- names listed under a name box while typing
calcState = calcState or {}   -- the calculator's inputs (survives the UI being rebuilt)
-- who has it open; who is picking a Pokémon from the table for which side; whose type list is open; the names'
-- list under each name box ({ color, names })
calcViewers, calcPicking, calcMenus, calcSuggest = {}, {}, {}, {}

local function trunc(x)
  return x >= 0 and math.floor(x) or math.ceil(x)
end

-- A stat stage's multiplier: ATK, DEF and SPD go 0.25x..4x, accuracy and evasion 0.33x..3x.
local function stageMult(s, base)
  s = s or 0
  return s > 0 and (base + s) / base or base / (base - s)
end

-- An attacking type against a defender's one or two types (the sheet's TYPEMULT).
function typeMult(atk, t1, t2)
  local row = TYPE_CHART[atk or ""]
  if not row then return 1 end
  local m = 1
  for _, t in ipairs({ t1 or "", t2 or "" }) do
    local i = TYPE_INDEX[t]
    if i then m = m * TYPE_STEP[row:sub(i, i)] end
  end
  return TYPE_MULT[m] or m
end

-- The product of the extra multipliers typed in (none, or a product of 0, counts as 1: the sheet's PRODUCT).
local function miscProduct(s, prefix)
  local p, any = 1, false
  for i = 1, 3 do
    local v = s[prefix .. i]
    if v then p, any = p * v, true end
  end
  return (any and p > 0) and p or 1
end

-- The sheet's formulas, in its order of operations: { acc, dmg, hp (after), hpNow, mType, types = { defender's },
-- mult (the move's type against them) }, or nil without both Pokémon. acc is the move's own accuracy text where it
-- has no number ("x").
function calcResult(s)
  local A, D = stats[s.att or ""], stats[s.def or ""]
  if not (A and D) then return nil end
  local am = A.move or {}
  local mType = s.mType or am.type
  local p1, p2 = s.pType or (D.types or {})[1], s.sType or (D.types or {})[2]
  local aSpd = trunc((s.aspdOvr or A.spd) * stageMult(s.aspdStage, 2))
  local dSpd = trunc((s.dspdOvr or D.spd) * stageMult(s.dspdStage, 2))
  local pwr = s.pwrOvr or tonumber(am.power or "")
  local hpNow = s.hpOvr or D.hp
  local atkM = (s.crit and (s.atkStage or 0) < 0) and 1 or stageMult(s.atkStage, 2)
  local defM = (s.crit and (s.defStage or 0) > 0) and 1 or stageMult(s.defStage, 2)
  local atk = trunc((s.atkOvr or A.atk) * atkM * miscProduct(s, "atkMisc"))
  local def = trunc((s.defOvr or D.def) * defM * miscProduct(s, "defMisc"))
  local dir = DIRECTIONS[s.dir or ""]
  local acc = s.accOvr
  if not acc then
    local base = tonumber(am.acc or "")
    if base then
      acc = trunc(base * stageMult(s.accStage, 3) / (s.evaOvr or stageMult(s.evaStage, 3))) + trunc((aSpd - dSpd) / 10)
        + (dir and dir[2] or 0) + (s.height or 0) * 5
    else
      acc = am.acc
    end
  end
  local mult = mType == "Neutral" and 1 or typeMult(mType, p1, p2)
  local dmg = nil
  if pwr and def > 0 then
    dmg = trunc(atk * pwr / def)
    dmg = trunc(dmg * ((dir and dir[1] or 1) + 0.15 * (s.height or 0))
      * ((s.dist or 0) > 0 and (1.05 - 0.1 * s.dist) or 1)
      * (s.d20 and (80 + s.d20) / 100 or 1)
      * (s.crit or 1)
      * mult
      * ((s.walk or 0) > 3 and (1 - 0.05 * (s.walk - 3)) or 1))
  end
  return { acc = acc, dmg = dmg, hp = dmg and hpNow - dmg, hpNow = hpNow, mType = mType, types = { p1, p2 }, mult = mult }
end

-- A number as the sheet shows it: whole numbers without a point, others with what they need (up to 4 places).
function calcNum(x)
  if type(x) ~= "number" then return tostring(x or "") end
  if x == math.floor(x) then return string.format("%d", x) end
  local s = string.format("%.4f", x):gsub("0+$", "")
  return s
end

-- What a typed value means for a field (nil = blank, or not something it takes).
function calcParse(key, value)
  local f = CALC_FIELDS[key]
  value = tostring(value or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if not f or value == "" then return nil end
  if f.mon then   -- a Pokémon: as written, or the best match for what's typed
    if not catalog.dex then return nil end
    local exact = catalog.dex.lookup[norm(value)]
    if exact and stats[exact] then return exact end
    local _, hits = search("dex", value, 50)
    for _, h in ipairs(hits) do
      if stats[h.name] then return h.name end
    end
    return nil
  end
  local n = tonumber((value:gsub(",", ".")))
  if not n then return nil end
  if f.int then n = trunc(n) end
  if f.lo and n < f.lo then n = f.lo end
  if f.hi and n > f.hi then n = f.hi end
  return n
end

-- How a field shows its value.
local function calcText(key)
  local v = calcState[key]
  if v == nil then return "" end
  return type(v) == "number" and calcNum(v) or v
end

-- A type's chip: the type's colour with white text, Neutral grey, none a dark blank.
local function typeCell(t)
  if t == "Neutral" then return "#D9D9D9", "#181A1B" end
  if TYPE_COLORS[t or ""] then return TYPE_COLORS[t], "#FFFFFF" end
  return "#16191B", CALC_DIM
end

-- Everything the panel shows, by element id: text, color (a box's or a text's), textColor and colors (buttons'),
-- hint (what a typed box shows while empty: the number it would replace), width, offset and active (the HP bar's
-- parts). Built into the panel's XML and set again whenever something changes.
function calcView()
  local v = { text = {}, color = {}, textColor = {}, colors = {}, hint = {}, width = {}, offset = {}, active = {} }
  local s = calcState
  for key, f in pairs(CALC_FIELDS) do
    if not (f.step or f.seg) then v.text["calcIn_" .. key] = calcText(key) end
  end
  local A, D = stats[s.att or ""], stats[s.def or ""]
  local am, dm = A and A.move or {}, D and D.move or {}
  local at, dt = A and A.types or {}, D and D.types or {}
  local r = calcResult(s)
  -- the chips: the attacker's types and its move's type (or the override), the defender's types (or the
  -- overrides) and its own move's type; the ones that can be changed are buttons, underlined while changed
  local types = {
    att_p = at[1], att_s = at[2], mType = A and (s.mType or am.type),
    pType = D and (s.pType or dt[1]), sType = D and (s.sType or dt[2]), def_m = dm.type,
  }
  for _, k in ipairs({ "att_p", "att_s", "def_m" }) do
    v.text["calcT_" .. k] = types[k] or ""
    v.color["calcTBg_" .. k], v.color["calcT_" .. k] = typeCell(types[k])
  end
  for key in pairs(CALC_MENUS) do
    local id = "calcSel_" .. key
    v.text[id] = types[key] or ""
    v.color["calcSelBg_" .. key], v.textColor[id] = typeCell(types[key])
    v.color["calcSelMark_" .. key] = s[key] and "#FFFFFF" or "#00000000"
  end
  -- each Pokémon's move, and its numbers: those shown in the boxes that replace one, and the rest
  local function eff(a, b)
    a, b = tonumber(a or ""), tonumber(b or "")
    return a and b and calcNum(a * b) or ""
  end
  for side, mon in pairs({ att = A or false, def = D or false }) do
    local m = mon and mon.move or {}
    local class = (m.class and m.class ~= "N/A") and ("   ·   " .. m.class) or ""
    v.text["calcMove_" .. side] = mon and ((m.name or "") .. class) or ""
    local shown = mon and { hp = calcNum(mon.hp), atk = calcNum(mon.atk), def = calcNum(mon.def), rng = calcNum(mon.rng),
      pwr = tostring(m.power or ""), acc = tostring(m.acc or ""), eatk = eff(mon.atk, m.power),
      edef = eff(mon.hp, mon.def) } or {}
    for _, st in ipairs(CALC_CARDS[side].shown) do v.text["calcStat_" .. side .. "_" .. st[2]] = shown[st[2]] or "" end
  end
  v.hint.calcIn_atkOvr, v.hint.calcIn_aspdOvr = A and calcNum(A.atk) or " ", A and calcNum(A.spd) or " "
  v.hint.calcIn_accOvr, v.hint.calcIn_pwrOvr = A and tostring(am.acc or " ") or " ", A and tostring(am.power or " ") or " "
  v.hint.calcIn_defOvr, v.hint.calcIn_dspdOvr = D and calcNum(D.def) or " ", D and calcNum(D.spd) or " "
  v.hint.calcIn_evaOvr, v.hint.calcIn_hpOvr = D and "1" or " ", D and calcNum(D.hp) or " "
  for _, card in pairs(CALC_CARDS) do   -- a box holding a number typed over the Pokémon's own is lit
    for _, t in ipairs(card.live) do v.color["calcWell_" .. t[2]] = s[t[2]] ~= nil and CALC_SET or CALC_WELL end
  end
  -- the stages and the other numbers moved with − and +
  for key, f in pairs(CALC_FIELDS) do
    if f.step then
      local n = s[key] or 0
      v.text["calcVal_" .. key] = (f.signed and n > 0) and ("+" .. n) or calcNum(n)
      v.color["calcVal_" .. key] = n == 0 and CALC_DIM or (not f.signed and CALC_INK) or (n > 0 and CALC_UP or CALC_DOWN)
    end
  end
  -- the rows of buttons: the one that counts lit
  local part = DIR_PARTS[s.dir or "Front"] or DIR_PARTS.Front
  local chosen = { crit = s.crit, face = part[1], times = part[2], dist = s.dist or 0 }
  for key, opts in pairs(CALC_SEGS) do
    for i, o in ipairs(opts) do
      local id, on = "calcSeg_" .. key .. "_" .. i, o.value == chosen[key]
      if key == "times" and part[1] == "Front" then   -- (the front has no bonus to count)
        v.colors[id], v.textColor[id] = CALC_OFF, CALC_NO_INK
      else
        v.colors[id], v.textColor[id] = on and CALC_ON or CALC_OFF, on and CALC_ON_INK or CALC_OFF_INK
      end
    end
  end
  -- the results: accuracy, damage (and the move's type against the defender), the HP left and its bar
  v.text.calcAcc = r and calcNum(r.acc) or ""
  v.text.calcDmg = r and r.dmg and calcNum(r.dmg) or ""
  v.text.calcHp = r and r.hp and calcNum(r.hp) or ""
  v.color.calcHp = (r and r.hp and r.hp <= 0) and CALC_RED or CALC_INK
  v.text.calcHpMax = D and ("of " .. calcNum(D.hp)) or ""
  local mc = r and r.mType and CALC_MULT_COLORS[r.mult]
  v.text.calcEff = mc and (r.mType .. "  ×" .. calcNum(r.mult)) or ""
  v.color.calcEffBg, v.color.calcEff = mc and mc[1] or "#00000000", mc and mc[2] or CALC_DIM
  local now = D and math.max(0, math.min(1, (s.hpOvr or D.hp) / D.hp)) or 0
  local left = (r and r.hp) and math.max(0, math.min(now, r.hp / D.hp)) or now
  local leftW = math.floor(CALC_BAR * left + 0.5)
  local lostW = math.floor(CALC_BAR * now + 0.5) - leftW
  v.active.calcBarLeft, v.width.calcBarLeft = leftW > 0, math.max(1, leftW)
  v.color.calcBarLeft = left > 0.5 and "#6CCB4A" or (left > 0.2 and "#E8C63A" or "#E5534B")
  v.active.calcBarLost, v.width.calcBarLost, v.offset.calcBarLost = lostW > 0, math.max(1, lostW), leftW .. " 0"
  for i, t in ipairs(CALC_TYPES) do   -- the defender's multiplier against each type
    local m = types.pType and typeMult(t, types.pType, types.sType)
    local c = m and CALC_MULT_COLORS[m] or CALC_MULT_COLORS[1]
    v.text["calcType_" .. i] = m and calcNum(m) or ""
    v.color["calcTypeBg_" .. i], v.color["calcType_" .. i] = c[1], c[2]
  end
  for _, side in ipairs({ "att", "def" }) do
    local on = false
    for _, p in pairs(calcPicking) do on = on or p == side end
    v.colors["calcPick_" .. side] = on and CALC_ON or CALC_OFF
    v.textColor["calcPick_" .. side] = on and CALC_ON_INK or CALC_OFF_INK
  end
  return v
end

-- Show what the calculator holds now (the typed boxes too, with `inputs`: after a swap, clear, pick or choice from
-- the names' list, not while typing).
function refreshCalc(inputs)
  local v = calcView()
  for id, t in pairs(v.text) do
    if inputs or not id:find("^calcIn_") then UI.setAttribute(id, "text", t) end
  end
  for id, c in pairs(v.color) do UI.setAttribute(id, "color", c) end
  for id, c in pairs(v.colors) do UI.setAttribute(id, "colors", c) end
  for id, c in pairs(v.textColor) do UI.setAttribute(id, "textColor", c) end   -- (after the text: it resets it)
  for id, t in pairs(v.hint) do UI.setAttribute(id, "placeholder", t) end
  for id, w in pairs(v.width) do UI.setAttribute(id, "width", w) end
  for id, o in pairs(v.offset) do UI.setAttribute(id, "offsetXY", o) end
  for id, on in pairs(v.active) do UI.setAttribute(id, "active", on and "true" or "false") end
end

-- The lists open under the type chips: each shown only to the players who opened it.
function showCalcMenus()
  for key in pairs(CALC_MENUS) do
    local who = {}
    for _, col in ipairs(COLORS) do
      if calcMenus[col] == key then who[#who + 1] = col end
    end
    if #who > 0 then UI.setAttribute("calcMenu_" .. key, "visibility", table.concat(who, "|")) end
    UI.setAttribute("calcMenu_" .. key, "active", #who > 0 and "true" or "false")
  end
end

-- The names matching what's being typed into a name box, in a list under it (only the typist sees it).
function showSuggestions(side)
  local sug = calcSuggest[side]
  local n = sug and #sug.names or 0
  for i = 1, CALC_SUGGEST do
    if i <= n then
      UI.setAttribute("calcSugRow_" .. side .. "_" .. i, "text", sug.names[i])
      UI.setAttribute("calcSugRow_" .. side .. "_" .. i, "textColor", CALC_INK)
    end
    UI.setAttribute("calcSugCell_" .. side .. "_" .. i, "active", i <= n and "true" or "false")
  end
  if n > 0 then
    UI.setAttribute("calcSug_" .. side, "visibility", sug.color)
    UI.setAttribute("calcSug_" .. side, "height", n * (CALC_MENU_ROW + 1) + 1)
  end
  UI.setAttribute("calcSug_" .. side, "active", n > 0 and "true" or "false")
end

-- Show or hide the calculator for one player.
function setCalcShown(c, on)
  if (calcViewers[c] or false) == on then return end
  calcViewers[c] = on or nil
  local viewers = {}
  for _, col in ipairs(COLORS) do
    if calcViewers[col] then viewers[#viewers + 1] = col end
  end
  if #viewers > 0 then UI.setAttribute("calc", "visibility", table.concat(viewers, "|")) end
  UI.setAttribute("calc", "active", #viewers > 0 and "true" or "false")
  if on then return refreshCalc(true) end
  calcPicking[c], calcMenus[c] = nil, nil
  showCalcMenus()
  for _, side in ipairs({ "att", "def" }) do
    if calcSuggest[side] and calcSuggest[side].color == c then
      calcSuggest[side] = nil
      showSuggestions(side)
    end
  end
end

-- A box typed into: what it means is kept and shown to everyone (a name as the Pokémon found: the first in its list).
function calcEdited(_, value, id)
  local key = tostring(id or ""):match("^calcIn_(%w+)$")
  if not CALC_FIELDS[key] then return end
  calcState[key] = calcParse(key, value)
  UI.setAttribute(id, "text", calcText(key))
  refreshCalc()
  local sug = calcSuggest[key]
  if sug then   -- the names' list goes a moment later: leaving the box by clicking a name in it must still pick it
    Wait.time(function()
      if calcSuggest[key] == sug then
        calcSuggest[key] = nil
        showSuggestions(key)
      end
    end, 0.5)
  end
end

-- Typing a name: the matching Pokémon in a list under the box.
function calcTyping(player, value, id)
  local side = tostring(id or ""):match("^calcIn_(%a+)$")
  if (side ~= "att" and side ~= "def") or not player then return end
  value = tostring(value or "")
  if value == calcText(side) then return end   -- (the box being set to the name chosen)
  local names = {}
  if value:find("%S") and catalog.dex then
    local _, hits = search("dex", value, 0)
    for _, h in ipairs(hits) do
      if stats[h.name] then names[#names + 1] = h.name end
      if #names == CALC_SUGGEST then break end
    end
  end
  calcSuggest[side] = #names > 0 and { color = player.color, names = names } or nil
  showSuggestions(side)
end

-- A name clicked in that list.
function calcSuggestPick(_, button, id)
  if NOT_LEFT[button] then return end
  local side, i = tostring(id or ""):match("^calcSugRow_(%a+)_(%d+)$")
  local sug = side and calcSuggest[side]
  local name = sug and sug.names[tonumber(i)]
  if not name then return end
  calcState[side], calcSuggest[side] = name, nil
  showSuggestions(side)
  refreshCalc(true)
end

-- A type chip clicked (the defender's types, the attacker's move): its list opens under it (again: it closes).
function calcMenu(player, button, id)
  if NOT_LEFT[button] then return end
  local key = tostring(id or ""):match("^calcSel_(%w+)$")
  if not CALC_MENUS[key] then return end
  local c = player.color
  calcMenus[c] = (calcMenus[c] ~= key) and key or nil
  showCalcMenus()
end

-- A choice in a type list.
function calcOption(player, button, id)
  if NOT_LEFT[button] then return end
  local key, i = tostring(id or ""):match("^calcOpt_(%w+)_(%d+)$")
  local o = CALC_MENUS[key or ""] and CALC_MENUS[key].options[tonumber(i)]
  if not o then return end
  calcState[key] = o.value
  if calcMenus[player.color] == key then calcMenus[player.color] = nil end
  showCalcMenus()
  refreshCalc()
end

-- A − or + beside a number (a stage, the height difference, the distance walked): one down or up, within its limits.
function calcStep(_, button, id)
  if NOT_LEFT[button] then return end
  local key, way = tostring(id or ""):match("^calcStep_(%w+)_([mp])$")
  local f = CALC_FIELDS[key or ""]
  if not (f and f.step) then return end
  local n = math.max(f.lo, math.min(f.hi, (calcState[key] or 0) + (way == "p" and 1 or -1)))
  calcState[key] = n ~= 0 and n or nil
  refreshCalc()
end

-- A button in a row of choices (the crit, the side attacked from and how many times, the attack's distance).
function calcSeg(_, button, id)
  if NOT_LEFT[button] then return end
  local key, i = tostring(id or ""):match("^calcSeg_(%a+)_(%d+)$")
  local o = CALC_SEGS[key or ""] and CALC_SEGS[key][tonumber(i)]
  if not o then return end
  local s = calcState
  local part = DIR_PARTS[s.dir or "Front"] or DIR_PARTS.Front
  if key == "crit" then
    s.crit = o.value
  elseif key == "face" then
    s.dir = dirName(o.value, part[2])
  elseif key == "times" then
    s.dir = dirName(part[1], o.value)
  elseif key == "dist" then
    s.dist = o.value > 0 and o.value or nil
  end
  refreshCalc()
end

-- Swap attacker and defender (with their SPD stage and override, as the sheet's Swap does).
function calcSwap(_, button)
  if NOT_LEFT[button] then return end
  local s = calcState
  s.att, s.def = s.def, s.att
  s.aspdStage, s.dspdStage = s.dspdStage, s.aspdStage
  s.aspdOvr, s.dspdOvr = s.dspdOvr, s.aspdOvr
  refreshCalc(true)
end

-- Blank every input but the two Pokémon (the sheet's Clear).
function calcClear(_, button)
  if NOT_LEFT[button] then return end
  calcState = { att = calcState.att, def = calcState.def }
  refreshCalc(true)
end

-- Pick (inside a name box): the next left-click on a Pokémon on the table puts it there (again: never mind).
function calcPick(player, button, id)
  if NOT_LEFT[button] then return end
  local side = tostring(id or ""):match("^calcPick_(%a+)$")
  local c = player.color
  calcPicking[c] = (calcPicking[c] ~= side) and side or nil
  refreshCalc()
end

-- A Pokémon clicked while picking: its name in that side's box (a defender that has taken damage: its HP too).
function calcFromFigure(c, obj)
  local side = calcPicking[c]
  calcPicking[c] = nil
  local st = figureState(obj)
  if side and stats[st.pokemon or ""] then
    calcState[side] = st.pokemon
    if side == "def" then
      calcState.hpOvr = (st.hp and st.maxHp and st.hp < st.maxHp) and st.hp or nil
    end
  end
  refreshCalc(true)
end

-- The panel: one for everyone, hanging from the dock like the others. Five cards down it, everything placed by hand:
--   the attacker and the defender: the name (typed, or Pick), the Pokémon's types, its move; the four numbers the
--     attack uses, each a box showing the Pokémon's own number until another is typed over it, with its stage
--     under it; the rest of its stats; its three extra multipliers
--   the attack: the side it comes from, the crit, its distance, the height difference, the d20, the distance walked
--   the result: accuracy, damage (with the move's type against the defender), the HP left and its bar
--   the defender's multiplier against every type
-- The names' lists and the type lists come last in the XML, so they are drawn over what's below them.
function calcXml()
  local v = calcView()
  local out, popups = {}, {}
  local function rect(x, y, w, h)
    return string.format('rectAlignment="UpperLeft" offsetXY="%d %d" width="%d" height="%d"', x, -y, w, h)
  end
  local function idAttr(id) return id and (' id="' .. id .. '"') or "" end
  local function panel(x, y, w, h, color, inner, id)
    out[#out + 1] = string.format('<Panel%s %s color="%s">%s</Panel>', idAttr(id), rect(x, y, w, h), color, inner or "")
  end
  local function text(x, y, w, h, str, size, ink, align, bold, id)
    out[#out + 1] = string.format('<Text%s %s fontSize="%d"%s color="%s" alignment="%s">%s</Text>', idAttr(id),
      rect(x, y, w, h), size, bold and ' fontStyle="Bold"' or "", (id and v.color[id]) or ink, align or "MiddleCenter",
      xmlText((id and v.text[id]) or str or ""))
  end
  -- a typed box: a see-through text box on a dark well; `extra`: room kept at its right and what goes there (the
  -- text then starts at the left, a little in)
  local function well(x, y, w, h, key, size, extra)
    local id = "calcIn_" .. key
    panel(x, y, w, h, v.color["calcWell_" .. key] or CALC_WELL, string.format('<InputField id="%s" onEndEdit="calcEdited"%s rectAlignment="MiddleLeft" '
      .. 'offsetXY="%d 0" width="%d" height="%d" fontSize="%d" textColor="%s" textAlignment="%s" colors="%s" '
      .. 'selectionColor="#8DB8F766" characterLimit="30" placeholder="%s" text="%s"/>%s', id,
      extra and ' onValueChanged="calcTyping"' or "", extra and 6 or 0, w - (extra and (extra.w + 6) or 0), h, size,
      CALC_INK, extra and "MiddleLeft" or "MiddleCenter", CALC_CLEAR,
      xmlText(v.hint[id] or (extra and "Type a name...") or " "), xmlText(v.text[id]),
      extra and extra.xml or ""), v.color["calcWell_" .. key] and ("calcWell_" .. key))
  end
  local function push(x, y, w, h, id, label, onClick, size, bold)   -- a button
    out[#out + 1] = string.format('<Button%s %s onClick="%s" text="%s" fontSize="%d"%s textColor="%s" colors="%s" '
      .. 'padding="0 0 0 0"/>', idAttr(id), rect(x, y, w, h), onClick, xmlText(label), size,
      bold and ' fontStyle="Bold"' or "", (id and v.textColor[id]) or CALC_OFF_INK, (id and v.colors[id]) or CALC_OFF)
  end
  -- a type's chip; with `key` it is a button that opens that type list (a white line under it while changed)
  local function chip(x, y, w, h, name, key)
    if not key then
      return panel(x, y, w, h, v.color["calcTBg_" .. name], string.format('<Text id="calcT_%s" fontSize="12" '
        .. 'fontStyle="Bold" color="%s" alignment="MiddleCenter">%s</Text>', name, v.color["calcT_" .. name],
        xmlText(v.text["calcT_" .. name])), "calcTBg_" .. name)
    end
    local id = "calcSel_" .. key
    panel(x, y, w, h, v.color["calcSelBg_" .. key], string.format('<Button id="%s" onClick="calcMenu" width="100%%" '
      .. 'height="100%%" text="%s" fontSize="12" fontStyle="Bold" textColor="%s" colors="%s" padding="0 0 0 0"/>'
      .. '<Panel id="calcSelMark_%s" rectAlignment="LowerCenter" width="%d" height="2" color="%s"/>', id,
      xmlText(v.text[id]), v.textColor[id], CALC_FLAT, key, w, v.color["calcSelMark_" .. key]), "calcSelBg_" .. key)
  end
  local function stepper(x, y, w, h, key, bw)   -- − number +
    push(x, y, bw, h, "calcStep_" .. key .. "_m", "−", "calcStep", 14, true)
    text(x + bw, y, w - 2 * bw, h, nil, 13, nil, "MiddleCenter", true, "calcVal_" .. key)
    push(x + w - bw, y, bw, h, "calcStep_" .. key .. "_p", "+", "calcStep", 14, true)
  end
  local function segments(x, y, w, h, key, gap)   -- a row of choices, x..x+w
    local n = #CALC_SEGS[key]
    local bw = (w - (n - 1) * gap) / n
    for i, o in ipairs(CALC_SEGS[key]) do
      push(math.floor(x + (i - 1) * (bw + gap) + 0.5), y, math.floor(bw + 0.5), h, "calcSeg_" .. key .. "_" .. i, o.label,
        "calcSeg", 13)
    end
  end
  -- A card: what's added between `open` and `close` goes inside it, placed from the card's own corner.
  local outer = nil
  local function open() outer, out = out, {} end
  local function close(x, y, w, h, color)
    local inner = table.concat(out, "\n    ")
    out, outer = outer, nil
    out[#out + 1] = string.format('<Panel %s color="%s">\n    %s\n  </Panel>', rect(x, y, w, h), color, inner)
  end

  local P, W = PANEL_PAD, CALC_W
  local y = P
  out[#out + 1] = string.format('<Text class="title" %s>Damage Calculator</Text>', rect(P, y, W - 170, 28))
  push(P + W - 152, y + 2, 56, 24, "calcSwap", "Swap", "calcSwap", 13)
  push(P + W - 92, y + 2, 56, 24, "calcClear", "Clear", "calcClear", 13)
  out[#out + 1] = string.format('<Button class="close" %s onClick="closePanel" text="X"/>', rect(P + W - 28, y, 28, 28))
  y = y + 34

  -- the two Pokémon
  local nameCells, menuCells = {}, {}
  local X = 11   -- from a card's left edge to what's in it (past the stripe); 8 at its right
  for _, side in ipairs({ "att", "def" }) do
    local card, att, H = CALC_CARDS[side], side == "att", 168
    open()
    panel(0, 0, 3, H, att and CALC_ATT or CALC_DEF)
    text(X, 7, 200, 16, card.title, 11, att and CALC_ATT or CALC_DEF, "MiddleLeft", true)
    -- the name, with Pick inside its box; the Pokémon's two types at the right
    well(X, 26, 238, 32, side, 15, { w = 50, xml = string.format('<Button id="calcPick_%s" onClick="calcPick" '
      .. 'rectAlignment="MiddleRight" offsetXY="-4 0" width="44" height="24" text="Pick" fontSize="12" textColor="%s" '
      .. 'colors="%s"/>', side, v.textColor["calcPick_" .. side], v.colors["calcPick_" .. side]) })
    nameCells[side] = { x = P + X, y = y + 26, w = 238, h = 32 }
    for i, t in ipairs({ "p", "s" }) do
      local cx = W - 8 - (3 - i) * 74 + 4
      if att then
        chip(cx, 30, 70, 24, "att_" .. t)
      else
        chip(cx, 30, 70, 24, nil, t .. "Type")
        menuCells[t .. "Type"] = { x = P + cx, y = y + 30, w = 70, h = 24 }
      end
    end
    -- its move: the type, then the name and class
    if att then
      chip(X, 64, 70, 22, nil, "mType")
      menuCells.mType = { x = P + X, y = y + 64, w = 70, h = 22 }
    else
      chip(X, 64, 70, 22, "def_m")
    end
    text(X + 80, 64, W - X - 88, 22, nil, 13, CALC_SOFT, "MiddleLeft", false, "calcMove_" .. side)
    -- the four numbers the attack uses: the box that replaces each, its stage under it
    for i, t in ipairs(card.live) do
      local tx = X + (i - 1) * 54
      text(tx, 92, 50, 14, t[1], 10, CALC_DIM, "MiddleCenter", true)
      well(tx, 106, 50, 30, t[2], 14)
      if t[3] then stepper(tx, 140, 50, 20, t[3], 16) end
    end
    panel(X + 217, 94, 1, 64, "#343A3F")
    -- the rest of its stats, and its extra multipliers under them
    local rx = X + 222
    for i, st in ipairs(card.shown) do
      text(rx + (i - 1) * 44, 92, 44, 14, st[1], 10, CALC_DIM, "MiddleCenter", true)
      text(rx + (i - 1) * 44, 106, 44, 20, nil, 13, CALC_SOFT, "MiddleCenter", false, "calcStat_" .. side .. "_" .. st[2])
    end
    text(rx + 2, 130, 70, 30, "Multipliers", 11, CALC_DIM, "MiddleLeft", true)
    for i = 1, 3 do well(rx + 72 + (i - 1) * 49, 130, 46, 30, card.misc .. i, 13) end
    close(P, y, W, H, CALC_CARD)
    y = y + H + 6
  end

  -- the attack
  do
    local H, L, R = 108, 70, 268   -- the labels' width; where the right half starts
    open()
    text(X, 8, L, 28, "Direction", 12, CALC_SOFT, "MiddleLeft")
    segments(X + L, 8, 190, 28, "face", 2)
    segments(X + R, 8, W - 8 - X - R, 28, "times", 2)
    text(X, 40, L, 28, "Critical", 12, CALC_SOFT, "MiddleLeft")
    segments(X + L, 40, 190, 28, "crit", 2)
    text(X + R, 40, 62, 28, "Dropoff", 12, CALC_SOFT, "MiddleLeft")
    segments(X + R + 62, 40, W - 8 - X - R - 62, 28, "dist", 2)
    text(X, 72, L, 28, "Height", 12, CALC_SOFT, "MiddleLeft")
    stepper(X + L, 74, 84, 24, "height", 24)
    text(X + L + 100, 72, 34, 28, "d20", 12, CALC_SOFT, "MiddleLeft")
    well(X + L + 134, 72, 56, 28, "d20", 13)
    text(X + R, 72, 62, 28, "Walked", 12, CALC_SOFT, "MiddleLeft")
    stepper(X + R + 62, 74, W - 8 - X - R - 62, 24, "walk", 24)
    close(P, y, W, H, CALC_CARD)
    y = y + H + 6
  end

  -- the result
  do
    local H = 90
    open()
    text(X, 8, 100, 14, "ACCURACY", 10, CALC_DIM, "MiddleLeft", true)
    text(X, 22, 110, 38, nil, 28, CALC_INK, "MiddleLeft", true, "calcAcc")
    text(X + 120, 8, 100, 14, "DAMAGE", 10, CALC_DIM, "MiddleLeft", true)
    text(X + 120, 22, 140, 38, nil, 28, CALC_INK, "MiddleLeft", true, "calcDmg")
    panel(X + 120, 62, 110, 18, v.color.calcEffBg, string.format('<Text id="calcEff" fontSize="11" fontStyle="Bold" '
      .. 'color="%s" alignment="MiddleCenter">%s</Text>', v.color.calcEff, xmlText(v.text.calcEff)), "calcEffBg")
    local bx = W - 8 - CALC_BAR
    text(bx, 8, 100, 14, "FINAL HP", 10, CALC_DIM, "MiddleLeft", true)
    text(bx, 22, 110, 38, nil, 28, CALC_INK, "MiddleLeft", true, "calcHp")
    text(bx + 110, 36, CALC_BAR - 110, 22, nil, 13, CALC_DIM, "MiddleRight", false, "calcHpMax")
    panel(bx, 66, CALC_BAR, 10, CALC_WELL, string.format(
      '<Panel id="calcBarLeft" active="%s" rectAlignment="MiddleLeft" width="%d" height="10" color="%s"/>'
      .. '<Panel id="calcBarLost" active="%s" rectAlignment="MiddleLeft" offsetXY="%s" width="%d" height="10" color="#8E2A22"/>',
      v.active.calcBarLeft and "true" or "false", v.width.calcBarLeft, v.color.calcBarLeft,
      v.active.calcBarLost and "true" or "false", v.offset.calcBarLost, v.width.calcBarLost))
    close(P, y, W, H, CALC_CARD)
    y = y + H + 6
  end

  -- the defender's multiplier against each type
  do
    local H = 106
    open()
    text(X, 7, 200, 14, "DEFENDER TAKES", 10, CALC_DIM, "MiddleLeft", true)
    for i, t in ipairs(CALC_TYPES) do
      local cx, cy = 10 + ((i - 1) % 9) * 49, i <= 9 and 24 or 64
      panel(cx, cy, 48, 16, TYPE_COLORS[t], string.format('<Text fontSize="10" fontStyle="Bold" color="#FFFFFF" '
        .. 'alignment="MiddleCenter">%s</Text>', t))
      panel(cx, cy + 16, 48, 20, v.color["calcTypeBg_" .. i], string.format('<Text id="calcType_%d" fontSize="12" '
        .. 'fontStyle="Bold" color="%s" alignment="MiddleCenter">%s</Text>', i, v.color["calcType_" .. i],
        v.text["calcType_" .. i]), "calcTypeBg_" .. i)
    end
    close(P, y, W, H, CALC_CARD)
    y = y + H
  end
  local height = y + P

  -- the names matching what's typed, under each name box
  for _, side in ipairs({ "att", "def" }) do
    local r, rows = nameCells[side], {}
    for i = 1, CALC_SUGGEST do
      rows[i] = string.format('<Panel id="calcSugCell_%s_%d" %s color="#2B3136"><Button id="calcSugRow_%s_%d" '
        .. 'onClick="calcSuggestPick" width="100%%" height="100%%" text=" " fontSize="13" textColor="%s" '
        .. 'textAlignment="MiddleLeft" padding="8 0 0 0" colors="%s"/></Panel>', side, i,
        rect(1, 1 + (i - 1) * (CALC_MENU_ROW + 1), r.w, CALC_MENU_ROW), side, i, CALC_INK, CALC_FLAT)
    end
    popups[#popups + 1] = string.format('<Panel id="calcSug_%s" active="false" %s color="%s">%s</Panel>', side,
      rect(r.x - 1, r.y + r.h, r.w + 2, CALC_SUGGEST * (CALC_MENU_ROW + 1) + 1), CALC_LINE, table.concat(rows))
  end
  -- each type list, under its chip (kept inside the panel)
  for _, key in ipairs(CALC_MENU_ORDER) do
    local m, r, opts = CALC_MENUS[key], menuCells[key], {}
    local cw = CALC_TYPE_OPTION
    for i, o in ipairs(m.options) do
      local col, row = (i - 1) % m.cols, math.floor((i - 1) / m.cols)
      local bg, ink = typeCell(o.value)
      if not o.value then bg, ink = "#2B3136", CALC_INK end
      opts[i] = string.format('<Panel %s color="%s"><Button id="calcOpt_%s_%d" onClick="calcOption" width="100%%" '
        .. 'height="100%%" text="%s" fontSize="12" textColor="%s" colors="%s" padding="0 0 0 0"/></Panel>',
        rect(1 + col * (cw + 1), 1 + row * (CALC_MENU_ROW + 1), cw, CALC_MENU_ROW), bg, key, i, xmlText(o.label), ink,
        CALC_FLAT)
    end
    for i = #m.options + 1, math.ceil(#m.options / m.cols) * m.cols do   -- the last row's empty places
      opts[i] = string.format('<Panel %s color="#2B3136"/>', rect(1 + ((i - 1) % m.cols) * (cw + 1),
        1 + math.floor((i - 1) / m.cols) * (CALC_MENU_ROW + 1), cw, CALC_MENU_ROW))
    end
    local mw = m.cols * (cw + 1) + 1
    popups[#popups + 1] = string.format('<Panel id="calcMenu_%s" active="false" %s color="%s">%s</Panel>', key,
      rect(math.min(r.x - 1, P + W - mw), r.y + r.h, mw, math.ceil(#m.options / m.cols) * (CALC_MENU_ROW + 1) + 1),
      CALC_LINE, table.concat(opts))
  end

  local viewers = {}
  for _, col in ipairs(COLORS) do
    if calcViewers[col] then viewers[#viewers + 1] = col end
  end
  return string.format('<Panel id="calc" active="%s"%s rectAlignment="UpperRight" width="%d" height="%d" '
    .. 'color="#141414F2" outline="#303030" outlineSize="1 1">\n  %s\n  %s\n</Panel>\n',
    #viewers > 0 and "true" or "false", #viewers > 0 and (' visibility="' .. table.concat(viewers, "|") .. '"') or "",
    W + 2 * P, height, table.concat(out, "\n  "), table.concat(popups, "\n  "))
end


----------------------------------------------------------------------------------------------------
-- The filter search (the toolbar's magnifying glass): the sheet's filterSearch tab. Each player has their own
-- (what they look for is theirs); the panels are built DB_SLOTS times and lent to the players who have it open.
--   Filters, all of which must hold: a type (the Pokémon's first or second), the move's type, its class (the
--     sheet's Physical / Physical, Contact / Physical, Noncontact / Special, found anywhere in the class), a
--     minimum for HP, ATK, DEF, SPD, BST, RNG, PWR, ACC, eATK (ATK x PWR) and eDEF (HP x DEF), typed under each
--     column (a move with no number for its power or accuracy passes, as in the sheet), and text found anywhere
--     in the name, the move's name, its coverage, its text, an ability's name or an ability's text.
--   The list: DB_PAGE Pokémon at a time, sorted by the column whose heading was clicked (again: the other way
--     round; the sheet's own order to begin with, BST from the top). Pokémon level on that column stay in
--     Pokédex order (the sheet's Sort Key; it and the sheet's AD BST aren't shown: the user didn't want them).
--   Under the list, the Pokémon clicked (or the first listed): its move's text and its abilities with theirs.
-- A narrow text box can't show its text (a text box keeps 10 clear at each side of it), so the boxes for the
-- minimums are wider than they look, inside a <Mask> that cuts them off, for the eye and for the pointer.
----------------------------------------------------------------------------------------------------
DB_SLOTS, DB_PAGE = 4, 8
-- the columns of numbers, each with a minimum typed under it: key, heading, width
DB_COLS = { { "hp", "HP", 33 }, { "atk", "ATK", 37 }, { "def", "DEF", 37 }, { "spd", "SPD", 37 }, { "bst", "BST", 41 },
  { "rng", "RNG", 40 }, { "pwr", "PWR", 40 }, { "acc", "ACC", 39 }, { "eatk", "eATK", 47 }, { "edef", "eDEF", 49 } }
DB_TEXTS = { "name", "move", "cov", "mtext", "ability", "atext" }   -- typed filters: text found anywhere
DB_CLASSES = { { label = "Any" }, { value = "physical", label = "Physical" }, { value = "physical, contact", label = "Contact" },
  { value = "physical, noncontact", label = "Noncontact" }, { value = "special", label = "Special" } }
DB_SORT_UP = { lname = true }   -- columns first sorted from the lowest (the rest from the highest)
DB_STRIPES, DB_PICKED = { "#1F2326", "#252A2E" }, "#2B4263"   -- the rows' two shades, and the one shown below
dbState = dbState or {}   -- colour -> { f = the filters, sort, desc, page, pick = the Pokémon shown below }
-- which panel each player has, who has each panel, what each panel shows now (only what changes is set), and
-- which of its two type lists is open
dbSlotOf, dbSlotUser, dbCache, dbMenu = {}, {}, {}, {}
dbRows = nil   -- every Pokémon as the search reads it (made from the stats when first needed)

-- Every Pokémon with what the search filters, sorts and shows (text also in lower case, to find in).
function dbData()
  if dbRows then return dbRows end
  local rows = {}
  local cards = catalog.abilities and catalog.abilities.index or {}
  for name, p in pairs(stats) do
    local m = p.move or {}
    local pwr, acc = tonumber(m.power or ""), tonumber(m.acc or "")
    local r = { name = name, lname = name:lower(), key = p.key or 100000, hp = p.hp or 0, atk = p.atk or 0,
      def = p.def or 0, spd = p.spd or 0, rng = p.rng or 0, pwr = pwr, acc = acc, pwrText = m.power or "",
      accText = m.acc or "", t1 = (p.types or {})[1], t2 = (p.types or {})[2], mtype = m.type, move = m.name or "",
      cov = m.cov or "", class = m.class or "", mtext = m.text or "", abilities = p.abilities or {} }
    r.bst, r.eatk, r.edef = r.hp + r.atk + r.def + r.spd, r.atk * (pwr or 0), r.hp * r.def
    r.lmove, r.lcov, r.lclass, r.lmtext = r.move:lower(), r.cov:lower(), r.class:lower(), r.mtext:lower()
    local names, texts = {}, {}
    for i, a in ipairs(r.abilities) do
      names[i], texts[i] = a:lower(), ((cards[a] or {}).effect or ""):lower()
    end
    r.lability, r.latext = table.concat(names, "\n"), table.concat(texts, "\n")
    rows[#rows + 1] = r
  end
  dbRows = rows
  return rows
end

-- The Pokémon that pass a player's filters, in their order.
function dbSearch(st)
  local f, q, hits = st.f, {}, {}
  for _, k in ipairs(DB_TEXTS) do
    if type(f[k]) == "string" and f[k]:find("%S") then q[k] = f[k]:lower():gsub("^%s+", ""):gsub("%s+$", "") end
  end
  for _, r in ipairs(dbData()) do
    local ok = true
    if f.type and r.t1 ~= f.type and r.t2 ~= f.type then ok = false end
    if ok and f.mtype and r.mtype ~= f.mtype then ok = false end
    if ok and f.class and not r.lclass:find(f.class, 1, true) then ok = false end
    if ok and q.name and not r.lname:find(q.name, 1, true) then ok = false end
    if ok and q.move and not r.lmove:find(q.move, 1, true) then ok = false end
    if ok and q.cov and not r.lcov:find(q.cov, 1, true) then ok = false end
    if ok and q.mtext and not r.lmtext:find(q.mtext, 1, true) then ok = false end
    if ok and q.ability and not r.lability:find(q.ability, 1, true) then ok = false end
    if ok and q.atext and not r.latext:find(q.atext, 1, true) then ok = false end
    if ok then
      for _, col in ipairs(DB_COLS) do
        local least, v = f[col[1]], r[col[1]]
        if type(least) == "number" and v and v < least then
          ok = false
          break
        end
      end
    end
    if ok then hits[#hits + 1] = r end
  end
  local key, desc = st.sort, st.desc
  table.sort(hits, function(a, b)
    local x, y = a[key], b[key]
    if x == y then return a.key < b.key end
    if x == nil then return false end   -- (no number: last)
    if y == nil then return true end
    if desc then return x > y end
    return x < y
  end)
  return hits
end

local function dbNew()
  return { f = {}, sort = "bst", desc = true, page = 1 }   -- (the sheet's own order: BST, descending)
end

-- Set something a panel shows, unless it already shows it. (A button's text colour is lost with its text.)
local function dbSet(slot, id, attr, value)
  local cache, k = dbCache[slot], id .. "." .. attr
  if cache[k] == value then return end
  cache[k] = value
  if attr == "text" then cache[id .. ".textColor"] = nil end
  UI.setAttribute(id, attr, value)
end

local function dbChipColors(t, none)
  if TYPE_COLORS[t or ""] then return TYPE_COLORS[t], "#FFFFFF" end
  return none or "#00000000", CALC_DIM
end

-- Show a player's search in their panel (the typed boxes too, with `inputs`: when the panel is lent or cleared).
function refreshDb(c, inputs)
  local s, st = dbSlotOf[c], dbState[c]
  if not (s and st) then return end
  local f, hits = st.f, dbSearch(st)
  local pages = math.max(1, math.ceil(#hits / DB_PAGE))
  st.page = math.max(1, math.min(pages, st.page or 1))
  local function id(name, i) return name .. "_" .. s .. (i and ("_" .. i) or "") end
  if inputs then
    for _, k in ipairs(DB_TEXTS) do UI.setAttribute(id("dbIn", k), "text", f[k] or "") end
    for _, col in ipairs(DB_COLS) do
      UI.setAttribute(id("dbIn", col[1]), "text", f[col[1]] and calcNum(f[col[1]]) or "")
    end
  end
  -- the two type filters, and the type list (the one open, under its chip)
  for _, k in ipairs({ "type", "mtype" }) do
    local bg, ink = dbChipColors(f[k], CALC_WELL)
    dbSet(s, id("dbSel", k), "text", f[k] or "Any")
    dbSet(s, id("dbSelBg", k), "color", bg)
    dbSet(s, id("dbSel", k), "textColor", f[k] and ink or CALC_SOFT)
  end
  if dbMenu[s] then dbSet(s, id("dbMenu"), "offsetXY", DB_MENU_AT[dbMenu[s]]) end
  dbSet(s, id("dbMenu"), "active", dbMenu[s] and "true" or "false")
  for i, o in ipairs(DB_CLASSES) do
    local on = o.value == f.class
    dbSet(s, id("dbClass", i), "colors", on and CALC_ON or CALC_OFF)
    dbSet(s, id("dbClass", i), "textColor", on and CALC_ON_INK or CALC_OFF_INK)
  end
  -- the headings: the one the list is sorted by lit, with the way it runs
  for _, h in ipairs(DB_HEADS) do
    local on = st.sort == h[1]
    dbSet(s, id("dbSort", h[1]), "text", h[2] .. (on and (st.desc and "▼" or "▲") or ""))
    dbSet(s, id("dbSort", h[1]), "colors", on and CALC_ON or CALC_OFF)
    dbSet(s, id("dbSort", h[1]), "textColor", on and CALC_ON_INK or CALC_OFF_INK)
  end
  -- the list; the Pokémon shown below is the one clicked while it is among those found, else the first listed
  local first = (st.page - 1) * DB_PAGE
  local shown = hits[first + 1] and hits[first + 1].name
  for _, r in ipairs(hits) do
    if r.name == st.pick then shown = r.name end
  end
  for i = 1, DB_PAGE do
    local r = hits[first + i]
    dbSet(s, id("dbRowBg", i), "active", r and "true" or "false")
    if r then
      dbSet(s, id("dbRowBg", i), "color", r.name == shown and DB_PICKED or DB_STRIPES[i % 2 + 1])
      dbSet(s, id("dbN", i), "text", r.name)
      for n, t in ipairs({ r.t1 or "", r.t2 or "", r.mtype or "" }) do
        local bg, ink = dbChipColors(t)
        dbSet(s, id("dbT" .. n, i), "text", t)
        dbSet(s, id("dbT" .. n, i), "color", ink)
        dbSet(s, id("dbT" .. n .. "Bg", i), "color", bg)
      end
      for _, col in ipairs(DB_COLS) do
        local v = r[col[1]]
        if col[1] == "pwr" then v = r.pwrText elseif col[1] == "acc" then v = r.accText else v = calcNum(v) end
        dbSet(s, id("dbV", i .. "_" .. col[1]), "text", v)
      end
      dbSet(s, id("dbMv", i), "text", r.move .. "   ·   " .. r.cov .. "   ·   " .. r.class)
      dbSet(s, id("dbAb", i), "text", table.concat(r.abilities, "  /  "))
    end
  end
  local last = math.min(#hits, first + DB_PAGE)
  dbSet(s, id("dbCount"), "text", #hits == 0 and "None found" or ((first + 1) .. " – " .. last .. " of " .. #hits))
  for _, way in ipairs({ { "p", st.page > 1 }, { "n", st.page < pages } }) do
    dbSet(s, id("dbPage", way[1]), "textColor", way[2] and CALC_OFF_INK or CALC_NO_INK)
  end
  -- the Pokémon shown below
  local p = shown and stats[shown]
  local m = p and p.move or {}
  local cards = catalog.abilities and catalog.abilities.index or {}
  dbSet(s, id("dbDName"), "text", shown or "")
  for n, t in ipairs({ p and p.types[1] or "", p and p.types[2] or "", m.type or "" }) do
    local bg, ink = dbChipColors(t)
    dbSet(s, id("dbDT" .. n), "text", t)
    dbSet(s, id("dbDT" .. n), "color", ink)
    dbSet(s, id("dbDT" .. n .. "Bg"), "color", bg)
  end
  dbSet(s, id("dbDMove"), "text", p and ((m.name or "") .. "   ·   PWR " .. (m.power or "") .. "   ·   ACC " .. (m.acc or "")
    .. "   ·   " .. (m.cov or "") .. "   ·   " .. (m.class or "")) or "")
  dbSet(s, id("dbDText"), "text", m.text or "")
  for i = 1, 3 do
    local a = p and (p.abilities or {})[i]
    dbSet(s, id("dbDA", i), "text", a or "")
    dbSet(s, id("dbDAT", i), "text", a and (cards[a] or {}).effect or "")
  end
end

-- The stats or the ability cards arrived (again): the search reads them afresh.
function dbReload()
  dbRows = nil
  for c in pairs(dbSlotOf) do refreshDb(c) end
end

-- Show or hide the search for one player: a free panel is lent to them, and given back.
function setDbShown(c, on)
  local s = dbSlotOf[c]
  if on then
    if s then return end
    for i = 1, DB_SLOTS do
      if not dbSlotUser[i] then
        s = i
        break
      end
    end
    if not s then return end   -- (every panel is in use)
    dbSlotOf[c], dbSlotUser[s], dbCache[s], dbMenu[s] = s, c, {}, nil
    dbState[c] = dbState[c] or dbNew()
    UI.setAttribute("db_" .. s, "visibility", c)
    UI.setAttribute("db_" .. s, "active", "true")
    refreshDb(c, true)
  elseif s then
    dbSlotOf[c], dbSlotUser[s], dbMenu[s] = nil, nil, nil
    UI.setAttribute("db_" .. s, "active", "false")
  end
end

-- Whose panel an element of it belongs to, when it is the player using it: their colour, state, and the id's tail.
local function dbFrom(player, id, name)
  local s, tail = tostring(id or ""):match("^" .. name .. "_(%d+)_?(.*)$")
  local c = player and player.color
  if not (s and c and dbSlotUser[tonumber(s)] == c and dbState[c]) then return nil end
  return c, dbState[c], tail, tonumber(s)
end

-- A filter typed (as it is typed): text, or a number for a minimum.
function dbTyped(player, value, id)
  local c, st, key = dbFrom(player, id, "dbIn")
  if not c then return end
  value = tostring(value or "")
  local v = nil
  if value:find("%S") then
    v = value
    for _, col in ipairs(DB_COLS) do
      if col[1] == key then v = tonumber((value:gsub(",", "."))) end
    end
  end
  if st.f[key] == v then return end
  st.f[key], st.page = v, 1
  refreshDb(c)
end

-- A type chip: its list opens under it (again: it closes); a type in the list: Pokémon of that type only.
function dbTypeMenu(player, button, id)
  if NOT_LEFT[button] then return end
  local c, _, key, s = dbFrom(player, id, "dbSel")
  if not c then return end
  dbMenu[s] = dbMenu[s] ~= key and key or nil
  refreshDb(c)
end

function dbTypeOption(player, button, id)
  if NOT_LEFT[button] then return end
  local c, st, i, s = dbFrom(player, id, "dbOpt")
  if not (c and dbMenu[s]) then return end
  st.f[dbMenu[s]] = CALC_TYPES[tonumber(i) - 1]   -- (the first is "Any": none)
  st.page, dbMenu[s] = 1, nil
  refreshDb(c)
end

function dbClass(player, button, id)
  if NOT_LEFT[button] then return end
  local c, st, i = dbFrom(player, id, "dbClass")
  if not (c and DB_CLASSES[tonumber(i)]) then return end
  st.f.class, st.page = DB_CLASSES[tonumber(i)].value, 1
  refreshDb(c)
end

-- A heading: the list sorted by its column (again: the other way round).
function dbSort(player, button, id)
  if NOT_LEFT[button] then return end
  local c, st, key = dbFrom(player, id, "dbSort")
  if not c then return end
  if st.sort == key then st.desc = not st.desc else st.sort, st.desc = key, not DB_SORT_UP[key] end
  st.page = 1
  refreshDb(c)
end

function dbPage(player, button, id)
  if NOT_LEFT[button] then return end
  local c, st, way = dbFrom(player, id, "dbPage")
  if not c then return end
  st.page = st.page + (way == "n" and 1 or -1)
  refreshDb(c)
end

-- A Pokémon in the list: shown below.
function dbRowClick(player, button, id)
  if NOT_LEFT[button] then return end
  local c, st, i = dbFrom(player, id, "dbRow")
  if not c then return end
  local r = dbSearch(st)[(st.page - 1) * DB_PAGE + tonumber(i)]
  if not r then return end
  st.pick = r.name
  refreshDb(c)
end

-- Clear: every filter off and the sheet's own order again.
function dbClear(player, button, id)
  if NOT_LEFT[button] then return end
  local c = dbFrom(player, id, "dbClear")
  if not c then return end
  dbState[c] = dbNew()
  dbMenu[dbSlotOf[c]] = nil
  refreshDb(c, true)
end

-- The panel's measures: its width inside its padding; in the list's card, where the columns start.
DB_W = 684
DB_X = { name = 8, t1 = 170, t2 = 222, cols = 276 }
DB_HEADS = { { "lname", "Pokémon" } }   -- every heading that sorts: its column, its words
for _, col in ipairs(DB_COLS) do DB_HEADS[#DB_HEADS + 1] = { col[1], col[2] } end
DB_MENU_AT = {}   -- where the type list goes for each of the two chips (set as the panel is laid out)

-- One of the panels (all alike). Three cards: the filters that have no column, the list under its headings and
-- the filters typed under those, and the Pokémon shown. The type list comes last, so it is drawn over them.
function dbXml(s)
  local out, stack = {}, {}
  local function rect(x, y, w, h)
    return string.format('rectAlignment="UpperLeft" offsetXY="%d %d" width="%d" height="%d"', x, -y, w, h)
  end
  local function id(name, i) return name .. "_" .. s .. (i and ("_" .. i) or "") end
  local function panel(x, y, w, h, color, inner, pid)
    out[#out + 1] = string.format('<Panel%s %s color="%s">%s</Panel>', pid and (' id="' .. pid .. '"') or "",
      rect(x, y, w, h), color, inner or "")
  end
  -- text; with `fit` it shrinks (down to that size) rather than be cut off
  local function text(x, y, w, h, str, size, ink, align, bold, tid, fit)
    out[#out + 1] = string.format('<Text%s %s fontSize="%d"%s%s color="%s" alignment="%s">%s</Text>',
      tid and (' id="' .. tid .. '"') or "", rect(x, y, w, h), size, bold and ' fontStyle="Bold"' or "",
      fit and string.format(' resizeTextForBestFit="true" resizeTextMinSize="%d" resizeTextMaxSize="%d"', fit, size) or "",
      ink, align or "MiddleCenter", xmlText(str or ""))
  end
  -- a typed filter: a see-through text box on a dark well. A narrow one (no `align`: a number, centred) holds a
  -- text box wider than itself, cut off at the well's edges: a text box keeps 10 clear at each side of its text,
  -- which left a 30-wide box room for one digit.
  local function well(x, y, w, h, key, size, hint, align)
    local field = string.format('<InputField id="%s" onValueChanged="dbTyped" rectAlignment="%s" offsetXY="%d 0" '
      .. 'width="%d" height="%d" fontSize="%d" textColor="%s" textAlignment="%s" colors="%s" '
      .. 'selectionColor="#8DB8F766" characterLimit="40" placeholder="%s" text=""/>', id("dbIn", key),
      align and "MiddleLeft" or "MiddleCenter", align and 6 or 0, align and (w - 6) or (w + 18), h, size, CALC_INK,
      align or "MiddleCenter", CALC_CLEAR, xmlText(hint))
    if align then return panel(x, y, w, h, CALC_WELL, field) end
    out[#out + 1] = string.format('<Mask %s><Panel width="100%%" height="100%%" color="%s"/>%s</Mask>', rect(x, y, w, h),
      CALC_WELL, field)
  end
  local function push(x, y, w, h, bid, label, onClick, size, bold)
    out[#out + 1] = string.format('<Button id="%s" %s onClick="%s" text="%s" fontSize="%d"%s textColor="%s" colors="%s" '
      .. 'padding="0 0 0 0"/>', bid, rect(x, y, w, h), onClick, xmlText(label), size, bold and ' fontStyle="Bold"' or "",
      CALC_OFF_INK, CALC_OFF)
  end
  local function chip(x, y, w, h, tid, size)   -- a type: its colour behind its name
    panel(x, y, w, h, "#00000000", string.format('<Text id="%s" fontSize="%d" fontStyle="Bold" color="#FFFFFF" '
      .. 'alignment="MiddleCenter"></Text>', tid, size), (tid:gsub("^(db%a+%d)", "%1Bg")))
  end
  local function typeFilter(x, y, w, h, key)   -- a type to filter by: a chip that opens the type list
    panel(x, y, w, h, CALC_WELL, string.format('<Button id="%s" onClick="dbTypeMenu" width="100%%" height="100%%" '
      .. 'text="Any" fontSize="12" fontStyle="Bold" textColor="%s" colors="%s" padding="0 0 0 0"/>', id("dbSel", key),
      CALC_SOFT, CALC_FLAT), id("dbSelBg", key))
  end
  -- A box: what's added between `open` and `close` goes inside it, placed from its own corner.
  local function open() stack[#stack + 1], out = out, {} end
  local function close(x, y, w, h, color, pid)
    local inner = table.concat(out, "\n    ")
    out, stack[#stack] = stack[#stack], nil
    out[#out + 1] = string.format('<Panel%s %s color="%s">\n    %s\n  </Panel>', pid and (' id="' .. pid .. '"') or "",
      rect(x, y, w, h), color, inner)
  end
  local function label(x, y, w, str) text(x, y, w, 14, str, 10, CALC_DIM, "MiddleLeft", true) end

  local P, W = PANEL_PAD, DB_W
  local y = P
  out[#out + 1] = string.format('<Text class="title" %s>Filter Search</Text>', rect(P, y, W - 110, 28))
  push(P + W - 92, y + 2, 56, 24, id("dbClear"), "Clear", "dbClear", 13)
  out[#out + 1] = string.format('<Button class="close" %s onClick="closePanel" text="X"/>', rect(P + W - 28, y, 28, 28))
  y = y + 34

  -- the filters that have no column: the move, its type, coverage and class; the texts; the abilities
  do
    local H = 106
    open()
    label(8, 8, 150, "MOVE")
    well(8, 22, 150, 28, "move", 13, "Any", "MiddleLeft")
    label(164, 8, 76, "MOVE TYPE")
    typeFilter(164, 24, 76, 24, "mtype")
    DB_MENU_AT.mtype = (P + 164) .. " " .. -(y + 24 + 24)
    label(246, 8, 152, "COVERAGE")
    well(246, 22, 152, 28, "cov", 13, "Any", "MiddleLeft")
    label(404, 8, 100, "CLASS")
    local x = 404
    for i, w in ipairs({ 34, 57, 54, 71, 48 }) do
      push(x, 22, w, 28, id("dbClass", i), DB_CLASSES[i].label, "dbClass", 12)
      x = x + w + 2
    end
    label(8, 56, 230, "MOVE TEXT")
    well(8, 70, 230, 28, "mtext", 13, "Any words", "MiddleLeft")
    label(244, 56, 160, "ABILITY")
    well(244, 70, 160, 28, "ability", 13, "Any", "MiddleLeft")
    label(410, 56, 266, "ABILITY TEXT")
    well(410, 70, 266, 28, "atext", 13, "Any words", "MiddleLeft")
    close(P, y, W, H, CALC_CARD)
    y = y + H + 6
  end

  -- the list: headings that sort, the filters typed under them, then the Pokémon
  do
    local ROW = 40
    local H = 64 + DB_PAGE * ROW + 4 + 24 + 8
    open()
    push(DB_X.name, 8, 158, 22, id("dbSort", "lname"), "Pokémon", "dbSort", 10, true)
    text(DB_X.t1, 8, 102, 22, "TYPE", 10, CALC_DIM, "MiddleCenter", true)
    well(DB_X.name, 32, 158, 28, "name", 13, "Any name", "MiddleLeft")
    typeFilter(DB_X.t1, 34, 102, 24, "type")
    DB_MENU_AT.type = (P + DB_X.t1) .. " " .. -(y + 34 + 24)
    local x = DB_X.cols
    for _, col in ipairs(DB_COLS) do
      push(x, 8, col[3] - 2, 22, id("dbSort", col[1]), col[2], "dbSort", 10, true)
      well(x, 32, col[3] - 2, 28, col[1], 12, "min")
      x = x + col[3]
    end
    for i = 1, DB_PAGE do
      open()
      text(DB_X.name, 2, 154, 22, "", 13, CALC_INK, "MiddleLeft", true, id("dbN", i), 9)
      chip(DB_X.t1 - 4, 4, 50, 18, id("dbT1", i), 11)
      chip(DB_X.t2 - 4, 4, 50, 18, id("dbT2", i), 11)
      local cx = DB_X.cols - 4
      for _, col in ipairs(DB_COLS) do
        text(cx, 2, col[3] - 2, 22, "", 12, CALC_SOFT, "MiddleCenter", false, id("dbV", i .. "_" .. col[1]))
        cx = cx + col[3]
      end
      chip(DB_X.name, 23, 50, 14, id("dbT3", i), 10)
      text(DB_X.name + 56, 22, 336, 16, "", 11, CALC_DIM, "MiddleLeft", false, id("dbMv", i), 8)
      text(DB_X.name + 396, 22, W - 12 - DB_X.name - 396, 16, "", 11, CALC_DIM, "MiddleRight", false, id("dbAb", i), 8)
      out[#out + 1] = string.format('<Button id="%s" onClick="dbRowClick" rectAlignment="UpperLeft" offsetXY="0 0" '
        .. 'width="%d" height="%d" text="" colors="%s"/>', id("dbRow", i), W - 8, ROW - 2, CALC_FLAT)
      close(4, 64 + (i - 1) * ROW, W - 8, ROW - 2, DB_STRIPES[i % 2 + 1], id("dbRowBg", i))
    end
    local py = 64 + DB_PAGE * ROW + 4
    push(W / 2 - 110, py, 30, 24, id("dbPage", "p"), "◄", "dbPage", 12)
    text(W / 2 - 78, py, 156, 24, "", 12, CALC_SOFT, "MiddleCenter", false, id("dbCount"))
    push(W / 2 + 80, py, 30, 24, id("dbPage", "n"), "►", "dbPage", 12)
    close(P, y, W, H, CALC_CARD)
    y = y + H + 6
  end

  -- the Pokémon shown: its name and types, its move and the move's text, its abilities and theirs
  do
    local H = 204
    open()
    text(8, 8, 300, 24, "", 15, CALC_INK, "MiddleLeft", true, id("dbDName"), 10)
    chip(W - 8 - 124, 10, 60, 20, id("dbDT1"), 12)
    chip(W - 8 - 60, 10, 60, 20, id("dbDT2"), 12)
    chip(8, 38, 60, 18, id("dbDT3"), 11)
    text(76, 36, W - 84, 22, "", 12, CALC_SOFT, "MiddleLeft", false, id("dbDMove"), 9)
    text(8, 60, W - 16, 34, "", 12, CALC_SOFT, "UpperLeft", false, id("dbDText"), 8)
    for i = 1, 3 do
      local ay = 98 + (i - 1) * 34
      text(8, ay, 150, 30, "", 12, CALC_INK, "UpperLeft", true, id("dbDA", i), 9)
      text(162, ay, W - 170, 30, "", 12, CALC_SOFT, "UpperLeft", false, id("dbDAT", i), 8)
    end
    close(P, y, W, H, CALC_CARD)
    y = y + H
  end
  local height = y + P

  -- the type list (for whichever of the two chips was clicked): Any, then the 18 types
  local opts, cw, ch = {}, 62, 22
  for i = 1, 20 do
    local t = i > 1 and CALC_TYPES[i - 1] or nil
    local bg, ink = "#2B3136", CALC_INK
    if t then bg, ink = TYPE_COLORS[t], "#FFFFFF" end
    local place = rect(1 + ((i - 1) % 4) * (cw + 1), 1 + math.floor((i - 1) / 4) * (ch + 1), cw, ch)
    if i == 1 or t then
      opts[i] = string.format('<Panel %s color="%s"><Button id="%s" onClick="dbTypeOption" width="100%%" height="100%%" '
        .. 'text="%s" fontSize="12" textColor="%s" colors="%s" padding="0 0 0 0"/></Panel>', place, bg, id("dbOpt", i),
        t or "Any", ink, CALC_FLAT)
    else
      opts[i] = string.format('<Panel %s color="#2B3136"/>', place)
    end
  end
  out[#out + 1] = string.format('<Panel id="%s" active="false" %s color="%s">%s</Panel>', id("dbMenu"),
    rect(P, 0, 4 * (cw + 1) + 1, 5 * (ch + 1) + 1), CALC_LINE, table.concat(opts))

  return string.format('<Panel id="db_%d" active="false" rectAlignment="UpperRight" width="%d" height="%d" '
    .. 'color="#141414F2" outline="#303030" outlineSize="1 1">\n  %s\n</Panel>\n', s, W + 2 * P, height,
    table.concat(out, "\n  "))
end
