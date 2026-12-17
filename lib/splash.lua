-- the opening: the title is woven. The threads that make a row of the
-- letters are lifted, the shuttle crosses under them, the row is beaten in
-- and the cloth comes down by one; the letters are woven from their feet up.
-- Silent; any key skips it.

local Title = include("lib/title")

local S = {}

S.DUR = 3.4
local WORD = "métier"
local P = 3                     -- a thread, a row: pixels
local THREADS = 43              -- across the screen
local ROWS = 13                 -- woven: the letters are nine of them
local FIRST = 3                 -- rows of ground under the letters
local OLD = 16                  -- rows woven before the opening begins
local FELL = 15                 -- where the cloth begins
local T0, PICK = 0.3, 0.145     -- when the first shuttle leaves; a crossing
local SUB = T0 + ROWS * PICK

local function lv(x) return util.clamp(math.floor(x + 0.5), 0, 15) end

-- the cloth: up[row][thread], row 1 the first of the opening. The ground is
-- rule 90, from one thread.
local up
local function weave()
  if up then return end
  up = {}
  local ground = {}
  for i = 1, THREADS do ground[i] = (i == 22) and 1 or 0 end
  for r = 1 - OLD, ROWS do
    up[r] = {}
    local nxt = {}
    for i = 1, THREADS do
      up[r][i] = ground[i] == 1 and 1 or 0
      nxt[i] = ((ground[i - 1] or 0) + (ground[i + 1] or 0)) % 2
    end
    ground = nxt
  end
  local left = (THREADS - Title.cells(WORD)) // 2
  local word = {}
  for _, c in ipairs(Title.cell_list(WORD, 1)) do
    word[(c[1] + left + 1) .. "," .. (9 - c[2])] = true
  end
  -- around the letters the ground is plain, so that they can be read
  for r = 1, ROWS do
    for i = 1, THREADS do
      local y = r - FIRST + 2
      if word[i .. "," .. y] then up[r][i] = 2
      else
        for dx = -1, 1 do for dy = -1, 1 do
          if word[(i + dx) .. "," .. (y + dy)] then up[r][i] = 0 end
        end end
      end
    end
  end
end

-- the pick being laid at t (1 to ROWS), and how far across the shuttle is
local function pick_at(t)
  local k = math.floor((t - T0) / PICK)
  return k + 1, (t - T0) / PICK - k
end

local by = {}
local function dot(l, x, y, w, h)
  l = lv(l)
  if l < 1 then return end
  local b = by[l]
  if not b then b = {} by[l] = b end
  b[#b + 1] = { x, y, w, h }
end

function S.draw(t)
  weave()
  by = {}
  local fade = util.clamp((S.DUR - t) / 0.4, 0, 1)
  local come = util.clamp(t / 0.25, 0, 1)
  local k, part = pick_at(t)
  if t < T0 then k, part = 1, 0 end
  local done = k > ROWS
  -- when all is woven the cloth comes down to the middle and the loom goes
  local after = math.max(0, t - SUB)
  local leave = util.clamp(after / 0.35, 0, 1)
  local down = math.floor(4 * (1 - (1 - leave) ^ 2) + 0.5)
  -- the warp, over the fell and under the cloth: the threads lifted for this
  -- row are drawn high
  local row = up[math.min(k, ROWS)]
  for i = 1, THREADS do
    local x = (i - 1) * P + 1
    local lifted = not done and row[i] > 0
    if lifted then dot((row[i] == 2 and 11 or 5) * come * fade, x, 1, 1, 11)
    else dot(2 * come * (1 - leave), x, 7, 1, 6) end
  end
  -- the cloth: the newest row at the fell
  local right = k % 2 == 1                       -- the shuttle goes to the right
  for r = 1 - OLD, math.min(k, ROWS) do
    local y = FELL + (math.min(k, ROWS) - r) * P + down
    -- it goes over the beam at the bottom, and makes place for the words
    local dim = come * fade * util.clamp((62 - y) / 14, 0, 1)
    if r < 2 then dim = dim * (1 - 0.9 * leave) end
    if y > 62 then goto next end
    local edge = THREADS
    if r == k then edge = part * (THREADS + 8) - 4 end
    local age = t - T0 - r * PICK
    for i = 1, THREADS do
      local laid = r < k or (right and i or THREADS + 1 - i) <= edge
      if laid then
        local x = (i - 1) * P
        local u = up[r][i]
        if u == 2 then
          -- a light goes across the letters once they are whole
          local wave = math.exp(-((i - after * 70 + 4) / 4) ^ 2) * 4
          local l = 11 + 4 * math.exp(-math.max(0, age) / 0.12)
          dot((l + wave) * fade, x, y, P - 1, P)
          dot((l + wave) * 0.65 * fade, x + P - 1, y, 1, P)
        elseif u == 1 then dot(6 * dim, x, y, P - 1, P) dot(3 * dim, x + P - 1, y, 1, P)
        else dot(2 * dim, x, y + 1, P, 1) end
      end
    end
    ::next::
  end
  -- the shuttle, and the thread it draws
  if t >= T0 and not done then
    local x = part * (128 + 24) - 12
    if not right then x = 128 - x end
    local y = FELL + 1
    dot(15, x - 8, y, 17, 1)
    dot(15, x - 5, y - 1, 11, 3)
    dot(3, x - 2, y, 5, 1)
  end
  for l, b in pairs(by) do
    screen.level(l)
    for _, q in ipairs(b) do screen.rect(math.floor(q[1]), math.floor(q[2]), q[3], q[4]) end
    screen.fill()
  end
  if after > 0.15 then
    screen.font_face(1)
    screen.font_size(8)
    screen.level(lv(util.clamp((after - 0.15) / 0.35, 0, 1) * 8 * fade))
    screen.move(64, 61)
    screen.text_center("eight weavers, one rule each")
  end
end

-- the grid, meanwhile: rule 90 from one thread, a row a pick, a light for
-- the shuttle. x and y from 1; how bright
function S.grid(x, y, cols, rows, t)
  local per = (S.DUR - 0.9) / rows
  local k = math.floor((t - 0.2) / per) + 1
  if y > k then return 0 end
  local fade = util.clamp((S.DUR - t) / 0.5, 0, 1)
  local part = (t - 0.2) / per - (k - 1)
  local at = (k % 2 == 1 and part or 1 - part) * (cols + 2) - 0.5
  if y == k then
    if math.abs(x - at) < 1 then return 15 end
    if (k % 2 == 1) ~= (x < at) then return 0 end
  end
  -- Pascal's triangle, modulo 2
  local i = x - 1 - cols // 2 + (y - 1)
  local odd = i % 2 == 0 and i >= 0 and i // 2 <= y - 1 and (i // 2 & (y - 1 - i // 2)) == 0
  return math.floor((odd and 9 or 2) * fade + 0.5)
end

return S
