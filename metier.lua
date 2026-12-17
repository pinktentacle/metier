-- metier
-- a loom: eight weavers,
-- one rule each; the cloth
-- is sound, beat, picture
--
-- E1 weaver
-- E2 repeat: from a tone
--   to a texture
-- E3 pitch
-- K2 play / stop
-- K3 a new rule
--
-- K1 held:
--   E1 page  E2 filter
--   E3 level  K2 mute
--   K3 the rule before
--
-- songs (left of the loom):
--   E1 tempo  E2 a piece
--   E3 how far chance goes
--   K3 a new one by chance
--   K1+K2 keep it
--   K1+K3 the one before
-- card (left of the songs):
--   E2 a part  E3 who plays
--   K1+K2 follow the card
--   K1+E3 what comes after
-- draft: E2 a shaft, a
--   thread or a step,
--   E3 lifts it
-- bench: E2 what, E3 how
--   much
--
-- grid, arc, knobs,
-- faders, midi: README

engine.name = "Metier"

local musicutil = require("musicutil")
local Cloth = include("lib/cloth")
local W = include("lib/weavers")
local First = include("lib/first")
local Songs = include("lib/songs")
local Chance = include("lib/chance")
local Card = include("lib/card")
local View = include("lib/view")
local Splash = include("lib/splash")
local Controllers = include("lib/controllers")

local N = 8
local DATA = _path.data .. "metier/"
local VERSION = 2

local floor, max, min = math.floor, math.max, math.min
local clamp = util.clamp

local splash_t0 = nil           -- the opening plays until splash_t0 + Splash.DUR, or a key
local function splashing()
  return splash_t0 ~= nil and util.time() < splash_t0 + Splash.DUR
end
local function skip_splash()
  if splashing() then splash_t0 = nil return true end
  return false
end

local PAGES = { "card", "songs", "loom", "cloth", "draft", "bench" }
local page, sel = 3, 1          -- the page, the weaver chosen
local k1, k1_at, k1_used = false, 0, false
local cursor = 0                -- draft: 0 the rule's number, 1-8 its shafts, 9-16 the seed, 17-32 the steps
local item = 1                  -- bench: see BENCH

local playing = false
local tick = 0                  -- sixteenths since the start
local runner = nil              -- the clock's coroutine
local move = 0                  -- semitones a keyboard has moved the piece by
local ready = false

-- of each weaver: its cloth, how much of it the engine has, its rhythm, the
-- steps forced by hand (true on, false off), the rules before, and what it
-- played last
local cloths, shipped, rhythms, hands, before, last = {}, {}, {}, {}, {}, {}
for v = 1, N do hands[v], before[v], last[v] = {}, {}, { t = -100 } end

-- the pieces: the one that plays, its values when it was put on the loom, the
-- one the songs page looks at and since when, the one that waits for the next
-- bar, those that were there before, and whether chance is at work
local playing_song, put_values = nil, nil
local looking, looked_at = 1, nil
local coming, trail, making = nil, {}, false
-- the card of the piece, whether somebody has punched it, the part looked at,
-- and the part to go to at the next bar
local card, punched = nil, false
local part, jump = 1, nil
-- what comes after a piece: the piece one set out from, and how many went by
local theme, since = nil, 0
local opening = {}              -- [weaver] how open the card has its filter

local function P(id) return params:get(id) end
local function wp(v, id) return params:get("w" .. v .. "_" .. id) end
local function set_wp(v, id, x) params:set("w" .. v .. "_" .. id, x) end

-- ------------------------------------------------------------------------
-- weaving

-- the engine's copy of a cloth, sixteen rows at a time
local BLOCK = 16
local function ship(v, upto)
  local c = cloths[v]
  while shipped[v] < min(Cloth.ROWS, upto) do
    local r = shipped[v]
    Cloth.need(c, r + BLOCK)
    engine.weave(v - 1, r, table.unpack(c.words, r * 4 + 1, (r + BLOCK) * 4))
    shipped[v] = r + BLOCK
  end
end

local function set_rhythm(v)
  local R = Cloth.rhythm(wp(v, "rule"), wp(v, "seed"), W.PHRASES[wp(v, "phrase")])
  for r, row in ipairs(R.rows) do
    local n = 0
    for s = 1, Cloth.STEPS do
      local h = hands[v][s]
      if h == false then row[s] = 0
      elseif h and row[s] == 0 then row[s] = 1 end
      if row[s] > 0 then n = n + 1 end
    end
    R.hits[r] = n
  end
  rhythms[v] = R
end

local function set_cloth(v)
  local rule, seed, w = wp(v, "rule"), wp(v, "seed"), Cloth.WIDTHS[wp(v, "width")]
  local c = cloths[v]
  if c and c.rule == rule and c.seed == seed and c.w == w then return end
  -- that of a piece that waited is begun already
  local n = coming and coming.cloths[v]
  cloths[v] = n and n.rule == rule and n.seed == seed and n.w == w and n or Cloth.new(rule, seed, w)
  shipped[v] = 0
  -- with the loom stopped, what it would weave is shown at once
  if ready and not playing then View.lay(v, cloths[v], 0, View.SEEN) end
end

-- ------------------------------------------------------------------------
-- a note

local function scale() return W.SCALES[P("scale")] end

-- what the engine needs to read `rows` rows from `from` at a pitch
local function reading(v, from, semi)
  local c, rows = cloths[v], W.REPEATS[wp(v, "repeat")]
  local hz = 440 * 2 ^ ((P("root") + semi - 69) / 12)
  -- read faster than the engine can follow, a wide cloth is read one thread
  -- in two, or in four
  local skip = 1
  while hz * c.w / skip > 40000 and skip < 4 do skip = skip * 2 end
  ship(v, from + rows)
  local gain, dc, fix = Cloth.listen(c, from, rows, wp(v, "filter") / hz, skip)
  return rows, c.w // skip, skip, hz * fix, gain, dc, hz
end

-- the more of a thread's three neighbours were up, the louder it is
local ACCENT = { [0] = 0.25, 0.5, 0.75, 1 }

-- k: how many notes it has played since its seed came back; a note reads the
-- rows after those of the one before
local function play_note(v, k, semi, shaft, accent, secs, id)
  local from = k * W.REPEATS[wp(v, "repeat")] % Cloth.ROWS
  local rows, w, skip, hz, gain, dc, note = reading(v, from, semi)
  engine.hit(v - 1, id or 0, from, rows, w, skip, hz, gain, dc, accent, secs)
  local l = last[v]
  l.t, l.from, l.semi, l.shaft, l.accent, l.secs = util.time(), from, semi, shaft, accent, secs
  l.rows, l.hz, l.w, l.held = rows, note, cloths[v].w, id ~= nil
  if playing or id then View.lay(v, cloths[v], from, rows) end
  return note
end

-- a weaver's note changed while it sounds
local function retune(v)
  local l = last[v]
  if not ready or not l.semi or l.held then return end
  local rows, w, skip, hz, gain, dc, note = reading(v, l.from, l.semi)
  engine.again(v - 1, rows, w, skip, hz, gain, dc)
  l.rows, l.hz, l.w = rows, note, cloths[v].w
end

-- the chord at a sixteenth: how far from home in notes of the scale, how many
-- sixteenths it has left (nil: there is only one), and which it is
local function chord_at(t)
  local c = W.CHORDS[P("chords")]
  if #c == 1 then return 0, nil, 1 end
  local long = W.CHORD_BARS[P("chord_bars")] * 16
  local i = t // long % #c + 1
  return W.shift(P("scale"), c[i]), long - t % long, i
end
local chord = 0                 -- the one that plays

local function pitch_of(v, shaft)
  local semi = W.note(scale(), wp(v, "pitch"), wp(v, "melody"), shaft, W.FOLLOWS[v] and chord or 0)
  -- the kick stays where it is tuned
  return semi + (v > 1 and move or 0)
end

-- with the loom stopped, a weaver that is changed by hand sounds once
local tasted = 0
local function taste(v)
  if playing or not ready or wp(v, "mute") ~= 1 or util.time() - tasted < 0.09 then return end
  tasted = util.time()
  play_note(v, 0, pitch_of(v, 2), 2, 0.75, 0.3)
end

-- ------------------------------------------------------------------------
-- MIDI out: the eight rhythms, a channel or a note each

local OUT = { "off", "a channel each", "a note each" }
local midi_out
local function midi_note(v, hz, accent, secs)
  local how = P("midi_out")
  if how == 1 or not midi_out then return end
  local first = P("midi_out_ch")
  local note, ch
  if how == 2 then
    note, ch = floor(69 + 12 * math.log(hz / 440, 2) + 0.5), (first + v - 2) % 16 + 1
  else
    note, ch = P("midi_out_note") + v - 1, first
  end
  note = clamp(note, 0, 127)
  midi_out:note_on(note, floor(40 + 87 * accent), ch)
  clock.run(function()
    clock.sleep(max(0.03, secs))
    midi_out:note_off(note, 0, ch)
  end)
end

-- ------------------------------------------------------------------------
-- the rhythm

-- where a weaver is: its row, its step (from 1), and whether a step begins
local function place(v, t)
  local pace = W.PACES[wp(v, "pace")]
  local n = t // pace
  return (n // Cloth.STEPS) % #rhythms[v].rows + 1, n % Cloth.STEPS + 1, t % pace == 0, pace
end

-- the card. Not followed, everybody plays all the time
local PART_BARS = { 4, 8, 16 }
local EVERY = { 8, 16, 32, 64, 128 }
local function follows() return P("card_on") == 2 end
local function part_long() return PART_BARS[P("part_bars")] * 16 end
-- the part at a sixteenth, and how far into it one is
local function part_at(t)
  local long = part_long()
  return min(Card.PARTS, t // long + 1), t % long, long
end
-- how long the piece lasts, in sixteenths; nil: for as long as one likes
local function piece_long()
  if follows() then return Card.parts(card) * part_long() end
  if P("goes_on") > 1 then return EVERY[P("every")] * 16 end
  return nil
end
local function called(v, t)
  if not follows() then return true end
  local q, at, long = part_at(t)
  if not Card.hole(card, v, q) then return false end
  -- the kick holds its breath for half a bar before others come or go
  return v > 1 or at < long - 8 or not Card.turns(card, q)
end

-- the filters, as open as the card has them
local function send_filter(v, x) engine.set(v - 1, "cut", (x or wp(v, "filter")) * (opening[v] or 1)) end
local function open_filters(t)
  for v = 1, N do
    local k = 1
    if t and follows() then
      local q, at, long = part_at(t)
      k = Card.open(card, v, q, at / long)
    end
    if math.abs(k - (opening[v] or 1)) > 0.004 then
      opening[v] = k
      send_filter(v)
    end
  end
end

local function play_tick(t)
  local beat = clock.get_beat_sec()
  if t % 2 == 0 then open_filters(t) end
  local left
  chord, left = chord_at(t)
  for v = 1, N do
    local r, s, begins, pace = place(v, t)
    if begins and wp(v, "mute") == 1 and called(v, t) then
      local R = rhythms[v]
      local len = R.rows[r][s]
      if len > 0 then
        local k = 0
        for q = 1, r - 1 do k = k + R.hits[q] end
        for q = 1, s - 1 do if R.rows[r][q] > 0 then k = k + 1 end end
        local shaft = R.shafts[r][s]
        local secs = len * pace * beat / 4 * 0.95
        local held = secs * W.HOLDS[wp(v, "hold")]
        -- a note does not outlast its chord
        if left and W.FOLLOWS[v] then held = min(held, left * beat / 4) end
        local accent = ACCENT[(shaft & 1) + (shaft >> 1 & 1) + (shaft >> 2 & 1)]
        local hz = play_note(v, k, pitch_of(v, shaft), shaft, accent, held)
        midi_note(v, hz, accent, secs)
      end
    end
  end
end

local put_coming, go_on         -- a piece that waits goes on the loom, one is asked for: see the songs
local said = {}                 -- errors are told once
local function tell(e)
  e = tostring(e)
  if not said[e] then said[e] = true print("metier: error: " .. e) end
end

-- what happens between two bars: a piece that waited begins, or a part of
-- the card one has chosen, or the piece is over
local function between_bars()
  if jump then
    tick, jump = (jump - 1) * part_long(), nil
    if coming and not coming.at_end then put_coming() tick = 0 end
    return
  end
  local long = piece_long()
  local over = long and tick >= long
  if coming and coming.at_end and not (long and P("goes_on") > 1) then coming = nil end
  if coming and (over or not coming.at_end) then
    put_coming()
    tick = 0
  elseif over then tick = 0
  elseif long and P("goes_on") > 1 and tick >= long - 32 and not coming and not making then go_on() end
end

-- at: the first sixteenth plays at once (another clock has just started)
local function start(at)
  if runner then clock.cancel(runner) end
  tick, playing = jump and (jump - 1) * part_long() or 0, true
  jump = nil
  runner = clock.run(function()
    if not at then clock.sync(P("clock_source") == 1 and 1 / 4 or 1) end
    while true do
      if tick % 16 == 0 then
        local ok, e = pcall(between_bars)
        if not ok then tell(e) coming, ready = nil, true end
      end
      if tick % 2 == 1 and P("swing") > 50 then
        clock.sleep((P("swing") / 50 - 1) * clock.get_beat_sec() / 4)
      end
      local t = tick
      tick = tick + 1
      local ok, e = pcall(play_tick, t)
      if not ok then tell(e) end
      clock.sync(1 / 4)
    end
  end)
end

local function stop()
  if runner then clock.cancel(runner) end
  runner, playing = nil, false
  engine.hush()
  chord = 0
  open_filters()
end

-- ------------------------------------------------------------------------
-- rules chosen by chance, and the ones before

local function remember(v)
  local b = before[v]
  b[#b + 1] = { wp(v, "rule"), wp(v, "seed") }
  if #b > 16 then table.remove(b, 1) end
end

-- how far a rhythm is from what suits this weaver (0: it suits)
-- (for a rule or a seed alone, where none of lib/draws.lua has it)
local function unfit(v, rule, seed)
  local e = W.LIST[v]
  local J = Cloth.judge(Cloth.rhythm(rule, seed, W.PHRASES[wp(v, "phrase")]))
  return max(0, e.hits[1] - J.hits, J.hits - e.hits[2])
    + 4 * max(0, J.off - e.off) + 2 * max(0, J.change - e.change)
end

-- the first of a dozen draws that suits it, or the nearest
local function draw(v, pick)
  local best, gap
  for _ = 1, 12 do
    local rule, seed = pick()
    if rule ~= wp(v, "rule") or seed ~= wp(v, "seed") then
      local d = unfit(v, rule, seed)
      if not best or d < gap then best, gap = { rule, seed }, d end
      if d == 0 then break end
    end
  end
  return best
end

local function set_both(v, to)
  set_wp(v, "rule", to[1])
  set_wp(v, "seed", to[2])
end

-- a rule and a seed that go together
local function new_rule(v)
  local to
  for _ = 1, 8 do
    to = Chance.draw(v)
    if to[1] ~= wp(v, "rule") then break end
  end
  remember(v)
  set_both(v, to)
  taste(v)
end

local function new_seed(v)
  local known, to = Chance.draws_with(v, 1, wp(v, "rule")), nil
  if #known > 2 then
    for _ = 1, 8 do
      to = known[math.random(#known)]
      if to[2] ~= wp(v, "seed") then break end
    end
  else to = draw(v, function() return wp(v, "rule"), math.random(1, 255) end) end
  if to then remember(v) set_both(v, to) taste(v) end
end

local function rule_before(v)
  local b = table.remove(before[v])
  if b then set_both(v, b) taste(v) end
  return b ~= nil
end

-- ------------------------------------------------------------------------
-- the bench: what E2 chooses there. The first ones are the weaver's, the
-- others the whole piece's.

local BENCH = {
  { id = "level", own = true }, { id = "pitch", own = true }, { id = "repeat", own = true },
  { id = "width", own = true }, { id = "filter", own = true }, { id = "drive", own = true },
  { id = "attack", own = true }, { id = "decay", own = true }, { id = "hold", own = true },
  { id = "drop", own = true }, { id = "lowcut", own = true }, { id = "room", own = true },
  { id = "pan", own = true }, { id = "melody", own = true }, { id = "pace", own = true },
  { id = "phrase", own = true },
  { id = "clock_tempo" }, { id = "swing" }, { id = "root" },
  { id = "scale" }, { id = "echo" }, { id = "room_level" },
  { id = "room_size" }, { id = "duck" },
  { id = "chords" }, { id = "chord_bars" },
}
local OWN = 16                  -- how many of them are the weaver's

local function bench_id(i, v)
  local b = BENCH[i]
  return b.own and ("w" .. v .. "_" .. b.id) or b.id
end

-- a parameter as a share of its range, and back
local function share(id)
  local p = params:lookup_param(id)
  if p.t == params.tCONTROL then return p:get_raw() end
  if p.t == params.tOPTION then return (p:get() - 1) / max(1, p.count - 1) end
  local lo, hi = p.min, p.max
  if id == "clock_tempo" then lo, hi = 60, 180 end
  return clamp((p:get() - lo) / (hi - lo), 0, 1)
end
local function set_share(id, x)
  local p = params:lookup_param(id)
  x = clamp(x, 0, 1)
  if p.t == params.tCONTROL then p:set_raw(x)
  elseif p.t == params.tOPTION then p:set(floor(x * (p.count - 1) + 0.5) + 1)
  else
    local lo, hi = p.min, p.max
    if id == "clock_tempo" then lo, hi = 60, 180 end
    p:set(floor(lo + x * (hi - lo) + 0.5))
  end
end

-- the pitch goes from one note of the scale to the next
local function step_pitch(v, d)
  local s = scale()
  set_wp(v, "pitch", clamp(W.semi(s, W.place(s, wp(v, "pitch")) + d), -24, 60))
end

local function turn(id, v, d)
  if id == "pitch" then step_pitch(v, d)
  else params:delta("w" .. v .. "_" .. id, d) end
  taste(v)
end

-- ------------------------------------------------------------------------
-- what is said at the top of the screen for a moment, after a turn

local note_text, note_until = nil, 0
local function say(left, right)
  note_text, note_until = { left, right }, util.time() + 1.5
end
-- (a number parameter gives a number here, and the screen wants text)
local function value_text(v, id) return tostring(params:string("w" .. v .. "_" .. id)) end
local function say_param(v, id)
  say(W.LIST[v].name .. "  " .. (W.NAMES[id] or id), value_text(v, id))
end

-- ------------------------------------------------------------------------
-- what the views and the controllers see and do

local app = {}
local go, by_chance, keep, song_before, settle   -- the songs, further down
app.OWN, app.BENCH = OWN, BENCH
app.W, app.Cloth, app.Card = W, Cloth, Card
app.skip_splash, app.share, app.set_share, app.say_param = skip_splash, share, set_share, say_param
function app.opening() return splashing() and util.time() - splash_t0 or nil end
function app.page() return PAGES[page] end
function app.sel() return sel end
function app.select(v) sel = v end
function app.k1() return k1 end
-- K1 held for long enough to want to know what it does
function app.helping() return k1 and not k1_used and util.time() - k1_at > 0.35 end
function app.playing() return playing end
function app.cursor() return cursor end
function app.item() return item end
function app.value(v, id) return wp(v, id) end
function app.set(v, id, x) set_wp(v, id, x) end
function app.text(v, id) return value_text(v, id) end
function app.turn(v, id, d) turn(id, v, d) end
function app.bench_id(i, v) return bench_id(i, v) end
function app.name(v) return W.LIST[v].name end
function app.on(v) return wp(v, "mute") == 1 end
-- not muted, and called by the card if it is followed
function app.awake(v) return wp(v, "mute") == 1 and (not playing or not follows() or Card.hole(card, v, (part_at(max(0, tick - 1))))) end
function app.cloth(v) return cloths[v] end
function app.rhythm(v) return rhythms[v] end
function app.hand(v, s) return hands[v][s] end
function app.last(v) return last[v] end
function app.note_text() return util.time() < note_until and note_text or nil end
-- where a weaver is: its row and its step, and how far into the step (0-1)
function app.place(v)
  if not playing then return 1, 0, 0 end
  local t = max(0, tick - 1)
  local r, s, _, pace = place(v, t)
  return r, s, (t % pace) / pace
end

function app.songs() return Songs.list end
function app.song() return playing_song, looking, coming and not coming.at_end and coming.song or nil end
function app.making() return making end
function app.how() return P("chance"), Chance.HOW[P("chance")] end
function app.go(i) if Songs.list[i] then looking, looked_at = i, nil go(Songs.list[i]) end end
function app.chance(how) by_chance(how) end
-- the card
function app.card() return card, part, jump end
function app.follows() return follows() end
function app.part_now() if playing and follows() then return part_at(max(0, tick - 1)) end end
function app.goes_on() return P("goes_on"), params:string("goes_on") end
function app.part_bars() return PART_BARS[P("part_bars")] end
-- how far into the piece one is, 0 to 1; with no end, into its eight bars
function app.progress()
  local long = piece_long() or 128
  return max(0, tick - 1) % long / long
end
function app.punch(v, q, on)
  if on == nil then on = not Card.hole(card, v, q) end
  if on == Card.hole(card, v, q) then return end
  local t = { table.unpack(card) }
  t[v] = t[v] ~ 1 << (q - 1)
  -- at least one hole must be left
  local any = 0
  for w = 1, N do any = any | t[w] end
  if any == 0 then return end
  card, punched = t, true
end
function app.look_at_part(q) part = clamp(q, 1, Card.PARTS) end
function app.from_part(q)
  q = min(q or part, Card.parts(card))
  part, jump = q, q
  if not follows() then params:set("card_on", 2) end
  if not playing then start() end
end
function app.new_card()
  card, punched = Card.draw(math.random(1, 2000000000)), true
end
function app.follow()
  params:set("card_on", 3 - P("card_on"))
  if follows() and playing then jump = 1 end
end
-- the chords by name, and the one that plays
function app.chords()
  local c = W.CHORDS[P("chords")]
  if #c == 1 then return nil end
  local names = {}
  for i, d in ipairs(c) do names[i] = musicutil.note_num_to_name(floor(P("root") + W.semi(scale(), W.shift(P("scale"), d)))) end
  local _, _, i = chord_at(max(0, tick - 1))
  return names, playing and i or nil
end
function app.keep()
  local done = keep()
  say(playing_song.name, done and (playing_song.kept and "kept" or "not kept") or "always here")
end
function app.before() if not song_before() then say("no piece before", "") end end

function app.sixteenth() return max(0, tick - 1) end
function app.key_name(n) return musicutil.note_num_to_name(floor(n)) end

function app.mute(v) set_wp(v, "mute", 3 - wp(v, "mute")) end
function app.press(what, v)
  v = v or sel
  if what == "play" then if playing then stop() else start() end
  elseif what == "new" then new_rule(v)
  elseif what == "seed" then new_seed(v)
  elseif what == "back" then return rule_before(v)
  end
end

-- a shaft (1 to 8, from 111 down to 000) or a thread of the seed (1 to 8)
function app.shaft(v, i) return wp(v, "rule") >> (8 - i) & 1 end
function app.thread(v, i) return wp(v, "seed") >> (i - 1) & 1 end
function app.lift(v, i) set_wp(v, "rule", wp(v, "rule") ~ (1 << (8 - i))) taste(v) end
function app.move_thread(v, i) set_wp(v, "seed", wp(v, "seed") ~ (1 << (i - 1))) taste(v) end

-- a step by hand: the other way round from what is woven now, and back to
-- what is woven
function app.force(v, s, on)
  local h = hands[v]
  if h[s] ~= nil and on == nil then h[s] = nil
  elseif on == nil then
    local r = app.place(v)
    h[s] = rhythms[v].rows[r][s] == 0
  else h[s] = on end
  set_rhythm(v)
end
function app.let_go(v) hands[v] = {} set_rhythm(v) end
function app.say_step(v, s)
  local h = hands[v][s]
  say(W.LIST[v].name .. "  step " .. s, h == nil and "as woven" or (h and "always" or "never"))
end

-- a key of a MIDI keyboard held (until lift), on the weaver chosen
local played = {}               -- [note] the weaver it plays
local strokes = 0
function app.key_on(note, vel)
  local v = sel
  played[note] = v
  strokes = strokes + 1
  play_note(v, strokes % 16, note - P("root"), 2, 0.15 + 0.85 * vel, 3600, note + 1)
end
function app.key_off(note)
  if played[note] then engine.lift(played[note] - 1, note + 1) played[note] = nil end
end
function app.move_to(semis)
  move = semis
  say("moved", string.format("%+d", semis))
end
function app.bend(ratio, all)
  for v = 1, N do engine.set(v - 1, "bend", (all and v > 1 or v == sel) and ratio or 1) end
end

-- ------------------------------------------------------------------------
-- parameters

local function names(list, f)
  local t = {}
  for i, x in ipairs(list) do t[i] = f and f(x) or tostring(x) end
  return t
end

-- to the engine, under the engine's own name
local SENT = { level = "level", filter = "cut", lowcut = "low", drive = "drive", attack = "atk",
  decay = "dec", drop = "drop", room = "send", pan = "pan" }

local function hz_text(p)
  local x = p:get()
  return x < 1000 and string.format("%d Hz", floor(x + 0.5)) or string.format("%.1f kHz", x / 1000)
end
local function ms_text(p)
  local x = p:get()
  return x < 0.1 and string.format("%.1f ms", x * 1000) or string.format("%.2f s", x)
end
local function pct_text(p) return string.format("%d %%", floor(p:get() * 100 + 0.5)) end

local function add_weaver(v)
  local e = W.LIST[v]
  local id = "w" .. v .. "_"
  local function control(name, title, spec, text)
    params:add_control(id .. name, title, spec, text)
    params:set_action(id .. name, function(x)
      if name == "filter" then send_filter(v, x) retune(v) else engine.set(v - 1, SENT[name], x) end
    end)
  end
  local function woven(name, f)
    params:set_action(id .. name, function() if ready then f(v) end end)
  end
  params:add_group("weaver_" .. v, v .. "  " .. e.name, 19)
  params:add_option(id .. "mute", "plays", { "yes", "muted" }, 1)
  params:add_number(id .. "rule", "rule", 0, 255, e.rule)
  params:add_number(id .. "seed", "seed", 0, 255, e.seed)
  params:add_number(id .. "pitch", "pitch", -24, 60, e.pitch, function(p)
    return musicutil.note_num_to_name(P("root") + W.snap(scale(), p:get()), true)
  end)
  params:add_option(id .. "repeat", "repeat (rows)", names(W.REPEATS), e.rows)
  params:add_option(id .. "width", "width (threads)", names(Cloth.WIDTHS), e.width)
  params:add_option(id .. "phrase", "seed back after (rows)", names(W.PHRASES), e.phrase)
  params:add_option(id .. "pace", "a step", W.PACE_NAMES, e.pace)
  params:add_option(id .. "hold", "held for (steps)", names(W.HOLDS), e.hold)
  params:add_option(id .. "melody", "melody", W.TUNES, e.tune)
  control("level", "level", controlspec.new(0, 1, "lin", 0.01, e.level, "", 0.01), pct_text)
  control("filter", "filter", controlspec.new(60, 12000, "exp", 0, e.cut, "", 0.01), hz_text)
  control("lowcut", "low cut", controlspec.new(16, 8000, "exp", 0, e.low, "", 0.01), hz_text)
  control("drive", "drive", controlspec.new(0, 1, "lin", 0.01, e.drive, "", 0.01), pct_text)
  control("attack", "attack", controlspec.new(0.0005, 3, "exp", 0, e.atk, "", 0.01), ms_text)
  control("decay", "decay", controlspec.new(0.01, 12, "exp", 0, e.dec, "", 0.01), ms_text)
  control("drop", "pitch drop (octaves)", controlspec.new(0, 4, "lin", 0.05, e.drop, "", 0.0125), function(p) return string.format("%.1f oct", p:get()) end)
  control("room", "room", controlspec.new(0, 1, "lin", 0.01, e.send, "", 0.01), pct_text)
  control("pan", "pan", controlspec.new(-1, 1, "lin", 0.02, e.pan, "", 0.01), function(p)
    local x = floor(p:get() * 100 + 0.5)
    return x == 0 and "middle" or (math.abs(x) .. (x < 0 and " left" or " right"))
  end)
  woven("rule", function() set_cloth(v) set_rhythm(v) end)
  woven("seed", function() set_cloth(v) set_rhythm(v) end)
  woven("width", function() set_cloth(v) retune(v) end)
  woven("phrase", set_rhythm)
  woven("repeat", retune)
  woven("pitch", function()
    local l = last[v]
    if l.semi and not l.held then l.semi = pitch_of(v, l.shaft) retune(v) end
  end)
  woven("mute", function()
    if not app.on(v) then engine.quiet(v - 1) end
  end)
end

-- names the piece that plays, with the keys of the norns
local function name_song()
  settle()
  if playing_song == Songs.list[1] then return end
  local s = playing_song
  require("textentry").enter(function(text)
    text = text and text:gsub("%c", ""):match("^%s*(.-)%s*$")
    if text and text ~= "" and text ~= s.name then
      s.name = ""
      s.name = Songs.free(text)
      s.kept = true
      Songs.dirty = true
    end
  end, s.name, "its name")
end

local function add_params()
  params:add_separator("metier", "métier")
  params:add_group("songs", "songs", 8)
  params:add_option("chance", "chance gives", Chance.HOW, 2)
  params:add_trigger("song_new", "a piece by chance")
  params:set_action("song_new", function() by_chance(P("chance")) end)
  params:add_trigger("song_keep", "keep it")
  params:set_action("song_keep", function() app.keep() end)
  params:add_trigger("song_before", "the piece before")
  params:set_action("song_before", function() song_before() end)
  params:add_trigger("song_next", "the next one in the book")
  params:set_action("song_next", function() app.go((Songs.index(playing_song) or 0) % #Songs.list + 1) end)
  params:add_trigger("song_name", "name it...")
  params:set_action("song_name", function() name_song() end)
  params:add_trigger("song_remove", "take it out of the book")
  params:set_action("song_remove", function()
    local s = playing_song
    if s == Songs.list[1] then return end
    app.go(Songs.index(s) - 1)
    Songs.remove(s)
    looking = min(looking, #Songs.list)
  end)
  params:add_option("start_with", "starts with", { "the first piece", "the last one" }, 1)
  params:add_group("card", "the card, and after", 6)
  params:add_option("card_on", "the card", { "not followed", "followed" }, 1)
  params:add_option("part_bars", "a part lasts (bars)", names(PART_BARS), 2)
  params:add_trigger("card_new", "another card")
  params:set_action("card_new", function() app.new_card() end)
  params:add_trigger("card_own", "the card it came with")
  params:set_action("card_own", function() card, punched = Card.of(playing_song.v), false if playing_song.card then settle(true) end end)
  params:add_option("goes_on", "then", { "the same", "variations", "new pieces", "far ones", "the book" }, 1)
  params:add_option("every", "after (bars, no card)", names(EVERY), 3)
  params:add_number("root", "root", 24, 47, 33, function(p) return musicutil.note_num_to_name(p:get(), true) end)
  params:add_option("scale", "scale", names(W.SCALES, function(s) return s.name end), 1)
  params:add_number("swing", "swing", 50, 75, 54, function(p) return p:get() .. " %" end)
  local function whole(id, title, default, text, sc)
    params:add_control(id, title, controlspec.new(0, 1, "lin", 0.01, default, "", 0.01), text or pct_text)
    params:set_action(id, function(x) engine.all(sc, x) end)
  end
  params:add_option("chords", "chords", names(W.CHORDS, function(c) return c.name end), 1)
  params:add_option("chord_bars", "a chord lasts (bars)", names(W.CHORD_BARS), 2)
  whole("echo", "echo", 0.35, nil, "echo")
  whole("room_level", "room", 0.45, nil, "room")
  whole("room_size", "room size", 0.45, nil, "size")
  whole("duck", "kick makes room", 0.4, nil, "duck")
  params:add_control("out_level", "level", controlspec.new(0, 1.5, "lin", 0.01, 1, "", 0.01), pct_text)
  params:set_action("out_level", function(x) engine.all("level", x) end)
  params:add_separator("weavers_sep", "the weavers")
  for v = 1, N do add_weaver(v) end
  params:add_separator("devices_sep", "devices")
  params:add_option("faders_low", "faders 9 to 16", { "repeat", "filter", "room" }, 1)
  params:add_option("keys_do", "midi keyboard", { "plays the weaver", "moves the piece" }, 1)
  params:add_option("keys_ch", "keyboard channel", { "all", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16" }, 1)
  params:add_option("midi_out", "midi out", OUT, 1)
  params:add_number("midi_out_dev", "midi out port", 1, 16, 1)
  params:set_action("midi_out_dev", function(n) midi_out = midi.connect(n) end)
  params:add_number("midi_out_ch", "midi out channel", 1, 16, 1)
  params:add_number("midi_out_note", "midi out, first note", 0, 120, 36)
end

-- ------------------------------------------------------------------------
-- the songs

-- what a piece is made of, and what stays as it is from one to the next
local PIECE = { "tempo", "root", "scale", "swing", "echo", "room_level", "room_size", "duck", "chords", "chord_bars" }
for v = 1, N do
  for _, id in ipairs({ "mute", "rule", "seed", "pitch", "repeat", "width", "phrase", "pace", "hold", "melody",
    "level", "filter", "lowcut", "drive", "attack", "decay", "drop", "room", "pan" }) do
    PIECE[#PIECE + 1] = "w" .. v .. "_" .. id
  end
end
-- (the ways of playing come back only with the last piece: the first one is
-- heard as it is)
local WAYS = { card_on = true, goes_on = true }
local SETUP = { "out_level", "chance", "start_with", "card_on", "goes_on", "part_bars", "every", "faders_low", "keys_do", "keys_ch",
  "midi_out", "midi_out_dev", "midi_out_ch", "midi_out_note" }

local function values_now()
  local t = {}
  for _, id in ipairs(PIECE) do t[id] = P(id == "tempo" and "clock_tempo" or id) end
  return t
end
local function hands_now()
  local h = {}
  for v = 1, N do
    h[v] = {}
    for s, x in pairs(hands[v]) do h[v][s] = x end
  end
  return h
end

-- whether a hand has changed the piece since it was put on the loom
local function touched()
  if not put_values then return false end
  for _, id in ipairs(PIECE) do
    -- a tempo that comes from elsewhere is not this piece's
    if id ~= "tempo" or P("clock_source") == 1 then
      if P(id == "tempo" and "clock_tempo" or id) ~= put_values[id] then return true end
    end
  end
  if punched then
    local c = playing_song.card
    if not c then return true end
    for v = 1, N do if c[v] ~= card[v] then return true end end
  end
  local kept = playing_song.hands
  for v = 1, N do
    for s = 1, Cloth.STEPS do
      if hands[v][s] ~= (kept[v] and kept[v][s]) then return true end
    end
  end
  return false
end

-- what a hand has changed is kept: in the piece itself if it is a loose one,
-- or else in a loose copy of it, and the one that was kept stays as it was
settle = function(sure)
  if not sure and not touched() then return end
  local v, h = values_now(), hands_now()
  local c = punched and { table.unpack(card) } or nil
  local tempo = P("clock_source") == 1 and v.tempo or playing_song.v.tempo
  v.tempo = tempo
  if playing_song.kept then
    local at = looking == Songs.index(playing_song)
    local was = playing_song
    playing_song = Songs.add(was.name, v, h, was)
    if theme == was then theme = playing_song end
    if at then looking = #Songs.list end
  else
    playing_song.v, playing_song.hands, playing_song.squares = v, h, nil
    playing_song.passing = nil
    Songs.dirty = true
  end
  playing_song.card = c
  put_values = values_now()
end

-- a piece on the loom, at once
local function put(s)
  ready = false
  for _, id in ipairs(PIECE) do
    local x = s.v[id]
    if id == "tempo" then
      if P("clock_source") == 1 then params:set("clock_tempo", clamp(x, 20, 300)) end
    else
      if params:lookup_param(id).t ~= params.tCONTROL then x = floor(x) end
      params:set(id, x)
    end
  end
  for v = 1, N do
    hands[v], before[v] = {}, {}
    for i, x in pairs(s.hands[v] or {}) do hands[v][i] = x end
    set_cloth(v)
    set_rhythm(v)
  end
  card, punched = s.card and { table.unpack(s.card) } or Card.of(s.v), s.card ~= nil
  ready = true
  playing_song, put_values = s, values_now()
end

-- whether a weaver does the same in both pieces
local function same_work(a, b, v)
  if a.v.root ~= b.v.root or a.v.scale ~= b.v.scale or a.v.chords ~= b.v.chords then return false end
  for _, id in ipairs({ "rule", "seed", "width", "repeat", "pitch", "melody", "mute" }) do
    if a.v["w" .. v .. "_" .. id] ~= b.v["w" .. v .. "_" .. id] then return false end
  end
  return true
end

put_coming = function()
  local s, by_itself = coming.song, coming.at_end
  -- a weaver that goes on as it was is not interrupted
  for v = 1, N do if not same_work(playing_song, s, v) then engine.quiet(v - 1) end end
  put(s)
  if not by_itself then theme, since = s, 0 end
  coming = nil
  looking, looked_at = Songs.index(s) or looking, nil
end

-- a piece is asked for: it begins with the next bar, or waits for K2.
-- at_end: when the one that plays is over
go = function(s, at_end)
  if s == playing_song then coming = nil return end
  settle()
  if trail[#trail] ~= playing_song then trail[#trail + 1] = playing_song end
  if #trail > 32 then table.remove(trail, 1) end
  coming = { song = s, cloths = {}, at_end = at_end }
  if not at_end then looking = Songs.index(s) or looking end
  if not playing then
    put_coming()
    for v = 1, N do View.lay(v, cloths[v], 0, View.SEEN) end
  end
end

song_before = function()
  if coming and not coming.at_end then
    -- the one that waited is let go
    coming, looking = nil, Songs.index(playing_song) or 1
    if trail[#trail] == playing_song then table.remove(trail) end
    return true
  end
  while #trail > 0 do
    local s = table.remove(trail)
    if s ~= playing_song and Songs.index(s) then
      local n = #trail
      go(s)
      -- going back leaves no trace
      while #trail > n do table.remove(trail) end
      return true
    end
  end
  return false
end

keep = function()
  settle()
  if playing_song == Songs.list[1] then return false end
  playing_song.kept = not playing_song.kept or nil
  playing_song.passing = nil
  Songs.dirty = true
  return true
end

-- a new piece by chance: see lib/chance.lua. It is made a little at a time,
-- and plays from the next bar
by_chance = function(how, at_end)
  if making then return end
  settle()
  making = true
  clock.run(function()
    local ok, e = pcall(function()
      local from = playing_song
      local start_v = {}
      for _, id in ipairs(PIECE) do start_v[id] = from.v[id] end
      local v = Chance.piece(how, First, start_v, function() clock.sleep(0.002) end)
      local name = how == 1 and from.name or Songs.new_name()
      -- somebody has chosen another one meanwhile
      if at_end and (not playing or coming or playing_song ~= from) then return end
      local s = Songs.add(name, v, how == 1 and from.hands or {}, playing_song, at_end)
      go(s, at_end)
      if not playing and not at_end then start() end
    end)
    making = false
    if not ok then tell(e) end
  end)
end

-- The piece is nearly over: what comes next. Variations are those of a theme:
-- after four of them the piece one set out from comes back.
go_on = function()
  local how = P("goes_on")
  if not theme or not Songs.index(theme) then theme, since = playing_song, 0 end
  if how == 2 then
    since = since + 1
    if since > 4 and theme ~= playing_song then
      since = 0
      go(theme, true)
    else by_chance(1, true) end
  elseif how == 3 or how == 4 then by_chance(how - 1, true)
  elseif how == 5 then
    -- the kept ones, one after the other
    local i = Songs.index(playing_song) or 0
    for k = 1, #Songs.list do
      local s = Songs.list[(i + k - 1) % #Songs.list + 1]
      if s.kept and s ~= playing_song then go(s, true) return end
    end
  end
end

-- a little of what waits is made ready, so that the bar begins on time
local function prepare()
  if not coming then return end
  local v = #coming.cloths + 1
  if v > N then return end
  local x = coming.song.v
  local function at(id) return floor(x["w" .. v .. "_" .. id]) end
  local c = Cloth.new(at("rule"), at("seed"), Cloth.WIDTHS[at("width")])
  Cloth.need(c, min(Cloth.ROWS, W.REPEATS[at("repeat")] + 16))
  coming.cloths[v] = c
end

-- ------------------------------------------------------------------------
-- what is kept from one time to the next

local function save_setup()
  local t = { version = VERSION, values = {}, sel = sel, last = playing_song and playing_song.name }
  for _, id in ipairs(SETUP) do t.values[id] = P(id) end
  tab.save(t, DATA .. "setup.data")
end

local function save()
  settle()
  util.make_dir(DATA)
  if Songs.dirty then Songs.save() end
  save_setup()
end

local function recall()
  local f = DATA .. "setup.data"
  local t = util.file_exists(f) and tab.load(f) or nil
  Songs.load(DATA .. "songs.txt", PIECE, First, Card)
  playing_song = Songs.list[1]
  if type(t) ~= "table" or t.version ~= VERSION then return end
  local last = type(t.values) == "table" and t.values.start_with == 2
  for _, id in ipairs(SETUP) do
    local x = type(t.values) == "table" and tonumber(t.values[id])
    if x and x == x and (last or not WAYS[id]) then
      if params:lookup_param(id).t ~= params.tCONTROL then x = floor(x) end
      params:set(id, x, true)
    end
  end
  sel = clamp(floor(tonumber(t.sel) or 1), 1, N)
  if P("start_with") == 2 then
    for i, s in ipairs(Songs.list) do if s.name == t.last then playing_song, looking = s, i end end
  end
end

-- ------------------------------------------------------------------------
-- the norns

-- E3 on the draft: what the cursor is on, up or down
local function lift_at_cursor(d)
  if cursor == 0 then params:delta("w" .. sel .. "_rule", d) taste(sel) return end
  local on = d > 0
  if cursor <= 8 then
    if (app.shaft(sel, cursor) == 1) ~= on then app.lift(sel, cursor) end
  elseif cursor <= 16 then
    if (app.thread(sel, cursor - 8) == 1) ~= on then app.move_thread(sel, cursor - 8) end
  else
    -- a step: off, as woven, on
    local s = cursor - 16
    local h = hands[sel][s]
    if h == nil then app.force(sel, s, on)
    elseif h ~= on then hands[sel][s] = nil set_rhythm(sel) end
  end
end

function enc(n, d)
  if skip_splash() then return end
  if k1 then
    k1_used = true
    if n == 1 then page = clamp(page + (d > 0 and 1 or -1), 1, #PAGES) looking = Songs.index(playing_song) or 1
    elseif page == 1 then
      local id = n == 2 and "chords" or "goes_on"
      params:delta(id, d > 0 and 1 or -1)
      say(n == 2 and "chords" or "then", params:string(id))
    elseif page == 2 then
      local id = n == 2 and "root" or "out_level"
      params:delta(id, d)
      say(n == 2 and "root" or "level", params:string(id))
    elseif n == 2 then turn("filter", sel, d) say_param(sel, "filter")
    else turn("level", sel, d) say_param(sel, "level") end
    return
  end
  if page == 1 and n > 1 then
    local up = d > 0 and 1 or -1
    note_until = 0
    if n == 2 then part = clamp(part + up, 1, Card.PARTS)
    else app.punch(sel, part, d > 0) end
  elseif page == 2 then
    local up = d > 0 and 1 or -1
    if n == 1 then
      params:delta("clock_tempo", up)
      say("tempo", params:string("clock_tempo"))
    elseif n == 2 then
      local to = clamp(looking + up, 1, #Songs.list)
      if to ~= looking then looking, looked_at, note_until = to, util.time(), 0 end
    else params:delta("chance", up) end
  elseif n == 1 then
    sel = clamp(sel + (d > 0 and 1 or -1), 1, N)
    note_until = 0
  elseif page <= 4 then
    if n == 2 then turn("repeat", sel, d > 0 and 1 or -1) say_param(sel, "repeat")
    else turn("pitch", sel, d > 0 and 1 or -1) say_param(sel, "pitch") end
  elseif page == 5 then
    if n == 2 then cursor = clamp(cursor + (d > 0 and 1 or -1), 0, 32)
    else lift_at_cursor(d) end
  else
    if n == 2 then item = clamp(item + (d > 0 and 1 or -1), 1, #BENCH)
    elseif BENCH[item].own then turn(BENCH[item].id, sel, d)
    else params:delta(BENCH[item].id, d) end
  end
end

function key(n, z)
  if n == 1 then
    if z == 1 then
      if skip_splash() then return end
      k1, k1_at, k1_used = true, util.time(), false
    else k1 = false end
    return
  end
  if z == 0 or skip_splash() then return end
  if k1 then
    k1_used = true
    if page == 1 then
      if n == 2 then app.follow() say("the card", follows() and "followed" or "not followed")
      else app.from_part() say("from part " .. part, "next bar") end
    elseif page == 2 then
      if n == 2 then app.keep() else app.before() end
    elseif n == 2 then app.mute(sel) say(app.name(sel), app.on(sel) and "plays" or "muted")
    elseif rule_before(sel) then say(app.name(sel) .. ", before", "rule " .. wp(sel, "rule"))
    else say(app.name(sel), "no rule before") end
    return
  end
  if n == 2 then
    if playing then stop() else start() end
  elseif page == 1 then app.new_card() say("another card", "")
  elseif page == 2 then by_chance(P("chance"))
  elseif page == 5 and cursor > 8 and cursor <= 16 then
    new_seed(sel)
    say(app.name(sel) .. ", new seed", "seed " .. wp(sel, "seed"))
  elseif page == 5 and cursor > 16 then
    app.let_go(sel)
    say(app.name(sel), "steps as woven")
  elseif page == 6 and not BENCH[item].own then
    for v = 1, N do new_rule(v) end
    say("all eight", "new rules")
  else
    new_rule(sel)
    say(app.name(sel) .. ", new rule", "rule " .. wp(sel, "rule"))
  end
end

-- ------------------------------------------------------------------------

function redraw()
  screen.clear()
  screen.aa(0)
  screen.line_width(1)
  screen.font_face(1)
  screen.font_size(8)
  if splashing() then Splash.draw(util.time() - splash_t0)
  else View.draw(app) end
  screen.update()
end

local tempo_sent, settled = 0, 0
local function life()
  while true do
    -- smoother while the opening plays
    clock.sleep(splashing() and 1 / 30 or 1 / 20)
    local ok, e = pcall(function()
      local beat = clock.get_beat_sec()
      if math.abs(beat - tempo_sent) > 1e-4 then engine.all("beat", beat) tempo_sent = beat end
      -- what the engine has not got yet of the cloths, a piece at a time
      for v = 1, N do
        if shipped[v] < Cloth.ROWS then ship(v, shipped[v] + BLOCK) break end
      end
      prepare()
      -- the piece one has stopped on is the one to play
      if looked_at and util.time() - looked_at > 0.35 then
        looked_at = nil
        if Songs.list[looking] then go(Songs.list[looking]) end
      end
      if util.time() - settled > 1 and not coming and not making then
        settled = util.time()
        settle()
        if Songs.dirty then util.make_dir(DATA) Songs.save() end
      end
      redraw()
      Controllers.redraw()
    end)
    if not ok then tell(e) end
  end
end

function init()
  for n = 1, 3 do norns.enc.sens(n, n == 1 and 4 or 2) end
  norns.enc.accel(1, false)
  norns.enc.accel(2, false)
  Chance.init(Cloth, W, include("lib/draws"))
  add_params()
  local ok, e = pcall(recall)
  if not ok then print("metier: what was kept could not be read: " .. tostring(e)) end
  if not playing_song then Songs.load("", PIECE, First, Card) playing_song = Songs.list[1] end
  put(playing_song)
  params:bang()
  View.init(app)
  ready = true
  app.grid_bench, app.grid_layer = Controllers.bench, Controllers.layer
  Controllers.start(app, Splash)
  clock.transport.start = function() if P("clock_source") ~= 1 then start(true) end end
  clock.transport.stop = function() if P("clock_source") ~= 1 then stop() end end
  splash_t0 = util.time()
  clock.run(life)
end

function cleanup()
  save()
end
