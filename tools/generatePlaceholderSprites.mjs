import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { saveRgbaPng } from './cleanPixelSprite.mjs';

// Zero-dependency procedural 64x64 / 96x96 / 128x128 pixel art generator for Ironclad Build 1.
// Produces palette-matched sprites for remaining enemies, summons, fortress wall overlays,
// facilities, spell icons, barricades, obstacles, and seamless terrain tiles.

const scriptDir = path.dirname(fileURLToPath(import.meta.url));
const spritesRoot = path.resolve(scriptDir, '..', 'Ironclad', 'assets', 'sprites');

// --- Modular OOP Pixel Canvas ---

class pixelCanvas {
	constructor(width, height) {
		this.width = width;
		this.height = height;
		this.data = new Uint8Array(width * height * 4);
	}

	set(x, y, color) {
		const ix = Math.round(x);
		const iy = Math.round(y);
		if (ix < 0 || iy < 0 || ix >= this.width || iy >= this.height) return;
		const i = (iy * this.width + ix) * 4;
		const a = color.length > 3 ? color[3] : 255;
		if (a >= 255 || this.data[i + 3] === 0) {
			this.data[i] = color[0];
			this.data[i + 1] = color[1];
			this.data[i + 2] = color[2];
			this.data[i + 3] = a;
			return;
		}
		if (a <= 0) return;
		const sa = a / 255;
		const da = this.data[i + 3] / 255;
		const outA = sa + da * (1 - sa);
		this.data[i] = Math.round((color[0] * sa + this.data[i] * da * (1 - sa)) / outA);
		this.data[i + 1] = Math.round((color[1] * sa + this.data[i + 1] * da * (1 - sa)) / outA);
		this.data[i + 2] = Math.round((color[2] * sa + this.data[i + 2] * da * (1 - sa)) / outA);
		this.data[i + 3] = Math.round(outA * 255);
	}

	getAlpha(x, y) {
		if (x < 0 || y < 0 || x >= this.width || y >= this.height) return 0;
		return this.data[(y * this.width + x) * 4 + 3];
	}

	rect(x, y, w, h, color) {
		for (let py = y; py < y + h; py++) {
			for (let px = x; px < x + w; px++) {
				this.set(px, py, color);
			}
		}
	}

	ellipse(cx, cy, rx, ry, color) {
		const minX = Math.floor(cx - rx - 1);
		const maxX = Math.ceil(cx + rx + 1);
		const minY = Math.floor(cy - ry - 1);
		const maxY = Math.ceil(cy + ry + 1);
		for (let y = minY; y <= maxY; y++) {
			for (let x = minX; x <= maxX; x++) {
				const dx = (x - cx) / rx;
				const dy = (y - cy) / ry;
				if (dx * dx + dy * dy <= 1.0) {
					this.set(x, y, color);
				}
			}
		}
	}

	ring(cx, cy, innerR, outerR, color) {
		for (let y = Math.floor(cy - outerR - 1); y <= Math.ceil(cy + outerR + 1); y++) {
			for (let x = Math.floor(cx - outerR - 1); x <= Math.ceil(cx + outerR + 1); x++) {
				const d = Math.hypot(x - cx, y - cy);
				if (d >= innerR && d <= outerR) {
					this.set(x, y, color);
				}
			}
		}
	}

	line(x0, y0, x1, y1, color, thickness = 1) {
		const steps = Math.max(1, Math.ceil(Math.hypot(x1 - x0, y1 - y0) * 1.5));
		const r = (thickness - 1) / 2;
		for (let i = 0; i <= steps; i++) {
			const t = i / steps;
			const px = x0 + (x1 - x0) * t;
			const py = y0 + (y1 - y0) * t;
			if (thickness <= 1) {
				this.set(px, py, color);
			} else {
				this.ellipse(px, py, r + 0.35, r + 0.35, color);
			}
		}
	}

	triangle(x0, y0, x1, y1, x2, y2, color) {
		const minX = Math.floor(Math.min(x0, x1, x2));
		const maxX = Math.ceil(Math.max(x0, x1, x2));
		const minY = Math.floor(Math.min(y0, y1, y2));
		const maxY = Math.ceil(Math.max(y0, y1, y2));
		const edge = (ax, ay, bx, by, px, py) => (px - ax) * (by - ay) - (py - ay) * (bx - ax);
		for (let y = minY; y <= maxY; y++) {
			for (let x = minX; x <= maxX; x++) {
				const e1 = edge(x0, y0, x1, y1, x, y);
				const e2 = edge(x1, y1, x2, y2, x, y);
				const e3 = edge(x2, y2, x0, y0, x, y);
				const hasNeg = (e1 < 0) || (e2 < 0) || (e3 < 0);
				const hasPos = (e1 > 0) || (e2 > 0) || (e3 > 0);
				if (!(hasNeg && hasPos)) {
					this.set(x, y, color);
				}
			}
		}
	}

	addShadowUnderlay(cx, cy, rx, ry, color = [22, 26, 20, 105]) {
		for (let y = Math.floor(cy - ry - 1); y <= Math.ceil(cy + ry + 1); y++) {
			for (let x = Math.floor(cx - rx - 1); x <= Math.ceil(cx + rx + 1); x++) {
				if (x < 0 || y < 0 || x >= this.width || y >= this.height) continue;
				const i = (y * this.width + x) * 4;
				if (this.data[i + 3] > 0) continue;
				const dx = (x - cx) / rx;
				const dy = (y - cy) / ry;
				if (dx * dx + dy * dy <= 1.0) {
					this.data[i] = color[0];
					this.data[i + 1] = color[1];
					this.data[i + 2] = color[2];
					this.data[i + 3] = color[3];
				}
			}
		}
	}

	addOutline(color = [26, 24, 32, 255]) {
		const out = new Uint8Array(this.data);
		for (let y = 0; y < this.height; y++) {
			for (let x = 0; x < this.width; x++) {
				if (this.getAlpha(x, y) > 0) continue;
				const adj = this.getAlpha(x - 1, y) > 0 || this.getAlpha(x + 1, y) > 0 ||
					this.getAlpha(x, y - 1) > 0 || this.getAlpha(x, y + 1) > 0;
				if (adj) {
					const i = (y * this.width + x) * 4;
					out[i] = color[0];
					out[i + 1] = color[1];
					out[i + 2] = color[2];
					out[i + 3] = color[3];
				}
			}
		}
		this.data = out;
	}

	save(relPath) {
		saveRgbaPng(path.join(spritesRoot, relPath), this.width, this.height, this.data);
	}
}

// --- Enemies & Summoner Minions ---

function buildHexArcher() {
	const c = new pixelCanvas(64, 64);
	// Quiver & feathered arrows on back
	c.line(18, 22, 24, 38, [104, 68, 38], 5);
	c.line(15, 16, 19, 25, [196, 184, 212], 1.5);
	c.line(18, 15, 22, 24, [158, 92, 206], 1.5);
	c.line(21, 17, 23, 25, [196, 184, 212], 1.5);

	// Boots & legs
	c.line(24, 46, 21, 56, [76, 50, 32], 4);
	c.line(33, 46, 36, 56, [76, 50, 32], 4);
	c.ellipse(20, 57, 4, 2.5, [92, 62, 38]);
	c.ellipse(37, 57, 4, 2.5, [92, 62, 38]);

	// Purple hooded cloak & tunic
	c.triangle(28, 12, 12, 47, 40, 47, [84, 48, 124]);
	c.triangle(28, 16, 16, 46, 37, 46, [112, 66, 162]);
	c.rect(20, 38, 17, 4, [66, 44, 28]);
	c.rect(27, 37, 4, 5, [212, 178, 72]);

	// Goblin face inside hood with ears
	c.triangle(16, 23, 9, 18, 18, 29, [98, 154, 58]);
	c.triangle(35, 23, 43, 19, 34, 29, [84, 134, 48]);
	c.ellipse(29, 25, 7, 6.5, [106, 164, 62]);
	c.rect(22, 20, 14, 4, [52, 28, 78]);
	// Pointed goblin nose & glowing hex eyes
	c.triangle(32, 24, 38, 27, 32, 28, [88, 142, 48]);
	c.rect(27, 23, 2, 2, [242, 224, 72]);
	c.rect(32, 23, 2, 2, [242, 224, 72]);
	// Hood point & trim
	c.triangle(17, 22, 28, 9, 37, 22, [96, 56, 144]);
	c.line(18, 22, 28, 11, [142, 94, 198], 2);

	// Extended arms holding bow
	c.line(25, 34, 42, 31, [98, 154, 58], 3);
	c.line(25, 34, 33, 33, [120, 72, 168], 4);

	// Curved darkwood hex bow & taut string
	c.line(42, 14, 48, 26, [118, 74, 38], 3);
	c.line(48, 26, 48, 36, [100, 60, 30], 3);
	c.line(48, 36, 42, 48, [118, 74, 38], 3);
	c.line(42, 14, 41, 48, [224, 214, 242], 1);

	// Glowing purple-tipped hex arrow
	c.line(30, 31, 55, 31, [142, 98, 56], 2);
	c.triangle(53, 27, 61, 31, 53, 35, [188, 96, 238]);
	c.triangle(54, 29, 59, 31, 54, 33, [238, 200, 255]);
	c.addOutline();
	c.save('enemies/hexArcher.png');
}

function buildSummonImp() {
	const c = new pixelCanvas(64, 64);
	// Arcane wings
	c.triangle(28, 30, 8, 14, 14, 34, [92, 54, 152]);
	c.triangle(28, 31, 12, 18, 17, 32, [132, 86, 212]);
	c.triangle(36, 30, 56, 14, 50, 34, [92, 54, 152]);
	c.triangle(36, 31, 52, 18, 47, 32, [132, 86, 212]);

	// Curled imp tail
	c.line(32, 44, 22, 54, [108, 62, 184], 2.5);
	c.line(22, 54, 16, 48, [108, 62, 184], 2.5);
	c.triangle(13, 44, 19, 46, 14, 52, [104, 228, 248]);

	// Compact glowing body & legs
	c.ellipse(32, 36, 10, 12, [118, 68, 196]);
	c.ellipse(32, 35, 7, 9, [148, 94, 228]);
	c.line(27, 45, 25, 55, [92, 52, 158], 3);
	c.line(37, 45, 39, 55, [92, 52, 158], 3);

	// Head & curved dark horns
	c.ellipse(32, 23, 9, 8, [126, 74, 206]);
	c.line(25, 18, 18, 8, [54, 42, 74], 3);
	c.line(39, 18, 46, 8, [54, 42, 74], 3);
	c.set(18, 8, [132, 236, 252]);
	c.set(46, 8, [132, 236, 252]);

	// Glowing cyan eyes & chest rune gem
	c.ellipse(28, 23, 2.5, 2, [122, 240, 255]);
	c.ellipse(36, 23, 2.5, 2, [122, 240, 255]);
	c.set(28, 23, [235, 255, 255]);
	c.set(36, 23, [235, 255, 255]);
	c.triangle(32, 31, 28, 37, 32, 43, [96, 224, 248]);
	c.triangle(32, 31, 36, 37, 32, 43, [188, 248, 255]);

	// Arcane clawed arms
	c.line(23, 34, 15, 42, [118, 68, 196], 3);
	c.line(41, 34, 49, 42, [118, 68, 196], 3);
	c.ellipse(15, 43, 3, 2.5, [138, 244, 255]);
	c.ellipse(49, 43, 3, 2.5, [138, 244, 255]);
	c.addOutline([32, 18, 48, 255]);
	c.save('enemies/summonImp.png');
}

function buildSummonGolem() {
	const c = new pixelCanvas(96, 96);
	// Heavy granite legs
	c.rect(28, 64, 16, 24, [82, 92, 104]);
	c.rect(52, 64, 16, 24, [72, 82, 94]);
	c.rect(26, 82, 20, 8, [64, 72, 84]);
	c.rect(50, 82, 20, 8, [56, 64, 74]);

	// Massive granite torso & moss shoulders
	c.rect(24, 26, 48, 42, [104, 114, 126]);
	c.rect(26, 28, 44, 18, [128, 138, 152]);
	c.rect(24, 52, 48, 16, [76, 84, 96]);
	c.ellipse(22, 34, 15, 13, [114, 124, 136]);
	c.ellipse(74, 34, 15, 13, [96, 106, 118]);
	// Moss patches across shoulders
	c.ellipse(20, 26, 10, 5, [76, 134, 62]);
	c.ellipse(74, 26, 10, 5, [64, 118, 52]);
	c.ellipse(36, 26, 8, 3, [86, 146, 68]);

	// Massive boulder forearms & fists
	c.rect(9, 40, 17, 28, [96, 106, 118]);
	c.rect(70, 40, 17, 28, [84, 92, 104]);
	c.rect(7, 58, 20, 18, [118, 128, 140]);
	c.rect(69, 58, 20, 18, [102, 112, 124]);

	// Carved stone head crest & glowing cyan rune visor
	c.rect(34, 10, 28, 20, [116, 126, 138]);
	c.rect(36, 8, 24, 5, [146, 156, 170]);
	c.rect(38, 18, 20, 6, [34, 42, 54]);
	c.rect(40, 20, 6, 3, [92, 234, 255]);
	c.rect(50, 20, 6, 3, [92, 234, 255]);
	c.rect(42, 21, 3, 1, [224, 255, 255]);
	c.rect(52, 21, 3, 1, [224, 255, 255]);
	// Stone crack lines & forearm joint seams
	c.line(24, 42, 36, 48, [68, 76, 88], 1);
	c.line(60, 44, 71, 39, [68, 76, 88], 1);
	c.rect(9, 58, 17, 2, [64, 72, 82]);
	c.rect(70, 58, 17, 2, [64, 72, 82]);

	// Glowing arcane chest core & carved runes
	c.triangle(48, 34, 38, 46, 48, 58, [44, 174, 224]);
	c.triangle(48, 34, 58, 46, 48, 58, [88, 228, 255]);
	c.triangle(48, 40, 43, 46, 48, 52, [218, 252, 255]);
	c.line(17, 46, 17, 54, [88, 228, 255], 2);
	c.line(78, 46, 78, 54, [88, 228, 255], 2);
	c.line(35, 70, 35, 78, [74, 208, 242], 2);
	c.line(61, 70, 61, 78, [74, 208, 242], 2);

	c.addOutline([24, 26, 34, 255]);
	c.save('enemies/summonGolem.png');
}

// --- Fortress Wall Overlays (128x128 Transparent, Framing Keep) ---

function buildTier1Wall() {
	const c = new pixelCanvas(128, 128);
	// Low timber palisade flank wings & front corner rails leaving center open
	for (let x = 6; x <= 26; x += 6) {
		c.rect(x, 78, 5, 36, [132, 86, 46]);
		c.triangle(x, 78, x + 2.5, 70, x + 5, 78, [164, 114, 66]);
		c.rect(x + 1, 80, 1, 32, [158, 108, 58]);
	}
	for (let x = 96; x <= 118; x += 6) {
		c.rect(x, 78, 5, 36, [120, 76, 40]);
		c.triangle(x, 78, x + 2.5, 70, x + 5, 78, [152, 102, 56]);
		c.rect(x + 1, 80, 1, 32, [146, 98, 50]);
	}
	// Front timber curb beams flanking gate
	c.rect(6, 102, 42, 7, [104, 66, 34]);
	c.rect(80, 102, 42, 7, [104, 66, 34]);
	c.rect(6, 92, 42, 5, [118, 76, 40]);
	c.rect(80, 92, 42, 5, [118, 76, 40]);
	c.addOutline([28, 20, 16, 255]);
	c.save('fortress/tier1_wall.png');
}

function buildTier2Wall() {
	const c = new pixelCanvas(128, 128);
	// Stone bastioned wing walls & crenels framing the keep
	const drawStoneWing = (startX, endX) => {
		c.rect(startX, 82, endX - startX, 34, [132, 138, 146]);
		c.rect(startX, 82, endX - startX, 6, [164, 170, 178]);
		c.rect(startX, 110, endX - startX, 6, [98, 104, 112]);
		// Gold trim band
		c.rect(startX, 89, endX - startX, 3, [214, 172, 68]);
		// Brick mortar lines
		for (let y = 95; y < 110; y += 6) {
			c.rect(startX, y, endX - startX, 1, [88, 94, 104]);
		}
		for (let x = startX; x < endX - 2; x += 8) {
			c.rect(x, 75, 5, 7, [148, 154, 162]);
			c.rect(x, 75, 5, 2, [182, 188, 198]);
		}
	};
	drawStoneWing(5, 42);
	drawStoneWing(86, 123);
	// Corner bastion pillars
	c.rect(4, 72, 12, 45, [118, 124, 134]);
	c.rect(112, 72, 12, 45, [108, 114, 124]);
	c.addOutline([26, 28, 36, 255]);
	c.save('fortress/tier2_wall.png');
}

function buildTier3Wall() {
	const c = new pixelCanvas(128, 128);
	// Heavy dark ironclad ramparts with amber sconce braziers
	const drawIronWing = (startX, endX) => {
		c.rect(startX, 80, endX - startX, 38, [72, 78, 88]);
		c.rect(startX, 80, endX - startX, 6, [108, 114, 126]);
		c.rect(startX, 111, endX - startX, 7, [50, 54, 62]);
		// Riveted steel band
		c.rect(startX, 94, endX - startX, 4, [96, 102, 114]);
		for (let x = startX + 3; x < endX - 2; x += 7) {
			c.rect(x, 95, 2, 2, [154, 162, 174]);
		}
		// Spiked iron battlements
		for (let x = startX + 2; x < endX - 4; x += 8) {
			c.triangle(x, 80, x + 3, 70, x + 6, 80, [116, 122, 134]);
			c.triangle(x + 2, 80, x + 3, 72, x + 5, 80, [156, 162, 174]);
		}
	};
	drawIronWing(4, 44);
	drawIronWing(84, 124);
	// Corner glowing amber braziers
	c.rect(10, 68, 8, 8, [64, 66, 74]);
	c.ellipse(14, 65, 4, 4, [242, 134, 38]);
	c.ellipse(14, 65, 2, 2, [255, 232, 128]);
	c.rect(110, 68, 8, 8, [64, 66, 74]);
	c.ellipse(114, 65, 4, 4, [242, 134, 38]);
	c.ellipse(114, 65, 2, 2, [255, 232, 128]);
	c.addOutline([20, 22, 28, 255]);
	c.save('fortress/tier3_wall.png');
}

function buildWallReinforce() {
	const c = new pixelCanvas(128, 128);
	// Steel-and-iron cross-brace corner plates reinforcing outer wall flanks
	const drawBrace = (x, w) => {
		c.rect(x, 88, w, 28, [98, 108, 122]);
		c.rect(x + 2, 90, w - 4, 4, [152, 164, 178]);
		c.rect(x + 2, 110, w - 4, 4, [152, 164, 178]);
		c.line(x + 2, 92, x + w - 3, 112, [174, 186, 200], 3);
		c.line(x + w - 3, 92, x + 2, 112, [142, 154, 168], 3);
		c.rect(x + 3, 91, 2, 2, [224, 232, 244]);
		c.rect(x + w - 5, 91, 2, 2, [224, 232, 244]);
		c.rect(x + 3, 111, 2, 2, [224, 232, 244]);
		c.rect(x + w - 5, 111, 2, 2, [224, 232, 244]);
	};
	drawBrace(8, 28);
	drawBrace(92, 28);
	// Lower horizontal steel trim strap across sides
	c.rect(14, 116, 28, 5, [126, 138, 152]);
	c.rect(86, 116, 28, 5, [126, 138, 152]);
	c.addOutline([22, 24, 30, 255]);
	c.save('fortress/wall_reinforce.png');
}

function buildWallSpikes() {
	const c = new pixelCanvas(128, 128);
	// Sharp iron defensive spikes jutting outward around bottom wall line
	for (let x = 8; x <= 44; x += 9) {
		c.triangle(x, 108, x + 3, 124, x + 7, 108, [132, 140, 152]);
		c.triangle(x + 2, 108, x + 3, 122, x + 5, 108, [206, 214, 226]);
	}
	for (let x = 78; x <= 114; x += 9) {
		c.triangle(x, 108, x + 3, 124, x + 7, 108, [132, 140, 152]);
		c.triangle(x + 2, 108, x + 3, 122, x + 5, 108, [206, 214, 226]);
	}
	// Side jutting flank spikes
	for (let y = 84; y <= 102; y += 9) {
		c.triangle(12, y, 2, y + 3, 12, y + 7, [164, 174, 188]);
		c.triangle(116, y, 126, y + 3, 116, y + 7, [164, 174, 188]);
	}
	c.addOutline([24, 26, 32, 255]);
	c.save('fortress/wall_spikes.png');
}

// --- Facilities (64x64 + icons/<id>.png) ---

function saveFacilityPair(id, canvas) {
	canvas.addOutline([26, 24, 30, 255]);
	canvas.save(`facilities/${id}.png`);
	canvas.save(`icons/${id}.png`);
}

function buildFacilities() {
	// 1. Barracks
	const barracks = new pixelCanvas(64, 64);
	barracks.rect(12, 32, 40, 24, [136, 98, 62]);
	barracks.rect(12, 46, 40, 10, [118, 122, 130]);
	barracks.triangle(6, 34, 32, 12, 58, 34, [142, 48, 44]);
	barracks.triangle(10, 34, 32, 16, 54, 34, [178, 62, 52]);
	barracks.rect(25, 42, 14, 14, [66, 42, 24]);
	barracks.ellipse(32, 42, 7, 5, [66, 42, 24]);
	// Crossed swords plaque & crimson pennant
	barracks.line(25, 22, 39, 32, [206, 214, 226], 2);
	barracks.line(39, 22, 25, 32, [206, 214, 226], 2);
	barracks.line(50, 8, 50, 28, [168, 172, 180], 2);
	barracks.triangle(51, 9, 60, 14, 51, 19, [212, 62, 52]);
	saveFacilityPair('barracksFacility', barracks);

	// 2. Blacksmith Forge
	const forge = new pixelCanvas(64, 64);
	forge.rect(40, 10, 12, 24, [96, 100, 110]);
	forge.ellipse(46, 8, 6, 4, [186, 190, 198]);
	forge.rect(10, 28, 42, 28, [104, 108, 118]);
	for (let y = 34; y < 56; y += 6) {
		forge.rect(10, y, 42, 1, [76, 80, 90]);
	}
	forge.triangle(6, 30, 28, 14, 52, 30, [74, 78, 88]);
	forge.triangle(10, 29, 28, 16, 47, 29, [92, 98, 110]);
	// Glowing molten furnace hearth
	forge.rect(18, 36, 18, 18, [46, 32, 28]);
	forge.ellipse(27, 47, 7, 6, [238, 106, 28]);
	forge.ellipse(27, 49, 4, 4, [255, 218, 88]);
	// Iron anvil outside
	forge.rect(42, 48, 14, 6, [66, 72, 82]);
	forge.rect(45, 52, 8, 4, [52, 56, 66]);
	forge.triangle(54, 48, 60, 48, 55, 53, [94, 102, 116]);
	saveFacilityPair('forgeFacility', forge);

	// 3. Arcane Obelisk
	const obelisk = new pixelCanvas(64, 64);
	obelisk.rect(16, 48, 32, 8, [96, 102, 116]);
	obelisk.rect(20, 42, 24, 7, [122, 128, 142]);
	obelisk.triangle(22, 42, 32, 8, 42, 42, [74, 82, 108]);
	obelisk.triangle(26, 42, 32, 13, 38, 42, [96, 108, 144]);
	// Glowing cyan crystal rune core & ring
	obelisk.ring(32, 24, 9, 11, [104, 218, 248]);
	obelisk.triangle(32, 12, 26, 24, 32, 36, [72, 198, 242]);
	obelisk.triangle(32, 12, 38, 24, 32, 36, [182, 246, 255]);
	obelisk.line(32, 36, 32, 46, [122, 238, 255], 2);
	saveFacilityPair('obeliskFacility', obelisk);

	// 4. Apothecary Shrine
	const shrine = new pixelCanvas(64, 64);
	shrine.rect(12, 48, 40, 8, [186, 184, 176]);
	shrine.rect(16, 28, 6, 20, [212, 208, 198]);
	shrine.rect(42, 28, 6, 20, [212, 208, 198]);
	shrine.ellipse(32, 26, 20, 12, [64, 162, 148]);
	shrine.ellipse(32, 24, 16, 8, [88, 196, 176]);
	shrine.rect(29, 8, 6, 12, [224, 188, 74]);
	shrine.rect(26, 11, 12, 4, [242, 214, 102]);
	// Glowing green-gold healing basin
	shrine.ellipse(32, 46, 9, 4, [118, 238, 154]);
	shrine.ellipse(32, 44, 5, 3, [218, 255, 224]);
	saveFacilityPair('shrineFacility', shrine);

	// 5. Hero Hall
	const hall = new pixelCanvas(64, 64);
	hall.rect(10, 28, 44, 28, [168, 164, 154]);
	hall.rect(16, 52, 32, 5, [132, 130, 122]);
	hall.triangle(6, 29, 32, 11, 58, 29, [62, 82, 142]);
	hall.triangle(12, 28, 32, 15, 52, 28, [226, 188, 78]);
	hall.rect(25, 36, 14, 20, [78, 52, 30]);
	hall.ellipse(32, 36, 7, 5, [244, 196, 86]);
	// Twin crimson banners
	hall.rect(14, 32, 6, 14, [188, 48, 48]);
	hall.rect(44, 32, 6, 14, [188, 48, 48]);
	hall.set(32, 21, [255, 238, 134]);
	saveFacilityPair('heroHallFacility', hall);
}

// --- Spell Icons (64x64 RPG Skill Badges) ---

function makeSpellBadge(bgTop, bgBot, borderCol) {
	const c = new pixelCanvas(64, 64);
	for (let y = 4; y < 60; y++) {
		const t = (y - 4) / 56;
		const r = Math.round(bgTop[0] + (bgBot[0] - bgTop[0]) * t);
		const g = Math.round(bgTop[1] + (bgBot[1] - bgTop[1]) * t);
		const b = Math.round(bgTop[2] + (bgBot[2] - bgTop[2]) * t);
		for (let x = 4; x < 60; x++) {
			const corner = (x < 9 || x > 54) && (y < 9 || y > 54) && (Math.hypot(Math.max(9 - x, x - 54, 0), Math.max(9 - y, y - 54, 0)) > 5);
			if (!corner) c.set(x, y, [r, g, b]);
		}
	}
	// Beveled gold/themed frame border
	for (let i = 4; i < 60; i++) {
		c.set(i, 4, borderCol); c.set(i, 5, borderCol);
		c.set(i, 58, borderCol); c.set(i, 59, borderCol);
		c.set(4, i, borderCol); c.set(5, i, borderCol);
		c.set(58, i, borderCol); c.set(59, i, borderCol);
	}
	return c;
}

function buildSpells() {
	// 1. Fire Nova
	const fire = makeSpellBadge([92, 24, 18], [38, 12, 14], [242, 142, 54]);
	fire.ellipse(32, 32, 20, 20, [218, 66, 26]);
	for (let a = 0; a < 8; a++) {
		const rad = (a * Math.PI) / 4;
		fire.line(32, 32, 32 + Math.cos(rad) * 23, 32 + Math.sin(rad) * 23, [252, 152, 38], 5);
	}
	fire.ellipse(32, 32, 12, 12, [252, 198, 56]);
	fire.ellipse(32, 32, 6, 6, [255, 246, 196]);
	fire.addOutline([20, 14, 18, 255]);
	fire.save('icons/fireNova.png');

	// 2. Fortress Defense
	const def = makeSpellBadge([34, 52, 86], [18, 24, 42], [224, 186, 74]);
	def.ring(32, 32, 20, 22, [242, 208, 96]);
	def.rect(20, 18, 24, 16, [142, 156, 174]);
	def.triangle(20, 34, 44, 34, 32, 50, [142, 156, 174]);
	def.rect(23, 21, 18, 12, [196, 208, 222]);
	def.triangle(23, 33, 41, 33, 32, 46, [196, 208, 222]);
	def.rect(30, 20, 4, 24, [238, 192, 64]);
	def.rect(22, 28, 20, 4, [238, 192, 64]);
	def.addOutline([18, 20, 28, 255]);
	def.save('icons/fortressDefense.png');

	// 3. Frost Blast
	const frost = makeSpellBadge([24, 58, 96], [14, 26, 48], [122, 224, 252]);
	for (let a = 0; a < 6; a++) {
		const rad = (a * Math.PI) / 3;
		const tx = 32 + Math.cos(rad) * 21;
		const ty = 32 + Math.sin(rad) * 21;
		frost.line(32, 32, tx, ty, [124, 232, 255], 4);
		frost.line(32 + Math.cos(rad) * 12, 32 + Math.sin(rad) * 12, 32 + Math.cos(rad + 0.45) * 17, 32 + Math.sin(rad + 0.45) * 17, [202, 248, 255], 2);
		frost.line(32 + Math.cos(rad) * 12, 32 + Math.sin(rad) * 12, 32 + Math.cos(rad - 0.45) * 17, 32 + Math.sin(rad - 0.45) * 17, [202, 248, 255], 2);
	}
	frost.ellipse(32, 32, 6, 6, [238, 254, 255]);
	frost.addOutline([16, 22, 34, 255]);
	frost.save('icons/frostBlast.png');

	// 4. Arrow Shower
	const arrows = makeSpellBadge([44, 68, 42], [20, 32, 22], [198, 174, 118]);
	const shafts = [[12, 16, 30, 48], [26, 12, 44, 44], [40, 18, 52, 42], [18, 30, 34, 52], [36, 28, 48, 52]];
	for (const [x0, y0, x1, y1] of shafts) {
		arrows.line(x0, y0, x1, y1, [212, 222, 232], 2);
		arrows.triangle(x1 - 3, y1, x1 + 2, y1 + 3, x1 + 3, y1 - 3, [232, 238, 246]);
		arrows.line(x0, y0, x0 - 3, y0 - 2, [214, 72, 54], 2);
	}
	arrows.addOutline([18, 22, 18, 255]);
	arrows.save('icons/arrowShower.png');

	// 5. Turret Overclock
	const clock = makeSpellBadge([58, 48, 24], [28, 24, 18], [244, 198, 68]);
	clock.ring(28, 34, 9, 14, [218, 168, 52]);
	for (let a = 0; a < 8; a++) {
		const rad = (a * Math.PI) / 4;
		clock.line(28 + Math.cos(rad) * 13, 34 + Math.sin(rad) * 13, 28 + Math.cos(rad) * 17, 34 + Math.sin(rad) * 17, [242, 198, 72], 4);
	}
	clock.line(48, 10, 36, 28, [122, 238, 255], 3.5);
	clock.line(36, 28, 46, 28, [122, 238, 255], 3.5);
	clock.line(46, 28, 34, 46, [212, 252, 255], 3);
	clock.addOutline([20, 18, 18, 255]);
	clock.save('icons/turretOverclock.png');

	// 6. Battle Enrage
	const rage = makeSpellBadge([102, 24, 28], [44, 12, 16], [244, 88, 68]);
	rage.line(18, 50, 44, 16, [154, 104, 56], 4);
	rage.triangle(28, 14, 50, 18, 40, 36, [214, 220, 232]);
	rage.triangle(32, 17, 46, 20, 40, 32, [242, 118, 56]);
	rage.line(18, 24, 26, 16, [252, 198, 56], 3);
	rage.line(16, 36, 26, 26, [252, 134, 44], 3);
	rage.addOutline([24, 12, 16, 255]);
	rage.save('icons/battleEnrage.png');

	// 7. Meteor
	const meteor = makeSpellBadge([76, 30, 18], [32, 12, 14], [252, 126, 44]);
	meteor.triangle(10, 10, 38, 24, 24, 40, [244, 112, 32]);
	meteor.triangle(16, 16, 36, 28, 28, 36, [255, 212, 82]);
	meteor.ellipse(38, 38, 13, 12, [96, 56, 48]);
	meteor.ellipse(40, 36, 10, 9, [132, 74, 58]);
	meteor.line(33, 34, 42, 42, [252, 142, 38], 2.5);
	meteor.line(32, 42, 46, 34, [255, 222, 102], 2);
	meteor.addOutline([22, 14, 14, 255]);
	meteor.save('icons/meteorSpell.png');

	// 8. Divine Blessing
	const bless = makeSpellBadge([96, 82, 34], [48, 38, 18], [255, 226, 108]);
	// Wings & glowing halo
	bless.triangle(32, 32, 10, 22, 16, 42, [246, 240, 212]);
	bless.triangle(32, 32, 54, 22, 48, 42, [246, 240, 212]);
	bless.ring(32, 17, 7, 10, [255, 232, 102]);
	bless.rect(29, 24, 6, 26, [255, 244, 172]);
	bless.rect(20, 32, 24, 6, [255, 244, 172]);
	bless.addOutline([34, 26, 16, 255]);
	bless.save('icons/divineBlessing.png');
}

// --- World Props & Seamless 64x64 Terrain Tiles ---

function buildWorldAssets() {
	// 1. Frontier Wooden Barricade
	const barricade = new pixelCanvas(64, 64);
	// Sharpened diagonal stakes
	for (const x of [12, 24, 36, 48]) {
		barricade.line(x, 52, x + 5, 18, [132, 86, 44], 5);
		barricade.line(x + 4, 22, x + 6, 14, [188, 148, 96], 3);
		barricade.line(x + 5, 52, x - 3, 24, [104, 66, 32], 4);
	}
	// Horizontal heavy crossbar & hemp rope lashings
	barricade.rect(6, 34, 52, 8, [146, 98, 52]);
	barricade.rect(6, 34, 52, 2, [176, 128, 74]);
	for (const x of [13, 25, 37, 49]) {
		barricade.rect(x - 1, 33, 5, 10, [202, 178, 122]);
	}
	barricade.addOutline([28, 22, 16, 255]);
	barricade.save('world/barricade.png');

	// 2. Rock Obstacle
	const rock = new pixelCanvas(64, 64);
	rock.ellipse(32, 38, 21, 15, [96, 102, 112]);
	rock.ellipse(27, 32, 14, 10, [132, 140, 152]);
	rock.ellipse(42, 42, 11, 9, [78, 84, 94]);
	rock.ellipse(22, 29, 7, 4, [168, 176, 188]);
	// Subtle crack & moss cap on top ridge
	rock.line(30, 36, 36, 46, [62, 68, 76], 1);
	rock.ellipse(26, 24, 8, 3.5, [76, 134, 58]);
	rock.ellipse(35, 25, 5, 2.5, [96, 158, 68]);
	rock.addOutline([26, 28, 32, 255]);
	rock.addShadowUnderlay(32, 50, 23, 6, [22, 26, 20, 95]);
	rock.save('world/rockObstacle.png');

	// 3. Tree Obstacle
	const tree = new pixelCanvas(64, 64);
	tree.rect(27, 38, 10, 17, [104, 68, 38]);
	tree.rect(29, 39, 3, 15, [132, 88, 52]);
	tree.rect(34, 42, 1, 11, [74, 46, 24]);
	// Layered lush pixel-art canopy
	tree.ellipse(32, 34, 22, 13, [44, 98, 42]);
	tree.ellipse(22, 31, 11, 9, [58, 126, 52]);
	tree.ellipse(42, 32, 10, 8, [48, 106, 44]);
	tree.ellipse(32, 24, 17, 11, [68, 144, 58]);
	tree.ellipse(26, 19, 10, 7, [98, 176, 72]);
	tree.ellipse(38, 20, 9, 6, [82, 158, 64]);
	tree.ellipse(30, 13, 8, 5, [122, 196, 86]);
	tree.addOutline([20, 32, 20, 255]);
	tree.addShadowUnderlay(32, 54, 17, 5, [22, 28, 20, 95]);
	tree.save('world/treeObstacle.png');

	// 4. Seamless Ground Tile (64x64 opaque meadow grass)
	const ground = new pixelCanvas(64, 64);
	const hash = (x, y) => {
		const wx = ((x % 64) + 64) % 64;
		const wy = ((y % 64) + 64) % 64;
		return ((wx * 374761393 + wy * 668265263) ^ (wx * 1274126177)) >>> 0;
	};
	for (let y = 0; y < 64; y++) {
		for (let x = 0; x < 64; x++) {
			const h = hash(x, y) % 100;
			const tileBlob = (Math.sin((x / 64) * Math.PI * 4) + Math.cos((y / 64) * Math.PI * 4)) * 0.5;
			if (tileBlob > 0.35 && h < 45) {
				ground.set(x, y, [88, 146, 62]);
			} else if (tileBlob < -0.35 && h < 45) {
				ground.set(x, y, [68, 122, 48]);
			} else {
				ground.set(x, y, h < 20 ? [82, 138, 58] : (h < 40 ? [72, 128, 52] : [76, 132, 54]));
			}
		}
	}
	// Seamless grass tufts & tiny meadow flower accents
	const tufts = [[8, 10], [26, 18], [52, 12], [14, 42], [38, 48], [56, 36], [22, 56], [46, 26]];
	for (const [tx, ty] of tufts) {
		ground.set(tx, ty, [58, 108, 42]);
		ground.set(tx + 1, ty - 1, [104, 166, 68]);
		ground.set(tx - 1, ty - 1, [94, 152, 62]);
	}
	ground.set(16, 24, [238, 224, 118]);
	ground.set(44, 52, [242, 238, 212]);
	ground.save('world/groundTile.png');

	// 5. Seamless Road Tile (64x64 opaque dirt & worn cobble path)
	const road = new pixelCanvas(64, 64);
	for (let y = 0; y < 64; y++) {
		for (let x = 0; x < 64; x++) {
			const h = hash(x + 17, y + 31) % 100;
			const edgeWave = Math.sin((x / 64) * Math.PI * 2) * 3;
			if (h < 22) {
				road.set(x, y, [166, 132, 88]);
			} else if (h < 45) {
				road.set(x, y, [142, 110, 72]);
			} else if (edgeWave > 1.2 && h < 65) {
				road.set(x, y, [178, 144, 98]);
			} else {
				road.set(x, y, [156, 122, 80]);
			}
		}
	}
	// Subtle worn cobble stones embedded in dirt road
	const stones = [[10, 12, 5, 3], [32, 8, 6, 3], [52, 18, 4, 3], [18, 34, 6, 3.5], [40, 38, 5, 3], [12, 52, 5, 3], [48, 54, 6, 3]];
	for (const [sx, sy, rx, ry] of stones) {
		road.ellipse(sx, sy, rx, ry, [122, 108, 92]);
		road.ellipse(sx - 1, sy - 0.5, rx - 1.5, ry - 1, [148, 134, 116]);
	}
	road.save('world/roadTile.png');
}

function runAll() {
	buildHexArcher();
	buildSummonImp();
	buildSummonGolem();
	buildTier1Wall();
	buildTier2Wall();
	buildTier3Wall();
	buildWallReinforce();
	buildWallSpikes();
	buildFacilities();
	buildSpells();
	buildWorldAssets();
	console.log('generatePlaceholderSprites complete.');
}

const isMain = process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (isMain) {
	runAll();
}
