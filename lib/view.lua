-- the pictures: the card (who plays when), the songs, the loom (eight ribbons side by side), the cloth of the
-- weaver chosen, the draft (a weaver's word: the plan of a cloth) and the
-- bench. A thread that is up shows its warp, bright and upright; where it is
-- down the weft passes over it, dark and lying.
--
-- Cloth is worked out as strings of levels, one byte a pixel, and put on the
-- screen in one screen.poke: the strings are kept with the cloth.

local V = {}

local app
local floor, max, min, exp, abs = math.floor, math.max, math.min, math.exp, math.abs
local char, rep, concat = string.char, string.rep, table.concat
local clamp = util.clamp

local TOP = 9                   -- the first line under the text and its descenders
local FELL = 17                 -- where the cloth begins: its edge, last woven
local HIGH = 64 - FELL          -- what is seen of it
local SEEN = HIGH // 2 + 1        -- rows of a ribbon on the screen
V.SEEN = SEEN
local PAST = 2 * SEEN           -- rows remembered: those, and those on their way
local B = {}                    -- B[level]: the level as a byte
for l = 0, 15 do B[l] = char(l) end

---------------------------------------------------------------------------
-- strings of levels, made brighter or darker: shade(s, k), k in fifteenths

local shades, maps, kept = {}, {}, 0
local function shade(s, k)
  if k == 15 then return s end
  local t = shades[k]
  if not t then
    t, maps[k] = {}, {}
    shades[k] = t
    for l = 0, 15 do maps[k][B[l]] = B[clamp(floor(l * k / 15 + 0.5), 0, 15)] end
  end
  local r = t[s]
  if not r then
    if kept > 6000 then shades, kept = {}, 0 return shade(s, k) end
    r = s:gsub(".", maps[k])
    t[s] = r
    kept = kept + 1
  end
  return r
end

---------------------------------------------------------------------------
-- the weave: a thread's crossing with a row, p pixels a side

-- WARP[p][y][x], WEFT[p][y][x]: a crossing inside a float; where a float
-- ends the thread dives, and the edge is darker
local WARP = {
  [1] = { { 11 } },
  [2] = { { 13, 8 }, { 12, 7 } },
  [3] = { { 8, 14, 7 }, { 8, 15, 7 }, { 7, 13, 6 } },
  [4] = { { 5, 12, 15, 7 }, { 6, 13, 15, 8 }, { 6, 13, 15, 8 }, { 5, 12, 14, 7 } },
}
local WEFT = {
  [1] = { { 2 } },
  [2] = { { 4, 4 }, { 1, 1 } },
  [3] = { { 2, 2, 2 }, { 5, 5, 5 }, { 1, 1, 1 } },
  [4] = { { 1, 1, 1, 1 }, { 4, 5, 5, 4 }, { 3, 3, 3, 3 }, { 0, 0, 0, 0 } },
}

local function cell(c, row, i)
  return c.words[row * 4 + (i >> 4) + 1] >> (i & 15) & 1
end

-- a row of a cloth as p strings, n threads from thread `from` (they go round)
local function weave_row(c, row, from, n, p, px)
  local w = c.w
  local newer, older = (row + 1) % app.Cloth.ROWS, (row - 1) % app.Cloth.ROWS
  app.Cloth.need(c, max(newer, older, row) + 1)
  local warp, weft = WARP[p], WEFT[p]
  local lines = {}
  for y = 1, p do lines[y] = {} end
  local k = 0
  for j = 0, n - 1 do
    local i = (from + j) % w
    local up = cell(c, row, i) == 1
    local a, b
    if up then a, b = cell(c, newer, i) == 1, cell(c, older, i) == 1
    else a, b = cell(c, row, (i - 1) % w) == 0, cell(c, row, (i + 1) % w) == 0 end
    for x = 1, p do
      k = k + 1
      for y = 1, p do
        local l
        if up then
          l = warp[y][x]
          if y == 1 and not a or y == p and not b then l = p > 2 and l // 2 or l * 2 // 3 end
        else
          l = weft[y][x]
          if x == 1 and not a or x == p and not b then l = l // 2 end
        end
        lines[y][k] = B[l]
      end
    end
  end
  for y = 1, p do lines[y] = concat(lines[y], "", 1, px) end
  return lines
end

-- a ribbon's row: fifteen pixels and a dark one, two lines
local function ribbon_row(c, row)
  c.ribbon = c.ribbon or {}
  local t = c.ribbon[row]
  if t then return t end
  local w = c.w
  local newer, older = (row + 1) % app.Cloth.ROWS, (row - 1) % app.Cloth.ROWS
  app.Cloth.need(c, max(newer, older, row) + 1)
  local wide = w == 8 and 2 or 1
  local from = w > 16 and (w - 16) // 2 or 0
  local a, b = {}, {}
  for x = 0, 14 do
    local i = (from + x // wide) % w
    local l1, l2
    if cell(c, row, i) == 1 then
      l1 = cell(c, newer, i) == 1 and 13 or 9
      l2 = cell(c, older, i) == 1 and 12 or 7
      if wide == 2 and x % 2 == 1 then l1, l2 = l1 - 5, l2 - 5 end
    else
      l1, l2 = 3, 1
      if cell(c, row, (i - 1) % w) == 1 then l1 = 2 end
    end
    a[x + 1], b[x + 1] = B[l1], B[l2]
  end
  a[16], b[16] = B[0], B[0]
  t = { concat(a), concat(b) }
  c.ribbon[row] = t
  return t
end

-- the same row across the whole screen, for the page of one cloth
local function side(w) return w > 32 and 2 or (w > 16 and 3 or 4) end
local function cloth_row(c, row)
  c.wide = c.wide or {}
  local t = c.wide[row]
  if t then return t end
  local p = side(c.w)
  local n = 127 // p + 1
  t = weave_row(c, row, (c.w // 2 - n // 2) % c.w, n, p, 128)
  c.wide[row] = t
  return t
end

---------------------------------------------------------------------------
-- what each weaver has woven: the last rows, and how far they still have to
-- come down

local wovens = {}
local function push(w, c, row)
  w.n = w.n + 1
  w[w.n] = { c, row }
  w[w.n - PAST] = nil
end

-- rows `from` to `from + rows - 1` of a cloth have come off the loom
function V.lay(v, c, from, rows)
  local w = wovens[v]
  if not w then return end
  for r = max(0, rows - SEEN), rows - 1 do push(w, c, (from + r) % app.Cloth.ROWS) end
  w.due = min(SEEN, w.due + rows)
end

local function roll(w)
  if w.due > 0 then
    w.due = w.due < 0.3 and 0 or w.due * 0.5
  end
end

-- how strongly a weaver sounds now, 0 to 1
local function sounding(v, now)
  local l = app.last(v)
  local a = now - l.t
  if a < 0 or a > 4 then return 0 end
  local d = max(0.12, min(1.2, app.value(v, "decay") * 0.4))
  return exp(-a / d) * (0.5 + 0.5 * (l.accent or 0))
end

-- the cloth goes over the breast beam and down out of sight
local DEPTH = {}
for y = 0, HIGH - 1 do
  local a = clamp((y - (HIGH - 17)) / 16, 0, 1)
  DEPTH[y] = math.cos(a * 1.45) * (y == 0 and 0.75 or 1)
end

---------------------------------------------------------------------------
-- text

local function put(x, y, s, level, right)
  screen.level(level)
  screen.move(x, y)
  if right then screen.text_right(s) else screen.text(s) end
end

local function header(right)
  local v = app.sel()
  local n = app.note_text()
  if n then
    put(0, 6, n[1], 15)
    if n[2] then put(127, 6, n[2], 15, true) end
    return
  end
  put(0, 6, v .. " " .. app.name(v), app.on(v) and 15 or 5)
  if not app.on(v) then put(40, 6, "muted", 5) end
  put(127, 6, right, 8, true)
end

local function help()
  if app.page() == "card" then
    screen.level(0) screen.rect(0, 43, 128, 21) screen.fill()
    screen.level(5) screen.rect(0, 43, 128, 1) screen.fill()
    put(1, 52, "E1 page", 15)
    put(45, 52, "E2 chords", 15)
    put(127, 52, "E3 then", 15, true)
    put(1, 61, app.follows() and "K2 let it go" or "K2 follow it", 15)
    put(127, 61, "K3 from here", 15, true)
    return
  end
  local songs = app.page() == "songs"
  local grid = not songs and app.grid_layer()
  local top = grid and 34 or 43
  screen.level(0)
  screen.rect(0, top, 128, 64 - top)
  screen.fill()
  screen.level(5)
  screen.rect(0, top, 128, 1)
  screen.fill()
  if grid then put(1, 43, grid, 7) end
  put(1, 52, "E1 page", 15)
  put(45, 52, songs and "E2 root" or "E2 filter", 15)
  put(127, 52, "E3 level", 15, true)
  if songs then
    local s, i = app.song()
    put(1, 61, (i == 1 or not s.kept) and "K2 keep it" or "K2 let it go", i == 1 and 5 or 15)
    put(127, 61, "K3 piece before", 15, true)
    return
  end
  put(1, 61, app.on(app.sel()) and "K2 mute" or "K2 unmute", 15)
  put(127, 61, "K3 rule before", 15, true)
end

-- while a key of the grid is held: a line a row of keys, what it sets
local function legend(b)
  local v = b.v
  for y = 1, 8 do
    local id, base = b[y], y * 8 - 2
    if y == b.y then
      put(1, base, v .. " " .. app.name(v), 15)
      put(127, base, app.on(v) and "a key here: mute" or "muted", 15, true)
    elseif id == "seed" then
      put(1, base, id, 8)
      for i = 1, 8 do
        screen.level(app.thread(v, i) == 1 and 13 or 3)
        screen.rect(87 + (i - 1) * 5, base - 5, 3, 5)
        screen.fill()
      end
    elseif id then
      screen.level(2)
      screen.rect(0, base - 6, max(1, floor(app.share("w" .. v .. "_" .. id) * 128)), 7)
      screen.fill()
      put(1, base, app.W.NAMES[id] or id, 8)
      put(127, base, app.text(v, id), 12, true)
    end
  end
end

---------------------------------------------------------------------------
-- the loom

-- over a ribbon, the sixteen threads of this bar: those that are up, those
-- that are down, the ones that strike higher still, and the shuttle where
-- the bar is
local sheds = {}
local SHED = FELL - TOP - 1     -- lines, under the tab of the weaver chosen
local function shed(v)
  local r, s = app.place(v)
  local R = app.rhythm(v)
  local mine, on = v == app.sel(), app.awake(v)
  local t = sheds[v]
  if not t then t = {} sheds[v] = t end
  if t.R == R and t.r == r and t.s == s and t.mine == mine and t.on == on then return t end
  t.R, t.r, t.s, t.mine, t.on = R, r, s, mine, on
  local cells, hits = R.cells[r], R.rows[r]
  local up, hit, low = mine and 8 or 5, mine and 12 or 8, mine and 3 or 2
  if not on then up, hit, low = 2, 3, 1 end
  for y = 1, SHED do
    local a = {}
    for x = 1, 16 do
      local l = 0
      if y == SHED then
        -- the shuttle and its thread
        local d = x - s
        l = (s > 0 and d >= -1 and d <= 1) and (on and 15 or 5) or (d < 0 and 4 or 1)
      elseif hits[x] > 0 then l = hit
      elseif cells[x] == 1 then l = y > 2 and up or 0
      else l = y > 4 and low or 0 end
      if x == s and l > 0 and y < SHED then l = on and 15 or 4 end
      a[x] = B[l]
    end
    t[y] = concat(a)
  end
  return t
end

local BLANK = rep(B[0], 16)
local TAB = rep(B[15], 15) .. B[0]
local NOTAB = rep(B[1], 15) .. B[0]

local function draw_loom(now)
  local lines, n = {}, 0
  for v = 1, 8 do n = n + 1 lines[n] = v == app.sel() and TAB or NOTAB end
  local up = {}
  for v = 1, 8 do up[v] = shed(v) end
  for y = 1, SHED do
    for v = 1, 8 do n = n + 1 lines[n] = up[v][y] end
  end
  local base, glow, lit, off = {}, {}, {}, {}
  for v = 1, 8 do
    local w = wovens[v]
    roll(w)
    off[v] = floor(w.due * 2 + 0.5)
    local a = sounding(v, now)
    base[v] = not app.awake(v) and 0.25 or (v == app.sel() and 0.95 or 0.62)
    glow[v] = not app.awake(v) and 0 or a * 0.75
    lit[v] = 2 * (app.last(v).rows or 1)
  end
  for y = 0, HIGH - 1 do
    local d = DEPTH[y]
    for v = 1, 8 do
      local w = wovens[v]
      local at = y + off[v]
      local e = w[w.n - (at >> 1)]
      n = n + 1
      if e then
        local k = base[v]
        if at < lit[v] then k = k + glow[v] end
        lines[n] = shade(ribbon_row(e[1], e[2])[(at & 1) + 1], floor(k * d * 15 + 0.5))
      else lines[n] = BLANK end
    end
  end
  screen.poke(0, TOP, 128, 64 - TOP, concat(lines))
end

---------------------------------------------------------------------------
-- one cloth, as large as the screen

local BLANK128 = rep(B[0], 128)

local function big_shed(v, lines)
  local r, s, part = app.place(v)
  local R = app.rhythm(v)
  local cells, hits = R.cells[r], R.rows[r]
  local on = app.awake(v)
  local shuttle = s > 0 and (s - 1 + part) * 8 + 4 or -20
  local last = FELL - TOP - 1
  for y = 0, last do
    local a = {}
    for x = 0, 127 do
      local st = x // 8 + 1
      local l = 0
      if y >= last - 1 then
        -- the shuttle, pointed at both ends, over the thread it leaves
        local d = math.abs(x - shuttle)
        if d <= (y < last and 7 or 5) then l = on and 15 or 5
        elseif y == last then l = x < shuttle and 5 or 1 end
      elseif x % 2 == 1 and x % 8 < 7 then
        if hits[st] > 0 then l = 10
        elseif cells[st] == 1 then l = y > 1 and 6 or 0
        else l = y > 3 and 2 or 0 end
        if st == s and l > 0 then l = min(15, l + 5) end
        if not on then l = l // 3 end
      end
      a[x + 1] = B[l]
    end
    lines[#lines + 1] = concat(a)
  end
end

local function draw_cloth(now)
  local v = app.sel()
  local w = wovens[v]
  for q = 1, 8 do roll(wovens[q]) end
  local lines = {}
  big_shed(v, lines)
  local l = app.last(v)
  local a = app.on(v) and sounding(v, now) or 0
  local base = app.awake(v) and 0.72 or 0.3
  local off = w.due
  for y = 0, HIGH - 1 do
    local e = w[w.n - floor((y + floor(off * side(w[w.n][1].w))) / side(w[w.n][1].w))]
    local s = BLANK128
    if e then
      local p = side(w[w.n][1].w)
      local at = y + floor(off * p)
      local row = cloth_row(e[1], e[2])
      local q = at % p + 1
      local k = base
      if at < (l.rows or 1) * p then k = k + a * 0.5 end
      s = shade(row[min(q, #row)], floor(k * DEPTH[y] * 15 + 0.5))
    end
    lines[#lines + 1] = s
  end
  screen.poke(0, TOP, 128, 64 - TOP, concat(lines))
end

---------------------------------------------------------------------------
-- the draft: sixteen columns, as a row of the grid. The eight shafts with
-- what they answer to, the eight threads of the seed, the bar's sixteen
-- steps, and under them the cloth from its first row

local DRAFT = 31                -- where its cloth begins

local function draft_lines(c)
  if c.draft then return c.draft, c.draft_p end
  local p = c.w > 32 and 1 or 2
  local n, rows = 128 // p, (64 - DRAFT) // p + 1
  local t = {}
  for r = 0, rows - 1 do
    local row = {}
    app.Cloth.need(c, rows + 1)
    if p == 1 then
      local a = {}
      for x = 0, 127 do
        local i = (x - 64 + c.w // 2) % c.w
        a[x + 1] = B[cell(c, r, i) == 1 and (cell(c, r + 1, i) == 1 and 12 or 9) or ((x + r) % 2 == 0 and 2 or 1)]
      end
      row[1] = concat(a)
    else
      -- here the older row is above
      row = weave_row(c, r, (c.w // 2 - n // 2) % c.w, n, p, 128)
    end
    for q = 1, p do t[#t + 1] = row[q] end
  end
  c.draft, c.draft_p = t, p
  return t, p
end

local function draw_draft(now)
  local v, cur = app.sel(), app.cursor()
  local c, R = app.cloth(v), app.rhythm(v)
  local l = app.last(v)
  local a = app.on(v) and sounding(v, now) or 0
  -- the cloth, the rows being read brighter
  local t, p = draft_lines(c)
  local lines = {}
  local from, rows = l.from or 0, l.rows or 1
  for y = 0, 63 - DRAFT do
    local r = y // p
    local read = (r - from) % app.Cloth.ROWS < rows
    local k = 0.6
    if a > 0.02 and read then k = k + 0.7 * a end
    lines[#lines + 1] = shade(t[y + 1], floor(k * (y > 24 and 1 - (y - 24) * 0.09 or 1) * 15 + 0.5))
  end
  screen.poke(0, DRAFT, 128, 64 - DRAFT, concat(lines))

  local by = {}
  local function rect(level, x, y, w, h)
    local b = by[level]
    if not b then b = {} by[level] = b end
    b[#b + 1] = x b[#b + 1] = y b[#b + 1] = w b[#b + 1] = h
  end
  -- a new shaft strikes: it shines
  local struck = a > 0.1 and l.shaft and (8 - l.shaft) or 0
  for i = 1, 8 do
    local x = (i - 1) * 8
    local up = app.shaft(v, i) == 1
    local n = 8 - i
    -- the three neighbours it answers to
    for q = 0, 2 do rect((n >> (2 - q) & 1) == 1 and 12 or 3, x + q * 2, 9, 2, 2) end
    -- the shaft, up or down, and its cords
    local level = up and 11 or 4
    if struck == i then level = 15 end
    local y = up and 13 or 18
    rect(level, x, y, 7, 2)
    rect(up and 4 or 1, x + 3, 20, 1, 2)
    if up then rect(3, x + 1, 15, 1, 5) rect(3, x + 5, 15, 1, 5) end
  end
  for i = 1, 8 do
    local x = 64 + (i - 1) * 8
    local up = app.thread(v, i) == 1
    if up then rect(11, x + 2, 11, 2, 11) rect(6, x + 4, 11, 1, 11)
    else rect(2, x + 2, 11, 1, 3) rect(2, x + 2, 16, 1, 2) rect(2, x + 2, 20, 1, 2) end
  end
  -- the bar
  local r, s = app.place(v)
  for i = 1, 16 do
    local x = (i - 1) * 8
    local h = R.rows[r][i]
    local level = h > 0 and 11 or (R.cells[r][i] == 1 and 6 or 2)
    local forced = app.hand(v, i)
    if i == s then level = h > 0 and 15 or level + 3 end
    if h > 0 then rect(level, x, 24, 7, 4)
    elseif R.cells[r][i] == 1 and forced == nil then rect(level, x, 25, 8, 2)
    else rect(level, x, 27, 7, 1) end
    if forced ~= nil then rect(15, x + 3, 29, 1, 1) end
  end
  for level, b in pairs(by) do
    screen.level(level)
    for i = 1, #b, 4 do screen.rect(b[i], b[i + 1], b[i + 2], b[i + 3]) end
    screen.fill()
  end
  -- the cursor
  if cur > 0 then
    local x, y, h = ((cur - 1) % 16) * 8, cur > 16 and 22 or 8, cur > 16 and 8 or 15
    screen.level(15)
    screen.rect(x - 0.5, y + 0.5, 8, h)
    screen.stroke()
  end
  -- the words
  local rule = "rule " .. app.value(v, "rule")
  local n = app.note_text()
  if n then header("") return end
  if cur == 0 then
    put(0, 6, v .. " " .. app.name(v), 8)
    put(127, 6, rule, 15, true)
  elseif cur <= 8 then
    local k = 8 - cur
    put(0, 6, rule, 8)
    put(127, 6, string.format("shaft %d%d%d %s", k >> 2 & 1, k >> 1 & 1, k & 1, app.shaft(v, cur) == 1 and "up" or "down"), 15, true)
  elseif cur <= 16 then
    put(0, 6, "seed " .. app.value(v, "seed"), 8)
    put(127, 6, string.format("thread %d %s", cur - 8, app.thread(v, cur - 8) == 1 and "up" or "down"), 15, true)
  else
    local h = app.hand(v, cur - 16)
    put(0, 6, "bar " .. r .. " of " .. #R.rows, 8)
    put(127, 6, string.format("step %d %s", cur - 16, h == nil and "as woven" or (h and "always" or "never")), 15, true)
  end
end

---------------------------------------------------------------------------
-- the bench: eight bobbins, wound as high as the value is. Those of the
-- eight weavers, then those of the whole piece

local BASE = 54
local TALL = 38

-- from: where the winding begins, 0 the bottom
local function bobbin(i, share, bright, hollow, from)
  local lo, hi = min(share, from or 0), max(share, from or 0)
  local y0, h = floor(lo * TALL + 0.5), floor(hi * TALL + 0.5)
  if from and h - y0 < 3 then y0, h = floor(from * TALL) - 1, floor(from * TALL) + 2 end
  local cx = (i - 1) * 16
  -- the flanges and the core
  screen.level(bright and 10 or 4)
  screen.rect(cx + 1, BASE, 13, 1)
  screen.rect(cx + 1, BASE - TALL - 2, 13, 1)
  screen.fill()
  screen.level(bright and 4 or 2)
  screen.rect(cx + 7, BASE - TALL - 1, 1, TALL - h + 1)
  if y0 > 0 then screen.rect(cx + 7, BASE - y0, 1, y0) end
  screen.fill()
  -- the thread, wound: light in the middle, its turns showing
  if h > y0 then
    for _, b in ipairs({ { 2, 11, bright and 6 or 2 }, { 4, 7, bright and 11 or 4 }, { 6, 2, bright and 15 or 6 } }) do
      screen.level(hollow and max(1, b[3] // 3) or b[3])
      for y = y0, h - 1 do
        if y % 3 ~= 2 then screen.rect(cx + b[1], BASE - 1 - y, b[2], 1) end
      end
      screen.fill()
    end
    screen.level(bright and 4 or 1)
    for y = y0, h - 1 do if y % 3 == 2 then screen.rect(cx + 2, BASE - 1 - y, 11, 1) end end
    screen.fill()
  end
end

-- what those of the whole piece are: the tempo, the swing, the root, the
-- scale, the echo, the room, its size, how far the kick pushes the rest, the
-- chords, and how long one lasts
local ICONS = {
  { "...#...", "..#.#..", "..#.#.#", ".#..##.", ".#..#.#", "#######" },
  { ".##....", "#..#...", "#..#..#", "...#..#", "....##.", "......." },
  { "...##..", "...#.#.", "...#...", ".###...", "####...", ".##...." },
  { "......#", "....###", "....#..", "..###..", "..#....", "###...." },
  { "#......", "#..#...", "#..#...", "#..#..#", "#..#..#", "#..#..#" },
  { "#######", "#.....#", "#.....#", "#.....#", "#.....#", "#######" },
  { "###....", "#......", "#.....#", "......#", "....###", "......." },
  { "##...##", "#.....#", ".#...#.", ".#...#.", "..#.#..", "...#..." },
  { "....##.", ".##.##.", ".##....", "....##.", ".##.##.", ".##...." },
  { "#.....#", "#.....#", "#######", "#.....#", "#.....#", "......." },
}
local function icon(n, x, y, level)
  screen.level(level)
  for j, row in ipairs(ICONS[n]) do
    for k = 1, 7 do if row:sub(k, k) == "#" then screen.rect(x + k - 1, y + j - 1, 1, 1) end end
  end
  screen.fill()
end

local function draw_bench()
  local i, v = app.item(), app.sel()
  local b = app.BENCH[i]
  local own = b.own
  if own then
    for q = 1, 8 do
      local id = app.bench_id(i, q)
      local x = app.share(id)
      -- the least of a list is not nothing: one turn
      if params:lookup_param(id).t == params.tOPTION then x = max(x, 0.06) end
      bobbin(q, x, q == v, not app.on(q), b.id == "pan" and 0.5 or nil)
      screen.level(q == v and 15 or 5)
      screen.move((q - 1) * 16 + 7, 62)
      screen.text_center(app.on(q) and tostring(q) or "-")
    end
  else
    local from = (i - app.OWN - 1) // 8 * 8
    for q = 1, 8 do
      local o = app.BENCH[app.OWN + from + q]
      if o then
        local x = app.share(o.id)
        if params:lookup_param(o.id).t == params.tOPTION then x = max(x, 0.06) end
        bobbin(q, x, app.OWN + from + q == i)
        icon(from + q, (q - 1) * 16 + 4, 57, app.OWN + from + q == i and 15 or 4)
      end
    end
  end
  -- where this is among all there is to set
  for q = 1, #app.BENCH do
    screen.level(q == i and 15 or (q > app.OWN and 3 or 2))
    screen.rect(floor((q - 1) * 128 / #app.BENCH), 9, 4, 1)
    screen.fill()
  end
  local n = app.note_text()
  if n then header("") return end
  local id = app.bench_id(i, v)
  if own then
    put(0, 6, v .. " " .. app.name(v), app.on(v) and 8 or 4)
    put(127, 6, (app.W.NAMES[b.id] or b.id) .. "  " .. params:string(id), 15, true)
  else
    put(0, 6, "all", 8)
    put(127, 6, (app.W.NAMES[b.id] or b.id) .. "  " .. params:string(id), 15, true)
  end
end

---------------------------------------------------------------------------
-- the songs: a book of patchworks. A piece is eight squares sewn together,
-- the beginning of each weaver's cloth, from its seed down; a square lights
-- up when its weaver plays.

local SHORT = { ["minor pentatonic"] = "m pent", ["major pentatonic"] = "M pent", mixolydian = "mixo", hirajoshi = "hira", ["whole tone"] = "whole", phrygian = "phryg", chromatic = "chrom" }
local ORDER = { 1, 8, 3, 6, 7, 4, 2, 5 }       -- whose the squares are: four above, four below
local YARN = { 13, 9, 11, 7, 8, 12, 10, 8 }    -- how light each weaver's yarn is
local PW, PH = 14, 16                           -- a square, with its seam
local QW, QH = 4 * PW, 2 * PH                   -- the eight

-- the lines of one square
local function square(s, v)
  s.squares = s.squares or {}
  local t = s.squares[v]
  if t then return t end
  local function id(x) return floor(s.v["w" .. v .. "_" .. x]) end
  local c = app.Cloth.new(id("rule"), id("seed"), app.Cloth.WIDTHS[id("width")])
  app.Cloth.need(c, PH + 1)
  local from, on, yarn = (c.w - PW + 1) // 2, id("mute") == 1, YARN[v]
  t = {}
  for y = 0, PH - 2 do
    local line = {}
    for x = 0, PW - 2 do
      local i = (from + x) % c.w
      local l
      if cell(c, y, i) == 1 then l = cell(c, y + 1, i) == 1 and yarn or yarn - 3
      else l = (x + y) % 2 == 0 and 2 or 1 end
      line[x + 1] = B[on and l or l // 4]
    end
    -- the seam: a stitch, a gap
    line[PW] = B[y % 3 < 2 and 3 or 0]
    t[y + 1] = concat(line)
  end
  local seam = {}
  for x = 1, PW do seam[x] = B[x % 3 < 2 and 3 or 0] end
  t[PH] = concat(seam)
  s.squares[v] = t
  return t
end

-- the piece, from x; what is out of the screen is cut off. bright(v): how
-- strongly a square is lit, in fifteenths
local function quilt(s, x, y, bright)
  local x0, x1 = max(0, x), min(128, x + QW)
  if x1 <= x0 then return end
  local lines = {}
  for j = 0, 1 do
    local q, k = {}, {}
    for i = 1, 4 do
      local v = ORDER[j * 4 + i]
      q[i], k[i] = square(s, v), bright(v)
    end
    for n = 1, PH do
      local a = shade(q[1][n], k[1]) .. shade(q[2][n], k[2]) .. shade(q[3][n], k[3]) .. shade(q[4][n], k[4])
      lines[#lines + 1] = x1 - x0 < QW and a:sub(x0 - x + 1, x1 - x) or a
    end
  end
  screen.poke(x0, y, x1 - x0, QH, concat(lines))
  -- cut with pinking shears: a tooth every four pixels, above and below
  screen.level(max(1, bright(0) // 4))
  for k = 0, QW - 4, 4 do
    screen.rect(x + k, y - 1, 3, 1)
    screen.rect(x + k + 1, y - 2, 1, 1)
    screen.rect(x + k, y + QH, 3, 1)
    screen.rect(x + k + 1, y + QH + 1, 1, 1)
  end
  screen.fill()
end

-- a kept one is pinned to its page
local function pin(x, y, level)
  screen.level(0)
  screen.rect(x - 2, y - 4, 5, 8)
  screen.fill()
  screen.level(level)
  screen.rect(x - 1, y - 3, 3, 3)
  screen.fill()
  screen.level(level // 2)
  screen.rect(x, y, 1, 4)
  screen.fill()
end

local slide, leaf = 0, 1         -- the book is being leafed through: how far there is to go
local function draw_songs(t)
  for q = 1, 8 do roll(wovens[q]) end
  local list = app.songs()
  local now, look, next = app.song()
  if look ~= leaf then slide = clamp(slide + look - leaf, -1.5, 1.5) leaf = look end
  slide = abs(slide) < 0.04 and 0 or slide * 0.55
  local s = list[look]
  if not s then return end
  local y = 14
  for d = -2, 2 do
    local o = list[look + d]
    local x = floor(36 + (d + slide) * 64 + 0.5)
    if o and x > -QW and x < 128 then
      local plays = o == now and app.playing()
      quilt(o, x, y, function(v)
        local k = d == 0 and 11 or 5
        if v == 0 then return k end
        return plays and floor(k + sounding(v, t) * 14) or k
      end)
      if o.kept then pin(x + QW // 2 - 1, y - 2, d == 0 and 15 or 6) end
    end
  end
  -- under the one that plays, a running stitch: its eight bars, or the whole
  -- of it if it has an end
  if s == now and app.playing() and slide == 0 then
    local at = floor(app.progress() * QW)
    for k = 0, QW - 1, 7 do
      screen.level(k + 6 <= at and 8 or (k <= at and 15 or 2))
      screen.rect(36 + k, y + QH + 3, 5, 1)
      screen.fill()
    end
  end
  -- the words
  local n = app.note_text()
  if n then
    put(0, 6, n[1], 15)
    if n[2] then put(127, 6, n[2], 15, true) end
  else
    local what = look .. " of " .. #list
    if app.making() then what = "weaving..."
    elseif next then what = "next bar"
    elseif not app.playing() then what = "K2 plays" end
    put(0, 6, s.name, 15)
    put(127, 6, what, (app.making() or next) and 15 or 7, true)
  end
  put(0, 62, floor(s.v.tempo + 0.5) .. " " .. app.key_name(s.v.root) .. " " .. (SHORT[app.W.SCALES[floor(s.v.scale)].name] or app.W.SCALES[floor(s.v.scale)].name), 5)
  put(127, 62, "K3 " .. select(2, app.how()), 11, true)
end

---------------------------------------------------------------------------
-- the card: a plate of cardboard with light behind it. A row a weaver, a
-- column a part; where there is a hole the weaver plays, and its light
-- flickers with it

local CX, CY, CH = 0, 10, 5      -- where the first hole is; columns are 8 wide
local function draw_card(now)
  for q = 1, 8 do roll(wovens[q]) end
  local card, cur = app.card()
  local sel, here = app.sel(), app.part_now()
  local parts = app.Card.parts(card)
  local follow = app.follows()
  -- the plate, as far as the last part; its corner is cut, as theirs were
  screen.level(follow and 3 or 2)
  screen.rect(CX, CY - 2, parts * 8, 8 * CH + 3)
  screen.fill()
  screen.level(0)
  screen.rect(CX, CY - 2, 2, 1)
  screen.rect(CX, CY - 1, 1, 1)
  screen.fill()
  -- the column that is being read, the one looked at
  if here then
    screen.level(5)
    screen.rect(CX + (here - 1) * 8, CY - 2, 8, 8 * CH + 3)
    screen.fill()
  end
  local by = {}
  for v = 1, 8 do
    local a = app.on(v) and here and sounding(v, now) or 0
    for p = 1, app.Card.PARTS do
      local hole = app.Card.hole(card, v, p)
      local l
      if hole then
        l = not app.on(v) and 4 or (p == here and floor(9 + 6 * a + 0.5) or (follow and 9 or 6))
        if v == sel and p ~= here and app.on(v) then l = l + 2 end
      elseif p <= parts then l = 1 end
      if l then
        local b = by[l]
        if not b then b = {} by[l] = b end
        b[#b + 1] = { CX + (p - 1) * 8, CY + (v - 1) * CH, hole }
      end
    end
  end
  for l, b in pairs(by) do
    screen.level(l)
    for _, h in ipairs(b) do
      -- a hole is round, as far as it can be; where there is none, a dot
      if h[3] then
        screen.rect(h[1] + 2, h[2], 4, 3)
        screen.rect(h[1] + 1, h[2] + 1, 6, 1)
      else screen.rect(h[1] + 3, h[2] + 1, 2, 1) end
    end
    screen.fill()
  end
  -- what E2 and E3 are on
  screen.level(15)
  screen.rect(CX + (cur - 1) * 8 + 0.5, CY + (sel - 1) * CH - 0.5, 7, CH - 1)
  screen.stroke()
  -- the words
  local n = app.note_text()
  if n then
    put(0, 6, n[1], 15)
    if n[2] then put(127, 6, n[2], 15, true) end
  else
    put(0, 6, sel .. " " .. app.name(sel), app.on(sel) and 15 or 5)
    local at = here or cur
    put(127, 6, (here and "plays " or "part ") .. at .. " of " .. parts, here and 12 or 7, true)
  end
  -- the chords, and what comes after
  local names, i = app.chords()
  local x = 0
  for k, c in ipairs(names or {}) do
    put(x, 62, c, k == i and 15 or 5)
    x = x + screen.text_extents(c) + 5
  end
  if not names then put(0, 62, follow and "followed" or "not followed", 5) end
  local after, text = app.goes_on()
  put(127, 62, "then " .. text, after > 1 and 11 or 5, true)
end

---------------------------------------------------------------------------

function V.init(a)
  app = a
  for v = 1, 8 do
    local w = { n = 0, due = 0 }
    wovens[v] = w
    -- a length of it is there already
    for r = 0, PAST - 1 do push(w, app.cloth(v), r) end
  end
end

function V.draw()
  local now, page, v = util.time(), app.page(), app.sel()
  local b = app.grid_bench()
  if b then legend(b) return end
  if page == "card" then draw_card(now)
  elseif page == "songs" then draw_songs(now)
  elseif page == "loom" or page == "cloth" then
    if page == "loom" then draw_loom(now) else draw_cloth(now) end
    header(page == "cloth" and ("rule " .. app.value(v, "rule")) or (app.text(v, "pitch") .. "  x" .. app.text(v, "repeat")))
    if not app.playing() and not app.note_text() then put(64 - 14, 6, "K2 plays", 12) end
  elseif page == "draft" then draw_draft(now)
  else draw_bench() end
  if app.helping() then help() end
end

return V
