class_name AbilitySoundSet
extends Resource
## Which sound each hero ability plays, and how loud (card T32). Owner: John (game/ui).
## The one file of this kind is game/ui/data/ability_sounds.tres; change it in the Inspector.
## game/ui/tools/test_ability_sounds.gd runs validate() on it.

## The quietest and loudest one sound may play, in dB, with its own extra volume: the
## same limits as volume_db's range below.
const QUIETEST_DB: float = -24.0
const LOUDEST_DB: float = 6.0

## One sound per ability. The key is the ability's file name in game/heroes/data
## without ".tres", for example "blink" for blink.tres.
@export var sounds: Dictionary[String, AudioStream] = {}
@export_range(-24.0, 6.0, 0.5, "suffix:dB") var volume_db: float = -6.0
## Extra volume for one sound, in dB, added to volume_db, because the files are not all
## as loud. Same keys as sounds; a sound with no entry plays at volume_db.
@export var sound_volume_db: Dictionary[String, float] = {}
## +/- share of pitch change on every sound, so two uses never sound identical.
@export_range(0.0, 0.2, 0.01) var pitch_spread: float = 0.05
## Most ability sounds at once; one more is dropped.
@export_range(1, 16, 1) var max_voices: int = 6
## Silent when the hero is this many screen widths away from the middle of your screen.
@export_range(0.5, 4.0, 0.1, "suffix:screens") var silent_beyond_screens: float = 1.5


## The sound for an ability's data file, or null when it has none.
func sound_for(ability: Resource) -> AudioStream:
	if ability == null:
		return null
	var stream: AudioStream = sounds.get(key_of(ability))
	return stream


## How loud an ability's sound plays before distance: volume_db plus its own extra.
func volume_for(ability: Resource) -> float:
	if ability == null:
		return volume_db
	return volume_db + float(sound_volume_db.get(key_of(ability), 0.0))


## What is wrong with this file, one plain line per problem; empty when it is fine.
func validate() -> PackedStringArray:
	var problems: PackedStringArray = DataCheck.ranges(self)
	if sounds.is_empty():
		problems.append("sounds is empty; each hero ability needs one")
	for key: String in sounds:
		if sounds[key] == null:
			problems.append("sounds[\"%s\"] has no sound file" % key)
	for key: String in sound_volume_db:
		var total: float = volume_db + sound_volume_db[key]
		if not sounds.has(key):
			problems.append("sound_volume_db[\"%s\"] names no sound in sounds" % key)
		elif not (total >= QUIETEST_DB and total <= LOUDEST_DB):
			problems.append("%s plays at %.1f dB (volume_db %.1f + its %.1f); it must be %.0f to %.0f dB"
				% [key, total, volume_db, sound_volume_db[key], QUIETEST_DB, LOUDEST_DB])
	return problems


## The key an ability's data file has in sounds: its file name without ".tres".
static func key_of(ability: Resource) -> String:
	return ability.resource_path.get_file().get_basename()
