-- the card: a piece in sixteen parts, and who plays in each. It is a Jacquard
-- card, a row a weaver, a column a part: where there is a hole, the weaver
-- plays. A card is eight numbers, the first part in the lowest bit.

local M = {}

M.PARTS = 16

-- forms, a word a part. k b s h: the kick, the bass, the snap, the hiss;
-- w x y z: the four others, in an order that is drawn; a: everybody
local FORMS = {
  -- it comes in one by one, stops for breath in the middle, and goes as it came
  "w wx wxh kwxh kbwxh kbshwx kbshwxy a wxy wxyzh a a kbshwyz kbshxz khwx wx",
  -- the beat is there from the start
  "kh khw kbhw kbshw kbshwx kbshwxy a wxz wxyzh a a kbshwyz a kbshwx kbhw kw",
  -- two waves
  "w wx kwxh kbwxh kbshwx a wy wyzh a kbshwxy a xz xzsh a a wx",
  -- a long climb
  "wz wzx hwzx khwz khwzx kbhwzx kbhwzxy kbshzx a a wxyz shwxyz a a kbhwz wz",
}

-- numbers by chance that are always the same for the same piece
local function dice(seed)
  local x = seed % 2147483647
  if x < 1 then x = 1 end
  return function(n)
    x = x * 48271 % 2147483647
    return x % n + 1
  end
end

-- a card from a number
function M.draw(seed)
  local d = dice(seed)
  for _ = 1, 4 do d(2) end
  local form = FORMS[d(#FORMS)]
  -- the pad or the reed is more often the one that begins
  local rest, order = { 8, 7, 6, 5 }, {}
  order[1] = table.remove(rest, ({ 1, 1, 1, 2, 2, 3 })[d(6)])
  while #rest > 0 do order[#order + 1] = table.remove(rest, d(#rest)) end
  local who = { k = 1, b = 2, s = 3, h = 4, w = order[1], x = order[2], y = order[3], z = order[4] }
  local card = { 0, 0, 0, 0, 0, 0, 0, 0 }
  local p = 0
  for word in form:gmatch("%S+") do
    if word == "a" then for v = 1, 8 do card[v] = card[v] | 1 << p end
    else for c in word:gmatch(".") do card[who[c]] = card[who[c]] | 1 << p end end
    p = p + 1
  end
  return card
end

-- the card a piece has when nobody has punched one for it
function M.of(v)
  local n = 7
  for q = 1, 8 do n = (n * 257 + v["w" .. q .. "_rule"] * 256 + v["w" .. q .. "_seed"]) % 2147483647 // 1 | 0 end
  return M.draw(n)
end

function M.hole(card, v, part) return card[v] >> (part - 1) & 1 == 1 end

-- how many parts it has: the last column with a hole is the last one
function M.parts(card)
  local all = 0
  for v = 1, 8 do all = all | card[v] end
  local n = 1
  for p = 1, M.PARTS do if all >> (p - 1) & 1 == 1 then n = p end end
  return n
end

-- whether another lot plays in the next part
function M.turns(card, part)
  if part >= M.parts(card) then return false end
  for v = 1, 8 do if M.hole(card, v, part) ~= M.hole(card, v, part + 1) then return true end end
  return false
end

-- How open a weaver's filter is in a part (times what it is set to), x being
-- how far into the part one is, 0 to 1. One that comes in opens little by
-- little; while the kick is away and about to come back, all that is tuned
-- opens beyond itself.
local FROM = { 1, 0.5, 1, 0.5, 0.45, 0.3, 0.4, 0.5 }
function M.open(card, v, part, x)
  local k = 1
  if FROM[v] < 1 and part > 1 and not M.hole(card, v, part - 1) then
    -- wide open after half the part
    k = FROM[v] ^ (1 - math.min(1, x * 2))
  end
  if v > 4 and not M.hole(card, 1, part) and part < M.parts(card) and M.hole(card, 1, part + 1) then k = k * 1.7 ^ x end
  return k
end

function M.text(card)
  local t = {}
  for v = 1, 8 do t[v] = string.format("%04x", card[v]) end
  return table.concat(t)
end
function M.read(s)
  if not s or not s:match("^%x+$") or #s ~= 32 then return nil end
  local card = {}
  for v = 1, 8 do card[v] = tonumber(s:sub(v * 4 - 3, v * 4), 16) end
  return card
end

return M
