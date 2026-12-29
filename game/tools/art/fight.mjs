// Writes the render jobs for the fight screen: node tools/art/fight.mjs <work folder>
// Then: render.gd -- <work>/fight.json, and pixelate.gd -- <work>/fight_sheets.json
import fs from 'node:fs';
import path from 'node:path';
import process from 'node:process';

const out = path.resolve(process.argv[2]).replaceAll('\\', '/');
fs.mkdirSync(out, { recursive: true });
const FACTOR = 4;
const PIXELS_PER_METRE = 110;
const jobs = [];
const sheets = [];

function picture(name, [w, h], shader, set, passes) {
	const files = {};
	for (const [pass, debug] of Object.entries(passes)) {
		files[pass] = `${out}/${name}_${pass}.png`;
		jobs.push({ out: files[pass], w: w * FACTOR, h: h * FACTOR, raw: true, shader, set: { ...set, debug } });
	}
	return files;
}

const FOREST = [640, 240];
sheets.push({ out: 'art/fight/forest', frame: FOREST, opaque: true, rows: [[picture('forest', FOREST, 'res://tools/art/forest_fight.gdshader', {}, { color: 0, normal: 2 })]] });

// Columns are the states of a part, rows are breaths. The mask tells the parts apart.
const DOG = [232, 152];
const dog = (state, breath) => picture(`dog_${state}_${breath}`, DOG, 'res://tools/art/ember_dog.gdshader', { who: state, breath: breath * 0.016, yaw: 0.98, look: [0, 0.52, 0.02], span: DOG[1] / 2 / 128 }, { color: 0, normal: 2, mask: 3 });
sheets.push({ out: 'art/fight/ember_dog', frame: DOG, rows: [0, 1].map((breath) => [0, 1, 2, 3].map((state) => dog(state, breath))) });

const HERO = [120, 208];
const hero = (breath) => picture(`hero_${breath}`, HERO, 'res://tools/heroine/heroine.gdshader', { yaw: -0.95, pitch: 0.12, look: [0, 0.9, 0], span: HERO[1] / 2 / PIXELS_PER_METRE, breath: breath * 0.012, figures: 2 }, { color: 0, normal: 2 });
sheets.push({ out: 'art/fight/ishtra', frame: HERO, rows: [[hero(0), hero(1)]] });

const hald = (breath) => picture(`hald_${breath}`, HERO, 'res://tools/art/folk.gdshader', { who: 5, yaw: -0.95, pitch: 0.12, look: [0, 0.9, 0], span: HERO[1] / 2 / PIXELS_PER_METRE, breath: breath * 0.012 }, { color: 0, normal: 2 });
sheets.push({ out: 'art/fight/hald', frame: HERO, rows: [[hald(0), hald(1)]] });

const only = process.argv.slice(3);
if (only.length > 0) {
	const wanted = (file) => only.some((name) => path.basename(file).startsWith(name));
	jobs.splice(0, jobs.length, ...jobs.filter((job) => wanted(job.out)));
	sheets.splice(0, sheets.length, ...sheets.filter((sheet) => wanted(sheet.out)));
}
fs.writeFileSync(`${out}/fight.json`, JSON.stringify(jobs));
fs.writeFileSync(`${out}/fight_sheets.json`, JSON.stringify(sheets));
