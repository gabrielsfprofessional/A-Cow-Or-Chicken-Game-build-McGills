extends SceneTree
## Tests for the credits screen (part of card T29). Owner: John (game/ui). Run from the
## repo folder with APPDATA pointed at a temp folder:
##   godot --headless --path . --script res://game/ui/tools/test_credits.gd
## Exits with code 1 when any case is wrong. It reads CREDITS.md and docs/team/*.md from
## the repo (neither is inside the exported game), writes only user://test_credits*.json
## and never reads the real profile.json. Autoloads exist only at run time, so the scenes
## are loaded with load(), after they exist.
##
## The rules it checks:
## 1. credits.tres holds every row of CREDITS.md and every docs/team card, and no other.
## 2. The page shows the team, every asset, Godot's license text (not empty), every
##    copyright notice and every third-party license inside Godot. The licenses join
##    the page over several frames, so opening the screen never stalls.
## 3. Back (a click or Enter) and Esc leave the screen for the main menu.
## 4. The mouse wheel, the arrow keys, Page Up/Down and Home/End scroll the page.
## 5. The screen and the main menu fit the 1920x1080 base area (all of it shows in a
##    1280x720 window) at every UI scale, and no text runs past the page's sides.
## 6. No text under 18 px, and the screen sets no font size of its own (main_theme.tres).
## 7. The main menu has Credits between Settings and Quit, and it opens the screen.
## 8. A main menu on a headless run loads none of the credits screen.

const SCREEN_PATH: String = "res://game/ui/credits_screen.tscn"
const MENU_PATH: String = "res://game/ui/main_menu.tscn"
const DATA_PATH: String = "res://game/ui/data/credits.tres"
const CREDITS_MD: String = "res://CREDITS.md"
const TEAM_FOLDER: String = "res://docs/team"
const ProfileScript: GDScript = preload("res://game/players/profile.gd")
## The profile the test menus are started with, so they open on the menu.
const TEST_PROFILE: String = "user://test_credits_profile.json"
## The base area the UI is laid out in; a 1280x720 window shows all of it (#88).
const BASE_SIZE: Vector2i = Vector2i(1920, 1080)
const MIN_FONT_PX: int = 18
## Longest wait for the page to be built and laid out, in seconds of clock time (frames
## can be very short on a headless run, so they are not counted).
const MAX_LAYOUT_SEC: float = 15.0

var _failures: int = 0
var _closed_count: int = 0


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
	_clean()
	_check(ProfileScript.save({"name": "Credits", "color": "#3B82F6"}, TEST_PROFILE), "the test profile was written")
	# First, while nothing has loaded the credits screen yet.
	await _check_menu()
	_check_rows()
	await _check_page()
	await _check_layout()
	_clean()
	quit(1 if _failures > 0 else 0)


## Rules 7 and 8.
func _check_menu() -> void:
	var viewport: SubViewport = _viewport()
	var menu: Control = _menu()
	viewport.add_child(menu)
	await process_frame
	_check(not ResourceLoader.has_cached(SCREEN_PATH) and not ResourceLoader.has_cached(DATA_PATH),
		"a main menu on a headless run loads none of the credits screen")
	var buttons: Node = menu.get_node(^"Center/Menu")
	var credits_button: Button = buttons.get_node_or_null(^"CreditsButton") as Button
	_check(credits_button != null and credits_button.is_visible_in_tree() and credits_button.text == "Credits",
		"the main menu shows a Credits button")
	if credits_button == null:
		viewport.queue_free()
		await process_frame
		return
	var at: int = credits_button.get_index()
	var settings_at: int = buttons.get_node(^"SettingsButton").get_index()
	var quit_at: int = buttons.get_node(^"QuitButton").get_index()
	_check(at == settings_at + 1 and at == quit_at - 1, "Credits sits between Settings and Quit")
	credits_button.pressed.emit()
	await process_frame
	await process_frame
	_check(current_scene != null and current_scene.scene_file_path == SCREEN_PATH, "Credits opens the credits screen")
	if current_scene != null:
		# Freed only after its background layout is done, so no layout thread outlives it.
		if current_scene.scene_file_path == SCREEN_PATH:
			await _laid_out(current_scene as Control)
		unload_current_scene()
	viewport.queue_free()
	await process_frame


## Rule 1: credits.tres and the files it copies hold the same rows.
func _check_rows() -> void:
	var data: CreditsData = load(DATA_PATH) as CreditsData
	_check(data != null, "credits.tres loads as CreditsData")
	if data == null:
		return
	var md_rows: PackedStringArray = _credits_md_rows()
	_check(not md_rows.is_empty(), "CREDITS.md has asset rows (%d)" % md_rows.size())
	var asset_rows: PackedStringArray = []
	for row: PackedStringArray in data.asset_rows:
		asset_rows.append(" | ".join(row))
	_check_same(md_rows, asset_rows, "CREDITS.md", "credits.tres asset_rows")
	var cards: PackedStringArray = _team_card_rows()
	_check(not cards.is_empty(), "docs/team has team cards (%d)" % cards.size())
	var team_rows: PackedStringArray = []
	for row: PackedStringArray in data.team_rows:
		team_rows.append(" | ".join(row))
	_check_same(cards, team_rows, "docs/team", "credits.tres team_rows")


## Two checks: the copy holds every row of the source, and no row the source lacks.
func _check_same(source: PackedStringArray, copy: PackedStringArray, source_name: String, copy_name: String) -> void:
	var missing: PackedStringArray = []
	for row: String in source:
		if not copy.has(row):
			missing.append(row)
	var extra: PackedStringArray = []
	for row: String in copy:
		if not source.has(row):
			extra.append(row)
	_check(missing.is_empty(), "every %s row is in %s%s" % [source_name, copy_name,
		"" if missing.is_empty() else " (missing: %s)" % "; ".join(missing)])
	_check(extra.is_empty(), "%s has no row that %s lacks%s" % [copy_name, source_name,
		"" if extra.is_empty() else " (extra: %s)" % "; ".join(extra)])


## The rows of the asset table in CREDITS.md (the table whose header starts with "Asset"),
## each as its first four cells (asset, author, license, link) joined by " | ".
func _credits_md_rows() -> PackedStringArray:
	var rows: PackedStringArray = []
	var in_table: bool = false
	for line: String in FileAccess.get_file_as_string(CREDITS_MD).split("\n"):
		var trimmed: String = line.strip_edges()
		if not trimmed.begins_with("|"):
			in_table = false
			continue
		var cells: PackedStringArray = _cells(trimmed)
		if not in_table:
			in_table = cells[0] == "Asset"
			continue
		if cells[0].begins_with("---"):
			continue
		rows.append(" | ".join(cells.slice(0, 4)))
	return rows


## One "<first name> | <role>" per docs/team/<name>.md: its "# <name>" title and its Role row.
func _team_card_rows() -> PackedStringArray:
	var rows: PackedStringArray = []
	var files: PackedStringArray = DirAccess.get_files_at(TEAM_FOLDER)
	files.sort()
	for file: String in files:
		if file.get_extension() != "md":
			continue
		var first_name: String = ""
		var role: String = ""
		for line: String in FileAccess.get_file_as_string(TEAM_FOLDER.path_join(file)).split("\n"):
			var trimmed: String = line.strip_edges()
			if trimmed.begins_with("# ") and first_name == "":
				first_name = trimmed.substr(2).strip_edges()
			elif trimmed.begins_with("|"):
				var cells: PackedStringArray = _cells(trimmed)
				if cells.size() >= 2 and cells[0] == "Role":
					role = cells[1]
		rows.append("%s | %s" % [first_name, role])
	return rows


## The cells of one Markdown table line, trimmed.
func _cells(line: String) -> PackedStringArray:
	var cells: PackedStringArray = []
	for cell: String in line.trim_prefix("|").trim_suffix("|").split("|"):
		cells.append(cell.strip_edges())
	return cells


## Rules 2, 3 and 4, on a screen at UI scale 100.
func _check_page() -> void:
	var settings: Node = root.get_node(^"/root/Settings")
	settings.ui_scale = 1.0
	var viewport: SubViewport = _viewport()
	var screen: Control = _screen()
	viewport.add_child(screen)
	_check(not bool(screen.call(&"is_built")), "Godot's licenses join the page over several frames, so opening never stalls")
	_check(await _laid_out(screen), "the page is built and Godot's long texts finish their layout in the background")
	var back: Button = screen.get_node(^"Margin/Rows/BackButton") as Button
	_check(back.has_focus(), "Back has the keyboard focus when the screen opens")

	var text: String = _page_text(screen)
	var data: CreditsData = screen.get(&"credits") as CreditsData
	_check(data != null, "the screen's credits file is set")
	if data != null:
		var missing: PackedStringArray = []
		for row: PackedStringArray in data.team_rows:
			if not text.contains(CreditsData.team_text(row)):
				missing.append(row[0])
		for row: PackedStringArray in data.asset_rows:
			if not text.contains(CreditsData.asset_text(row)):
				missing.append(row[0])
		_check(missing.is_empty() and not data.team_rows.is_empty() and not data.asset_rows.is_empty(),
			"the page shows every team and asset row%s" % ("" if missing.is_empty() else " (missing: %s)" % "; ".join(missing)))
	var license: String = Engine.get_license_text()
	_check(license.strip_edges() != "", "Godot's license text is not empty")
	_check(text.contains(license), "the page shows Godot's license text")
	var notices: PackedStringArray = []
	for component: Variant in Engine.get_copyright_info():
		var entry: Dictionary = component
		var component_name: String = str(entry.get("name", ""))
		var shown: bool = text.contains(component_name)
		for part: Variant in entry.get("parts", []):
			for holder: Variant in (part as Dictionary).get("copyright", []):
				shown = shown and text.contains(str(holder))
		if not shown:
			notices.append(component_name)
	_check(notices.is_empty(), "the page shows every copyright notice inside Godot (%d parts)%s" % [Engine.get_copyright_info().size(),
		"" if notices.is_empty() else ", not: %s" % ", ".join(notices)])
	var licenses: Dictionary = Engine.get_license_info()
	var absent: PackedStringArray = []
	for license_name: Variant in licenses.keys():
		if not text.contains(str(license_name)) or not text.contains(str(licenses[license_name])):
			absent.append(str(license_name))
	_check(absent.is_empty() and not licenses.is_empty(), "the page shows every third-party license text inside Godot (%d)%s" % [licenses.size(),
		"" if absent.is_empty() else ", not: %s" % ", ".join(absent)])

	await _check_scrolling(viewport, screen)

	_closed_count = 0
	_mouse(viewport, back.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	_check(_closed_count == 1, "a click on Back leaves the screen")
	_key(viewport, KEY_ENTER)
	_check(_closed_count == 2, "Enter on Back leaves the screen")
	_key(viewport, KEY_ESCAPE)
	_check(_closed_count == 3, "Esc leaves the screen")
	var constants: Dictionary = (screen.get_script() as GDScript).get_script_constant_map()
	var menu_scene: String = str(constants.get("MENU_SCENE", ""))
	_check(menu_scene == str(ProjectSettings.get_setting("application/run/main_scene")),
		"leaving opens the main menu the game starts on (%s)" % menu_scene)
	viewport.queue_free()
	await process_frame


## Rule 4: each scroll key and the mouse wheel move the page.
func _check_scrolling(viewport: SubViewport, screen: Control) -> void:
	var scroll: ScrollContainer = screen.get_node(^"Margin/Rows/Scroll") as ScrollContainer
	var bar: VScrollBar = scroll.get_v_scroll_bar()
	_check(bar.max_value > bar.page * 2.0, "the page is longer than the window, so it scrolls (%d px in a %d px view)" % [bar.max_value, bar.page])
	var bottom: int = roundi(bar.max_value - bar.page)
	scroll.scroll_vertical = 0
	_key(viewport, KEY_DOWN)
	var after_arrow: int = scroll.scroll_vertical
	_check(after_arrow > 0, "the Down arrow scrolls down (%d px)" % after_arrow)
	_key(viewport, KEY_UP)
	_check(scroll.scroll_vertical == 0, "the Up arrow scrolls back up")
	_key(viewport, KEY_PAGEDOWN)
	var after_page: int = scroll.scroll_vertical
	_check(after_page > after_arrow, "Page Down scrolls further than an arrow (%d px)" % after_page)
	_key(viewport, KEY_PAGEUP)
	_check(scroll.scroll_vertical == 0, "Page Up scrolls back up")
	_key(viewport, KEY_END)
	_check(absi(scroll.scroll_vertical - bottom) <= 1, "End goes to the bottom (%d of %d px)" % [scroll.scroll_vertical, bottom])
	_key(viewport, KEY_HOME)
	_check(scroll.scroll_vertical == 0, "Home goes back to the top")
	var middle: Vector2 = scroll.get_global_rect().get_center()
	_mouse(viewport, middle, MOUSE_BUTTON_WHEEL_DOWN)
	await process_frame
	var after_wheel: int = scroll.scroll_vertical
	_check(after_wheel > 0, "the mouse wheel over the page scrolls down (%d px)" % after_wheel)
	_mouse(viewport, middle, MOUSE_BUTTON_WHEEL_UP)
	await process_frame
	_check(scroll.scroll_vertical < after_wheel, "the mouse wheel scrolls back up")


## Rules 5 and 6 at every UI scale, for the screen and for the main menu with Credits.
func _check_layout() -> void:
	var settings: Node = root.get_node(^"/root/Settings")
	var base: Rect2 = Rect2(Vector2.ZERO, Vector2(BASE_SIZE))
	for scale: float in settings.SCALES:
		settings.ui_scale = scale
		var percent: int = roundi(scale * 100.0)
		var viewport: SubViewport = _viewport()
		var screen: Control = _screen()
		viewport.add_child(screen)
		await _laid_out(screen)
		var outside: PackedStringArray = []
		for path: NodePath in [^"Margin/Rows/Title", ^"Margin/Rows/Scroll", ^"Margin/Rows/Hint", ^"Margin/Rows/BackButton"]:
			var control: Control = screen.get_node(path) as Control
			if not base.encloses(control.get_global_rect()):
				outside.append("%s %s" % [control.name, control.get_global_rect()])
		_check(outside.is_empty(), "the credits screen fits the base area at UI scale %d%%%s" % [percent,
			"" if outside.is_empty() else " (outside: %s)" % ", ".join(outside)])
		var scroll: ScrollContainer = screen.get_node(^"Margin/Rows/Scroll") as ScrollContainer
		var lane: Rect2 = scroll.get_global_rect()
		var past: PackedStringArray = []
		for node: Node in scroll.get_node(^"Page").get_children():
			var rect: Rect2 = (node as Control).get_global_rect()
			if rect.position.x < lane.position.x - 0.5 or rect.end.x > lane.end.x + 0.5:
				past.append("%s %s" % [node.name, rect])
		_check(past.is_empty() and not scroll.get_h_scroll_bar().visible, "no credits text runs past the page's sides at %d%%%s" % [percent,
			"" if past.is_empty() else " (past: %s)" % ", ".join(past)])
		var fonts: PackedStringArray = _font_problems(screen)
		_check(fonts.is_empty(), "credits text is %d px or more and sized by the theme at %d%%%s" % [MIN_FONT_PX, percent,
			"" if fonts.is_empty() else " (%s)" % _first_few(fonts)])
		viewport.queue_free()
		await process_frame

		viewport = _viewport()
		var menu: Control = _menu()
		viewport.add_child(menu)
		await process_frame
		await process_frame
		outside = []
		var small: PackedStringArray = []
		for node: Node in menu.get_node(^"Center/Menu").get_children():
			var control: Control = node as Control
			if control == null or not control.is_visible_in_tree():
				continue
			if not base.encloses(control.get_global_rect()):
				outside.append("%s %s" % [control.name, control.get_global_rect()])
			if (control is Button or control is Label) and control.get_theme_font_size(&"font_size") < MIN_FONT_PX:
				small.append(control.name)
		_check(outside.is_empty() and small.is_empty(), "the main menu with Credits fits the base area at %d%%, text %d px or more%s" % [percent, MIN_FONT_PX,
			"" if outside.is_empty() and small.is_empty() else " (outside: %s; small: %s)" % [", ".join(outside), ", ".join(small)]])
		viewport.queue_free()
		await process_frame
	settings.ui_scale = 1.0


## The texts on screen under MIN_FONT_PX, or with a font size of their own.
func _font_problems(screen: Control) -> PackedStringArray:
	var problems: PackedStringArray = []
	for node: Node in screen.find_children("*", "Control", true, false):
		var size_name: StringName = &""
		if node is RichTextLabel:
			size_name = &"normal_font_size"
		elif node is Label or node is Button:
			size_name = &"font_size"
		else:
			continue
		var control: Control = node as Control
		var px: int = control.get_theme_font_size(size_name)
		if px < MIN_FONT_PX:
			problems.append("%s is %d px" % [control.name, px])
		if control.has_theme_font_size_override(size_name):
			problems.append("%s sets its own size" % control.name)
	return problems


## The first five problems, then how many more, so a failure stays readable.
func _first_few(problems: PackedStringArray) -> String:
	var shown: String = ", ".join(problems.slice(0, 5))
	if problems.size() > 5:
		shown += " and %d more" % (problems.size() - 5)
	return shown


## Waits until every part is on the page, Godot's long texts finished their background
## layout and the page stopped growing. False when that took more than MAX_LAYOUT_SEC.
func _laid_out(screen: Control) -> bool:
	var page: Control = screen.get_node(^"Margin/Rows/Scroll/Page") as Control
	var last_height: float = -1.0
	var still_frames: int = 0
	var give_up_msec: int = Time.get_ticks_msec() + roundi(MAX_LAYOUT_SEC * 1000.0)
	while Time.get_ticks_msec() < give_up_msec:
		await process_frame
		var busy: bool = not bool(screen.call(&"is_built"))
		if not busy:
			for node: Node in screen.find_children("*", "RichTextLabel", true, false):
				if not (node as RichTextLabel).is_finished():
					busy = true
					break
		if busy or not is_equal_approx(page.size.y, last_height):
			still_frames = 0
		else:
			still_frames += 1
			if still_frames >= 3:
				return true
		last_height = page.size.y
	return false


## Every text on the page, one block after the other.
func _page_text(screen: Control) -> String:
	var parts: PackedStringArray = []
	for node: Node in screen.get_node(^"Margin/Rows/Scroll/Page").get_children():
		if node is Label:
			parts.append((node as Label).text)
		elif node is RichTextLabel:
			parts.append((node as RichTextLabel).text)
	return "\n".join(parts)


## A viewport the size of the base area (a headless window ignores its own size).
func _viewport() -> SubViewport:
	var viewport: SubViewport = SubViewport.new()
	viewport.size = BASE_SIZE
	root.add_child(viewport)
	return viewport


## A credits screen that only reports Back (it stays in the scene).
func _screen() -> Control:
	var screen: Control = (load(SCREEN_PATH) as PackedScene).instantiate()
	screen.set(&"open_menu_on_back", false)
	screen.connect(&"closed", _on_closed)
	return screen


## A main menu started with the test profile (a debug build), so it opens on the menu
## and never reads the real profile.json.
func _menu() -> Control:
	var menu: Control = (load(MENU_PATH) as PackedScene).instantiate()
	menu.set(&"debug_build", true)
	menu.set(&"launch_args", PackedStringArray(["--profile=" + TEST_PROFILE]))
	menu.set(&"default_profile_path", TEST_PROFILE)
	return menu


## Counts each time a test screen reported Back.
func _on_closed() -> void:
	_closed_count += 1


## A key press and release, sent to viewport the way the window sends them.
func _key(viewport: SubViewport, key: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		viewport.push_input(event, true)


## A mouse button press and release at a point of viewport.
func _mouse(viewport: SubViewport, at: Vector2, button: MouseButton) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = button
		event.pressed = pressed
		event.position = at
		event.global_position = at
		event.factor = 1.0
		if pressed and button == MOUSE_BUTTON_LEFT:
			event.button_mask = MOUSE_BUTTON_MASK_LEFT
		viewport.push_input(event, true)


## Removes every file this test wrote.
func _clean() -> void:
	var dir: DirAccess = DirAccess.open("user://")
	if dir == null:
		return
	for file: String in dir.get_files():
		if file.begins_with("test_credits"):
			dir.remove(file)
