# métier

![the opening: a shuttle weaves the title](screenshots/opening.png)

A loom of eight weavers. Each has one rule, a number from 0 to 255, and
everything comes from it: the cloth you see, its timbre, its rhythm. The rule
says how a row of threads makes the next one (an elementary cellular
automaton). The row is read as a waveform, thread by thread, so the picture is
the sound. *Métier* is French for a loom, and for a trade.

The eight are a kick, a bass, a snap, a hiss, a tick, a pluck, a reed and a
pad, in one key. Everything can be played from the norns alone. A grid, an arc,
knobs, faders and MIDI are all optional, and can be used together.

## Install

- **norns-js**: open the scripts store (the bag button, top right), find it on the *made for
  norns-js* shelf, press **get**, then **restart** when the page asks.
- **norns**: in maiden, `;install https://github.com/pinktentacle/metier`,
  then SYSTEM > RESTART once so its engine is loaded.

It uses only what SuperCollider has by itself.

## Play

Press K2: it begins with the piece it was made with, *first cloth*. To hear
others, or keep your own, see **Songs**. To change the one that plays, choose a
weaver with E1 and turn E2: this is the heart of it.

| | |
|---|---|
| E1 | choose a weaver |
| K2 | play, stop |
| K3 | a new rule and seed for this weaver, among those that suit it |
| K1 + E1 | the page: card, songs, loom, cloth, draft, bench |
| K1 + E2 | its filter |
| K1 + E3 | its level |
| K1 + K2 | mute it |
| K1 + K3 | the rule it had before (the last sixteen are kept) |

Hold K1 for a moment and the screen says so too. While the loom is stopped, a
weaver you change sounds once.

**The loom** is the page you start on. Each ribbon is one weaver's cloth, the
first weaver on the left and the eighth on the right, and it comes down the
screen as it is woven. The ribbon of the weaver you chose is the brighter
one. Over each ribbon are the sixteen threads of the bar, and the shuttle
shows where the bar is. At the top left are the chosen weaver's number and
name; at the top right, its pitch and how many rows a note reads.

![the loom: eight ribbons of cloth side by side, the hiss chosen, a shuttle over each](screenshots/loom.png)

| | loom, cloth | draft | bench |
|---|---|---|---|
| E2 | **repeat**: how many rows a note reads, 1 to 128. One row is a steady tone; more rows let the automaton be heard, up to a texture | walk along the rule, its 8 shafts, the 8 threads of the seed, the 16 steps | choose a value |
| E3 | pitch, from one note of the scale to the next | lift or lower it; on the rule, its number | change it |
| K3 | a new rule | on the seed, a new seed; on a step, all steps as woven again | past the weaver's own values, new rules for all eight |

On a **step** of the draft, E3 to the right makes it always play, to the left
never; turned back, it plays as it is woven.

The **cloth** page shows the chosen weaver's cloth as large as the screen, with
its rule at the top right. A bright thread is up, a dark one is down. The marks
along the top are the threads of the bar, with the shuttle where the bar is.

![one cloth as large as the screen: the pad, rule 126, woven into triangles](screenshots/cloth.png)

The **draft** page is the plan of the cloth. At the top left are the eight
shafts, 111 to 000: each is lifted (up) or lowered (down), and the three
small marks over it are the three threads it answers to. At the top right are
the eight threads of the seed. Under them are the sixteen steps of the bar: a
tall block is a note struck, a thin one is a step that is up but not struck.
Below comes the cloth they give. The white frame is where E2 has put you, and
the words at the top say what it is.

![the draft: rule 110 as eight shafts, the seed, the bar, and the cloth they give](screenshots/draft.png)

The **bench** has sixteen values for each weaver, then ten for the whole
piece: tempo, swing, root, scale, echo, room, room size, how far the kick
pushes the others down, the chords, and how long one lasts.

On the bench page, each bobbin is one weaver's value, wound as high as the
value is, and the number under it is the weaver. The bright one is the weaver
chosen. At the top right are the name and the figure of the value on view,
and the row of dashes under the title shows which of all the values it is.

![the bench: the decay of the eight weavers as eight bobbins](screenshots/bench.png)

## Songs

The page to the left of the loom (K1 + E1) is a book of patchworks. A piece is
eight squares sewn together, one a weaver, and a square lights up when its
weaver plays.

![the book of pieces: one patchwork a piece, the kept ones pinned](screenshots/songs.png)

| | |
|---|---|
| E2 | choose a piece. It begins at the next bar |
| K3 | a new piece by chance, at the next bar |
| E3 | how far chance goes: **a variation** (two or three weavers of the piece that plays begin again, the rest stays), **a new piece** (near the first in its tempo and its sound), **a far one** (other tempos, scales, beats) |
| K2 | play, stop |
| K1 + K2 | keep it: it is pinned. Again: it is let go |
| K1 + K3 | the piece before |
| E1 | tempo |
| K1 + E2, K1 + E3 | the root, the level of the whole |

*First cloth* never changes, nor does a piece you have kept: if you turn
something in one of them, what you hear becomes a copy, and the piece stays as
it was. Pieces that are not kept stay in the book too, the last sixteen of them.
Everything is on the disk a second later, in `dust/data/metier/songs.txt`.

With a grid, while this page is shown, a key is a piece, from the top left. Of the
last two rows, the first three keys are a variation, a new piece, a far one;
then play, keep, the piece before.

A piece may go from chord to chord: half of those made by chance do, and
*chords* (on the card's page, on the bench or in PARAMS) gives any piece one of
ten progressions, such as 1 6 3 7, or lets it stay where it is, as the first does.
The kick, the snap and the hiss do not follow.

PARAMS > songs has the same, to map to a pedal or a pad, and also names a
piece, takes it out of the book, and chooses whether the script starts with the
first piece or the last one.

## The card

The page to the left of the songs is a Jacquard card, the punched cardboard that
told a loom what to lift. A row is a weaver, a column is a part of the piece, and
where there is a hole the weaver plays. Every piece comes with a card of its own:
weavers come in one by one, there is a pause without the kick, everybody comes back,
and it ends as it began. **At first it is not followed** and all eight play
all the time.

![the card: sixteen parts, the one that plays lit, the chords and what comes after below](screenshots/card.png)

| | |
|---|---|
| K1 + K2 | follow the card, from its beginning; or let it go |
| E1, E2 | a weaver, a part |
| E3 | right: a hole, it plays; left: none |
| K3 | another card by chance |
| K1 + K3 | go to this part at the next bar |
| K1 + E2 | the chords |
| K1 + E3 | what comes after the piece |

The last column with a hole is the end. A weaver that comes in opens its filter
little by little, the kick holds its breath for half a bar before others come
or go, and the notes open up before it returns.

**What comes after**: the same again; **variations**, where four follow
each other and then the piece you set out from comes back; new pieces; far ones; or the
pieces you have kept, in turn. With this the loom plays for as long as you
like. Without a card the next one comes after 32 bars. Pieces it went on to by
itself stay in the book too, the last eight; K1 + K2 on the songs page keeps
one you like.

With a grid, while this page is shown, the keys are the holes. 128: K1 and a key go
to that part. 64: the first eight parts, the others while K1 is held. 256: row
10 goes to a part; on row 12, key 1 follows the card, 3 to 7 are what comes
after, 9 to 11 how long a part lasts (4, 8 or 16 bars), 13 another card.

PARAMS > *the card, and after* has the same.

## Grid

A row is a weaver. Bright is now, middle is set, dim is possible.

**128**

| columns | |
|---|---|
| 1 to 8 | its rule: the shafts 111, 110 ... 000. The one a note came through flashes |
| 9 to 16 | its seed, with the place in the bar |

A press is heard at once and chooses the weaver.

**Hold a key** of a weaver for a moment: the press is taken back, and the other
seven rows set its level, pitch, repeat, width, filter, decay and room, from
left to right. The screen names them, a line a row: the bar behind a line is
how far the value is set, and the figure at the right is the value itself. The
bright line, with the weaver's name, is the row of the key you hold. Another
key of its own row mutes it.

![what the rows of a grid do while a key of the pluck is held](screenshots/held.png)

**With K1 held**: column 1 mutes, 2 to 8 are notes of the octave it is in, 9 to
16 are 1, 2, 4 ... 128 rows.

**64**: the eight rules. With K1 held, the eight seeds. Hold a key for the same
bench; its first row is the seed and the room is left out.

**256**: the upper half is the 128. The lower half is the eight rhythms with the
place in the bar. Press a step to have it always or never, press it again to
leave it to the cloth. K1 and a step frees the whole row.

## Arc

For the weaver chosen.

| ring | turn | shows |
|---|---|---|
| 1 | repeat | the rows being read, turning: the real threads |
| 2 | pitch | the notes of the scale, and the one that sounds |
| 3 | filter | how far it is open, and how the accent opens it |
| 4 | drive | how hard it is driven |

With two rings: repeat and pitch, and with K1 held filter and drive.

## Knobs

A Midi Fighter Twister as it leaves the factory, or the **knobs** of norns-js
(the devices button). The rings follow what you change elsewhere. The first
eight knobs of a bank are one value of the eight weavers, the last eight
another. The weaver chosen has its own colour.

| bank | knobs 1 to 8 | knobs 9 to 16 |
|---|---|---|
| 1 | pitch (press: choose the weaver) | repeat (press: choose) |
| 2 | level (press: mute) | room (press: choose) |
| 3 | filter (press: choose) | drive (press: choose) |
| 4 | seed (press: a new one) | rule, among those that suit it (press: a new one) |

## Faders

A 16n, or the **faders** of norns-js. 1 to 8 are the levels. 9 to 16 are the
repeats, the filters or the rooms: see the parameter *faders 9 to 16*. A fader
takes hold when it passes the value it moves, so nothing jumps.

## MIDI

Any other MIDI device is a **keyboard**. By the parameter *midi keyboard* it either

- plays the weaver chosen, at any pitch, over the rhythm or with the loom
  stopped: velocity, pitch bend (two semitones), the mod wheel on the filter,
  and the sustain pedal; or
- moves the whole piece, all but the kick. Middle C puts it back.

**MIDI out** (off at first) sends the eight rhythms as notes: to a channel each,
at their pitch, or to one channel, a note each, for a drum machine.

The norns' clock leads: internal, MIDI, Link or crow. With an outside clock
the loom starts and stops with it.

## Parameters

- **songs**, **the card, and after**: see above
- **chords, a chord lasts**
- **root, scale, swing, echo, room, room size, kick makes room, level**
- a group for **each weaver**: plays, rule, seed, pitch, repeat, width, seed back
  after, a step, held for, melody, level, filter, low cut, drive, attack, decay,
  pitch drop, room, pan
- **devices**: faders 9 to 16, midi keyboard and its channel, midi out with
  its port, channel and first note

*Width* is the number of threads in a row: more threads, more of the high
partials. *A step* is how long a thread of the rhythm lasts. *Seed back after*
is how many bars pass before the rhythm begins again. *Melody* is how the notes
move: one note, octaves, a chord, the scale.

What you leave is in the book of songs the next time. PSETs keep the parameters.

## How it works

**The cloth.** A thread is up or down. Whether it is up in the next row depends
on itself and its two neighbours: three threads, eight cases, 111 to 000, and
the rule says yes or no to each. These are the elementary cellular automata of
Stephen Wolfram ([*Statistical mechanics of cellular automata*, 1983](https://www.doi.org/10.1103/REVMODPHYS.55.601)),
and on a loom the eight cases are eight shafts, lifted or not. The threads go round
in a ring. The seed is the eight threads in the middle of the first row. If all
threads become alike the cloth would stay blank, so the seed is woven again.

**The timbre.** A note reads a row as one period of its wave, one thread after
the other, up one voltage, down another. Repeat 1 reads the same row for
ever. Repeat 8 reads eight rows, then begins again, so the wave changes
from one period to the next, as the automaton does. The steps are not smoothed;
only their moment is placed between two samples (polyBLEP, from Välimäki and
Huovilainen, *Antialiasing oscillators in subtractive synthesis*, IEEE Signal
Processing Magazine 24(2), 2007), which holds the note in tune and keeps false
tones down.

Some rules halve the period or slide sideways at each row, which would change
the note. The script looks for this in the rows it is about to read and
corrects the pitch. It also measures how loud they will be through
the filter, and evens the level, so a new rule does not jump out.

**The rhythm** is the same rule and seed on sixteen threads, the steps of a bar.
A note is struck where a thread is up and the one on its left is down, and lasts as
long as the threads beside it stay up. The next bar is the next row. After 1, 2, 4 or 8
bars the seed comes back, so it can be recognised. The shaft a thread came
through chooses the note and the accent. A note also reads the rows after those
of the note before, so the timbres repeat with the rhythm.

**What chance may draw.** All 65 280 pairs of a rule and a seed were tried for each
weaver. Kept are those whose rhythm does its work (the snap on two and four
at first, the bass beginning on its root...) and whose notes, worked out from
the cloth, are in tune and as bright as those of the first piece: about 1150
(`lib/draws.lua`). By hand, all 256 rules are free.

For a whole piece, chance draws the eight, then listens to them together, on
paper: do the notes rub, is there a calm bar and then a busy one, is the beat
too full or too empty, do two weavers say the same thing. The bounds are those
of the first piece, a little wider. It tries up to 64 and keeps the best
(`lib/chance.lua`). Sixteen pieces recorded: their level is within 0.6
dB of the first, and the new ones have the same balance of lows and highs,
within three decibels in each octave.

**Where it comes from.**

- [sc_ca](https://github.com/yotamorimoto/sc_ca), Yota Morimoto's cellular automata for
  SuperCollider, was the starting point, with his paper
  [*Hacking Cellular Automata*](https://github.com/yotamorimoto/sc_ca/blob/main/hacking.pdf):
  planting the seed again is his idea. Nothing of its code is here. His `CA1`
  makes one sample of a whole row; here a row is a whole period.
- That reading, a row as a wavetable and the next row as the next period, is
  close to LASy, by Jacques Chareyron (Computer Music Journal 14(4), 1990). His
  cells hold many values, these hold two. There is
  [a summary in maxlib's manual](https://sources.debian.org/data/main/p/pd-maxlib/1.6.0-1/manual/automata.txt).

## Not tried

Only the virtual devices of norns-js were used: not a real grid, arc, Midi
Fighter Twister, 16n or keyboard, nor a norns itself.

## Licence

MIT.
