class_name LfLook
extends RefCounted
## Landfall's colours, all from UI tokens (R1): the human is the one red sun,
## rivals take the muted sector tones (no purple, nothing neon), neutral
## land is a quiet teal-grey and the sea is the page's deep background.
## Drawing only: no Game, no rules.

const SEA := UI.BG
const NEUTRAL := UI.TRACK
const COAST := UI.DIM                 # the island's outline on neutral land
const YOU := UI.RED                   # the human player (player 1)
# Rivals in order (player 2, 3, ...). Twelve calm tones (1.12: the continent
# has up to 12 rivals): ui.gd has seven sector tones and five more of its own.
# Retail's rose sits nearest the red sun, so it comes late; the human stays
# the only red.
const RIVALS := [
	UI.SECTOR_COL["Tech"], UI.SECTOR_COL["Energy"], UI.SECTOR_COL["Food"],
	UI.SECTOR_COL["Finance"], UI.SECTOR_COL["Industry"], UI.SECTOR_COL["Transport"],
	UI.SECTOR_COL["Retail"], UI.LF_RIV_TAN, UI.LF_RIV_BLUE,
	UI.LF_RIV_OLIVE, UI.LF_RIV_EMERALD, UI.LF_RIV_CYAN,
]
# What a player can give their own land (Data.LF_LOOKS holds the ids, names
# and levels; the colours and drawings are the screen's).
const BORDERS := {
	"sun": UI.LF_BORDER_SUN, "ember": UI.LF_BORDER_EMBER, "gold": UI.LF_BORDER_GOLD,
	"ice": UI.LF_BORDER_ICE, "moss": UI.LF_BORDER_MOSS, "sand": UI.LF_BORDER_SAND,
	"rose": UI.LF_BORDER_ROSE, "steel": UI.LF_BORDER_STEEL,
}
const BORDER_NAMES := {"sun": "Sun", "ember": "Ember", "gold": "Gold", "ice": "Ice", "moss": "Moss", "sand": "Sand", "rose": "Rose", "steel": "Steel"}
const PATTERNS := ["none", "stripes", "dots", "checks"]
const PATTERN_NAMES := {"none": "Plain", "stripes": "Stripes", "dots": "Dots", "checks": "Checks"}
const FLAGS := ["none", "pennant", "banner", "ring", "star", "chevron"]
const FLAG_NAMES := {"none": "None", "pennant": "Pennant", "banner": "Banner", "ring": "Ring", "star": "Star", "chevron": "Chevron"}
const TITLE_NAMES := {"none": "None", "settler": "Settler", "pioneer": "Pioneer", "warden": "Warden", "admiral": "Admiral", "marshal": "Marshal", "sovereign": "Sovereign"}
const FILL_DARK := 0.52    # how far a player's land sinks towards the sea (its edge stays full colour)
const HILL_DARK := 0.32    # hills: a darker hatch over the fill
const TOWN := UI.TEXT
const TOWN_RING := UI.BG
const MARK := UI.TEXT                 # a city, fort, port, factory or bombard mark on its cell
const MARK_RING := UI.BG
const GOLD := UI.GOLD                 # gold: the HUD figure, a build's hover outline


## The human's colour (their border look, 1.12). The red sun unless they chose another.
static var human := YOU


static func set_human(look: Dictionary) -> void:
	human = border(String(look.get("border", "sun")))


static func border(id: String) -> Color:
	return BORDERS.get(id, YOU)


static func color(p: int) -> Color:
	## A player's own colour: their land's edge, their name, their swatch.
	if p <= 0:
		return NEUTRAL
	if p == 1:
		return human
	return RIVALS[(p - 2) % RIVALS.size()]


static func fill(p: int) -> Color:
	## The inside of a player's land.
	if p <= 0:
		return NEUTRAL
	return color(p).lerp(SEA, FILL_DARK)


static func hill(p: int) -> Color:
	return fill(p).lerp(SEA, HILL_DARK)


static func edge(p: int) -> Color:
	## A border against someone else (or the sea).
	if p <= 0:
		return COAST
	return color(p)
