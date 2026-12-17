-- the eight weavers: what each is for, how it starts, and which rules and
-- seeds are worth landing on when chance chooses for it.

local W = {}

W.REPEATS = { 1, 2, 3, 4, 6, 8, 12, 16, 24, 32, 48, 64, 96, 128 }
W.PHRASES = { 1, 2, 4, 8 }                       -- rows before the seed comes back
W.PACES = { 1, 2, 4, 8 }                         -- a thread, in sixteenths
W.PACE_NAMES = { "1/16", "1/8", "1/4", "1/2" }
W.HOLDS = { 1, 2, 3, 4, 6, 8, 12, 16 }          -- how long a hit is held, times its threads
W.TEMPO = 118
-- what the screen calls the parameters, where it is not their name
W.NAMES = { lowcut = "low cut", clock_tempo = "tempo", room_level = "room", room_size = "room size",
  pace = "a step is", phrase = "seed back after", hold = "held", duck = "kick makes room",
  chord_bars = "a chord lasts" }
W.TUNES = { "one note", "octaves", "chord", "scale" }

-- how many notes of the scale a hit goes up or down, by the shaft (0 to 7)
-- its thread came through: the lone thread, 010, is at home. An octave is
-- seven here, whatever the scale.
local UP = {
  { [0] = 0, 0, 0, 0, 0, 0, 0, 0 },
  { [0] = 7, 7, 0, 0, 0, 7, -7, 0 },
  { [0] = 7, 4, 0, 6, 2, 8, -3, 7 },
  { [0] = -2, -1, 0, 1, 2, 3, 4, 5 },
}

W.SCALES = {
  { name = "minor", 0, 2, 3, 5, 7, 8, 10 },
  { name = "dorian", 0, 2, 3, 5, 7, 9, 10 },
  { name = "phrygian", 0, 1, 3, 5, 7, 8, 10 },
  { name = "minor pentatonic", 0, 3, 5, 7, 10 },
  { name = "major", 0, 2, 4, 5, 7, 9, 11 },
  { name = "lydian", 0, 2, 4, 6, 7, 9, 11 },
  { name = "mixolydian", 0, 2, 4, 5, 7, 9, 10 },
  { name = "major pentatonic", 0, 2, 4, 7, 9 },
  { name = "hirajoshi", 0, 2, 3, 7, 8 },
  { name = "whole tone", 0, 2, 4, 6, 8, 10 },
  { name = "chromatic", 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11 },
}

-- the note of the scale nearest a number of semitones, as its place in the
-- scale (0 the root, negative under it), and back
function W.place(scale, semi)
  local n = #scale
  local oct, best, gap = semi // 12, 0, 99
  for i = 0, n do
    local s = i < n and scale[i + 1] or 12
    local d = math.abs(semi - oct * 12 - s)
    if d < gap then best, gap = i, d end
  end
  return oct * n + best
end
function W.semi(scale, place)
  local n = #scale
  return place // n * 12 + scale[place % n + 1]
end
function W.snap(scale, semi) return W.semi(scale, W.place(scale, semi)) end

-- the chords a piece goes through: how far each is from home, in notes of a
-- scale of seven
W.CHORDS = {
  { name = "stay", 0 },
  { name = "1 6 3 7", 0, -2, 2, -1 },
  { name = "1 7 6 7", 0, -1, -2, -1 },
  { name = "1 6 4 5", 0, -2, 3, -3 },
  { name = "1 4 6 5", 0, 3, -2, -3 },
  { name = "1 1 6 7", 0, 0, -2, -1 },
  { name = "1 3 7 4", 0, 2, -1, 3 },
  { name = "1 5 6 4", 0, -3, -2, 3 },
  { name = "1 4", 0, 3 },
  { name = "1 7", 0, -1 },
  { name = "1 2", 0, 1 },
}
W.CHORD_BARS = { 1, 2, 4 }
-- those that suit a scale, when chance chooses (by the scales above)
W.CHORDS_FOR = {
  { 2, 2, 3, 4, 5, 6, 7, 8 }, { 9, 9, 3, 10, 7 }, { 11, 11, 10 }, { 2, 3, 6, 10 }, { 8, 8, 4, 5, 9 },
  { 11, 11, 9 }, { 10, 10, 3, 9 }, { 8, 4, 9 }, { 2, 3, 6 }, { 1 }, { 1 },
}
-- a scale of five notes goes where the minor, or the major, would
local PARENT = { [4] = 1, [8] = 5, [9] = 1 }
-- which: the scale's number. How many notes of it a chord is from home
function W.shift(which, degree)
  if degree == 0 then return 0 end
  local scale = W.SCALES[which]
  return W.place(scale, W.semi(W.SCALES[PARENT[which] or which], degree))
end
-- those that follow the chords: not the kick, the snap nor the hiss
W.FOLLOWS = { false, true, false, false, true, true, true, true }

-- a hit's note, in semitones from the root. shift: the chord, in notes
function W.note(scale, semi, tune, shaft, shift)
  local up, n = UP[tune][shaft], #scale
  -- the octave of these tables is seven notes: that of the scale's own length
  if tune < 4 then
    local oct = up // 7
    up = oct * n + (up - oct * 7) * n // 7
  end
  return W.semi(scale, W.place(scale, semi) + up + (shift or 0))
end

-- each: its values at the start (ids of the parameters), and what a rhythm
-- chosen for it must be like: hits a row (from, to), the share of them that
-- may fall between the eighths, and how much a row may differ from the one
-- before (0 the same, 1 nothing in common). rules: those that chance may
-- choose, of the 256, for the timbre they give at its width
W.LIST = {
  { name = "kick", hits = { 3, 5 }, off = 0.1, change = 0.35,
    rules = { 4, 12, 28, 29, 60, 72, 76, 92, 108, 132, 140, 156, 157, 204, 207, 220 },
    rule = 204, seed = 0x55, pitch = 0, width = 1, rows = 1, phrase = 3, pace = 1, hold = 4, tune = 1,
    level = 0.95, cut = 300, low = 24, drive = 0.4, atk = 0.001, dec = 0.34, drop = 1.7, send = 0.02, pan = 0 },
  { name = "bass", hits = { 2, 6 }, off = 0.35, change = 0.8,
    rules = { 5, 15, 20, 28, 44, 52, 60, 62, 84, 85, 87, 92, 100, 110, 124, 125, 126, 137, 143, 148, 159, 188, 201, 206, 220, 228, 237, 252 },
    rule = 237, seed = 0x49, pitch = 0, width = 3, rows = 1, phrase = 3, pace = 1, hold = 2, tune = 2,
    level = 0.62, cut = 430, low = 30, drive = 0.35, atk = 0.002, dec = 0.45, drop = 0, send = 0.04, pan = 0 },
  { name = "snap", hits = { 1, 4 }, off = 0.4, change = 0.9,
    rules = { 30, 45, 73, 75, 86, 89, 101, 124, 135, 137, 149 },
    rule = 45, seed = 0x44, pitch = 24, width = 6, rows = 13, phrase = 3, pace = 1, hold = 2, tune = 1,
    level = 0.6, cut = 3600, low = 260, drive = 0.35, atk = 0.001, dec = 0.17, drop = 0.5, send = 0.3, pan = 0.06 },
  { name = "hiss", hits = { 3, 8 }, off = 0.7, change = 1,
    rules = { 30, 45, 73, 75, 86, 89, 101, 135, 149 },
    rule = 101, seed = 0xaa, pitch = 36, width = 7, rows = 14, phrase = 2, pace = 1, hold = 1, tune = 1,
    level = 0.75, cut = 9000, low = 5200, drive = 0, atk = 0.001, dec = 0.09, drop = 0, send = 0.12, pan = -0.25 },
  { name = "tick", hits = { 3, 8 }, off = 0.8, change = 1,
    rules = { 18, 22, 26, 45, 54, 57, 62, 73, 75, 90, 99, 105, 109, 118, 122, 146, 150, 154, 165, 182 },
    rule = 90, seed = 0x92, pitch = 36, width = 2, rows = 1, phrase = 3, pace = 1, hold = 1, tune = 4,
    level = 0.5, cut = 5200, low = 900, drive = 0, atk = 0.0005, dec = 0.03, drop = 0.6, send = 0.35, pan = 0.4 },
  { name = "pluck", hits = { 2, 6 }, off = 0.6, change = 1,
    rules = { 22, 41, 54, 60, 61, 97, 102, 105, 110, 124, 125, 137, 150, 169, 188, 190, 193, 195, 225, 230 },
    rule = 110, seed = 0x29, pitch = 24, width = 3, rows = 1, phrase = 3, pace = 1, hold = 2, tune = 3,
    level = 0.36, cut = 1300, low = 150, drive = 0.1, atk = 0.002, dec = 0.3, drop = 0, send = 0.45, pan = -0.35 },
  { name = "reed", hits = { 1, 4 }, off = 0.6, change = 1,
    rules = { 22, 41, 54, 60, 90, 102, 105, 106, 110, 120, 126, 129, 135, 150, 161, 165, 169, 188, 195, 225 },
    rule = 150, seed = 0x11, pitch = 12, width = 4, rows = 3, phrase = 3, pace = 2, hold = 2, tune = 3,
    level = 0.3, cut = 800, low = 120, drive = 0.25, atk = 0.02, dec = 1.1, drop = 0, send = 0.4, pan = 0.3 },
  { name = "pad", hits = { 1, 4 }, off = 1, change = 1,
    rules = { 18, 22, 60, 90, 102, 110, 124, 126, 129, 137, 146, 150, 161, 165, 182, 193, 195 },
    rule = 126, seed = 0x21, pitch = 12, width = 7, rows = 6, phrase = 2, pace = 3, hold = 5, tune = 3,
    level = 0.32, cut = 560, low = 110, drive = 0.05, atk = 0.8, dec = 7, drop = 0, send = 0.6, pan = 0 },
}

return W
