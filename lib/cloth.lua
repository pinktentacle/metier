-- the cloth: an elementary cellular automaton (Wolfram, 1983) on a ring of
-- threads, woven a row at a time and only as far as somebody needs it.
--
-- A rule is a number from 0 to 255. Its bit n says whether a thread is up in
-- the next row when it and its two neighbours read n in this one (left, the
-- thread, right, as a number in base two): the eight bits are eight shafts.
--
-- A row is kept as four words of sixteen threads, the first thread in the
-- lowest bit: that is what the engine's buffer holds too.

local C = {}

local floor, abs, max, min = math.floor, math.abs, math.max, math.min

C.ROWS = 128                                    -- a cloth's length; then it begins again
C.WIDTHS = { 8, 12, 16, 24, 32, 48, 64 }        -- threads
C.STEPS = 16                                    -- the threads of a rhythm

-- the next row of cur (cells 0 to w-1) into nxt; how many threads are up,
-- and into par, if given, which shaft each came through
local function pick(bits, cur, nxt, w, par)
  local ones = 0
  local n = cur[w - 1] * 2 + cur[0]
  for i = 0, w - 1 do
    n = (n << 1 & 7) | cur[(i + 1 < w) and (i + 1) or 0]
    local b = bits[n]
    nxt[i] = b
    ones = ones + b
    if par then par[i] = n end
  end
  return ones
end

local function bits_of(rule)
  local b = {}
  for n = 0, 7 do b[n] = rule >> n & 1 end
  return b
end

-- the warp: the seed's eight threads in the middle of the width, the others
-- down. All alike, they would sound like nothing: then one thread is moved.
local function warp(seed, w)
  local row, ones = {}, 0
  local left = (w - 8) // 2
  for i = 0, w - 1 do row[i] = 0 end
  for k = 0, 7 do
    local b = seed >> k & 1
    row[left + k] = b
    ones = ones + b
  end
  if ones == 0 or ones == w then
    row[left + 3] = 1 - row[left + 3]
    ones = ones == 0 and 1 or w - 1
  end
  return row, ones
end

---------------------------------------------------------------------------
-- a cloth to be heard: w threads wide

function C.new(rule, seed, w)
  local row, ones = warp(seed, w)
  return {
    rule = rule, seed = seed, w = w,
    n = 0,                        -- rows woven so far
    words = {},                   -- [row * 4 + 1 .. 4]
    ones = {},                    -- [row] how many threads are up
    heads = {},                   -- [row] true: the seed again
    bits = bits_of(rule),
    warp = row, warp_ones = ones,
    cur = nil, spare = {},
    heard = {},                   -- what C.listen has measured
  }
end

-- weaves it up to n rows. A row where every thread is alike says nothing
-- and would give only more of itself: the seed is woven again instead.
function C.need(c, n)
  n = min(n, C.ROWS)
  local w, words = c.w, c.words
  while c.n < n do
    local cells, ones
    if not c.cur then cells, ones = c.warp, c.warp_ones
    else
      cells = c.spare
      ones = pick(c.bits, c.cur, cells, w)
    end
    if ones == 0 or ones == w then cells, ones = c.warp, c.warp_ones end
    if cells == c.warp then c.heads[c.n] = true end
    c.spare = (c.cur and c.cur ~= c.warp) and c.cur or {}
    c.cur = cells
    local at = c.n * 4
    for q = 0, 3 do
      local v = 0
      for i = min(w, q * 16 + 16) - 1, q * 16, -1 do v = v << 1 | cells[i] end
      words[at + q + 1] = v
    end
    c.ones[c.n] = ones
    c.n = c.n + 1
  end
end

-- a thread of a row: 0 down, 1 up
function C.cell(c, row, i)
  return c.words[row * 4 + (i >> 4) + 1] >> (i & 15) & 1
end

-- What reading `rows` rows from `from` sounds like, over and over:
--   level  what brings it to an even loudness (times, at most 3)
--   dc     the mean to take away
--   pitch  what to multiply the pitch by for it to be the one asked for
-- cut: the low-pass it goes through, in turns of a row (harmonics). skip: one
-- thread in this many is read.
--
-- The pitch: some rules move the whole pattern one thread aside at each
-- row, so that it comes back a thread early or late and the note is off by
-- up to a semitone. The lag at which the cloth looks most like itself says
-- by how much.
local LISTEN = 512                -- no more cells than this are listened to
function C.listen(c, from, rows, cut, skip)
  cut = min(64, max(0.5, 2 ^ (floor(math.log(cut, 2) * 2 + 0.5) / 2)))
  skip = skip or 1
  local key = ((from * 256 + rows) * 256 + floor(cut * 2)) * 8 + skip
  local h = c.heard[key]
  if h then return h[1], h[2], h[3] end
  C.need(c, from + rows)
  local w, words = c.w, c.words
  local x, n = {}, 0
  local ones = 0
  for r = from, from + rows - 1 do
    local row = r % C.ROWS
    if n < LISTEN then
      for i = 0, w - 1, skip do
        n = n + 1
        local b = words[row * 4 + (i >> 4) + 1] >> (i & 15) & 1
        x[n] = b
        ones = ones + b
      end
    end
  end
  w = w // skip
  local mean = ones / n
  -- the rows all made of the same half, or quarter, or third: they would
  -- sound that much higher, and are read that much slower
  local pitch = 1
  for _, q in ipairs({ 8, 6, 4, 3, 2 }) do
    if w % q == 0 then
      local part, same = w // q, true
      for i = 1, n do
        local at = (i - 1) % w
        if x[i] ~= x[i - at + (at + part) % w] then same = false break end
      end
      if same then pitch = 1 / q break end
    end
  end
  -- the lag nearest a row at which it is most like itself
  if rows > 1 and pitch == 1 then
    local best, at = -1, 0
    for d = 0, 3 do
      for s = -1, 1, 2 do
        if d > 0 or s == 1 then
          local lag, r = w + d * s, 0
          for i = 1, n do
            if x[i] == x[(i + lag - 1) % n + 1] then r = r + 1 end
          end
          -- a little in favour of no drift at all
          r = r / n - 0.02 * d
          if r > best + 1e-9 then best, at = r, d * s end
        end
      end
    end
    pitch = pitch * (w + at) / w
  end
  -- two one-pole low-passes, as the engine's slopes: twice round, the first
  -- to settle
  local a = 1 - math.exp(-2 * math.pi * cut / pitch / w)
  local y, z, e = 0, 0, 0
  for pass = 1, 2 do
    for i = 1, n do
      y = y + a * (x[i] - mean - y)
      z = z + a * (y - z)
      if pass == 2 then e = e + z * z end
    end
  end
  local level = min(3, 0.35 / math.sqrt(max(e / n, 1e-6)))
  c.heard[key] = { level, mean, pitch }
  return level, mean, pitch
end

---------------------------------------------------------------------------
-- a rhythm: the same rule and the same seed on sixteen threads. The seed's
-- eight threads are the eighth notes of the first row, one thread in two;
-- each row after it is the next pick. A thread that is up beside one that is
-- down is a hit, and lasts as long as the threads after it are up too.
--
-- rows[r][s] (r from 1, s 1 to 16) = 0, or how many steps the hit lasts.
-- cells[r][s] = the thread, up or down.
-- shafts[r][s] = the shaft it came through, 0 to 7 (in the first row, what
-- the seed's own neighbours read).

local function threads16(seed)
  local row = {}
  for i = 0, 15 do row[i] = 0 end
  for k = 0, 7 do row[k * 2] = seed >> k & 1 end
  return row
end

function C.rhythm(rule, seed, rows)
  local bits = bits_of(rule)
  local R = { rows = {}, cells = {}, shafts = {}, hits = {} }
  local first = threads16(seed)
  local cur, par = first, nil
  for r = 1, rows do
    if r > 1 then
      local nxt, p = {}, {}
      local ones = pick(bits, cur, nxt, 16, p)
      if ones == 0 or ones == 16 then nxt, p = first, nil end
      cur, par = nxt, p
    end
    local hits, cells, shafts, n = {}, {}, {}, 0
    for s = 0, 15 do
      cells[s + 1] = cur[s]
      local len = 0
      if cur[s] == 1 and cur[(s + 15) % 16] == 0 then
        len = 1
        while cur[(s + len) % 16] == 1 and len < 16 do len = len + 1 end
        n = n + 1
      end
      hits[s + 1] = len
      if par then shafts[s + 1] = par[s]
      else
        local k = s // 2
        shafts[s + 1] = (seed >> ((k + 7) % 8) & 1) * 4 + (seed >> k & 1) * 2 + (seed >> ((k + 1) % 8) & 1)
      end
    end
    R.rows[r], R.cells[r], R.shafts[r], R.hits[r] = hits, cells, shafts, n
  end
  return R
end

-- what a rhythm is like: its hits a row, the share of them that fall between
-- the eighths, and how much of a row is not in the one before (0 the same
-- hits, 1 none of them)
function C.judge(R)
  local n, hits, off, change = #R.rows, 0, 0, 0
  for r = 1, n do
    local row, last = R.rows[r], R.rows[(r - 2) % n + 1]
    local both, either = 0, 0
    for s = 1, 16 do
      local a, b = row[s] > 0, last[s] > 0
      if a then
        hits = hits + 1
        if s % 2 == 0 then off = off + 1 end
      end
      if a or b then either = either + 1 end
      if a and b then both = both + 1 end
    end
    if either > 0 then change = change + 1 - both / either end
  end
  return { hits = hits / n, off = off / max(1, hits), change = change / n }
end

return C
