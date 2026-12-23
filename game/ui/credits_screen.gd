extends Control
## Credits screen (part of card T29). Owner: John (game/ui).
## One page that scrolls: who made the game, every asset in CREDITS.md, then Godot's
## license text, the copyright notices of the parts inside the engine and their license
## texts. The first two come from `credits` (game/ui/data/credits.tres), because
## CREDITS.md and docs/ are not inside the exported game. Godot's part is read from the
## engine when the screen opens, the same source tools/write_licenses.gd uses for
## LICENSES.txt, so it always matches the build.
## Godot's long texts are laid out in the background (RichTextLabel.threaded), and its
## third-party licenses join the page one per frame, so opening the screen never stalls.
## Back or Esc returns to the main menu. The mouse wheel, the arrow keys, Page Up/Down
## and Home/End scroll the page.

## Back or Esc was pressed. The screen then opens the main menu, unless a test stops it.
signal closed

const MENU_SCENE: String = "res://game/ui/main_menu.tscn"
const GODOT_LICENSE_URL: String = "https://godotengine.org/license"
## Theme styles (main_theme.tres): section headings, and Godot's long texts.
const HEADING: StringName = &"SubHeadingLabel"
const FINE_PRINT: StringName = &"FinePrint"

## The team and asset rows. The scene sets it to game/ui/data/credits.tres.
@export var credits: CreditsData
## How far one arrow key scrolls, as a share of the visible page.
@export_range(0.05, 1.0, 0.05) var arrow_step_pages: float = 0.15
## How far Page Up and Page Down scroll, as a share of the visible page. Under 1, so the
## last lines of the old page stay in view.
@export_range(0.25, 1.0, 0.05) var page_step_pages: float = 0.9
## Tests turn this off so Back does not leave the scene.
@export var open_menu_on_back: bool = true

## Godot's third-party licenses still to add to the page, as [name, text], in name order.
var _pending_licenses: Array[PackedStringArray] = []

@onready var _scroll: ScrollContainer = $Margin/Rows/Scroll
@onready var _page: VBoxContainer = $Margin/Rows/Scroll/Page
@onready var _back: Button = $Margin/Rows/BackButton


## Builds the page and gives Back the focus, so Enter works at once.
func _ready() -> void:
	_back.pressed.connect(_on_back_pressed)
	_build_page()
	_back.grab_focus()


## Adds one of Godot's third-party licenses per frame until all are on the page.
func _process(_delta: float) -> void:
	if _pending_licenses.is_empty():
		set_process(false)
		return
	var next: PackedStringArray = _pending_licenses.pop_front()
	_add_label(next[0])
	_add_fine_print(next[1])


## True once every part is on the page (Godot's long texts may still be laid out).
func is_built() -> bool:
	return _pending_licenses.is_empty()


## Esc goes back; the scroll keys move the page. Focus never leaves Back (nothing else on
## the screen takes it), so the arrow keys always reach this.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_on_back_pressed()
	elif _scroll_by_key(event):
		get_viewport().set_input_as_handled()


## Scrolls the page for the arrow keys, Page Up/Down and Home/End. True when event was one
## of them. The scroll bar keeps the page between its top and its bottom.
func _scroll_by_key(event: InputEvent) -> bool:
	var bar: VScrollBar = _scroll.get_v_scroll_bar()
	var value: float = bar.value
	if event.is_action_pressed(&"ui_down", true):
		value += bar.page * arrow_step_pages
	elif event.is_action_pressed(&"ui_up", true):
		value -= bar.page * arrow_step_pages
	elif event.is_action_pressed(&"ui_page_down", true):
		value += bar.page * page_step_pages
	elif event.is_action_pressed(&"ui_page_up", true):
		value -= bar.page * page_step_pages
	elif event.is_action_pressed(&"ui_end"):
		value = bar.max_value
	elif event.is_action_pressed(&"ui_home"):
		value = bar.min_value
	else:
		return false
	_scroll.scroll_vertical = roundi(value)
	return true


## Fills the page: the team and the assets from `credits`, then Godot's part. The
## third-party licenses are queued for _process().
func _build_page() -> void:
	if credits == null:
		push_warning("[UI] credits screen: no credits file, so only Godot's part shows")
	else:
		_add_label("Made by", HEADING)
		for row: PackedStringArray in credits.team_rows:
			_add_label(CreditsData.team_text(row))
		_add_label("Art and sound", HEADING)
		for row: PackedStringArray in credits.asset_rows:
			_add_label(CreditsData.asset_text(row))
	_add_label("Godot Engine", HEADING)
	_add_label(godot_intro())
	_add_fine_print(Engine.get_license_text())
	_add_label("Copyright notices of the parts inside Godot", HEADING)
	_add_fine_print(copyright_text())
	_add_label("Third-party licenses inside Godot", HEADING)
	var licenses: Dictionary = Engine.get_license_info()
	var names: Array = licenses.keys()
	names.sort()
	for license_name: Variant in names:
		_pending_licenses.append(PackedStringArray([str(license_name), str(licenses[license_name])]))
	set_process(not _pending_licenses.is_empty())


## A label on the page, wrapped to the page's width, in a theme style (default text if none).
func _add_label(text: String, style: StringName = &"") -> Label:
	var label: Label = Label.new()
	label.text = text
	label.theme_type_variation = style
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.focus_mode = Control.FOCUS_NONE
	_page.add_child(label)
	return label


## A long text on the page in the theme's FinePrint style, laid out in the background.
## The text is set after it joins the page; set before, it would be laid out twice. It
## ignores the mouse, so the wheel over it scrolls the page.
func _add_fine_print(text: String) -> RichTextLabel:
	var block: RichTextLabel = RichTextLabel.new()
	block.theme_type_variation = FINE_PRINT
	block.bbcode_enabled = false
	block.fit_content = true
	block.scroll_active = false
	block.threaded = true
	block.focus_mode = Control.FOCUS_NONE
	block.mouse_filter = Control.MOUSE_FILTER_IGNORE
	block.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page.add_child(block)
	block.text = text
	return block


## The line above Godot's license: the game's name, the engine version it is made with
## and where Godot's license lives.
static func godot_intro() -> String:
	var game_name: String = str(ProjectSettings.get_setting("application/config/name", ""))
	var info: Dictionary = Engine.get_version_info()
	var version: String = "%d.%d.%d" % [int(info.get("major", 0)), int(info.get("minor", 0)), int(info.get("patch", 0))]
	return "%s is made with the Godot Engine %s. Godot's license: %s" % [game_name, version, GODOT_LICENSE_URL]


## The copyright notices of the parts inside the engine, listed the way LICENSES.txt
## lists them: each part's name, then its files, copyright holders and license.
static func copyright_text() -> String:
	var lines: PackedStringArray = []
	for component: Variant in Engine.get_copyright_info():
		if not component is Dictionary:
			continue
		var entry: Dictionary = component
		if not lines.is_empty():
			lines.append("")
		lines.append(str(entry.get("name", "")))
		var parts: Variant = entry.get("parts", [])
		if not parts is Array:
			continue
		for part: Variant in parts:
			if not part is Dictionary:
				continue
			var details: Dictionary = part
			var files: Variant = details.get("files", [])
			if files is Array:
				lines.append("Files: %s" % ", ".join(PackedStringArray(files)))
			var holders: Variant = details.get("copyright", [])
			if holders is Array:
				for holder: Variant in holders:
					lines.append("Copyright: %s" % str(holder))
			lines.append("License: %s" % str(details.get("license", "")))
	return "\n".join(lines)


## Back or Esc: says so, then opens the main menu (unless a test turned that off).
func _on_back_pressed() -> void:
	closed.emit()
	if open_menu_on_back:
		get_tree().change_scene_to_file(MENU_SCENE)
