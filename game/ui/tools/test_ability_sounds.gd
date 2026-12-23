extends SceneTree
## Tests for card T32 (ability sounds): every hero on the roster has a sound for its
## ability, a use asks for that hero's sound, a headless run starts no sound, and the
## distance and voice limits hold. From #125: ability_sounds.tres passes validate() and
## validate() catches each kind of problem; each sound plays at its own volume; the
## Master bus ends in a limiter; and without a readable ability_sounds.tres nothing is
## built and nothing fails.
## Owner: John (game/ui). Run from the repo folder with APPDATA pointed at a temp folder:
##   godot --headless --path . --script res://game/ui/tools/test_ability_sounds.gd
## Exits with code 1 when any case is wrong. Autoloads exist only at run time, so the
## script reaches them by path and loads AbilitySounds with load().

const ROSTER_PATH: String = "res://game/heroes/data/roster.tres"
const SOUND_FOLDER: String = "res://audio/ability/"
const FIRST_PEER: int = 2
## A stand-in hero: a point in the world that carries the hero's data, as NetHero does.
const HERO_STUB_SOURCE: String = "extends Node2D\nvar hero_data: Resource = null\n"

var _failures: int = 0


## Prints one PASS or FAIL line and counts the failures.
func _check(ok: bool, what: String) -> void:
	if ok:
		print("PASS ", what)
	else:
		print("FAIL ", what)
		_failures += 1


## Runs every check once the autoloads exist, then quits with 1 on any failure.
func _initialize() -> void:
	await process_frame
	var events: Node = root.get_node(^"/root/Events")
	var sounds_script: GDScript = load("res://game/ui/ability_sounds.gd")
	var roster: Resource = load(ROSTER_PATH)
	var hero_list: Array = roster.heroes
	var stub: GDScript = GDScript.new()
	stub.source_code = HERO_STUB_SOURCE
	stub.reload()
	# A stand-in world: the current scene with Heroes/<peer id>, one per roster hero.
	var world: Node2D = Node2D.new()
	var heroes: Node = Node.new()
	heroes.name = &"Heroes"
	world.add_child(heroes)
	root.add_child(world)
	current_scene = world
	var sounds: Node = sounds_script.new()
	root.add_child(sounds)
	await process_frame
	var sound_set: Resource = sounds.sound_set
	var screen: Vector2 = root.get_visible_rect().size
	var middle: Vector2 = screen * 0.5
	var hero_nodes: Array[Node2D] = []
	for i: int in hero_list.size():
		var hero: Node2D = stub.new()
		hero.name = StringName(str(FIRST_PEER + i))
		hero.hero_data = hero_list[i]
		heroes.add_child(hero)
		hero.global_position = middle + Vector2(60.0 * i, 20.0)
		hero_nodes.append(hero)

	# #125 fix 2: the real file passes validate(), and validate() catches each kind of problem.
	var problems: PackedStringArray = sound_set.validate()
	_check(problems.is_empty(), "ability_sounds.tres passes validate()%s" % ("" if problems.is_empty() else ": " + "; ".join(problems)))
	_check_validate_catches(sound_set)
	# #125 fix 4: some sounds play above 0 dB, so the Master bus must end in a limiter.
	_check(_master_ends_in_limiter(), "the Master bus ends in an enabled hard limiter, so loud sounds never crackle")

	_check(hero_list.size() >= 4, "the roster has at least 4 heroes (got %d)" % hero_list.size())
	_check(sounds._voices.size() == sound_set.max_voices and sound_set.max_voices >= hero_list.size(),
		"there is a fixed pool of voices, at least one per hero (got %d)" % sounds._voices.size())
	var all_on_sfx: bool = true
	for voice: AudioStreamPlayer in sounds._voices:
		all_on_sfx = all_on_sfx and voice.bus == &"SFX"
	_check(all_on_sfx, "every voice plays on the SFX bus")

	# The rule: every hero on the roster has a sound for its ability, from audio/ability.
	var seen: Array[AudioStream] = []
	for i: int in hero_list.size():
		var ability: Resource = hero_list[i].ability
		var ability_name: String = ability.display_name if ability != null else "none"
		var stream: AudioStream = sound_set.sound_for(ability)
		_check(stream != null, "%s (%s) has an ability sound" % [ability_name, hero_list[i].display_name])
		if stream == null:
			continue
		_check(stream.resource_path.begins_with(SOUND_FOLDER),
			"%s's sound is a file in audio/ability (%s)" % [ability_name, stream.resource_path.get_file()])
		_check(stream.get_length() > 0.05 and stream.get_length() <= 1.5,
			"%s's sound is short (%.2f s)" % [ability_name, stream.get_length()])
		_check(not seen.has(stream), "%s's sound is not another ability's sound" % ability_name)
		seen.append(stream)

	# A use by each hero asks for that hero's sound, and a headless run starts none.
	for i: int in hero_list.size():
		_reset(sounds)
		events.ability_used.emit(FIRST_PEER + i, 8.0)
		var want: AudioStream = sound_set.sound_for(hero_list[i].ability)
		_check(want != null and _asked(sounds) == [want],
			"a use by %s asks for its own sound" % hero_list[i].display_name)
	_check(_playing(sounds) == 0, "headless run starts no sound")
	_reset(sounds)

	# #125 fix 4: each ability plays at its own volume (volume_db plus its extra), checked
	# with the hero in the middle of the screen, where distance takes nothing off.
	for i: int in hero_list.size():
		_reset(sounds)
		var spot: Vector2 = hero_nodes[i].global_position
		hero_nodes[i].global_position = middle
		events.ability_used.emit(FIRST_PEER + i, 8.0)
		var voice: AudioStreamPlayer = _busy_voice(sounds)
		var want_db: float = sound_set.volume_for(hero_list[i].ability)
		_check(voice != null and is_equal_approx(voice.volume_db, want_db),
			"%s's sound plays at its own volume (%.1f dB)" % [hero_list[i].display_name, want_db])
		hero_nodes[i].global_position = spot
	_reset(sounds)

	# Quieter with distance, silent beyond the limit.
	events.ability_used.emit(FIRST_PEER, 8.0)
	var near_db: float = _busy_voice(sounds).volume_db
	_reset(sounds)
	hero_nodes[0].global_position = middle + Vector2(screen.x, 0.0)
	events.ability_used.emit(FIRST_PEER, 8.0)
	var far_voice: AudioStreamPlayer = _busy_voice(sounds)
	_check(far_voice != null and far_voice.volume_db < near_db, "a use one screen away is quieter than one next to you")
	_reset(sounds)
	hero_nodes[0].global_position = middle + Vector2(screen.x * sound_set.silent_beyond_screens + 10.0, 0.0)
	events.ability_used.emit(FIRST_PEER, 8.0)
	_check(_asked(sounds).is_empty(), "a use beyond the silent distance asks for no sound")
	hero_nodes[0].global_position = middle

	# A hero that is not in the world: nothing to point at, so nothing.
	events.ability_used.emit(99, 8.0)
	_check(_asked(sounds).is_empty(), "a use by a hero that is not in the world asks for no sound")

	# Every voice busy: one more use is dropped, never stacked.
	for i: int in sound_set.max_voices + 1:
		events.ability_used.emit(FIRST_PEER, 8.0)
	_check(_asked(sounds).size() == sound_set.max_voices, "with every voice busy one more sound is dropped")
	_reset(sounds)

	# #125 fix 3: without a readable ability_sounds.tres, AbilitySounds warns, builds no
	# voices and listens to nothing, instead of failing in _ready().
	var silent: Node = sounds_script.new()
	silent.sound_set = null
	root.add_child(silent)
	await process_frame
	events.ability_used.emit(FIRST_PEER, 8.0)
	_check(silent._voices.is_empty() and not events.ability_used.is_connected(silent._on_ability_used),
		"without ability_sounds.tres, AbilitySounds builds no voices and listens to nothing")
	silent.queue_free()

	current_scene = null
	sounds.queue_free()
	world.queue_free()
	await process_frame
	quit(1 if _failures > 0 else 0)


## How many voices are really playing (always 0 on a headless run).
func _playing(sounds: Node) -> int:
	var playing: int = 0
	for voice: AudioStreamPlayer in sounds._voices:
		if voice.playing:
			playing += 1
	return playing


## The sounds the busy voices were asked to play, in voice order.
func _asked(sounds: Node) -> Array[AudioStream]:
	var asked: Array[AudioStream] = []
	var now: int = Time.get_ticks_msec()
	for i: int in sounds._voices.size():
		if sounds._voice_ends_msec[i] > now:
			var voice: AudioStreamPlayer = sounds._voices[i]
			asked.append(voice.stream)
	return asked


## The first busy voice, or null.
func _busy_voice(sounds: Node) -> AudioStreamPlayer:
	var now: int = Time.get_ticks_msec()
	for i: int in sounds._voices.size():
		if sounds._voice_ends_msec[i] > now:
			return sounds._voices[i]
	return null


## Frees every voice, as if all sounds had ended.
func _reset(sounds: Node) -> void:
	for i: int in sounds._voice_ends_msec.size():
		sounds._voice_ends_msec[i] = 0


## validate() catches each kind of problem, each on its own copy of the real set. Every
## copy gets new dictionaries, so the real set is never changed.
func _check_validate_catches(real: Resource) -> void:
	var broken: Resource = real.duplicate()
	broken.volume_db = 12.0
	_check(_mentions(broken.validate(), "volume_db is"), "validate() catches a volume_db out of its range")
	broken = real.duplicate()
	broken.max_voices = 0
	_check(_mentions(broken.validate(), "max_voices is"), "validate() catches max_voices out of its range")
	broken = real.duplicate()
	var no_sounds: Dictionary[String, AudioStream] = {}
	broken.sounds = no_sounds
	_check(_mentions(broken.validate(), "sounds is empty"), "validate() catches an empty sounds list")
	broken = real.duplicate()
	var with_hole: Dictionary[String, AudioStream] = {}
	for key: String in real.sounds:
		with_hole[key] = real.sounds[key]
	with_hole[with_hole.keys()[0]] = null
	broken.sounds = with_hole
	_check(_mentions(broken.validate(), "has no sound file"), "validate() catches a sound with no file")
	broken = real.duplicate()
	var stray: Dictionary[String, float] = {"nobody": 2.0}
	broken.sound_volume_db = stray
	_check(_mentions(broken.validate(), "names no sound"), "validate() catches an extra volume for a sound that is not there")
	broken = real.duplicate()
	var too_loud: Dictionary[String, float] = {str(real.sounds.keys()[0]): 30.0}
	broken.sound_volume_db = too_loud
	_check(_mentions(broken.validate(), "plays at"), "validate() catches a sound made louder than %.0f dB in all" % AbilitySoundSet.LOUDEST_DB)


## True when the last effect on the Master bus is an enabled AudioEffectHardLimiter
## (audio/default_bus_layout.tres).
func _master_ends_in_limiter() -> bool:
	var master: int = AudioServer.get_bus_index(&"Master")
	var count: int = AudioServer.get_bus_effect_count(master)
	if count == 0:
		return false
	return AudioServer.get_bus_effect(master, count - 1) is AudioEffectHardLimiter and AudioServer.is_bus_effect_enabled(master, count - 1)


## True when one of the problems contains words.
func _mentions(problems: PackedStringArray, words: String) -> bool:
	for problem: String in problems:
		if problem.contains(words):
			return true
	return false
