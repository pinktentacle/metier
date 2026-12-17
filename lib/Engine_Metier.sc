// Engine_Metier -- eight weavers: cloth, read thread by thread.
//
// The script weaves (lib/cloth.lua) and sends each row as four words of
// sixteen threads; a weaver's buffer holds its cloth, 128 rows long. A note
// reads some rows of it from left to right, over and over, one thread after
// the other: a thread up is one voltage, down another. A row lasts one
// period of the note, so one row is a steady tone, and many are what the
// automaton does.
//
// The steps between threads are left as they are (nothing is interpolated),
// but the moment of each step is kept to a fraction of a sample (polyBLEP),
// so that a high note stays in tune with itself and does not whistle.
//
//   weave(v, row, 64 words)     sixteen rows of a weaver's cloth (v from 0)
//   hit(v, id, start, rows, w, skip, freq, gain, dc, accent, dur)
//                               a note. w: the threads read of each row, one
//                               in `skip`. id 0 ends the note before it;
//                               another id sounds until lift(v, id)
//   again(v, rows, w, skip, freq, gain, dc)
//                               the note a weaver plays now, changed
//   lift(v, id)   quiet(v)   hush()
//   set(v, name, value)         a weaver's own: level pan cut low drive atk
//                               dec drop send bend
//   all(name, value)            level duck room size echo beat

Engine_Metier : CroneEngine {
	classvar nV = 8;
	var bufs, groups, last, held, vals, dry, kick, fx, master, gAll;

	*new { arg context, doneCallback;
		^super.new(context, doneCallback);
	}

	*defs {
		var note = { arg name, sides;
			SynthDef(name, {
				var acc = \acc.ir(0.5), dur = \dur.ir(0.1);
				var w = \w.kr(16), rows = \rows.kr(1), skip = \skip.kr(1);
				var dec = \dec.kr(0.4), atk = \atk.ir(0.001);
				var drop = EnvGen.kr(Env([1, 0], [0.16], -9));
				var freq = \freq.kr(110) * \bend.kr(1).lag(0.03) * (2 ** (\drop.kr(0) * drop));
				// threads a sample; where the reading is, in threads
				var inc = freq * w * SampleDur.ir;
				var at = Phasor.ar(0, inc, 0, rows * w);
				// the right side reads half the rows further on: the same note,
				// and another part of the cloth
				var sig = sides.collect { arg side;
					var p = at;
					var row = (p / w).floor;
					var col = (p - (row * w)).clip(0, w - 1);
					var thread = col.floor, up = thread * skip;
					var from = \start.ir(0) + if(side == 1, (rows * 0.5).floor, 0);
					var word = BufRd.ar(1, \buf.ir(0), (((row + from) % 128) * 4) + (up / 16).floor, 1, 1);
					var x = ((word >> (up % 16)) & 1) - \dc.kr(0.5).lag(0.01);
					// the step's place between two samples
					var d = ((col - thread) / inc).min(1);
					var dx = x - Delay1.ar(x);
					Delay1.ar(x - (dx * (1 - d).squared * 0.5)) + (dx * d.squared * 0.5)
				};
				var open = EnvGen.kr(Env([0, 1, 0], [0.002, (dec * 0.6).min(0.5)], [0, -4]));
				var cut = \cut.kr(1200) * (1 + (acc * 2.2 * open));
				// held while its threads stay up, or for as long as the decay lasts
				var gate = \gate.kr(1) * (Line.kr(dur, 0, dur) > 0);
				var env = EnvGen.ar(Env([0, 1, 0.001], [atk, dec], [2, -4.5]), doneAction: 2)
					* EnvGen.kr(Env.asr(0, 1, \rel.kr(0.08), -3), gate, doneAction: 2);
				var drive = \drive.kr(0.2), push = 1 + (drive.squared * 14);
				sig = LPF.ar(LPF.ar(sig * \gain.kr(1).lag(0.01), cut.clip(40, 16000)), (cut * 2.4).clip(60, 18000));
				sig = HPF.ar(sig, \low.kr(25).clip(10, 8000));
				sig = (sig * push).tanh * (0.55 / (0.3 * push).tanh);
				sig = sig * env * (0.45 + (0.55 * acc)) * \level.kr(0.5).lag(0.03) * \trim.kr(1);
				sig = if(sides.size == 1) { Pan2.ar(sig[0], \pan.kr(0)) } { Balance2.ar(sig[0], sig[1], \pan.kr(0)) };
				Out.ar(\out.ir(0), sig);
				Out.ar(\fx.ir(0), sig * \send.kr(0).lag(0.03));
			})
		};
		^[
			note.(\metier_mono, [0]),
			note.(\metier_wide, [0, 1]),
			// the weavers together: the first one (the kick) makes room for
			// itself, then the echo and the room, and a soft ceiling
			SynthDef(\metier_out, {
				var k = In.ar(\kick.ir(0), 2), dry = In.ar(\dry.ir(0), 2), send = In.ar(\fx.ir(0), 2);
				var duck = 1 - (\duck.kr(0.35) * (A2K.kr(Amplitude.ar(Mix(k), 0.002, 0.14)) * 5).min(1));
				var size = \size.kr(0.5).lag(0.2);
				// the echo: three sixteenths, side to side, darker each time
				var time = (\beat.kr(0.5) * 0.75).clip(0.05, 1.9);
				var back = LocalIn.ar(6);
				var echo = DelayC.ar(LPF.ar(HPF.ar(send + (back[[1, 0]] * 0.45), 180), 3800), 2, time.lag(0.3) * [1, 1.004] - ControlDur.ir);
				// the room: four delays into one another, their highs worn away
				var in = send + (echo * 0.4), t, d;
				in = AllpassN.ar(AllpassN.ar(DelayN.ar(in, 0.03, 0.017), 0.02, [0.0113, 0.0127], 0.06), 0.02, [0.0071, 0.0061], 0.05);
				t = [0.0531, 0.0617, 0.0713, 0.0797] * (0.5 + size);
				d = LPF.ar(back[2..5], 2600 + (2600 * size));
				d = d * (0.001 ** (t / (0.35 + (3.2 * size.squared))));
				d = [in[0] + d[1] - d[2], in[1] + d[0] + d[3], d[0] - d[3], d[1] + d[2]] * [1, 1, 0.7071, 0.7071];
				d = [d[0] * 0.7071, d[1] * 0.7071, d[2], d[3]];
				d = DelayC.ar(d, 0.13, (t + LFNoise2.kr([0.31, 0.43, 0.37, 0.29], 0.0005)) - ControlDur.ir);
				LocalOut.ar(echo ++ d);
				d = HPF.ar([d[0] + d[2], d[1] + d[3]], 160);
				dry = dry + (echo * \echo.kr(0.3).lag(0.05)) + (d * \room.kr(0.4).lag(0.05));
				dry = (dry * duck) + k;
				dry = LeakDC.ar(dry) * \level.kr(1).lag(0.05);
				// straight to 0.5, then bent: never above 0.9
				dry = (dry * 1.1).softclip * 0.9;
				Out.ar(\out.ir(0), dry);
			})
		]
	}

	// to a note that may have ended a moment ago: the server then says nothing
	tellNote { arg syn ... args;
		context.server.sendBundle(nil, ["/error", -1], syn.setMsg(*args), ["/error", -2]);
	}

	alloc {
		var s = context.server;
		Engine_Metier.defs.do(_.add);
		bufs = Array.fill(nV, { Buffer.alloc(s, 512, 1) });
		dry = Bus.audio(s, 2);
		kick = Bus.audio(s, 2);
		fx = Bus.audio(s, 2);
		s.sync;
		gAll = Group.head(context.xg);
		groups = Array.fill(nV, { Group.tail(gAll) });
		last = Array.newClear(nV);
		held = Array.fill(nV, { IdentityDictionary.new });
		vals = Array.fill(nV, { IdentityDictionary[
			\level -> 0.5, \pan -> 0, \cut -> 1200, \low -> 25, \drive -> 0.2,
			\atk -> 0.001, \dec -> 0.4, \drop -> 0, \send -> 0.2, \bend -> 1] });
		master = Synth.tail(context.xg, \metier_out, [\out, context.out_b, \dry, dry, \kick, kick, \fx, fx]);

		this.addCommand("weave", "ii" ++ String.fill(64, $f), { arg msg;
			var b = bufs[msg[1]];
			if (b.notNil) { b.setn(msg[2] * 4, msg[3..66]) };
		});

		this.addCommand("hit", "iiiiiifffff", { arg msg;
			var v = msg[1], id = msg[2], rows = msg[4], a = vals[v];
			if (a.notNil) {
				var syn, old, atk = a[\atk];
				// the note before goes as fast as this one comes
				if (id == 0) { old = last[v] } { old = held[v].removeAt(id) };
				if (old.notNil) { this.tellNote(old, \rel, atk.clip(0.012, 0.6), \gate, 0) };
				syn = Synth.tail(groups[v], if(rows > 1, \metier_wide, \metier_mono), [
					\out, if(v == 0, kick, dry), \fx, fx, \buf, bufs[v],
					\start, msg[3], \rows, rows, \w, msg[5], \skip, msg[6], \freq, msg[7], \gain, msg[8], \dc, msg[9],
					\acc, msg[10], \dur, msg[11], \rel, 0.06 + (a[\dec] * 0.2)
				] ++ a.getPairs);
				NodeWatcher.register(syn);
				if (id == 0) { last[v] = syn } { held[v][id] = syn };
				syn.onFree({
					if (last[v] === syn) { last[v] = nil };
					if (held[v][id] === syn) { held[v].removeAt(id) };
				});
			};
		});

		this.addCommand("again", "iiiifff", { arg msg;
			var syn = last[msg[1]];
			if (syn.notNil) { this.tellNote(syn, \rows, msg[2], \w, msg[3], \skip, msg[4], \freq, msg[5], \gain, msg[6], \dc, msg[7]) };
		});

		this.addCommand("lift", "ii", { arg msg;
			var syn = held[msg[1]].removeAt(msg[2]);
			if (syn.notNil) { this.tellNote(syn, \gate, 0) };
		});

		this.addCommand("quiet", "i", { arg msg; groups[msg[1]].set(\rel, 0.05, \gate, 0) });

		this.addCommand("hush", "", { gAll.set(\rel, 0.05, \gate, 0) });

		this.addCommand("set", "isf", { arg msg;
			var a = vals[msg[1]], k = msg[2].asSymbol;
			if (a.notNil) { a[k] = msg[3]; groups[msg[1]].set(k, msg[3]) };
		});

		this.addCommand("all", "sf", { arg msg; master.set(msg[1].asSymbol, msg[2]) });
	}

	free {
		[master, gAll].do { arg x; if (x.notNil) { x.free } };
		[dry, kick, fx].do { arg x; if (x.notNil) { x.free } };
		if (bufs.notNil) { bufs.do(_.free) };
	}
}
