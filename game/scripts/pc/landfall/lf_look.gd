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
# Rivals in order (player 2, 3, ...). ui.gd has no more distinct calm hues
# than these. Retail's rose sits nearest the red sun, so it comes last: only
# the Archipelago's seventh rival wears it.
const RIVALS := [
	UI.SECTOR_COL["Tech"], UI.SECTOR_COL["Energy"], UI.SECTOR_COL["Food"],
	UI.SECTOR_COL["Finance"], UI.SECTOR_COL["Industry"], UI.SECTOR_COL["Transport"],
	UI.SECTOR_COL["Retail"],
]
const FILL_DARK := 0.52    # how far a player's land sinks towards the sea (its edge stays full colour)
const HILL_DARK := 0.32    # hills: a darker hatch over the fill
const TOWN := UI.TEXT
const TOWN_RING := UI.BG
const MARK := UI.TEXT                 # a camp (a tent) or a fort (a ring) on its cell
const MARK_RING := UI.BG
const GOLD := UI.GOLD                 # gold: the HUD figure, a build's hover outline


static func color(p: int) -> Color:
	## A player's own colour: their land's edge, their name, their swatch.
	if p <= 0:
		return NEUTRAL
	if p == 1:
		return YOU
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
