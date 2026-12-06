class_name Licences
extends RefCounted
## The licences of what Sol is built with (Settings > Licences, LicencesPage).
## The texts live here, in code, so they are inside every build (the export
## only packs scripts and assets, not loose .txt files). Each "file" entry is
## a copy of that file in game/assets; tests/updater_test.gd checks they
## still match. Godot's own licence and the libraries inside it come from
## the engine itself (Engine.get_license_text(), get_copyright_info()).

const ENGINE := "ENGINE"   # text: read from the engine at run time

const LIST := [
	{
		"name": "Godot Engine",
		"what": "The game engine",
		"licence": "MIT License",
		"file": "",
		"text": """ENGINE""",
	},
	{
		"name": "Inter",
		"what": "Font",
		"licence": "SIL Open Font License 1.1",
		"file": "res://assets/fonts/LICENSE.txt",
		"text": """Copyright (c) 2016 The Inter Project Authors (https://github.com/rsms/inter)

This Font Software is licensed under the SIL Open Font License, Version 1.1.
This license is copied below, and is also available with a FAQ at:
http://scripts.sil.org/OFL

-----------------------------------------------------------
SIL OPEN FONT LICENSE Version 1.1 - 26 February 2007
-----------------------------------------------------------

PREAMBLE
The goals of the Open Font License (OFL) are to stimulate worldwide
development of collaborative font projects, to support the font creation
efforts of academic and linguistic communities, and to provide a free and
open framework in which fonts may be shared and improved in partnership
with others.

The OFL allows the licensed fonts to be used, studied, modified and
redistributed freely as long as they are not sold by themselves. The
fonts, including any derivative works, can be bundled, embedded,
redistributed and/or sold with any software provided that any reserved
names are not used by derivative works. The fonts and derivatives,
however, cannot be released under any other type of license. The
requirement for fonts to remain under this license does not apply
to any document created using the fonts or their derivatives.

DEFINITIONS
"Font Software" refers to the set of files released by the Copyright
Holder(s) under this license and clearly marked as such. This may
include source files, build scripts and documentation.

"Reserved Font Name" refers to any names specified as such after the
copyright statement(s).

"Original Version" refers to the collection of Font Software components as
distributed by the Copyright Holder(s).

"Modified Version" refers to any derivative made by adding to, deleting,
or substituting -- in part or in whole -- any of the components of the
Original Version, by changing formats or by porting the Font Software to a
new environment.

"Author" refers to any designer, engineer, programmer, technical
writer or other person who contributed to the Font Software.

PERMISSION AND CONDITIONS
Permission is hereby granted, free of charge, to any person obtaining
a copy of the Font Software, to use, study, copy, merge, embed, modify,
redistribute, and sell modified and unmodified copies of the Font
Software, subject to the following conditions:

1) Neither the Font Software nor any of its individual components,
in Original or Modified Versions, may be sold by itself.

2) Original or Modified Versions of the Font Software may be bundled,
redistributed and/or sold with any software, provided that each copy
contains the above copyright notice and this license. These can be
included either as stand-alone text files, human-readable headers or
in the appropriate machine-readable metadata fields within text or
binary files as long as those fields can be easily viewed by the user.

3) No Modified Version of the Font Software may use the Reserved Font
Name(s) unless explicit written permission is granted by the corresponding
Copyright Holder. This restriction only applies to the primary font name as
presented to the users.

4) The name(s) of the Copyright Holder(s) or the Author(s) of the Font
Software shall not be used to promote, endorse or advertise any
Modified Version, except to acknowledge the contribution(s) of the
Copyright Holder(s) and the Author(s) or with their explicit written
permission.

5) The Font Software, modified or unmodified, in part or in whole,
must be distributed entirely under this license, and must not be
distributed under any other license. The requirement for fonts to
remain under this license does not apply to any document created
using the Font Software.

TERMINATION
This license becomes null and void if any of the above conditions are
not met.

DISCLAIMER
THE FONT SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO ANY WARRANTIES OF
MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT
OF COPYRIGHT, PATENT, TRADEMARK, OR OTHER RIGHT. IN NO EVENT SHALL THE
COPYRIGHT HOLDER BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY,
INCLUDING ANY GENERAL, SPECIAL, INDIRECT, INCIDENTAL, OR CONSEQUENTIAL
DAMAGES, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
FROM, OUT OF THE USE OR INABILITY TO USE THE FONT SOFTWARE OR FROM
OTHER DEALINGS IN THE FONT SOFTWARE.
""",
	},
	{
		"name": "Switzer and Tanker",
		"what": "Fonts from Fontshare",
		"licence": "ITF Free Font License",
		"file": "",
		"text": """Switzer and Tanker are by the Indian Type Foundry, from fontshare.com, under the ITF Free Font License (fontshare.com/licenses/itf-ffl). The licence lets them be used and embedded in apps for free. They are not in Sol's source code.""",
	},
	{
		"name": "Phosphor Icons",
		"what": "Icons",
		"licence": "MIT License",
		"file": "res://assets/icons/LICENSE-phosphor.txt",
		"text": """MIT License

Copyright (c) 2023 Phosphor Icons

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
""",
	},
	{
		"name": "Kenney Boardgame Pack",
		"what": "Playing cards",
		"licence": "CC0 1.0 (public domain)",
		"file": "res://assets/cards/LICENSE-kenney.txt",
		"text": """

	Boardgame pack v2 by Kenney Vleugels (www.kenney.nl)

	------------------------------

	CC0 License (Creative Commons Zero)
	http://creativecommons.org/publicdomain/zero/1.0/

	You may use these graphics in personal and commercial projects.
	Credit (Kenney or www.kenney.nl) would be nice but is not mandatory.

	------------------------------

	More information:
	www.kenney.nl""",
	},
	{
		"name": "Casino sounds",
		"what": "Kenney and OpenGameArt",
		"licence": "CC0 1.0 (public domain)",
		"file": "res://assets/sounds/casino/LICENSE.txt",
		"text": """Casino sounds

Every file here is in the public domain under Creative Commons Zero (CC0 1.0):
https://creativecommons.org/publicdomain/zero/1.0/

Most come from Kenney (www.kenney.nl), CC0. Some were trimmed, mixed or
converted to mono OGG. Base URL for the downloads:
https://opengameart.org/sites/default/files/

File                      Source
chip_1..3.ogg             Kenney Casino Audio 1.1 (chip-lay-1..3)
chip_4.ogg                Kenney Casino Audio 1.1 (chips-collide-1)
stack_1..4.ogg            Kenney Casino Audio 1.1 (chips-stack-1..4)
pay_1.ogg, pay_2.ogg      Kenney Casino Audio 1.1 (chips-handle-1, chips-handle-5)
deal_1..4.ogg             Kenney Casino Audio 1.1 (card-slide-1, 3, 5, 7)
flip_1..3.ogg             Kenney Casino Audio 1.1 (card-place-1, 2, 4)
shuffle.ogg               Kenney Casino Audio 1.1 (card-shuffle)
shake_1.ogg, shake_2.ogg  Kenney Casino Audio 1.1 (dice-shake-1, 2)
land_1..3.ogg             Kenney Casino Audio 1.1 (die-throw-1..3)
                          https://opengameart.org/content/54-casino-sound-effects-cards-dice-chips
tick_1.ogg, tick_2.ogg    Kenney Interface Sounds (tick_001, tick_002)
click_1.ogg, click_2.ogg  Kenney Interface Sounds (click_001, select_001)
                          https://opengameart.org/content/interface-sounds
win_1..3.ogg              Kenney 85 short music jingles (jingles_STEEL00, 04, 05)
                          https://opengameart.org/content/85-short-music-jingles
win_big.ogg               a mix of Rise05 from "Level up, power up, coin get"
                          https://opengameart.org/content/level-up-power-up-coin-get-13-sounds
                          with jingles_STEEL07 (Kenney, above) and coin splash (below)
coin.ogg                  Coin splash
                          https://opengameart.org/content/coin-splash
wheel.ogg                 Spinning wheel
                          https://opengameart.org/content/spinning-wheel-0
drop.ogg, reel_stop_2.ogg Mechanical sounds (lightclunk1)
reel_spin.ogg             Mechanical sounds (mechanical1)
reel_stop_1.ogg           Mechanical sounds (clank1)
                          https://opengameart.org/content/mechanical-sounds

The lobby murmur is made in code (scripts/sfx.gd), not a file.
""",
	},
	{
		"name": "cryptocurrency-icons",
		"what": "Coin logos",
		"licence": "CC0 1.0 (public domain)",
		"file": "res://assets/coins/LICENSE.txt",
		"text": """Coin logos (BTC, ETH, SOL, XRP, DOGE, ADA, TRX, LINK, AVAX, DOT, LTC) come from
cryptocurrency-icons by Atomic Labs (github.com/spothq/cryptocurrency-icons),
released under CC0 1.0 (public domain). The coin names and logos belong to their
projects; this game is not linked to or endorsed by any of them.
Shiba Inu and Pepe badges are drawn in code (asset_tile.gd).
""",
	},
	# The town map (1.8). Sol draws the map itself from map data; these are
	# the data, the schema, the services and the world outline it uses.
	{
		"name": "OpenStreetMap",
		"what": "Map data (the town map and the area picker)",
		"licence": "Open Database License (ODbL) 1.0",
		"file": "",
		"text": """Map data © OpenStreetMap contributors.

The streets, parks, water and buildings on the town map, and the towns the area picker finds, come from OpenStreetMap. The data is available under the Open Database License (ODbL) 1.0: openstreetmap.org/copyright

Sol draws the map in its own style and keeps no names from the data.""",
	},
	{
		"name": "OpenMapTiles",
		"what": "The map tiles' schema",
		"licence": "CC BY 4.0",
		"file": "",
		"text": """Map design © OpenMapTiles (openmaptiles.org).

The layers Sol reads from the map tiles follow the OpenMapTiles schema, whose design is under the Creative Commons Attribution 4.0 licence (CC BY 4.0): creativecommons.org/licenses/by/4.0/""",
	},
	{
		"name": "OpenFreeMap",
		"what": "Map pictures (the main map service)",
		"licence": "Free service, attribution",
		"file": "",
		"text": """OpenFreeMap © OpenMapTiles. Data from OpenStreetMap.

OpenFreeMap (openfreemap.org) serves the map tiles Sol draws your area from. It needs no key and has no fees. It sees your internet address and the area you look at; Sol sends it the game's name and version only.""",
	},
	{
		"name": "VersaTiles",
		"what": "Town search, and the second map service",
		"licence": "Free service, attribution",
		"file": "",
		"text": """VersaTiles (versatiles.org) looks up towns when you press Search in the area picker, and serves map tiles if OpenFreeMap can't. Its results and tiles are OpenStreetMap data: © OpenStreetMap contributors. It sees your internet address and what you search for or look at.""",
	},
	{
		"name": "Photon",
		"what": "Town search when VersaTiles can't answer",
		"licence": "Apache License 2.0 (code); OpenStreetMap data",
		"file": "",
		"text": """Photon by komoot (photon.komoot.io, github.com/komoot/photon) is an open search for OpenStreetMap data. Its code is under the Apache License 2.0; its results are OpenStreetMap data: © OpenStreetMap contributors, ODbL 1.0.

Sol asks it only when you press Search and VersaTiles is busy or can't be reached.""",
	},
	{
		"name": "Natural Earth",
		"what": "The world outline in the area picker",
		"licence": "Public domain",
		"file": "",
		"text": """The world's land outline the area picker shows when zoomed right out comes from Natural Earth (naturalearthdata.com), which is in the public domain. Sol keeps only the shapes, with every name taken out.""",
	},
]


static func text_of(item: Dictionary) -> String:
	## The full licence text for one entry.
	var t := String(item.get("text", ""))
	return Engine.get_license_text() if t == ENGINE else t


static func engine_parts() -> Array:
	## The libraries inside Godot (FreeType, HarfBuzz, mbedTLS ...): one
	## {name, copyright, licence} each, from the engine itself.
	var out: Array = []
	for c in Engine.get_copyright_info():
		var lines: PackedStringArray = []
		var lic := ""
		for p in c.get("parts", []):
			for cr in p.get("copyright", []):
				if not lines.has(String(cr)):
					lines.append(String(cr))
			if lic == "":
				lic = String(p.get("license", ""))
		out.append({"name": String(c.get("name", "")), "copyright": "\n".join(lines), "licence": lic})
	return out


static func licence_text(id: String) -> String:
	## The text of a licence the engine names (for example "Expat" or "FTL").
	var info := Engine.get_license_info()
	for k in info:
		if String(k) == id:
			return String(info[k])
	return ""
