-- whole pieces by chance. Each weaver draws from lib/draws.lua; then the eight
-- are judged together, as the first piece would be: do their notes agree, is
-- there a calm bar and then a busy one, is anything left to say between the
-- kicks, does nobody repeat another. Many are made, the best is kept.

local M = {}

local Cloth, W, random
local floor, max, min, abs = math.floor, math.max, math.min, math.abs

M.HOW = { "a variation", "a new piece", "a far one" }

local draws = nil
local ROLES = { "kick", "bass", "snap", "hiss", "tick", "pluck", "reed", "pad" }

-- the draws as they are in the file: { rule, seed, phrase }
local function unpack_draws(s)
  local t = {}
  for i = 1, #s, 5 do
    t[#t + 1] = { tonumber(s:sub(i, i + 1), 16), tonumber(s:sub(i + 2, i + 3), 16), tonumber(s:sub(i + 4, i + 4)) }
  end
  return t
end

function M.init(cloth, weavers, list, rnd)
  Cloth, W, random = cloth, weavers, rnd or math.random
  draws = {}
  for role, s in pairs(list) do draws[role] = unpack_draws(s) end
end

local function chance(p) return random() < p end
-- one of a list where each is followed by its weight
local function among(t)
  local sum = 0
  for i = 2, #t, 2 do sum = sum + t[i] end
  local x = random() * sum
  for i = 2, #t, 2 do
    x = x - t[i]
    if x <= 0 then return t[i - 1] end
  end
  return t[#t - 1]
end
local function between(a, b) return a + (b - a) * random() end
local function near(x, octaves) return x * 2 ^ between(-octaves, octaves) end
local function round(x, step) return floor(x / step + 0.5) * step end

-- a draw for a weaver. far: from all of them, not mostly the first ones
function M.draw(v, far)
  local t = draws[ROLES[v]]
  if v == 1 and far and chance(0.45) then t = draws.broken end
  return t[min(#t, 1 + floor(#t * random() ^ (far and 1 or 1.4)))]
end

-- those of a weaver that have a given rule or seed (which: 1 or 2)
function M.draws_with(v, which, x)
  local t = {}
  for _, d in ipairs(draws[ROLES[v]]) do if d[which] == x then t[#t + 1] = d end end
  return t
end

---------------------------------------------------------------------------
-- how the eight do together

-- how two notes that many semitones apart rub
local RUB = { [0] = 0, 1, 0.12, 0, 0, 0, 0.45, 0, 0, 0, 0.06, 0.8 }
-- how much each is heard as a note, and those that are
local NOTE = { 0, 1, 0, 0, 0.35, 0.8, 0.9, 0.7 }
local BARS = 8
local LEN = BARS * 16

local rhythms, kept = {}, 0
local function rhythm(rule, seed, phrase)
  local key = (rule * 256 + seed) * 8 + phrase
  local R = rhythms[key]
  if not R then
    if kept > 400 then rhythms, kept = {}, 0 end
    R = Cloth.rhythm(rule, seed, W.PHRASES[phrase])
    rhythms[key] = R
    kept = kept + 1
  end
  return R
end

-- s: the values of a piece. What is measured of it
function M.measure(s)
  local scale = W.SCALES[s.scale]
  -- the chords: how far each is, and how many sixteenths it lasts
  local chords, long, shifts = W.CHORDS[s.chords or 1], W.CHORD_BARS[s.chord_bars or 2] * 16, {}
  for i, d in ipairs(chords) do shifts[i] = W.shift(s.scale, d) end
  local on, strikes, notes = {}, {}, {}
  for t = 0, LEN - 1 do on[t], notes[t] = 0, {} end
  local classes = {}
  for v = 1, 8 do
    local mine = {}
    strikes[v] = mine
    if s["w" .. v .. "_mute"] ~= 2 then
      local function p(id) return s["w" .. v .. "_" .. id] end
      local R = rhythm(p("rule"), p("seed"), p("phrase"))
      local pace, hold = W.PACES[p("pace")], W.HOLDS[p("hold")]
      local at, tune, rows, last = p("pitch"), p("melody"), #R.rows, p("decay") * 7
      for t = 0, LEN - 1, pace do
        local k = t // pace
        local r, i = k // 16 % rows + 1, k % 16 + 1
        local len = R.rows[r][i]
        if len > 0 then
          on[t] = on[t] + 1
          mine[t] = true
          if NOTE[v] > 0 then
            local shift = shifts[t // long % #shifts + 1]
            local n = W.note(scale, at, tune, R.shafts[r][i], shift)
            -- which note of its chord it is
            local of = (n - (shift == 0 and 0 or W.semi(scale, shift))) % 12
            classes[of] = (classes[of] or 0) + NOTE[v]
            local q1 = min(LEN, max(1, floor(min(len * pace * hold, last) + 0.5)))
            if #shifts > 1 then q1 = min(q1, long - t % long) end
            for q = 0, q1 - 1 do
              local a = notes[(t + q) % LEN]
              a[#a + 1] = n
              a[#a + 1] = NOTE[v]
            end
          end
        end
      end
    end
  end
  local m = { bars = {}, filled = 0, rub = 0, hits = 0 }
  for b = 0, BARS - 1 do
    local n = 0
    for t = b * 16, b * 16 + 15 do
      n = n + on[t]
      if on[t] > 0 then m.filled = m.filled + 1 / BARS end
    end
    m.bars[b + 1] = n
    m.hits = m.hits + n / BARS
  end
  local sorted = { table.unpack(m.bars) }
  table.sort(sorted)
  m.breath = (sorted[5] + sorted[6] + sorted[7] + sorted[8]) / max(1, sorted[1] + sorted[2] + sorted[3] + sorted[4])
  m.opening = m.bars[1] / max(1, m.hits)
  for t = 0, LEN - 1 do
    local a = notes[t]
    for i = 1, #a, 2 do
      for j = i + 2, #a, 2 do
        local d = abs(a[i] - a[j])
        -- low notes close together rub too
        local low = d > 0 and d < 5 and min(a[i], a[j]) < 3 and 0.5 or 0
        m.rub = m.rub + (RUB[d % 12] + low) * a[i + 1] * a[j + 1] / LEN
      end
    end
  end
  m.moves = #shifts > 1
  m.classes = 0
  for _ in pairs(classes) do m.classes = m.classes + 1 end
  m.home = (classes[0] or 0)
  local all = 0
  for _, x in pairs(classes) do all = all + x end
  m.home = m.home / max(1, all)
  -- the two that say most nearly the same thing
  m.same = 0
  for _, p in ipairs({ { 2, 6 }, { 2, 7 }, { 3, 5 }, { 3, 6 }, { 5, 6 }, { 6, 7 }, { 7, 8 }, { 3, 7 }, { 5, 7 } }) do
    local both, either = 0, 0
    for t = 0, LEN - 1 do
      local a, b = strikes[p[1]][t], strikes[p[2]][t]
      if a or b then either = either + 1 end
      if a and b then both = both + 1 end
    end
    if either > 0 then m.same = max(m.same, both / either) end
  end
  return m
end

local function out(x, lo, hi) return x < lo and lo - x or (x > hi and x - hi or 0) end

-- how far from what is wished (0: nothing to say against it). The bounds are
-- a little wider than the first piece on every side
function M.fault(m, far)
  return 9 * out(m.rub, 0, far and 0.1 or 0.06)
    + 0.12 * out(m.hits, far and 18 or 23, far and 34 or 31)
    + 0.2 * out(m.filled, 9.5, 13.5)
    + 3 * out(m.breath, far and 1.2 or 1.32, 1.9)
    + 2 * out(m.opening, 0.5, far and 1.05 or 0.95)
    + 0.6 * out(m.classes, far and 3 or 4, m.moves and 8 or 6)
    + 2 * out(m.home, 0.28, 0.62)
    + 2 * out(m.same, 0, 0.55)
end

---------------------------------------------------------------------------
-- a piece

-- first: the values of the first piece; from: those of the one playing
local function dress(s, first, v, far)
  local function id(x) return "w" .. v .. "_" .. x end
  local a = far and 2 or 1
  for _, x in ipairs({ "rule", "seed", "width", "repeat", "phrase", "pace", "hold", "melody", "pitch", "level",
    "filter", "lowcut", "drive", "attack", "decay", "drop", "room", "pan", "mute" }) do s[id(x)] = first[id(x)] end
  s[id("filter")] = near(s[id("filter")], 0.3 * a)
  s[id("decay")] = near(s[id("decay")], 0.35 * a)
  s[id("level")] = round(min(1, s[id("level")] * between(0.92, 1.06)), 0.01)
  s[id("drive")] = round(min(0.7, max(0, s[id("drive")] + between(-0.08, 0.08) * a)), 0.01)
  if v > 1 then s[id("room")] = round(min(0.8, max(0, s[id("room")] * near(1, 0.4 * a))), 0.01) end
  if v > 2 and chance(0.5) then s[id("pan")] = -s[id("pan")] end
end

-- the notes a weaver has: where its chord stands, and how it moves
local function notes(s, v, far)
  local scale = W.SCALES[s.scale]
  local function set(id, x) s["w" .. v .. "_" .. id] = x end
  local n = #scale
  -- a place in the scale as semitones: the third note of it, the fifth...
  local function degree(oct, d) return W.semi(scale, oct * n + (n < 7 and d // 2 or d)) end
  if v == 1 then set("drop", round(between(1.4, far and 2.2 or 1.9), 0.05))
  elseif v == 2 then
    set("melody", among({ 2, 8, 3, far and 5 or 2 }))
  elseif v == 3 then set("pitch", 24 + floor(between(-5, 6)))
  elseif v == 5 then
    set("melody", among({ 4, 6, 3, 3, 2, 1 }))
    set("pitch", degree(3, among({ 0, 7, 4, 2, 2, 1 })))
    if far and chance(0.3) then set("pace", 2) end
  elseif v == 6 then
    set("melody", among({ 3, 8, 4, 2, 2, 1 }))
    set("pitch", degree(far and among({ 2, 5, 1, 2, 3, 2 }) or 2, among({ 0, 7, 2, 2, 4, 2 })))
    if far and chance(0.25) then set("pace", 2) end
  elseif v == 7 then
    set("melody", among({ 3, 8, 2, 2 }))
    set("pitch", degree(far and chance(0.35) and 2 or 1, among({ 0, 7, 2, 1, 4, 2 })))
    if far then set("pace", among({ 1, 1, 2, 4, 3, 2 })) end
  elseif v == 8 then
    set("melody", 3)
    set("pitch", degree(1, among({ 0, 7, 2, 2, 4, 1 })))
  end
end

local function weave(s, v, far)
  local d = M.draw(v, far)
  s["w" .. v .. "_rule"], s["w" .. v .. "_seed"], s["w" .. v .. "_phrase"] = d[1], d[2], d[3]
end

local function copy(s) local t = {} for k, x in pairs(s) do t[k] = x end return t end

-- the values of a new piece. how: see M.HOW. rest: called now and then, for
-- somebody else to have their turn
function M.piece(how, first, from, rest)
  local far = how == 3
  local best, least
  local tries = 0
  local function try(s)
    tries = tries + 1
    local f = M.fault(M.measure(s), far)
    if not best or f < least then best, least = s, f end
    if rest then rest() end
  end
  if how == 1 then
    -- two weavers begin again, or three; the others do not notice
    local who = {}
    local pick = { 2, 3, 4, 5, 6, 7, 8 }
    for i = 1, chance(0.4) and 3 or 2 do who[i] = table.remove(pick, floor(random() * #pick) + 1) end
    local base = M.measure(from)
    -- what is wished of it is at least what it already is
    local was = M.fault(base, false)
    for _ = 1, 24 do
      local s = copy(from)
      for _, v in ipairs(who) do
        weave(s, v, false)
        if v ~= 4 then notes(s, v, false) end
      end
      try(s)
      if least <= max(0.05, was) and tries >= 6 then break end
    end
    return best, least, who
  end
  local s = copy(first)
  s.root = floor(between(far and 27 or 29, far and 40 or 37))
  s.scale = far and among({ 1, 3, 2, 3, 3, 2, 4, 2, 5, 1, 6, 1.5, 7, 1.5, 8, 1, 9, 2 })
    or among({ 1, 5, 2, 2.5, 4, 2, 3, 1 })
  s.tempo = floor(far and between(84, 138) or between(110, 125))
  s.swing = floor(far and between(50, 64) or between(51, 58))
  s.echo = round(between(0.24, far and 0.55 or 0.44), 0.01)
  s.room_level = round(between(0.34, far and 0.65 or 0.55), 0.01)
  s.room_size = round(between(0.3, far and 0.8 or 0.6), 0.01)
  s.duck = round(between(0.3, 0.5), 0.01)
  -- half of them go from chord to chord, the others stay, as the first does
  s.chords = chance(far and 0.6 or 0.5) and W.CHORDS_FOR[s.scale][floor(random() * #W.CHORDS_FOR[s.scale]) + 1] or 1
  s.chord_bars = chance(0.8) and 2 or 3
  for v = 1, 8 do dress(s, first, v, far) end
  for _ = 1, 40 do
    local t = copy(s)
    for v = 1, 8 do
      weave(t, v, far)
      notes(t, v, far)
    end
    try(t)
    if least == 0 and tries >= 4 then break end
  end
  -- what is left to say against it is said to one weaver at a time
  for _ = 1, 24 do
    if least <= 0.02 then break end
    local t, v = copy(best), floor(random() * 8) + 1
    weave(t, v, far)
    notes(t, v, far)
    try(t)
  end
  return best, least
end

return M
