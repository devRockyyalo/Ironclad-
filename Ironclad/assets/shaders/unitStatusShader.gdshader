shader_type canvas_item;

// Unified 2D combat status shader for Ironclad units, heroes, troops, and enemies.
// Blends icy freeze, fiery burn, radiant blessing aura, and crisp white hit flash
// while preserving original sprite alpha and modulate tint.

uniform float hitFlash : hint_range(0.0, 1.0) = 0.0;
uniform float freezeAmount : hint_range(0.0, 1.0) = 0.0;
uniform float burnAmount : hint_range(0.0, 1.0) = 0.0;
uniform float blessingAmount : hint_range(0.0, 1.0) = 0.0;

varying vec4 vertexColor;

void vertex() {
	// Capture Sprite2D / AnimatedSprite2D modulate color before fragment blending.
	vertexColor = COLOR;
}

void fragment() {
	vec4 baseColor = texture(TEXTURE, UV) * vertexColor;
	vec3 rgb = baseColor.rgb;

	// --- 1. Icy Cyan Freeze Tint ---
	if (freezeAmount > 0.001) {
		float luma = dot(rgb, vec3(0.299, 0.587, 0.114));
		vec3 frostColor = mix(vec3(0.32, 0.72, 0.98), vec3(0.84, 0.97, 1.0), clamp(luma * 1.25, 0.0, 1.0));
		rgb = mix(rgb, frostColor, clamp(freezeAmount, 0.0, 1.0) * 0.75);
	}

	// --- 2. Fiery Orange Burn Pulse ---
	if (burnAmount > 0.001) {
		float burnPulse = 0.70 + 0.30 * sin(TIME * 14.0 + UV.y * 8.0);
		vec3 emberColor = vec3(1.0, 0.42, 0.08);
		rgb = mix(rgb, emberColor, clamp(burnAmount * burnPulse, 0.0, 1.0) * 0.65);
	}

	// --- 3. Radiant Gold Invincibility Aura ---
	if (blessingAmount > 0.001) {
		float goldPulse = 0.65 + 0.35 * sin(TIME * 6.0);
		vec3 goldColor = vec3(1.0, 0.86, 0.34);
		rgb = mix(rgb, goldColor, clamp(blessingAmount * goldPulse, 0.0, 1.0) * 0.55);
		rgb += goldColor * (blessingAmount * goldPulse * 0.22);
	}

	// --- 4. Crisp White Hit Flash ---
	if (hitFlash > 0.001) {
		rgb = mix(rgb, vec3(1.0, 1.0, 1.0), clamp(hitFlash, 0.0, 1.0));
	}

	COLOR = vec4(rgb, baseColor.a);
}
