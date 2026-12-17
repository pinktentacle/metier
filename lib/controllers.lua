-- the controllers, all optional and all at once if one likes: a grid of any
-- size, an arc, knobs (a Midi Fighter Twister), faders (a 16n), and a MIDI
-- keyboard. Each is found when it is plugged in. What they show and do is
-- the script's: see the app table in metier.lua.

local C = {}

local app
local floor, max, min, abs, exp = math.floor, math.max, math.min, math.abs, math.exp
local clamp = util.clamp
local N = 8

-- how brightly a weaver sounds now, 0 to 1: up at once, down in a fifth of a
-- second or so
local function pulse(v, now)
  if not app.awake(v) then return 0 end
  local l = app.last(v)
  return exp(-max(0, now - l.t) / 0.16) * (0.5 + 0.5 * (l.accent or 0))
end

local function pid(v, id) return "w" .. v .. "_" .. id end

---------------------------------------------------------------------------
-- the grid. What a key is: a kind, the weaver (a row of keys is a weaver),
-- a number in it.
--   rule 1-8, seed 1-8, step 1-16
--   mute, note 1-7, rows 1-8     while the norns' K1 is held
--
-- A key of a weaver held down makes the other rows its bench: each row one
-- of its values, until the key is let go.

local g
local shown, shown_on = {}, nil  -- [y * 100 + x] the level it has, on which grid

local LAYOUT, LAYER = {}, {}     -- [64, 128, 256]: the keys; and those under K1
local BENCH = {                  -- by columns
  [16] = { "level", "pitch", "repeat", "width", "filter", "decay", "room" },
  [8] = { "seed", "level", "pitch", "repeat", "filter", "decay", "width" },
}
local HOLD = 0.35                -- s: a key held longer than that opens the bench

local function cell(l, kind, x, y, v, n) l[y * 100 + x] = { kind = kind, v = v, n = n } end
for size, cols in pairs({ [64] = 8, [128] = 16, [256] = 16 }) do
  local l, k = {}, {}
  for v = 1, N do
    for i = 1, 8 do
      cell(l, "rule", i, v, v, i)
      if cols == 16 then cell(l, "seed", 8 + i, v, v, i) else cell(k, "seed", i, v, v, i) end
    end
    if cols == 16 then
      cell(k, "mute", 1, v, v, 1)
      for i = 1, 7 do cell(k, "note", 1 + i, v, v, i) end
      for i = 1, 8 do cell(k, "rows", 8 + i, v, v, i) end
    end
    if size == 256 then
      for s = 1, 16 do
        cell(l, "step", s, 8 + v, v, s)
        cell(k, "step", s, 8 + v, v, s)
      end
    end
  end
  LAYOUT[size], LAYER[size] = l, k
end

local function size()
  local cols, rows = g.cols or 0, g.rows or 0
  if cols < 16 then return 64 end
  return rows < 16 and 128 or 256
end

-- while the norns shows the songs, the keys are the pieces, in the order of
-- the book; the last two rows: a new piece by chance (a variation, a new one,
-- a far one), then play, keep, the one before
local function song_at(x, y)
  local rows = g.rows == 16 and 16 or 8
  if y <= rows - 2 then
    local i = (y - 1) * (g.cols or 16) + x
    return "piece", app.songs()[i] and i
  elseif y == rows - 1 then return x <= 3 and "chance", x
  else return x <= 3 and ({ "play", "keep", "before" })[x], x end
end
local function song_level(x, y, now)
  local kind, i = song_at(x, y)
  local blink = now % 0.4 < 0.2
  if kind == "piece" then
    if not i then return 0 end
    local s = app.songs()[i]
    local at, _, next = app.song()
    if s == next then return blink and 15 or 4 end
    if s == at then return 15 end
    return i == 1 and 10 or (s.kept and 8 or 3)
  elseif kind == "chance" then
    if app.making() then return blink and 12 or 3 end
    return i == app.how() and 8 or 4
  elseif kind == "play" then return app.playing() and 12 or 5
  elseif kind == "keep" then return app.song().kept and 12 or 5
  elseif kind == "before" then return 4 end
  return 0
end
local function song_key(x, y)
  local kind, i = song_at(x, y)
  if kind == "piece" and i then app.go(i)
  elseif kind == "chance" then app.chance(i)
  elseif kind == "play" then app.press("play")
  elseif kind == "keep" then app.keep()
  elseif kind == "before" then app.before() end
end

-- while the norns shows the card: a row a weaver, a key a part. On a grid of
-- 64 the first eight parts, and the others while K1 is held; on the others K1
-- and a key go to that part. On a grid of 256, under it, the parts to go to,
-- whether the card is followed, what comes after, and how long a part lasts
local function card_key(x, y)
  local n = size()
  if y <= 8 then
    if n ~= 64 and app.k1() then app.from_part(x) return end
    local part = n == 64 and app.k1() and x + 8 or x
    app.select(y)
    app.look_at_part(part)
    app.punch(y, part)
  elseif y == 10 then app.from_part(x)
  elseif y == 12 then
    if x == 1 then app.follow()
    elseif x >= 3 and x <= 7 then params:set("goes_on", x - 2)
    elseif x >= 9 and x <= 11 then params:set("part_bars", x - 8)
    elseif x == 13 then app.new_card() end
  end
end
local function card_level(x, y, now)
  local n = size()
  local card = app.card()
  local here = app.part_now()
  if y <= 8 then
    local part = n == 64 and app.k1() and x + 8 or x
    local on = app.Card.hole(card, y, part)
    if part == here then return on and floor(9 + 6 * pulse(y, now)) or 3 end
    if not on then return part % 4 == 1 and part <= app.Card.parts(card) and 1 or 0 end
    return not app.on(y) and 3 or (app.follows() and (y == app.sel() and 8 or 6) or 4)
  elseif y == 10 then return x == here and 15 or (x <= app.Card.parts(card) and 4 or 0)
  elseif y == 12 then
    if x == 1 then return app.follows() and 12 or 4
    elseif x >= 3 and x <= 7 then return params:get("goes_on") == x - 2 and 10 or 3
    elseif x >= 9 and x <= 11 then return params:get("part_bars") == x - 8 and 10 or 3
    elseif x == 13 then return 5 end
  end
  return 0
end

local held = nil                 -- the key held: { x, y, v, t, undo, open }

-- the bench's row under a grid row, for the weaver held: what it sets
local function bench_at(y)
  if not held or not held.open or y > 8 or y == held.y then return nil end
  local list = BENCH[size() == 64 and 8 or 16]
  return list[y < held.y and y or y - 1]
end

-- for the screen: the weaver whose bench is open and what each of the eight
-- rows sets (nil: the row of the key held), or nil
function C.bench()
  if not held or not held.open then return nil end
  local t = { v = held.v, y = held.y }
  for y = 1, 8 do t[y] = bench_at(y) end
  return t
end

-- for the screen: what a grid's keys are while K1 is held, if there is one
function C.layer()
  if not g or not g.device then return nil end
  return size() == 64 and "grid: the seeds" or "grid: mute, 7 notes, rows"
end

-- the notes of the octave a weaver is in, as places in the scale
local function octave(v)
  local s = app.W.SCALES[params:get("scale")]
  local p = app.W.place(s, app.value(v, "pitch"))
  return p, p // #s * #s, s
end

local function level(c, now)
  local v, i = c.v, c.n
  local mine, on = v == app.sel(), app.awake(v)
  local a = pulse(v, now)
  if c.kind == "rule" then
    if app.shaft(v, i) == 1 then
      if not on then return mine and 5 or 3 end
      -- the shaft its note came through
      if a > 0.3 and app.last(v).shaft == 8 - i then return 15 end
      return floor((mine and 9 or 6) + 4 * a + 0.5)
    end
    return mine and 2 or 1
  elseif c.kind == "seed" then
    local up = app.thread(v, i) == 1
    local _, s = app.place(v)
    local here = s > 0 and (s + 1) // 2 == i
    if not on then return up and 3 or 0 end
    if up then return here and 15 or (mine and 8 or 5) end
    return here and 4 or (mine and 1 or 0)
  elseif c.kind == "step" then
    local R = app.rhythm(v)
    local r, s = app.place(v)
    local hit, hand = R.rows[r][i] > 0, app.hand(v, i)
    if i == s then return hit and on and 15 or 4 end
    if hand ~= nil then return hand and 12 or 3 end
    if hit then return on and 8 or 3 end
    if R.cells[r][i] == 1 then return on and 3 or 1 end
    return i % 4 == 1 and 1 or 0
  elseif c.kind == "mute" then return app.on(v) and floor(10 + 5 * a) or 3
  elseif c.kind == "note" then
    local p, base = octave(v)
    return p - base == i - 1 and (on and 15 or 6) or (i == 1 and 4 or 2)
  elseif c.kind == "rows" then
    local now_rows = app.W.REPEATS[app.value(v, "repeat")]
    local this = 1 << (i - 1)
    if this == now_rows then return on and 15 or 6 end
    -- between two keys: the lower one, less bright
    if this < now_rows and this * 2 > now_rows then return on and 10 or 5 end
    return this < now_rows and 5 or 1
  end
  return 0
end

-- a key of the bench: as far along the row as its value
local function bench_level(id, v, x, cols)
  if id == "seed" then return app.thread(v, x) == 1 and 12 or 2 end
  local at = floor(app.share(pid(v, id)) * (cols - 1) + 0.5) + 1
  return x == at and 15 or (x < at and 5 or 1)
end

local function grid_redraw(now)
  if not g.device then return end
  local n = size()
  local on = tostring(g.device) .. (g.cols or 0) .. "x" .. (g.rows or 0)
  if on ~= shown_on then
    shown, shown_on, held = {}, on, nil
    g:all(0)
  end
  if held and not held.open and now - held.t > HOLD then
    -- it was held, not pressed: what the press did is undone
    if held.undo then held.undo() end
    held.open = true
  end
  local cols, rows = n == 64 and 8 or 16, n == 256 and 16 or 8
  local l = app.k1() and LAYER[n] or LAYOUT[n]
  local t = app.opening()
  local songs, punching = app.page() == "songs", app.page() == "card"
  if songs or punching then held = nil end
  local changed = false
  for y = 1, rows do
    for x = 1, cols do
      local at = y * 100 + x
      local lv
      if t then lv = C.Splash.grid(x, y, cols, rows, t)
      else
        local id = bench_at(y)
        if songs then lv = song_level(x, y, now)
        elseif punching then lv = card_level(x, y, now)
        elseif id then lv = bench_level(id, held.v, x, cols)
        elseif held and held.open and y == held.y then lv = app.on(held.v) and (x == held.x and 15 or 8) or 2
        else lv = l[at] and level(l[at], now) or 0 end
      end
      lv = clamp(floor(lv), 0, 15)
      if shown[at] ~= lv then
        shown[at] = lv
        g:led(x, y, lv)
        changed = true
      end
    end
  end
  if changed then g:refresh() end
end

local function bench_press(id, v, x, cols)
  if id == "seed" then app.move_thread(v, x)
  else
    app.set_share(pid(v, id), (x - 1) / (cols - 1))
    app.say_param(v, id)
  end
end

local function grid_key(x, y, z)
  if z == 1 and app.skip_splash() then return end
  if z == 0 then
    if held and held.x == x and held.y == y then held = nil end
    return
  end
  if app.page() == "songs" then song_key(x, y) return end
  if app.page() == "card" then card_key(x, y) return end
  local n = size()
  if held and held.open then
    local id = bench_at(y)
    if id then bench_press(id, held.v, x, n == 64 and 8 or 16) return end
    if y == held.y then app.mute(held.v) return end
  end
  local c = (app.k1() and LAYER[n] or LAYOUT[n])[y * 100 + x]
  if not c then return end
  local v, i = c.v, c.n
  app.select(v)
  if c.kind == "rule" or c.kind == "seed" then
    local f = c.kind == "rule" and app.lift or app.move_thread
    f(v, i)
    app.say_param(v, c.kind)
    held = { x = x, y = y, v = v, t = util.time(), undo = function() f(v, i) end }
    return
  end
  if c.kind == "step" then
    if app.k1() then app.let_go(v) else app.force(v, i) end
    app.say_step(v, i)
  elseif c.kind == "mute" then app.mute(v)
  elseif c.kind == "note" then
    local _, base, s = octave(v)
    app.set(v, "pitch", clamp(app.W.semi(s, base + i - 1), -24, 60))
    app.say_param(v, "pitch")
  elseif c.kind == "rows" then
    for k, r in ipairs(app.W.REPEATS) do if r == 1 << (i - 1) then app.set(v, "repeat", k) end end
    app.say_param(v, "repeat")
  end
end

---------------------------------------------------------------------------
-- the arc, for the weaver chosen. Four rings: repeat, pitch, filter, drive;
-- two rings: repeat and pitch, or filter and drive while K1 is held. A ring
-- that is turned shows its value; left alone, it shows what is heard.

local ring
local rings_shown = {}
local RING = { "repeat", "pitch", "filter", "drive" }
local part = {}                  -- [ring] a turn not yet worth a step
local turned_at = { -10, -10, -10, -10 }
local spin, spin_at = 0, 0       -- turns the first ring has made

local function ring_count()
  return (ring.device and tostring(ring.device.name):match("arc 2")) and 2 or 4
end
local function ring_id(r)
  if ring_count() == 2 and app.k1() then r = r + 2 end
  return RING[r], r
end

local function ring_delta(r, d)
  if app.skip_splash() or r > ring_count() then return end
  local id, q = ring_id(r)
  local v = app.sel()
  turned_at[q] = util.time()
  if q <= 2 then
    -- one step, from one note or one repeat to the next, every so many ticks
    local every = q == 1 and 14 or 9
    local a = (part[q] or 0) + d
    local k = a >= 0 and a // every or -(-a // every)
    part[q] = a - k * every
    if k ~= 0 then app.turn(v, id, floor(k)) app.say_param(v, id) end
  else
    app.set_share(pid(v, id), app.share(pid(v, id)) + d / 500)
    app.say_param(v, id)
  end
end

-- 48 lights over three quarters of the ring, from bottom left
local function gauge(put, r, x, lit)
  local to = floor(x * 47 + 0.5)
  for k = 0, 47 do put(r, (k - 24) % 64 + 1, k == to and 15 or (k < to and lit or 1)) end
  for k = 48, 63 do put(r, (k - 24) % 64 + 1, 0) end
end

local DRAW = {
  -- the rows it reads, turning as they are read (far slower); one turn a row
  function(put, r, v, a, now)
    local c, l = app.cloth(v), app.last(v)
    local rows = l.rows or 1
    spin = spin + min(0.1, now - spin_at) * a * clamp((l.hz or 110) / 160, 0.25, 2.5)
    spin_at = now
    local row = ((l.from or 0) + floor(spin) % rows) % app.Cloth.ROWS
    app.Cloth.need(c, row + 1)
    local off = floor((spin % 1) * 64)
    for k = 0, 63 do
      local up = app.Cloth.cell(c, row, ((k + off) % 64) * c.w // 64) == 1
      put(r, k + 1, up and floor(5 + 10 * a) or (k == 0 and 3 or 0))
    end
  end,
  -- the notes of the scale, the weaver's own, and the one that sounds
  function(put, r, v, a)
    local s = app.W.SCALES[params:get("scale")]
    local l = app.last(v)
    for k = 1, 64 do put(r, k, 0) end
    local function at(semi) return floor((semi + 24) * 63 / 84) % 64 end
    for p = app.W.place(s, -24), app.W.place(s, 60) do
      put(r, (at(app.W.semi(s, p)) - 24) % 64 + 1, p % #s == 0 and 5 or 2)
    end
    put(r, (at(app.W.snap(s, app.value(v, "pitch"))) - 24) % 64 + 1, 11)
    if l.semi and a > 0.05 and l.semi >= -24 and l.semi <= 60 then put(r, (at(l.semi) - 24) % 64 + 1, floor(8 + 7 * a)) end
  end,
  -- how far the filter is open, and how much further the accent opens it
  function(put, r, v, a)
    local x = app.share(pid(v, "filter"))
    gauge(put, r, x, 5)
    for k = 1, floor(a * 12) do
      local at = floor(x * 47 + 0.5) + k
      if at <= 47 then put(r, (at - 24) % 64 + 1, floor(max(2, 13 - k))) end
    end
  end,
  -- from the top, to both sides, as far as it is driven
  function(put, r, v, a)
    local to = app.share(pid(v, "drive")) * 31
    for k = 0, 31 do
      local lv = k <= to and floor(4 + 5 * k / 31 + 6 * a) or (k % 8 == 0 and 1 or 0)
      put(r, k + 1, lv)
      put(r, (64 - k) % 64 + 1, lv)
    end
  end,
}

local function rings_redraw(now)
  if not ring.device then return end
  local changed = false
  local function put(r, x, lv)
    local at = r * 100 + x
    lv = clamp(floor(lv), 0, 15)
    if rings_shown[at] ~= lv then
      rings_shown[at] = lv
      ring:led(r, x, lv)
      changed = true
    end
  end
  -- what is drawn twice at a place is sent once
  local buf = {}
  local function into(r, x, lv) buf[r * 100 + x] = lv end
  local t = app.opening()
  local v = app.sel()
  local a = pulse(v, now)
  for r = 1, ring_count() do
    if t then
      -- a shuttle goes round, and leaves its thread
      local at = t * 1.3 % 1 * 64
      for x = 1, 64 do into(r, x, (x + r * 16) % 64 < at and ((x % 2 == 0) and 4 or 1) or 0) end
      into(r, floor(at - r * 16) % 64 + 1, 15)
    else
      local id, q = ring_id(r)
      if now - turned_at[q] < 0.7 and q ~= 2 then gauge(into, r, app.share(pid(v, id)), 6)
      else DRAW[q](into, r, v, a, now) end
    end
    for x = 1, 64 do put(r, x, buf[r * 100 + x] or 0) end
  end
  if changed then ring:refresh() end
end

---------------------------------------------------------------------------
-- the knobs: four banks of sixteen, two rows of four for each of two values
--   1  pitch, repeat      (a press chooses the weaver)
--   2  level, room        (a press on the level: mute)
--   3  filter, drive
--   4  seed, rule         (a press: a new one). The rule goes through those
--                         that suit the weaver

local BANKS = { { "pitch", "repeat" }, { "level", "room" }, { "filter", "drive" }, { "seed", "rule" } }
local ON, HERE = 64, 25          -- the colours of what is on, and of the weaver chosen
local knobs
local sent, colours = {}, {}     -- [cc] the value its ring was last sent, its colour

local function knob_at(cc)
  local e = cc % 16
  return BANKS[cc // 16 + 1][e // 8 + 1], e % 8 + 1
end

local function near_rule(v)
  local list, rule = app.W.LIST[v].rules, app.value(v, "rule")
  local best, gap = 1, 999
  for i, r in ipairs(list) do if abs(r - rule) < gap then best, gap = i, abs(r - rule) end end
  return best, list
end

local function knob_share(id, v)
  if id == "rule" then
    local i, list = near_rule(v)
    return (i - 1) / (#list - 1)
  end
  return app.share(pid(v, id))
end

local function knob_turn(cc, x)
  if app.skip_splash() then return end
  local id, v = knob_at(cc)
  if id == "rule" then
    local _, list = near_rule(v)
    app.set(v, "rule", list[floor(x / 127 * (#list - 1) + 0.5) + 1])
  else app.set_share(pid(v, id), x / 127) end
  app.say_param(v, id)
  -- the ring is where the hand put it: sent again only if the value moves
  sent[cc] = knob_share(id, v)
end

local function knob_press(cc)
  if app.skip_splash() then return end
  local id, v = knob_at(cc)
  if id == "level" then app.mute(v)
  elseif id == "seed" then app.press("seed", v) app.say_param(v, id)
  elseif id == "rule" then app.press("new", v) app.say_param(v, id)
  else app.select(v) end
end

local function knobs_redraw()
  if not knobs then return end
  for cc = 0, 63 do
    local id, v = knob_at(cc)
    local x, c = knob_share(id, v), not app.on(v) and 0 or (v == app.sel() and HERE or ON)
    if sent[cc] ~= x then
      knobs:cc(cc, floor(x * 127 + 0.5), 1)
      sent[cc] = x
    end
    if colours[cc] ~= c then
      knobs:cc(cc, c, 2)
      colours[cc] = c
    end
  end
end

---------------------------------------------------------------------------
-- the faders: the eight levels, then what the parameter "faders 9 to 16"
-- says. A fader takes hold once it reaches the value it moves, so nothing
-- jumps.

local LOW = { "repeat", "filter", "room" }
local faders = {}

local function fader_move(n, x)
  local id, v = "level", n
  if n > 8 then id, v = LOW[params:get("faders_low")], n - 8 end
  local f = faders[n] or {}
  faders[n] = f
  local now = app.share(pid(v, id)) * 127
  if f.id ~= id or (f.set and abs(now - f.set) > 0.1) then f.on = false end
  f.id = id
  if not f.on and (abs(x - now) <= 2 or (f.last and (f.last - now) * (x - now) <= 0)) then f.on = true end
  f.last = x
  if f.on then
    app.set_share(pid(v, id), x / 127)
    f.set = app.share(pid(v, id)) * 127
  end
  app.say_param(v, id)
end

---------------------------------------------------------------------------
-- a MIDI keyboard: any other device

local pedal, waiting = false, {}

local function keys_event(data)
  local m = midi.to_msg(data)
  local ch = params:get("keys_ch")
  if ch > 1 and m.ch ~= ch - 1 then return end
  local piece = params:get("keys_do") == 2
  if m.type == "note_on" then
    if app.skip_splash() then return end
    if piece then app.move_to(m.note - 60)
    else
      waiting[m.note] = nil
      app.key_on(m.note, m.vel / 127)
    end
  elseif m.type == "note_off" then
    if piece then return end
    if pedal then waiting[m.note] = true else app.key_off(m.note) end
  elseif m.type == "pitchbend" then app.bend(2 ^ ((m.val - 8192) / 8192 * 2 / 12), piece)
  elseif m.type == "cc" and m.cc == 1 then
    local v = app.sel()
    app.set_share(pid(v, "filter"), m.val / 127)
    app.say_param(v, "filter")
  elseif m.type == "cc" and m.cc == 64 then
    pedal = m.val >= 64
    if not pedal then
      for n in pairs(waiting) do app.key_off(n) end
      waiting = {}
    end
  end
end

---------------------------------------------------------------------------

local function attach(dev)
  local name = dev and dev.name or ""
  if name:match("^Midi Fighter Twister") then
    knobs, sent, colours = dev, {}, {}
    dev.event = function(data)
      local m = midi.to_msg(data)
      if m.type ~= "cc" or m.cc > 63 then return end
      -- turned on channel 1, pressed on channel 2
      if m.ch == 1 then knob_turn(m.cc, m.val)
      elseif m.ch == 2 and m.val > 0 then knob_press(m.cc) end
    end
  elseif name:match("^16n") then
    faders = {}
    dev.event = function(data)
      local m = midi.to_msg(data)
      if m.type == "cc" and m.ch == 1 and m.cc >= 32 and m.cc <= 47 then
        if not app.skip_splash() then fader_move(m.cc - 31, m.val) end
      end
    end
  elseif dev then dev.event = keys_event end
end

function C.start(a, splash)
  app, C.Splash = a, splash
  g = grid.connect()
  g.key = grid_key
  grid.add = function() shown_on = nil end
  ring = arc.connect()
  ring.delta = ring_delta
  arc.add = function() rings_shown = {} end
  for _, dev in pairs(midi.devices) do attach(dev) end
  midi.add = attach
  midi.remove = function(dev) if dev == knobs then knobs = nil end end
end

function C.redraw()
  if not app then return end
  local now = util.time()
  grid_redraw(now)
  rings_redraw(now)
  knobs_redraw()
end

return C
