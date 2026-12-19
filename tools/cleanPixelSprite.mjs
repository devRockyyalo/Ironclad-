import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import zlib from 'node:zlib';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

// Zero-dependency pixel sprite cleaner & PNG encoder for Ironclad Build 1.
// Decodes generated JPEG sheets (solid #FF00FF background) via Windows System.Drawing,
// strips magenta with flood-fill + pocket removal + anti-halo despill, slices cells,
// and outputs crisp transparent 64x64 / 128x128 PNG sprites.

const scriptDir = path.dirname(fileURLToPath(import.meta.url));
const projectRoot = path.resolve(scriptDir, '..');
const spritesRoot = path.join(projectRoot, 'Ironclad', 'assets', 'sprites');
const sourceDir = 'C:\\Users\\Admin\\.gemini\\antigravity\\brain\\a8903e96-09cf-40ba-ab38-0f18d32cf7bc';

// --- PNG Encoder (Pure Node.js + zlib) ---

const crcTable = new Uint32Array(256);
for (let n = 0; n < 256; n++) {
	let c = n;
	for (let k = 0; k < 8; k++) {
		c = (c & 1) ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
	}
	crcTable[n] = c >>> 0;
}

function crc32(buf) {
	let c = 0xffffffff;
	for (let i = 0; i < buf.length; i++) {
		c = crcTable[(c ^ buf[i]) & 0xff] ^ (c >>> 8);
	}
	return (c ^ 0xffffffff) >>> 0;
}

function makeChunk(typeStr, dataBuf) {
	const typeBuf = Buffer.from(typeStr, 'ascii');
	const lenBuf = Buffer.alloc(4);
	lenBuf.writeUInt32BE(dataBuf.length, 0);
	const crcInput = Buffer.concat([typeBuf, dataBuf]);
	const crcBuf = Buffer.alloc(4);
	crcBuf.writeUInt32BE(crc32(crcInput), 0);
	return Buffer.concat([lenBuf, typeBuf, dataBuf, crcBuf]);
}

export function saveRgbaPng(filePath, width, height, rgba) {
	fs.mkdirSync(path.dirname(filePath), { recursive: true });
	const signature = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);
	const ihdr = Buffer.alloc(13);
	ihdr.writeUInt32BE(width, 0);
	ihdr.writeUInt32BE(height, 4);
	ihdr[8] = 8; // bit depth
	ihdr[9] = 6; // RGBA color type
	ihdr[10] = 0;
	ihdr[11] = 0;
	ihdr[12] = 0;

	const stride = width * 4;
	const raw = Buffer.alloc((stride + 1) * height);
	for (let y = 0; y < height; y++) {
		const rowOffset = y * (stride + 1);
		raw[rowOffset] = 0; // filter: None
		raw.set(rgba.subarray(y * stride, (y + 1) * stride), rowOffset + 1);
	}

	const idatData = zlib.deflateSync(raw, { level: 9 });
	const pngBuf = Buffer.concat([
		signature,
		makeChunk('IHDR', ihdr),
		makeChunk('IDAT', idatData),
		makeChunk('IEND', Buffer.alloc(0))
	]);
	fs.writeFileSync(filePath, pngBuf);
}

// --- JPEG Decoder via Windows .NET System.Drawing (Zero npm Deps) ---

function escapePsSingle(str) {
	return str.replace(/'/g, "''");
}

function decodeImageToRgba(imagePath) {
	const tmpBin = path.join(os.tmpdir(), `ironclad_decode_${process.pid}_${Date.now()}_${Math.random().toString(16).slice(2)}.bin`);
	const psScript = [
		'Add-Type -AssemblyName System.Drawing',
		`$bmp = New-Object System.Drawing.Bitmap '${escapePsSingle(imagePath)}'`,
		'$w = $bmp.Width',
		'$h = $bmp.Height',
		'$rect = New-Object System.Drawing.Rectangle 0, 0, $w, $h',
		'$data = $bmp.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::ReadOnly, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)',
		'$len = [Math]::Abs($data.Stride) * $h',
		'$bytes = New-Object byte[] $len',
		'[System.Runtime.InteropServices.Marshal]::Copy($data.Scan0, $bytes, 0, $len)',
		'$bmp.UnlockBits($data)',
		'$stride = $data.Stride',
		'$bmp.Dispose()',
		`$fs = [System.IO.File]::Open('${escapePsSingle(tmpBin)}', [System.IO.FileMode]::Create)`,
		'$bw = New-Object System.IO.BinaryWriter $fs',
		'$bw.Write([int32]$w)',
		'$bw.Write([int32]$h)',
		'$bw.Write([int32]$stride)',
		'$bw.Write($bytes)',
		'$bw.Close()',
		'$fs.Close()'
	].join('; ');

	try {
		execFileSync('powershell.exe', ['-NoProfile', '-NonInteractive', '-Command', psScript], { stdio: 'pipe' });
		const buf = fs.readFileSync(tmpBin);
		const width = buf.readInt32LE(0);
		const height = buf.readInt32LE(4);
		const stride = buf.readInt32LE(8);
		const srcOffset = 12;
		const rgba = new Uint8Array(width * height * 4);
		for (let y = 0; y < height; y++) {
			const rowStart = srcOffset + y * stride;
			for (let x = 0; x < width; x++) {
				const si = rowStart + x * 4;
				const di = (y * width + x) * 4;
				// System.Drawing Format32bppArgb stores BGRA on little-endian systems.
				rgba[di] = buf[si + 2];
				rgba[di + 1] = buf[si + 1];
				rgba[di + 2] = buf[si];
				rgba[di + 3] = 255;
			}
		}
		return { width, height, rgba };
	} finally {
		if (fs.existsSync(tmpBin)) {
			fs.unlinkSync(tmpBin);
		}
	}
}

// --- Chroma-Key Magenta Removal + Flood-Fill + Anti-Halo Despill ---

function sampleCornerBg(rgba, width, height) {
	let sumR = 0;
	let sumG = 0;
	let sumB = 0;
	let count = 0;
	const patch = 10;
	const corners = [
		[0, 0],
		[Math.max(0, width - patch), 0],
		[0, Math.max(0, height - patch)],
		[Math.max(0, width - patch), Math.max(0, height - patch)]
	];
	for (const [cx, cy] of corners) {
		for (let y = cy; y < Math.min(height, cy + patch); y++) {
			for (let x = cx; x < Math.min(width, cx + patch); x++) {
				const i = (y * width + x) * 4;
				sumR += rgba[i];
				sumG += rgba[i + 1];
				sumB += rgba[i + 2];
				count++;
			}
		}
	}
	return [sumR / count, sumG / count, sumB / count];
}

function getMagentaScore(r, g, b) {
	return Math.min(r, b) - g;
}

function getColorDist(r, g, b, br, bg, bb) {
	const dr = r - br;
	const dg = g - bg;
	const db = b - bb;
	return Math.sqrt(dr * dr + dg * dg + db * db);
}

function stripMagentaBackground(image, options = {}) {
	const aggressivePockets = Boolean(options.aggressivePockets);
	const { width, height, rgba } = image;
	const total = width * height;
	const [bgR, bgG, bgB] = sampleCornerBg(rgba, width, height);
	const transparentMask = new Uint8Array(total);
	const queue = new Int32Array(total);
	let qHead = 0;
	let qTail = 0;

	const pushIfMatch = (idx, strictMode) => {
		if (transparentMask[idx]) return;
		const i = idx * 4;
		const r = rgba[i];
		const g = rgba[i + 1];
		const b = rgba[i + 2];
		const mag = getMagentaScore(r, g, b);
		const dist = getColorDist(r, g, b, bgR, bgG, bgB);
		const isBorderBg = dist < 105 || (mag > 85 && r > 125 && b > 125 && g < 135);
		const isSoftHalo = !strictMode && mag > 62 && r > 105 && b > 105 && g < 130;
		if (isBorderBg || isSoftHalo) {
			transparentMask[idx] = 1;
			queue[qTail++] = idx;
		}
	};

	// Pass 1: Border flood-fill from all 4 edges.
	for (let x = 0; x < width; x++) {
		pushIfMatch(x, true);
		pushIfMatch((height - 1) * width + x, true);
	}
	for (let y = 0; y < height; y++) {
		pushIfMatch(y * width, true);
		pushIfMatch(y * width + (width - 1), true);
	}
	while (qHead < qTail) {
		const idx = queue[qHead++];
		const x = idx % width;
		const y = (idx - x) / width;
		if (x > 0) pushIfMatch(idx - 1, false);
		if (x < width - 1) pushIfMatch(idx + 1, false);
		if (y > 0) pushIfMatch(idx - width, false);
		if (y < height - 1) pushIfMatch(idx + width, false);
	}

	// Pass 2: Detect enclosed magenta pockets (bowstrings, tower struts, eaves, braziers).
	qHead = 0;
	qTail = 0;
	for (let idx = 0; idx < total; idx++) {
		if (transparentMask[idx]) continue;
		const i = idx * 4;
		const r = rgba[i];
		const g = rgba[i + 1];
		const b = rgba[i + 2];
		const mag = getMagentaScore(r, g, b);
		const rbDiff = Math.abs(r - b);
		const dist = getColorDist(r, g, b, bgR, bgG, bgB);
		const isStandardSeed = dist < 85 || (mag > 110 && r > 160 && b > 160 && g < 95);
		// Aggressive mode clears shadowed pink/plum cutouts on sheets without purple art.
		const isAggressiveSeed = aggressivePockets && (
			(mag > 28 && rbDiff < 85) ||
			(mag > 20 && r > 85 && b > 55 && g < r - 32 && rbDiff < 90)
		);
		if (isStandardSeed || isAggressiveSeed) {
			transparentMask[idx] = 1;
			queue[qTail++] = idx;
		}
	}
	while (qHead < qTail) {
		const idx = queue[qHead++];
		const x = idx % width;
		const y = (idx - x) / width;
		const neighbors = [];
		if (x > 0) neighbors.push(idx - 1);
		if (x < width - 1) neighbors.push(idx + 1);
		if (y > 0) neighbors.push(idx - width);
		if (y < height - 1) neighbors.push(idx + width);
		for (const nIdx of neighbors) {
			if (transparentMask[nIdx]) continue;
			const ni = nIdx * 4;
			const r = rgba[ni];
			const g = rgba[ni + 1];
			const b = rgba[ni + 2];
			const mag = getMagentaScore(r, g, b);
			const rbDiff = Math.abs(r - b);
			const expandStandard = mag > 78 && r > 135 && b > 135 && g < 115;
			const expandAggressive = aggressivePockets && mag > 14 && rbDiff < 90 && r > g + 16 && b > g + 14;
			if (expandStandard || expandAggressive) {
				transparentMask[nIdx] = 1;
				queue[qTail++] = nIdx;
			}
		}
	}

	// Pass 3: Anti-halo edge trim & despill on opaque pixels adjacent to transparency.
	const touchesBg = (idx) => {
		const x = idx % width;
		const y = (idx - x) / width;
		if (x > 0 && transparentMask[idx - 1]) return true;
		if (x < width - 1 && transparentMask[idx + 1]) return true;
		if (y > 0 && transparentMask[idx - width]) return true;
		if (y < height - 1 && transparentMask[idx + width]) return true;
		return false;
	};

	const trimList = [];
	for (let idx = 0; idx < total; idx++) {
		if (transparentMask[idx] || !touchesBg(idx)) continue;
		const i = idx * 4;
		const r = rgba[i];
		const g = rgba[i + 1];
		const b = rgba[i + 2];
		const mag = getMagentaScore(r, g, b);
		if (mag > 48 && r > 90 && b > 90 && g < 135) {
			trimList.push(idx);
		}
	}
	for (const idx of trimList) {
		transparentMask[idx] = 1;
	}

	// Apply alpha mask and despill remaining magenta cast on a 2-pixel rim.
	const nearBg = new Uint8Array(total);
	for (let idx = 0; idx < total; idx++) {
		if (!transparentMask[idx] && touchesBg(idx)) {
			nearBg[idx] = 1;
		}
	}
	const inRim2 = new Uint8Array(nearBg);
	for (let idx = 0; idx < total; idx++) {
		if (transparentMask[idx] || nearBg[idx]) continue;
		const x = idx % width;
		const y = (idx - x) / width;
		if ((x > 0 && nearBg[idx - 1]) || (x < width - 1 && nearBg[idx + 1]) || (y > 0 && nearBg[idx - width]) || (y < height - 1 && nearBg[idx + width])) {
			inRim2[idx] = 1;
		}
	}

	for (let idx = 0; idx < total; idx++) {
		const i = idx * 4;
		if (transparentMask[idx]) {
			rgba[i] = 0;
			rgba[i + 1] = 0;
			rgba[i + 2] = 0;
			rgba[i + 3] = 0;
		} else if (inRim2[idx]) {
			const r = rgba[i];
			const g = rgba[i + 1];
			const b = rgba[i + 2];
			const mag = getMagentaScore(r, g, b);
			const lum = 0.299 * r + 0.587 * g + 0.114 * b;
			// Neutralize bright pink-white glow bleed (e.g. lightning arcs) and plum outlines.
			if (mag > 10 && r > g + 10 && b > g + 8) {
				if (lum > 185) {
					rgba[i] = Math.min(r, g + 4);
					rgba[i + 2] = Math.min(b, Math.max(g + 10, Math.round(b * 0.94)));
				} else if (lum < 92) {
					const neutral = Math.round(g + 4);
					rgba[i] = Math.min(r, neutral);
					rgba[i + 2] = Math.min(b, neutral);
				} else {
					const cap = Math.round(g + Math.max(0, mag * 0.12));
					rgba[i] = Math.min(r, cap);
					rgba[i + 2] = Math.min(b, cap);
				}
			}
		}
	}

	// Pass 4: Guard against residual bright magenta specs, plus plum cleanup on non-purple sheets.
	for (let idx = 0; idx < total; idx++) {
		const i = idx * 4;
		if (rgba[i + 3] === 0) continue;
		const r = rgba[i];
		const g = rgba[i + 1];
		const b = rgba[i + 2];
		const mag = getMagentaScore(r, g, b);
		const rbDiff = Math.abs(r - b);
		if (r > 195 && b > 195 && g < 85) {
			rgba[i] = 0;
			rgba[i + 1] = 0;
			rgba[i + 2] = 0;
			rgba[i + 3] = 0;
		} else if (aggressivePockets && mag > 12 && rbDiff < 90 && r > g + 14 && b > g + 12) {
			if (mag > 22) {
				rgba[i] = 0;
				rgba[i + 1] = 0;
				rgba[i + 2] = 0;
				rgba[i + 3] = 0;
			} else {
				const neutral = Math.round(g + 4);
				rgba[i] = Math.min(r, neutral);
				rgba[i + 2] = Math.min(b, neutral);
			}
		}
	}

	return image;
}

// --- Smart Grid Slicing, Noise Pruning & Crisp Pixel Resampling ---

function findBestSplitX(image, approxX, searchRadius) {
	const { width, height, rgba } = image;
	let bestX = Math.round(approxX);
	let bestCount = Infinity;
	const minX = Math.max(1, Math.floor(approxX - searchRadius));
	const maxX = Math.min(width - 2, Math.ceil(approxX + searchRadius));
	for (let x = minX; x <= maxX; x++) {
		let count = 0;
		for (let y = 0; y < height; y++) {
			if (rgba[(y * width + x) * 4 + 3] > 0) count++;
		}
		if (count < bestCount || (count === bestCount && Math.abs(x - approxX) < Math.abs(bestX - approxX))) {
			bestCount = count;
			bestX = x;
		}
	}
	return bestX;
}

function findBestSplitY(image, approxY, searchRadius) {
	const { width, height, rgba } = image;
	let bestY = Math.round(approxY);
	let bestCount = Infinity;
	const minY = Math.max(1, Math.floor(approxY - searchRadius));
	const maxY = Math.min(height - 2, Math.ceil(approxY + searchRadius));
	for (let y = minY; y <= maxY; y++) {
		let count = 0;
		for (let x = 0; x < width; x++) {
			if (rgba[(y * width + x) * 4 + 3] > 0) count++;
		}
		if (count < bestCount || (count === bestCount && Math.abs(y - approxY) < Math.abs(bestY - approxY))) {
			bestCount = count;
			bestY = y;
		}
	}
	return bestY;
}

function computeSplitBounds(image, cols, rows) {
	const xs = [0];
	const cellW = image.width / cols;
	for (let c = 1; c < cols; c++) {
		xs.push(findBestSplitX(image, c * cellW, cellW * 0.14));
	}
	xs.push(image.width);

	const ys = [0];
	const cellH = image.height / rows;
	for (let r = 1; r < rows; r++) {
		ys.push(findBestSplitY(image, r * cellH, cellH * 0.14));
	}
	ys.push(image.height);
	return { xs, ys };
}

function extractTightCell(image, x0, y0, x1, y1) {
	const { width, rgba } = image;
	const cw = x1 - x0;
	const ch = y1 - y0;
	const cellRgba = new Uint8Array(cw * ch * 4);
	for (let y = 0; y < ch; y++) {
		const srcRow = ((y0 + y) * width + x0) * 4;
		cellRgba.set(rgba.subarray(srcRow, srcRow + cw * 4), y * cw * 4);
	}

	// Remove tiny stray specks (< 16 pixels) caused by JPEG artifacts.
	const visited = new Uint8Array(cw * ch);
	const stack = [];
	for (let idx = 0; idx < cw * ch; idx++) {
		if (visited[idx] || cellRgba[idx * 4 + 3] === 0) continue;
		const component = [];
		visited[idx] = 1;
		stack.push(idx);
		while (stack.length > 0) {
			const cur = stack.pop();
			component.push(cur);
			const cx = cur % cw;
			const cy = (cur - cx) / cw;
			if (cx > 0 && !visited[cur - 1] && cellRgba[(cur - 1) * 4 + 3] > 0) {
				visited[cur - 1] = 1;
				stack.push(cur - 1);
			}
			if (cx < cw - 1 && !visited[cur + 1] && cellRgba[(cur + 1) * 4 + 3] > 0) {
				visited[cur + 1] = 1;
				stack.push(cur + 1);
			}
			if (cy > 0 && !visited[cur - cw] && cellRgba[(cur - cw) * 4 + 3] > 0) {
				visited[cur - cw] = 1;
				stack.push(cur - cw);
			}
			if (cy < ch - 1 && !visited[cur + cw] && cellRgba[(cur + cw) * 4 + 3] > 0) {
				visited[cur + cw] = 1;
				stack.push(cur + cw);
			}
		}
		if (component.length < 18) {
			for (const p of component) {
				cellRgba[p * 4] = 0;
				cellRgba[p * 4 + 1] = 0;
				cellRgba[p * 4 + 2] = 0;
				cellRgba[p * 4 + 3] = 0;
			}
		}
	}

	let minX = cw;
	let minY = ch;
	let maxX = -1;
	let maxY = -1;
	for (let y = 0; y < ch; y++) {
		for (let x = 0; x < cw; x++) {
			if (cellRgba[(y * cw + x) * 4 + 3] > 0) {
				if (x < minX) minX = x;
				if (y < minY) minY = y;
				if (x > maxX) maxX = x;
				if (y > maxY) maxY = y;
			}
		}
	}
	if (maxX < minX || maxY < minY) {
		throw new Error(`Empty sprite cell detected at (${x0},${y0})-(${x1},${y1})`);
	}

	const tw = maxX - minX + 1;
	const th = maxY - minY + 1;
	const tight = new Uint8Array(tw * th * 4);
	for (let y = 0; y < th; y++) {
		const sr = ((minY + y) * cw + minX) * 4;
		tight.set(cellRgba.subarray(sr, sr + tw * 4), y * tw * 4);
	}
	return { width: tw, height: th, rgba: tight };
}

function resampleCrispPixelArt(src, targetW, targetH, options = {}) {
	const padX = options.padX ?? 3;
	const padTop = options.padTop ?? 3;
	const padBottom = options.padBottom ?? 3;
	const align = options.align ?? 'bottom';

	const availW = targetW - padX * 2;
	const availH = targetH - padTop - padBottom;
	const scale = Math.min(availW / src.width, availH / src.height);
	const drawW = Math.max(1, Math.round(src.width * scale));
	const drawH = Math.max(1, Math.round(src.height * scale));
	const offsetX = Math.floor((targetW - drawW) / 2);
	const offsetY = align === 'center'
		? Math.floor((targetH - drawH) / 2)
		: (targetH - padBottom - drawH);

	const out = new Uint8Array(targetW * targetH * 4);

	for (let dy = 0; dy < drawH; dy++) {
		const sy0 = Math.floor((dy * src.height) / drawH);
		const sy1 = Math.max(sy0 + 1, Math.floor(((dy + 1) * src.height) / drawH));
		for (let dx = 0; dx < drawW; dx++) {
			const sx0 = Math.floor((dx * src.width) / drawW);
			const sx1 = Math.max(sx0 + 1, Math.floor(((dx + 1) * src.width) / drawW));

			// Nearest-neighbor-style crisp sampling with outline preservation.
			let totalSamples = 0;
			let opaqueCount = 0;
			let darkCount = 0;
			let sumR = 0;
			let sumG = 0;
			let sumB = 0;
			let darkR = 0;
			let darkG = 0;
			let darkB = 0;
			let sumLum = 0;
			const opaquePixels = [];

			for (let sy = sy0; sy < Math.min(src.height, sy1); sy++) {
				for (let sx = sx0; sx < Math.min(src.width, sx1); sx++) {
					totalSamples++;
					const si = (sy * src.width + sx) * 4;
					if (src.rgba[si + 3] > 127) {
						const r = src.rgba[si];
						const g = src.rgba[si + 1];
						const b = src.rgba[si + 2];
						const lum = 0.299 * r + 0.587 * g + 0.114 * b;
						opaqueCount++;
						sumR += r;
						sumG += g;
						sumB += b;
						sumLum += lum;
						opaquePixels.push([r, g, b, lum]);
						if (lum < 58) {
							darkCount++;
							darkR += r;
							darkG += g;
							darkB += b;
						}
					}
				}
			}

			if (opaqueCount === 0 || opaqueCount / totalSamples < 0.28) continue;

			const di = ((offsetY + dy) * targetW + (offsetX + dx)) * 4;
			// Preserve crisp dark pixel-art outlines when prominent in the block.
			if (darkCount > 0 && darkCount / opaqueCount >= 0.42) {
				out[di] = Math.round(darkR / darkCount);
				out[di + 1] = Math.round(darkG / darkCount);
				out[di + 2] = Math.round(darkB / darkCount);
				out[di + 3] = 255;
				continue;
			}

			// Pick the real source pixel closest to the mean to preserve crisp palette colors.
			const meanR = sumR / opaqueCount;
			const meanG = sumG / opaqueCount;
			const meanB = sumB / opaqueCount;
			const meanLum = sumLum / opaqueCount;
			let best = opaquePixels[0];
			let bestDist = Infinity;
			for (const px of opaquePixels) {
				const d = Math.abs(px[0] - meanR) + Math.abs(px[1] - meanG) + Math.abs(px[2] - meanB) + Math.abs(px[3] - meanLum) * 0.5;
				if (d < bestDist) {
					bestDist = d;
					best = px;
				}
			}
			out[di] = best[0];
			out[di + 1] = best[1];
			out[di + 2] = best[2];
			out[di + 3] = 255;
		}
	}

	// Final hard cleanup pass for any residual bright magenta or aggressive plum cast.
	const aggressivePockets = Boolean(options.aggressivePockets);
	for (let i = 0; i < out.length; i += 4) {
		if (out[i + 3] === 0) continue;
		const r = out[i];
		const g = out[i + 1];
		const b = out[i + 2];
		const mag = getMagentaScore(r, g, b);
		const rbDiff = Math.abs(r - b);
		if (r > 205 && b > 205 && g < 70) {
			out[i] = 0;
			out[i + 1] = 0;
			out[i + 2] = 0;
			out[i + 3] = 0;
		} else if (aggressivePockets && mag > 14 && rbDiff < 90 && r > g + 14 && b > g + 12) {
			if (mag > 22) {
				out[i] = 0;
				out[i + 1] = 0;
				out[i + 2] = 0;
				out[i + 3] = 0;
			} else {
				const neutral = Math.round(g + 4);
				out[i] = Math.min(r, neutral);
				out[i + 2] = Math.min(b, neutral);
			}
		}
	}
	return out;
}

// --- Crisp 64x64 Stone Mounting Pad Bases for Turrets ---

function makeTurretBaseRgba(accentRgb, trimStyle) {
	const size = 64;
	const rgba = new Uint8Array(size * size * 4);
	const setPx = (x, y, r, g, b, a = 255) => {
		if (x < 0 || y < 0 || x >= size || y >= size) return;
		const i = (y * size + x) * 4;
		rgba[i] = r;
		rgba[i + 1] = g;
		rgba[i + 2] = b;
		rgba[i + 3] = a;
	};

	// Isometric/elliptical stone plinth pad anchored cleanly inside bottom margin.
	const cx = 32;
	const cy = 46;
	const rx = 25;
	const ry = 9;
	const thickness = 5;

	for (let y = cy - ry - 2; y <= cy + ry + thickness + 2; y++) {
		for (let x = cx - rx - 2; x <= cx + rx + 2; x++) {
			const dx = (x - cx) / rx;
			const dyTop = (y - cy) / ry;
			const topDist = dx * dx + dyTop * dyTop;
			const dyBot = (y - (cy + thickness)) / ry;
			const botDist = dx * dx + dyBot * dyBot;

			// Dark crisp outline around stone pad
			const inOutlineTop = topDist <= 1.14;
			const inOutlineSide = Math.abs(dx) <= 1.06 && y >= cy && y <= cy + thickness;
			const inOutlineBot = botDist <= 1.14 && y >= cy;
			if (inOutlineTop || inOutlineSide || inOutlineBot) {
				setPx(x, y, 30, 32, 38);
			}
		}
	}

	// Stone plinth side skirt with subtle vertical block seams
	for (let y = cy; y <= cy + thickness + ry; y++) {
		for (let x = cx - rx; x <= cx + rx; x++) {
			const dx = (x - cx) / rx;
			const dyBot = (y - (cy + thickness)) / ry;
			const inSide = Math.abs(dx) <= 1.0 && y >= cy && dyBot * dyBot + dx * dx <= 1.0;
			if (!inSide) continue;
			const seam = ((x + 3) % 10 === 0);
			const shade = dx < -0.2 ? 98 : (dx > 0.35 ? 62 : 78);
			if (seam) {
				setPx(x, y, shade - 18, shade - 16, shade - 12);
			} else {
				const noise = ((x * 13 + y * 7) & 3) * 3;
				setPx(x, y, shade + noise, shade + noise + 2, shade + noise + 6);
			}
		}
	}

	// Top cobblestone face with recessed rim and subtle turret-specific accent
	for (let y = cy - ry; y <= cy + ry; y++) {
		for (let x = cx - rx; x <= cx + rx; x++) {
			const dx = (x - cx) / rx;
			const dy = (y - cy) / ry;
			const d2 = dx * dx + dy * dy;
			if (d2 > 1.0) continue;

			const mortar = ((x % 8 === 0) && (Math.floor(y / 4) % 2 === 0)) || (((x + 4) % 8 === 0) && (Math.floor(y / 4) % 2 === 1)) || (y % 4 === 0);
			const bevelLight = dy < -0.35 ? 20 : (dy > 0.4 ? -14 : 0);
			const noise = ((x * 17 + y * 29) & 3) * 4;
			if (d2 > 0.72 && d2 <= 0.90) {
				// Distinct accent trim ring matching each turret family
				if (trimStyle === 'rivet' && ((x + y) % 6 === 0)) {
					setPx(x, y, 54, 58, 66);
				} else {
					setPx(x, y, accentRgb[0], accentRgb[1], accentRgb[2]);
				}
			} else if (mortar) {
				setPx(x, y, 82, 86, 94);
			} else {
				const base = 126 + bevelLight + noise;
				setPx(x, y, base, base + 2, base + 8);
			}
		}
	}

	// Corner/cardinal stone studs or timber corner brackets
	const studs = [[cx - 18, cy], [cx + 18, cy], [cx, cy - 7], [cx, cy + 7]];
	for (const [sx, sy] of studs) {
		setPx(sx, sy, 32, 34, 40);
		setPx(sx + 1, sy, accentRgb[0], accentRgb[1], accentRgb[2]);
		setPx(sx, sy + 1, 70, 74, 82);
		setPx(sx + 1, sy + 1, 152, 156, 166);
	}
	return rgba;
}

// --- Sheet Processing Pipeline ---

function processSheet(config) {
	const fullSrc = path.join(sourceDir, config.fileName);
	if (!fs.existsSync(fullSrc)) {
		throw new Error(`Missing source sheet: ${fullSrc}`);
	}
	console.log(`Cleaning ${config.label} (${config.cols}x${config.rows})...`);
	const raw = decodeImageToRgba(fullSrc);
	const needsConservative = config.outputs.some((o) => o.aggressivePockets === false);
	const rawBackup = needsConservative ? new Uint8Array(raw.rgba) : null;
	const cleaned = stripMagentaBackground(raw, { aggressivePockets: config.aggressivePockets });
	const { xs, ys } = computeSplitBounds(cleaned, config.cols, config.rows);
	const rawConservative = needsConservative
		? stripMagentaBackground({ width: raw.width, height: raw.height, rgba: rawBackup }, { aggressivePockets: false })
		: null;

	for (const entry of config.outputs) {
		const useAggressive = entry.aggressivePockets ?? config.aggressivePockets;
		const srcSheet = (useAggressive === false && rawConservative) ? rawConservative : cleaned;
		const x0 = xs[entry.col];
		const x1 = xs[entry.col + 1];
		const y0 = ys[entry.row];
		const y1 = ys[entry.row + 1];
		const tight = extractTightCell(srcSheet, x0, y0, x1, y1);
		const finalRgba = resampleCrispPixelArt(tight, entry.width, entry.height, {
			...entry.options,
			aggressivePockets: useAggressive
		});
		for (const outRel of entry.targets) {
			const outAbs = path.join(spritesRoot, outRel);
			saveRgbaPng(outAbs, entry.width, entry.height, finalRgba);
		}
		if (entry.baseTarget) {
			const baseRgba = makeTurretBaseRgba(entry.baseAccent, entry.baseStyle || 'ring');
			saveRgbaPng(path.join(spritesRoot, entry.baseTarget), 64, 64, baseRgba);
		}
	}
}

function runPipeline() {
	// 1. Fortress Keeps (3x1 -> 128x128)
	processSheet({
		label: 'Fortress Keeps',
		fileName: 'fortress_keeps_spritesheet_1797691181008.jpg',
		cols: 3,
		rows: 1,
		aggressivePockets: true,
		outputs: [
			{ col: 0, row: 0, width: 128, height: 128, options: { padX: 4, padTop: 4, padBottom: 6, align: 'bottom' }, targets: ['fortress/tier1_keep.png'] },
			{ col: 1, row: 0, width: 128, height: 128, options: { padX: 4, padTop: 4, padBottom: 6, align: 'bottom' }, targets: ['fortress/tier2_keep.png'] },
			{ col: 2, row: 0, width: 128, height: 128, options: { padX: 4, padTop: 4, padBottom: 6, align: 'bottom' }, targets: ['fortress/tier3_keep.png'] }
		]
	});

	// 2. Heroes (3x1 -> 64x64 + icons)
	processSheet({
		label: 'Heroes',
		fileName: 'hero_units_sheet_1797691181101.jpg',
		cols: 3,
		rows: 1,
		outputs: [
			{ col: 0, row: 0, width: 64, height: 64, options: { padX: 2, padTop: 2, padBottom: 2, align: 'bottom' }, targets: ['heroes/knightHero.png', 'icons/knightHero.png'] },
			{ col: 1, row: 0, width: 64, height: 64, options: { padX: 2, padTop: 2, padBottom: 2, align: 'bottom' }, targets: ['heroes/archerHero.png', 'icons/archerHero.png'] },
			{ col: 2, row: 0, width: 64, height: 64, options: { padX: 2, padTop: 2, padBottom: 2, align: 'bottom' }, targets: ['heroes/summonerHero.png', 'icons/summonerHero.png'] }
		]
	});

	// 3. Troops (4x2 -> 64x64 + icons)
	processSheet({
		label: 'Troops',
		fileName: 'allied_defender_troops_sheet_clean_1797691277763.jpg',
		cols: 4,
		rows: 2,
		outputs: [
			{ col: 0, row: 0, width: 64, height: 64, options: { padX: 3, padTop: 3, padBottom: 3, align: 'bottom' }, targets: ['troops/warriorTroop.png', 'icons/warriorTroop.png'] },
			{ col: 1, row: 0, width: 64, height: 64, options: { padX: 3, padTop: 3, padBottom: 3, align: 'bottom' }, targets: ['troops/archerTroop.png', 'icons/archerTroop.png'] },
			{ col: 2, row: 0, width: 64, height: 64, options: { padX: 3, padTop: 3, padBottom: 3, align: 'bottom' }, targets: ['troops/spearmanTroop.png', 'icons/spearmanTroop.png'] },
			{ col: 3, row: 0, width: 64, height: 64, options: { padX: 3, padTop: 3, padBottom: 3, align: 'bottom' }, targets: ['troops/healerTroop.png', 'icons/healerTroop.png'] },
			{ col: 0, row: 1, width: 64, height: 64, options: { padX: 3, padTop: 3, padBottom: 3, align: 'bottom' }, targets: ['troops/gunmanTroop.png', 'icons/gunmanTroop.png'] },
			{ col: 1, row: 1, width: 64, height: 64, options: { padX: 3, padTop: 3, padBottom: 3, align: 'bottom' }, targets: ['troops/tankTroop.png', 'icons/tankTroop.png'] },
			{ col: 2, row: 1, width: 64, height: 64, options: { padX: 3, padTop: 3, padBottom: 3, align: 'bottom' }, targets: ['troops/mageTroop.png', 'icons/mageTroop.png'] },
			{ col: 3, row: 1, width: 64, height: 64, options: { padX: 2, padTop: 2, padBottom: 2, align: 'center' }, targets: ['troops/drakeTroop.png', 'icons/drakeTroop.png'] }
		]
	});

	// 4. Turrets (4x2 -> 64x64 heads + icons + stone base pads)
	processSheet({
		label: 'Turrets',
		fileName: 'fortress_turrets_spritesheet_crisp_1797691280205.jpg',
		cols: 4,
		rows: 2,
		aggressivePockets: true,
		outputs: [
			{ col: 0, row: 0, width: 64, height: 64, options: { padX: 3, padTop: 2, padBottom: 3, align: 'bottom' }, targets: ['turrets/archerTower_head.png', 'icons/archerTower.png'], baseTarget: 'turrets/archerTower_base.png', baseAccent: [142, 98, 52] },
			{ col: 1, row: 0, width: 64, height: 64, options: { padX: 3, padTop: 2, padBottom: 3, align: 'bottom' }, targets: ['turrets/cannonTower_head.png', 'icons/cannonTower.png'], baseTarget: 'turrets/cannonTower_base.png', baseAccent: [164, 170, 182], baseStyle: 'rivet' },
			{ col: 2, row: 0, width: 64, height: 64, options: { padX: 3, padTop: 2, padBottom: 3, align: 'bottom' }, targets: ['turrets/frostSpire_head.png', 'icons/frostSpire.png'], baseTarget: 'turrets/frostSpire_base.png', baseAccent: [104, 210, 245] },
			{ col: 3, row: 0, width: 64, height: 64, options: { padX: 3, padTop: 2, padBottom: 3, align: 'bottom' }, targets: ['turrets/flameBrazier_head.png', 'icons/flameBrazier.png'], baseTarget: 'turrets/flameBrazier_base.png', baseAccent: [232, 118, 44] },
			{ col: 0, row: 1, width: 64, height: 64, aggressivePockets: false, options: { padX: 2, padTop: 2, padBottom: 3, align: 'bottom' }, targets: ['turrets/lightningCoil_head.png', 'icons/lightningCoil.png'], baseTarget: 'turrets/lightningCoil_base.png', baseAccent: [212, 146, 68], baseStyle: 'rivet' },
			{ col: 1, row: 1, width: 64, height: 64, aggressivePockets: false, options: { padX: 3, padTop: 2, padBottom: 3, align: 'bottom' }, targets: ['turrets/ballistaTower_head.png', 'icons/ballistaTower.png'], baseTarget: 'turrets/ballistaTower_base.png', baseAccent: [168, 122, 66] },
			{ col: 2, row: 1, width: 64, height: 64, options: { padX: 3, padTop: 2, padBottom: 3, align: 'bottom' }, targets: ['turrets/mortarTower_head.png', 'icons/mortarTower.png'], baseTarget: 'turrets/mortarTower_base.png', baseAccent: [102, 108, 118], baseStyle: 'rivet' },
			{ col: 3, row: 1, width: 64, height: 64, aggressivePockets: false, options: { padX: 3, padTop: 2, padBottom: 3, align: 'bottom' }, targets: ['turrets/bannerTower_head.png', 'icons/bannerTower.png'], baseTarget: 'turrets/bannerTower_base.png', baseAccent: [218, 178, 66] }
		]
	});

	// 5. Enemies (4x1 -> 64x64)
	processSheet({
		label: 'Enemies',
		fileName: 'fantasy_enemy_spritesheet_pixelart_v3_1797691226245.jpg',
		cols: 4,
		rows: 1,
		outputs: [
			{ col: 0, row: 0, width: 64, height: 64, options: { padX: 3, padTop: 4, padBottom: 3, align: 'bottom' }, targets: ['enemies/goblinRaider.png'] },
			{ col: 1, row: 0, width: 64, height: 64, options: { padX: 2, padTop: 4, padBottom: 4, align: 'bottom' }, targets: ['enemies/direWolf.png'] },
			{ col: 2, row: 0, width: 64, height: 64, options: { padX: 3, padTop: 3, padBottom: 3, align: 'bottom' }, targets: ['enemies/armoredOrc.png'] },
			{ col: 3, row: 0, width: 64, height: 64, options: { padX: 2, padTop: 2, padBottom: 2, align: 'center' }, targets: ['enemies/harpyScout.png'] }
		]
	});

	// 6. Iron Ram Boss (single -> 128x128)
	processSheet({
		label: 'Iron Ram Boss',
		fileName: 'iron_ram_boss_sprite_topdown_1797691201477.jpg',
		cols: 1,
		rows: 1,
		aggressivePockets: true,
		outputs: [
			{ col: 0, row: 0, width: 128, height: 128, options: { padX: 4, padTop: 4, padBottom: 4, align: 'bottom' }, targets: ['enemies/ironRamBoss.png'] }
		]
	});

	console.log('cleanPixelSprite pipeline complete.');
}

const isMain = process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (isMain) {
	runPipeline();
}
