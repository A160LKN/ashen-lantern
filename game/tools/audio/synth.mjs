/* eslint-disable no-console -- command line tool */
// Synthesises every sound of the game: node tools/audio/synth.mjs
// Writes art/sound/*.wav and prints what can be measured: loudness, peak, the step at the loop point.
import { Buffer } from 'node:buffer';
import fs from 'node:fs';
import process from 'node:process';

const RATE = 32000;
/** The balance below is written for a very quiet mix; this lifts all of it at once. */
const LIFT = 9;
const TAU = Math.PI * 2;
let seed = 1;
const random = () => {
	seed = (seed * 1664525 + 1013904223) >>> 0;
	return seed / 4294967296;
};
const between = (a, b) => a + (b - a) * random();
const make = (seconds, at) => Float32Array.from({ length: Math.round(seconds * RATE) }, (_, i) => at(i / RATE, i));
const noise = (seconds) => make(seconds, () => random() * 2 - 1);
const gain = (a, k) => a.map((v, i) => v * (typeof k === 'function' ? k(i / RATE) : k));

function pink(seconds) {
	let a = 0, b = 0, c = 0;
	return make(seconds, () => {
		const w = random() * 2 - 1;
		a = 0.997 * a + 0.03 * w;
		b = 0.963 * b + 0.075 * w;
		c = 0.57 * c + 0.27 * w;
		return (a + b + c + w * 0.05) * 1.2;
	});
}

/** State variable filter. The frequency may change with time. */
function filter(input, kind, freq, q = 0.7) {
	let low = 0, band = 0;
	return input.map((v, i) => {
		const f = 2 * Math.sin((Math.PI * Math.min(typeof freq === 'function' ? freq(i / RATE) : freq, RATE / 6)) / RATE);
		low += f * band;
		const high = v - low - band / q;
		band += f * high;
		return kind === 'low' ? low : kind === 'high' ? high : band / q;
	});
}

function mix(seconds, ...parts) {
	const out = new Float32Array(Math.round(seconds * RATE));
	for (const [part, at = 0, k = 1] of parts) {
		const from = Math.round(at * RATE);
		for (let i = 0; i < part.length && from + i < out.length; i++) { out[from + i] += part[i] * k; }
	}
	return out;
}

/** A struck body: its own tones die at their own speed. */
const struck = (seconds, tones, decay) => make(seconds, (t) => tones.reduce((sum, [f, k], n) => sum + Math.sin(TAU * f * t + n) * k * Math.exp((-t / decay) * (1 + n * 0.5)), 0) * Math.min(1, t * 900));
const burst = (seconds, freq, q, decay, attack = 0.002) => gain(filter(noise(seconds), 'band', freq, q), (t) => Math.min(1, t / attack) * Math.exp(-t / decay));

/** The tail melts into the head, so the loop has no seam. */
function loop(raw, seam = 1.5) {
	const input = filter(raw, 'high', 28);
	const n = Math.round(seam * RATE);
	const out = input.slice(0, input.length - n);
	for (let i = 0; i < n; i++) {
		const k = i / n;
		out[i] = input[i] * Math.sqrt(k) + input[out.length + i] * Math.sqrt(1 - k);
	}
	return out;
}
/** Slow, never regular movement between 0 and 1. */
function drift(speed) {
	const waves = [1, 0.61, 0.37, 1.73].map((k) => [k * speed, random() * TAU]);
	return (t) => 0.5 + 0.5 * (waves.reduce((sum, [f, p]) => sum + Math.sin(TAU * f * t + p), 0) / 2.6);
}

function wind(seconds, low, high, q, speed) {
	const force = drift(speed), pitch = drift(speed * 1.7);
	return gain(filter(pink(seconds), 'band', (t) => low + (high - low) * pitch(t), q), (t) => 0.12 + 0.88 * Math.max(0, force(t)) ** 2);
}

function fire(seconds, crackles, body) {
	const swell = drift(0.9);
	const parts = [[gain(filter(pink(seconds), 'low', 190), (t) => body * (0.6 + 0.4 * swell(t)))], [gain(filter(noise(seconds), 'band', 1900, 0.5), (t) => 0.02 * body * (0.5 + 0.5 * swell(t)))]];
	for (let t = 0; t < seconds; t += -Math.log(1 - random()) / crackles) {
		parts.push([burst(0.03, between(1200, 4800), 1.6, between(0.0015, 0.007), 0.0004), t, between(0.04, 0.4) ** 1.6]);
	}
	return mix(seconds, ...parts);
}

function creak(seconds, from, to, tones) {
	let phase = 0;
	const wobble = drift(5);
	const pulses = make(seconds, (t) => {
		phase += (from + (to - from) * (t / seconds)) * (0.75 + 0.5 * wobble(t)) / RATE;
		if (phase < 1) { return 0; }
		phase -= 1;
		return between(0.5, 1);
	});
	const out = mix(seconds, ...tones.map(([f, k]) => [filter(pulses, 'band', f, 9), 0, k]));
	return gain(out, (t) => Math.sin(Math.PI * Math.min(1, t / seconds)) ** 0.7);
}

function breath(seconds, inward, rough) {
	const air = noise(seconds);
	const shape = (t) => Math.sin(Math.PI * (t / seconds) ** (inward ? 1.25 : 0.62)) ** 1.6;
	const bend = (t) => (inward ? 1 + 0.18 * (t / seconds) : 1.1 - 0.22 * (t / seconds));
	const mouth = [[inward ? 760 : 520, 1], [inward ? 1750 : 1350, 0.7], [2900, inward ? 0.5 : 0.28]];
	const out = mix(seconds, ...mouth.map(([f, k]) => [filter(air, 'band', (t) => f * bend(t), 2.4), 0, k]));
	return gain(out, (t) => shape(t) * (1 - rough * 0.45 * (0.5 + 0.5 * Math.sin(TAU * 27 * t))));
}

function step(ground) {
	const cloth = [burst(0.16, between(2600, 3400), 0.6, 0.05, 0.03), 0.02, 0.035];
	const toe = between(0.07, 0.1);
	if (ground === 'stone') {
		return mix(0.32, [burst(0.05, between(1500, 2100), 1.2, 0.007), 0, 0.5], [struck(0.12, [[between(82, 96), 1]], 0.028), 0, 0.5], [burst(0.12, between(2300, 3300), 0.8, 0.026, 0.008), toe, 0.16], cloth);
	}
	if (ground === 'boards') {
		return mix(0.4, [struck(0.3, [[between(118, 136), 1], [between(222, 246), 0.5], [between(385, 420), 0.22]], 0.055), 0, 0.55], [burst(0.04, 1100, 0.9, 0.007), 0, 0.3], [struck(0.2, [[between(150, 170), 1]], 0.03), toe, 0.2], cloth);
	}
	const grains = Array.from({ length: 16 }, () => [burst(0.03, between(900, 3600), 1.4, between(0.002, 0.007), 0.001), between(0, 0.16), between(0.05, 0.22)]);
	return mix(0.34, [struck(0.14, [[between(66, 78), 1]], 0.032), 0, 0.5], [gain(filter(noise(0.14), 'low', 420), (t) => Math.exp(-t / 0.035)), 0, 0.35], ...grains, cloth);
}

const metal = (k) => [[523 * k, 1], [1187 * k, 0.6], [1893 * k, 0.4], [2741 * k, 0.25]];
const drip = (pitch) => {
	const one = make(0.07, (t) => Math.sin(TAU * (pitch * t + pitch * 4.5 * t * t)) * Math.exp(-t / 0.014) * Math.min(1, t * 700));
	return mix(1.1, [one, 0, 0.7], ...[0.11, 0.19, 0.31, 0.46, 0.68].map((t, i) => [filter(one, 'low', 2400 - i * 380), t, 0.24 * 0.6 ** i]));
};

// name: [target loudness, loop, sound]. The mix is made here, the game only fades.
const sounds = {
	flame_low: [-44, true, () => loop(fire(12.7, 3, 0.7))],
	flame_open: [-40, true, () => loop(fire(14.9, 9, 1.2))],
	shutter_open: [-30, false, () => mix(0.7, [burst(0.14, 2700, 1.1, 0.05, 0.03), 0, 0.35], [struck(0.4, metal(1), 0.05), 0.12, 0.32], [gain(filter(pink(0.5), 'low', 500), (t) => Math.sin(Math.PI * Math.min(1, t / 0.5)) ** 2), 0.12, 0.5])],
	shutter_close: [-30, false, () => mix(0.55, [burst(0.12, 2200, 1.1, 0.04, 0.03), 0, 0.3], [struck(0.35, metal(0.83), 0.04), 0.1, 0.45], [struck(0.12, [[140, 1]], 0.03), 0.1, 0.4])],
	bed_yard_a: [-39, true, () => loop(wind(38.9, 170, 460, 1.1, 0.045), 3)],
	bed_yard_b: [-44, true, () => loop(wind(29.3, 650, 1250, 3.2, 0.07), 3)],
	bed_forest_a: [-38, true, () => loop(wind(41.7, 120, 330, 0.8, 0.035), 3)],
	bed_forest_b: [-43, true, () => loop(gain(wind(31.1, 1500, 3300, 0.7, 0.06), drift(0.11)), 3)],
	bed_mine_a: [-39, true, () => loop(mix(37.3, [gain(filter(pink(37.3), 'low', 95), drift(0.03)), 0, 1.2], [gain(make(37.3, (t) => Math.sin(TAU * 41 * t) + 0.6 * Math.sin(TAU * 61.4 * t)), drift(0.05)), 0, 0.05]), 3)],
	bed_mine_b: [-46, true, () => loop(wind(27.7, 230, 310, 6, 0.05), 3)],
	yard_shutter: [-37, false, () => mix(1.5, [creak(0.9, 38, 60, [[620, 1], [1240, 0.5]]), 0, 1], [struck(0.3, [[210, 1], [430, 0.5]], 0.05), 0.95, 1.4])],
	yard_rope: [-39, false, () => mix(1.3, [struck(0.3, [[320, 1], [610, 0.5]], 0.045), 0, 1], [struck(0.3, [[312, 1], [598, 0.5]], 0.04), 0.62, 0.5])],
	forest_crack: [-37, false, () => mix(0.9, ...[0, 0.035, 0.05, 0.21].map((t, i) => [burst(0.08, 1900 - i * 260, 1.5, 0.012, 0.0006), t, 1 - i * 0.2]))],
	forest_groan: [-39, false, () => creak(2.4, 24, 33, [[190, 1], [410, 0.6], [820, 0.25]])],
	mine_drip_1: [-38, false, () => drip(880)],
	mine_drip_2: [-40, false, () => drip(1130)],
	mine_timber: [-37, false, () => creak(2.9, 19, 27, [[130, 1], [270, 0.6], [560, 0.2]])],
	// Something further away that may be nothing.
	far: [-47, false, () => gain(filter(pink(5.2), 'band', (t) => 205 + 26 * Math.sin(TAU * 0.33 * t) - 7 * t, 14), (t) => Math.sin((Math.PI * t) / 5.2) ** 2)],
};
for (const ground of ['stone', 'earth', 'boards']) {
	for (let i = 1; i <= 4; i++) { sounds[`step_${ground}_${i}`] = [ground === 'earth' ? -34 : -32, false, () => step(ground)]; }
}
for (let i = 1; i <= 2; i++) {
	sounds[`breath_calm_in_${i}`] = [-41, false, () => breath(between(1.2, 1.4), true, 0)];
	sounds[`breath_calm_out_${i}`] = [-40, false, () => breath(between(1.6, 1.9), false, 0)];
	sounds[`breath_hard_in_${i}`] = [-33, false, () => breath(between(0.6, 0.72), true, 0.6)];
	sounds[`breath_hard_out_${i}`] = [-31, false, () => breath(between(0.7, 0.85), false, 0.8)];
}

/** Integrated loudness after ITU-R BS.1770, one channel. Short sounds are measured over their loudest 400 ms. */
function loudness(a) {
	const weigh = (input, [b0, b1, b2, a1, a2]) => {
		let x1 = 0, x2 = 0, y1 = 0, y2 = 0;
		return input.map((x) => {
			const y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2;
			[x2, x1, y2, y1] = [x1, x, y1, y];
			return y;
		});
	};
	const shelf = (() => {
		const k = Math.tan((Math.PI * 1681.97) / RATE), vh = 10 ** (3.99984 / 20), vb = vh ** 0.49967, q = 0.70718, a0 = 1 + k / q + k * k;
		return [(vh + (vb * k) / q + k * k) / a0, (2 * (k * k - vh)) / a0, (vh - (vb * k) / q + k * k) / a0, (2 * (k * k - 1)) / a0, (1 - k / q + k * k) / a0];
	})();
	const pass = (() => {
		const k = Math.tan((Math.PI * 38.135) / RATE), q = 0.50033, a0 = 1 + k / q + k * k;
		return [1, -2, 1, (2 * (k * k - 1)) / a0, (1 - k / q + k * k) / a0];
	})();
	const k = weigh(weigh(Float64Array.from(a), shelf), pass);
	const size = Math.min(k.length, Math.round(RATE * 0.4)), hop = Math.max(1, Math.round(size / 4)), blocks = [];
	for (let i = 0; i + size <= k.length; i += hop) {
		let sum = 0;
		for (let j = i; j < i + size; j++) { sum += k[j] * k[j]; }
		blocks.push(sum / size);
	}
	const db = (v) => -0.691 + 10 * Math.log10(v + 1e-12);
	if (a.length < RATE * 6) { return db(Math.max(...blocks)); }
	const mean = (list) => list.reduce((s, v) => s + v, 0) / Math.max(1, list.length);
	const heard = blocks.filter((v) => db(v) > -70);
	const gate = db(mean(heard)) - 10;
	return db(mean(heard.filter((v) => db(v) > gate)));
}

/** node tools/audio/synth.mjs --measure file.wav ... prints loudness and peak of finished recordings. */
function measure(files) {
	for (const file of files) {
		const raw = fs.readFileSync(file);
		const [channels, rate] = [raw.readUInt16LE(22), raw.readUInt32LE(24)];
		const from = raw.indexOf('data') + 8;
		const count = Math.floor((raw.length - from) / 2 / channels);
		const at = (i) => raw.readInt16LE(from + Math.min(count - 1, i) * 2 * channels) / 32768;
		const mono = Float32Array.from({ length: Math.floor((count * RATE) / rate) }, (_, i) => at(Math.round((i * rate) / RATE)));
		let peak = 0;
		for (let i = 0; i < count; i++) { peak = Math.max(peak, Math.abs(at(i))); }
		const third = Math.floor(mono.length / 3);
		// Two channels carry the same signal, which adds 3 LU.
		const lift = channels === 2 ? 3 : 0;
		console.log(`${file.split('/').pop()}: ${(loudness(mono) + lift).toFixed(1)} LUFS, last third ${(loudness(mono.slice(-third)) + lift).toFixed(1)}, peak ${(20 * Math.log10(peak + 1e-9)).toFixed(1)} dB`);
	}
}

function save(name, data, rate) {
	const file = Buffer.alloc(44 + data.length * 2);
	file.write('RIFF', 0); file.writeUInt32LE(36 + data.length * 2, 4); file.write('WAVEfmt ', 8);
	file.writeUInt32LE(16, 16); file.writeUInt16LE(1, 20); file.writeUInt16LE(1, 22); file.writeUInt32LE(rate, 24);
	file.writeUInt32LE(rate * 2, 28); file.writeUInt16LE(2, 32); file.writeUInt16LE(16, 34); file.write('data', 36); file.writeUInt32LE(data.length * 2, 40);
	data.forEach((v, i) => file.writeInt16LE(Math.round(Math.max(-1, Math.min(1, v)) * 32767), 44 + i * 2));
	fs.writeFileSync(`art/sound/${name}.wav`, file);
}

if (process.argv[2] === '--measure') {
	measure(process.argv.slice(3));
	process.exit(0);
}

fs.mkdirSync('art/sound', { recursive: true });
const rows = ['name,seconds,loudness_lufs,peak_dbfs,seam'];
let index = 0;
for (const [name, [target, looped, build]] of Object.entries(sounds)) {
	seed = 7919 * ++index;
	let data = build();
	if (!looped) {
		data = filter(data, 'high', 28);
		// No clicks: the first and last moments always start and end at zero.
		const edge = 0.004 * RATE;
		data = data.map((v, i) => v * Math.min(1, i / 32, (data.length - 1 - i) / edge));
	}
	data = gain(data, 10 ** ((target + LIFT - loudness(data)) / 20));
	const peak = data.reduce((m, v) => Math.max(m, Math.abs(v)), 0);
	if (!Number.isFinite(peak) || peak > 0.89) { console.log(`BAD ${name}: peak ${peak}`); process.exitCode = 1; }
	// The jump over the seam, measured in usual jumps between neighbours.
	let usual = 0;
	for (let i = 1; i < data.length; i++) { usual += Math.abs(data[i] - data[i - 1]); }
	const seam = looped ? (Math.abs(data[0] - data[data.length - 1]) / (usual / data.length)).toFixed(1) : '';
	if (looped && Number(seam) > 6) { console.log(`BAD ${name}: a click at the seam, ${seam}`); process.exitCode = 1; }
	rows.push([name, (data.length / RATE).toFixed(1), loudness(data).toFixed(1), (20 * Math.log10(peak)).toFixed(1), seam].join(','));
	// Beds hold nothing above 6 kHz, so half of the samples is enough.
	if (name.startsWith('bed_')) {
		const soft = filter(data, 'low', 5000);
		save(name, soft.filter((_, i) => i % 2 === 0), RATE / 2);
	} else {
		save(name, data, RATE);
	}
}
fs.writeFileSync('art/sound/measured.csv', `${rows.join('\n')}\n`);
console.log(rows.join('\n'));
