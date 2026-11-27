class_name Pal
extends RefCounted
## Slime Relay palette. The four blueprint tokens are SLIME, LAVENDER, PEACH and
## NAVY; everything else is derived to sit with them. Medals differ in shape as
## well as colour (a circle, a diamond, a star), and hazards in shape (spikes,
## a zig-zag beam) - never colour alone.

const SLIME := Color("6EEDB1")
const LAVENDER := Color("8A9BFF")
const PEACH := Color("FFD47D")
const NAVY := Color("2A4670")

const INK := Color("F4F6FF")
const INK_SOFT := Color("D3DAF2")
const INK_DARK := Color("1B2C48")
const NAVY_DEEP := Color("1E3355")
const NAVY_SOFT := Color("37598A")
const NAVY_PALE := Color("4A6DA0")
const SLIME_DEEP := Color("2FB57E")
const LAVENDER_DEEP := Color("5C6EE0")
const PEACH_DEEP := Color("E5A93F")
const BERRY := Color("FF7FA6")
const CORAL := Color("FF8A7A")
const CREAM := Color("FFF6E6")
const BRONZE := Color("D9925B")
const SILVER := Color("D6DEEC")
const GOLD := Color("FFD47D")


static func ui() -> Dictionary:
	return {
		"bg": NAVY,
		"surface": NAVY_SOFT,
		"surface_alt": NAVY_PALE,
		"primary": PEACH,
		"on_primary": INK_DARK,
		"accent": SLIME,
		"on_accent": INK_DARK,
		"text": INK,
		"text_dim": INK_SOFT,
		"danger": CORAL,
		"success": SLIME,
		"outline": Color(1, 1, 1, 0.16),
	}


## The three biomes' course colours.
static func biome(id: String) -> Dictionary:
	match id:
		"caves":
			return {"sky_top": Color("3A3F7A"), "sky_bottom": Color("5B5FA8"), "block": Color("8A9BFF"), "block_edge": Color("5C6EE0"), "top": Color("B8C3FF"), "deco": Color("6EEDB1"), "far": Color("4A4F92")}
		"sky":
			return {"sky_top": Color("FFC9A0"), "sky_bottom": Color("FFE9C7"), "block": Color("FFFFFF"), "block_edge": Color("E2C9B6"), "top": Color("FFFFFF"), "deco": Color("FF7FA6"), "far": Color("FFDCC0")}
		_:
			return {"sky_top": Color("9FD8FF"), "sky_bottom": Color("D9F2FF"), "block": Color("7BD88F"), "block_edge": Color("3F9E63"), "top": Color("FFB3CF"), "deco": Color("FFD47D"), "far": Color("BDE7D0")}
