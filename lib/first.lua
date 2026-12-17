-- the first piece, as it was the first time it was heard. It is written out
-- in full, and nothing else in the script may change it: whatever becomes of
-- the weavers' defaults, this one stays.

local P = { tempo = 118, root = 33, scale = 1, swing = 54, echo = 0.35, room_level = 0.45, room_size = 0.45, duck = 0.4,
  chords = 1, chord_bars = 2 }
local IDS = { "mute", "rule", "seed", "pitch", "repeat", "width", "phrase", "pace", "hold", "melody",
  "level", "filter", "lowcut", "drive", "attack", "decay", "drop", "room", "pan" }
for v, w in ipairs({
  { 1, 204, 85, 0, 1, 1, 3, 1, 4, 1, 0.95, 300, 24, 0.4, 0.001, 0.34, 1.7, 0.02, 0 },  -- kick
  { 1, 237, 73, 0, 1, 3, 3, 1, 2, 2, 0.62, 430, 30, 0.35, 0.002, 0.45, 0, 0.04, 0 },  -- bass
  { 1, 45, 68, 24, 13, 6, 3, 1, 2, 1, 0.6, 3600, 260, 0.35, 0.001, 0.17, 0.5, 0.3, 0.06 },  -- snap
  { 1, 101, 170, 36, 14, 7, 2, 1, 1, 1, 0.75, 9000, 5200, 0, 0.001, 0.09, 0, 0.12, -0.25 },  -- hiss
  { 1, 90, 146, 36, 1, 2, 3, 1, 1, 4, 0.5, 5200, 900, 0, 0.0005, 0.03, 0.6, 0.35, 0.4 },  -- tick
  { 1, 110, 41, 24, 1, 3, 3, 1, 2, 3, 0.36, 1300, 150, 0.1, 0.002, 0.3, 0, 0.45, -0.35 },  -- pluck
  { 1, 150, 17, 12, 3, 4, 3, 2, 2, 3, 0.3, 800, 120, 0.25, 0.02, 1.1, 0, 0.4, 0.3 },  -- reed
  { 1, 126, 33, 12, 6, 7, 2, 3, 5, 3, 0.32, 560, 110, 0.05, 0.8, 7, 0, 0.6, 0 },  -- pad
}) do
  for i, id in ipairs(IDS) do P["w" .. v .. "_" .. id] = w[i] end
end

return P
