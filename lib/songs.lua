-- the book of pieces. The first is always there and never changes; nor do
-- those that were kept. A piece made by chance, or a kept one that a hand has
-- touched, is a loose one: the last sixteen of these stay too, so that
-- nothing heard is lost before one has had the time to keep it. Those the
-- loom went on to by itself are passing: the last eight stay.
--
-- On disk, a line a piece: its name; kept, loose or passing; the steps forced
-- by hand; its values in the order of the second line; its card, if somebody
-- has punched one (lib/card.lua).

local S = {}

local LOOSE, PASSING = 16, 8
local NAMES = { "serge", "tulle", "voile", "gauze", "damask", "chintz", "gingham", "muslin", "batiste", "percale",
  "moire", "ikat", "madras", "tweed", "loden", "poplin", "crepe", "satin", "velvet", "brocade", "taffeta",
  "chambray", "cambric", "calico", "denim", "nankeen", "cretonne", "etamine", "flannel", "organza", "lawn",
  "linen", "twill", "herringbone", "houndstooth", "tartan", "seersucker", "corduroy", "chenille", "felt",
  "kersey", "hessian", "baize", "challis", "dimity", "drill", "faille", "fustian", "gabardine", "jersey",
  "marl", "nainsook", "ottoman", "sateen", "shantung", "ticking", "toile", "tricot", "velour", "worsted", "zephyr" }

local file, ids, Card
S.list = {}
S.dirty = false

local function index(s)
  for i, x in ipairs(S.list) do if x == s then return i end end
end
S.index = index

local function taken(name)
  for _, s in ipairs(S.list) do if s.name == name then return true end end
  return false
end
-- that name, or that name and the first number that is free
function S.free(name)
  local root = name:match("^(.-) %d+$") or name
  if not taken(name) then return name end
  local n = 2
  while taken(root .. " " .. n) do n = n + 1 end
  return root .. " " .. n
end
function S.new_name()
  for _ = 1, 12 do
    local n = NAMES[math.random(#NAMES)]
    if not taken(n) then return n end
  end
  return S.free(NAMES[math.random(#NAMES)])
end

-- the oldest goes when there are too many of a kind (never those of `stay`)
local function thin(passing, most, stay)
  local n = 0
  for _, x in ipairs(S.list) do if not x.kept and (x.passing or false) == passing then n = n + 1 end end
  local i = 2
  while n > most and i <= #S.list do
    local x = S.list[i]
    if not x.kept and (x.passing or false) == passing and not stay[x] then table.remove(S.list, i) n = n - 1
    else i = i + 1 end
  end
end

-- adds a loose one at the end, or a passing one. stay: the one that plays
function S.add(name, v, hands, stay, passing)
  local s = { name = S.free(name), v = v, hands = hands or {}, passing = passing or nil }
  S.list[#S.list + 1] = s
  local those = { [s] = true }
  if stay then those[stay] = true end
  thin(false, LOOSE, those)
  thin(true, PASSING, those)
  S.dirty = true
  return s
end

function S.remove(s)
  local i = index(s)
  if not i or i == 1 then return false end
  table.remove(S.list, i)
  S.dirty = true
  return true
end

-- the steps forced: "v.s+" always, "v.s-" never
local function hands_text(h)
  local t = {}
  for v = 1, 8 do
    for s = 1, 16 do
      local x = h[v] and h[v][s]
      if x ~= nil then t[#t + 1] = v .. "." .. s .. (x and "+" or "-") end
    end
  end
  return #t > 0 and table.concat(t, ",") or "-"
end
local function hands_read(text)
  local h = {}
  for v, s, x in text:gmatch("(%d+)%.(%d+)([+-])") do
    v, s = tonumber(v), tonumber(s)
    if v <= 8 and s <= 16 then h[v] = h[v] or {} h[v][s] = x == "+" end
  end
  return h
end

function S.save()
  local out = { "metier songs 1", table.concat(ids, " ") }
  for i = 2, #S.list do
    local s = S.list[i]
    local t = { (s.name:gsub("%c", " ")), s.kept and "kept" or (s.passing and "passing" or "loose"), hands_text(s.hands) }
    local n = {}
    for k, id in ipairs(ids) do n[k] = string.format("%.7g", s.v[id]) end
    t[4] = table.concat(n, " ")
    if s.card then t[5] = Card.text(s.card) end
    out[#out + 1] = table.concat(t, "\t")
  end
  local f = io.open(file, "w")
  if not f then return false end
  f:write(table.concat(out, "\n"), "\n")
  f:close()
  S.dirty = false
  return true
end

-- path: where they are kept; list: the values a piece is made of; first: the
-- first piece; card: lib/card.lua
function S.load(path, list, first, card)
  file, ids, Card = path, list, card
  S.list = { { name = "first cloth", v = first, hands = {}, kept = true } }
  local f = io.open(path, "r")
  if not f then return end
  local order
  for line in f:lines() do
    if not order then
      if not line:match("^metier songs") then
        order = {}
        for id in line:gmatch("%S+") do order[#order + 1] = id end
      end
    else
      local name, kept, hands, values, holes = line:match("^([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t?(.*)$")
      if name then
        -- a value that is missing is the first piece's
        local v, k = {}, 0
        for id, x in pairs(first) do v[id] = x end
        for x in values:gmatch("%S+") do
          k = k + 1
          local n = tonumber(x)
          if order[k] and v[order[k]] and n and n == n then v[order[k]] = n end
        end
        S.list[#S.list + 1] = { name = name, kept = kept == "kept" or nil, passing = kept == "passing" or nil,
          hands = hands_read(hands), v = v, card = Card.read(holes) }
      end
    end
  end
  f:close()
end

return S
