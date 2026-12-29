// Writes the render jobs for all rooms grown from their plans: node tools/art/rooms.mjs <work folder> [room ...]
// Then: render.gd -- <work>/rooms.json, pixelate.gd -- <work>/rooms_sheets.json, paint_rooms.gd -- <rooms> for the stamps.
import { Buffer } from 'node:buffer';
import fs from 'node:fs';
import path from 'node:path';
import process from 'node:process';
import zlib from 'node:zlib';

const out = path.resolve(process.argv[2]).replaceAll('\\', '/');
const only = process.argv.slice(3);
fs.mkdirSync(out, { recursive: true });
const plans = JSON.parse(fs.readFileSync('content/rooms/rooms.json', 'utf8'));
// DRAFT=1 gives small quick pictures for a first look.
const FACTOR = process.env.DRAFT ? 2 : 4;
const TABLE = 1, SHELF = 2, BED = 3, CHEST = 4, KILN = 5, STONES = 6, LOGS = 7, PROP = 8, KNIGHT = 9, SNAG = 10, ROCK = 11, POST = 12, ROOTS = 13;
// x and o are what the plan's letters mean here; "at" names single cells.
const looks = {
	keeper_house: { who: 0, rug: [7.4, 3.6, 11.6, 5.6], x: TABLE, at: { '4,2': SHELF, '5,2': SHELF, '13,2': BED, '14,2': BED } },
	oska_house: { who: 0, rug: [7.8, 5.5, 11.2, 7.3], x: TABLE, at: { '6,2': BED, '7,2': BED, '12,2': SHELF } },
	collier_hut: { who: 0, x: CHEST, at: { '6,2': SHELF, '7,2': SHELF, '11,2': BED, '12,2': BED, '8,5': TABLE } },
	village: { who: 4, doors: ['7,1', '13,1'], x: LOGS, o: POST },
	forest: { who: 1, o: SNAG, x: STONES },
	well_bottom: { who: 2, o: ROCK, wet: 1 },
	kilns: { who: 5, x: KILN, o: LOGS },
	mine_drift: { who: 2, o: PROP, rails: 5.5 },
	mine_nest: { who: 2, o: ROOTS },
	crypt_threshold: { who: 3, o: KNIGHT },
};

function png(name, width, height, pixels) {
	const chunk = (type, body) => {
		const data = Buffer.concat([Buffer.from(type), body]);
		const size = Buffer.alloc(4), sum = Buffer.alloc(4);
		size.writeUInt32BE(body.length);
		sum.writeUInt32BE(zlib.crc32(data));
		return Buffer.concat([size, data, sum]);
	};
	const head = Buffer.alloc(13);
	head.writeUInt32BE(width, 0);
	head.writeUInt32BE(height, 4);
	head.set([8, 6, 0, 0, 0], 8);
	const rows = Buffer.concat(Array.from({ length: height }, (_, y) => Buffer.concat([Buffer.from([0]), Buffer.from(pixels.slice(y * width * 4, (y + 1) * width * 4))])));
	fs.writeFileSync(name, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', head), chunk('IDAT', zlib.deflateSync(rows)), chunk('IEND', Buffer.alloc(0))]));
}

const jobs = [], sheets = [];
for (const [index, [id, look]] of Object.entries(looks).entries()) {
	if (only.length > 0 && !only.includes(id)) { continue; }
	const rows = plans[id].rows;
	const open = (x, y) => rows[y]?.[x] !== undefined && rows[y][x] !== '#';
	const pixels = [];
	for (let y = 0; y < 11; y++) {
		for (let x = 0; x < 20; x++) {
			const letter = rows[y][x];
			// A wall must not hide the floor behind it: the closer that floor, the lower the wall.
			const behind = [1, 2, 3].find((d) => open(x, y - d)) ?? 4;
			const height = [0, 0.32, 1.15, 1.9, 1.9][behind];
			let far = 15;
			for (let j = 0; j < 11; j++) {
				for (let i = 0; i < 20; i++) {
					if (open(i, j)) { far = Math.min(far, Math.max(Math.abs(i - x), Math.abs(j - y))); }
				}
			}
			// A door leads out here: the wall behind this cell shows it.
			if (look.doors?.includes(`${x},${y}`)) { far = 16; }
			const kind = look.at?.[`${x},${y}`] ?? look[letter] ?? 0;
			pixels.push(letter === '#' ? 1 : kind > 0 ? 2 : 0, Math.round(height * 100), kind, far);
		}
	}
	png(`${out}/${id}_plan.png`, 20, 11, pixels);
	const files = {};
	for (const [pass, debug] of [['color', 0], ['normal', 2]]) {
		files[pass] = `${out}/${id}_${pass}.png`;
		jobs.push({
			out: files[pass], w: 640 * FACTOR, h: 352 * FACTOR, raw: true, shader: 'res://tools/art/rooms.gdshader', textures: { plan: `${out}/${id}_plan.png` },
			set: { who: look.who, wet: look.wet ?? 0, rug: look.rug ?? [0, 0, 0, 0], rails: look.rails ?? 0, seed: index * 3.7 + 1, debug },
		});
	}
	sheets.push({ out: `art/rooms/${id}`, frame: [640, 352], rows: [[files]], opaque: true });
}
// Things with the same oblique view, two tiles by two; the cell they stand on is in the lower half.
const things = {
	stove: 20, grave: 21, ladder_mine: 22, bowls: 23, scratches: 24, moss: 25, sticks: 26, shirt: 27, fat: 28, rope_coil: 29, ash: 30,
	resin: 31, charcoal: 32, name_boards: 33, adit_shut: 34, adit_open: 35, tally: 36, cradle: 37, hole: 38, plate: 39, crypt_door: 40, threshold: 41, handful: 42, salt: 43,
};
for (const [name, prop] of Object.entries(things)) {
	if (only.length > 0 && !only.includes(name) && !only.includes('things')) { continue; }
	const files = {};
	for (const [pass, debug] of [['color', 0], ['normal', 2]]) {
		files[pass] = `${out}/${name}_${pass}.png`;
		jobs.push({ out: files[pass], w: 512, h: 512, raw: true, shader: 'res://tools/art/rooms.gdshader', set: { prop, debug, who: 2, seed: prop, image_size: [512, 512] } });
	}
	sheets.push({ out: `art/props/${name}`, frame: [64, 64], rows: [[files]] });
}
const half = Math.ceil(jobs.length / 4) * 2;
fs.writeFileSync(`${out}/rooms_a.json`, JSON.stringify(jobs.slice(0, half)));
fs.writeFileSync(`${out}/rooms_b.json`, JSON.stringify(jobs.slice(half)));
fs.writeFileSync(`${out}/rooms_sheets.json`, JSON.stringify(sheets));
