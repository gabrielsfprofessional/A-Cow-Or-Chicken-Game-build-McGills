class_name CreditsData
extends Resource
## The people and assets the credits screen lists (part of card T29). Owner: John (game/ui).
## The one file of this kind is game/ui/data/credits.tres. It is a copy of CREDITS.md and
## docs/team/*.md, kept by hand, because neither is inside the exported game.
## game/ui/tools/test_credits.gd fails when it and those files drift apart.

## Who made the game: one row per docs/team/<name>.md, as [first name, role].
@export var team_rows: Array[PackedStringArray] = []
## Every row of the table in CREDITS.md, as [asset, author, license, link].
@export var asset_rows: Array[PackedStringArray] = []


## One team row as the screen shows it, for example "Gabe: Tech lead, Heroes & Combat".
static func team_text(row: PackedStringArray) -> String:
	return ": ".join(row)


## One asset row as the screen shows it: the asset on the first line, then its author,
## license and link.
static func asset_text(row: PackedStringArray) -> String:
	if row.is_empty():
		return ""
	return row[0] + "\n" + " · ".join(row.slice(1))
