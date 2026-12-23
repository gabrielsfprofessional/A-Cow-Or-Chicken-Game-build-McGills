# game/ui

Owner: John

Menus, HUD, lobby, hero select, results, leaderboard. Cards: T10, T16, T17, T24, T28, A11.

Only the owner's cards change this folder. See CLAUDE.md, "Folders and owners".

## Main menu and the first launch (card T11)

`main_menu.tscn` opens `Your profile` first when there is no readable profile, except on
`--server`, `--bot` and `--join` launches.

- A debug window started with `-- --profile=<file>` checks and shows that file (the one
  joining uses, `Net.PROFILE_FLAG`), so a good file opens on the menu with
  `Playing as <its name>`. A file that is missing or unreadable falls back to the player's
  own profile. Joining with that flag still reads the missing file, so it joins as a guest,
  and the name on the menu isn't the one others see (debug builds only). A release build
  ignores the flag.
- The Profile button still edits the player's own `user://profile.json`, never the
  `--profile` file.
- The Practice Range button (`PracticeButton`) is hidden until T20 wires it. It stays in
  the scene: to bring it back, turn `visible` on again in `main_menu.tscn`.
- Test: `game/ui/tools/test_main_menu.gd` (smoke runs it; by hand, point `APPDATA` at a
  temp folder).

## Credits screen (part of card T29)

Credits on the main menu (between Settings and Quit) opens `credits_screen.tscn`, one page
that scrolls:

- **Made by**: first names and roles, copied from `docs/team/*.md`.
- **Art and sound**: every row of `CREDITS.md` (asset, author, license, link).
- **Godot Engine**: Godot's license text, the copyright notices of the parts inside the
  engine and their license texts, read from the engine when the screen opens
  (`Engine.get_license_text()`, `get_copyright_info()`, `get_license_info()`), the same
  source `tools/write_licenses.gd` uses for LICENSES.txt, so it always matches the build.
- `CREDITS.md` and `docs/` are not inside the exported game, so the first two parts come
  from `game/ui/data/credits.tres` (`CreditsData`, set on the screen's `credits`). When a
  CREDITS.md row or a team card changes, change that file too: the test fails until they
  match.
- Godot's long texts are laid out in the background (`RichTextLabel.threaded`) and its
  19 third-party licenses join the page one per frame, so the screen opens at once
  (`is_built()` says when all are on). Their text style is the theme's `FinePrint`
  (22 px); the rest uses the theme's sizes, and nothing on the screen sets a size of
  its own.
- Back or Esc returns to the main menu; Back has the focus, so Enter works too. The mouse
  wheel, the arrow keys, Page Up/Down and Home/End scroll. How far an arrow and a page go
  is `arrow_step_pages` and `page_step_pages` on the screen.
- The menu loads the screen only when Credits is clicked, so a server or bot run loads
  none of it.
- Test: `game/ui/tools/test_credits.gd` (smoke runs it; by hand, point `APPDATA` at a
  temp folder).

## Hero select (card T16)

Play on the main menu opens `hero_select.tscn`, then the Join screen, which calls
`Net.play()`. Back or Esc returns to the menu.

- One card per hero in `game/heroes/data/roster.tres`, in roster order, so the card's
  position is the roster slot the world spawns. Each card shows the hero's name, role,
  Q ability name and default weapon name, all read from the data (`HeroRoster.at()`).
  Nothing is listed by hand and Gabe's files are only read.
- Arrows and Tab move, Enter or a click picks, Esc goes back. The picked card uses the
  theme's `HeroCard` style (mint border), never a team color.
- A pick sets `Net.chosen_hero_index` (the roster slot) and saves `last_hero`, the hero's
  file name (for example `mage`), in `user://settings.json` through `Settings`. The key
  is optional, so the file's version stays 1. A missing or unknown value starts on the
  first hero. A failed join comes back to the Join screen with the pick kept.
- It logs one line per pick: `[UI] hero picked: <file> (slot <n>)`.
- `--server`, `--join` and `--bot` launches never open it; they use `--hero`.
- Test: `game/ui/tools/test_hero_select.gd` (smoke runs it; by hand, point `APPDATA`
  at a temp folder).

## HUD: team scores, clock and winner banner (card T17, part 2)

The HUD (`hud.tscn`, built by the `Overlay` autoload) also shows the match, from the
`Events` signals only (`game/core/events.gd`, README "Seams for week 3" in game/net):

- Top centre: `Blue n`, the clock as `mm:ss` (1200 is `20:00`), `Orange n`, and under them
  `You are on <team>`. Nothing shows until the first match event arrives, so the test
  world (no teams) looks the same as before.
- `team_assigned` counts for your own peer id only and is followed at any time, so a
  balance switch moves you to the other team on screen. Overlay hands the Hud your peer
  id (`set_own_peer()`); the Hud keeps every peer's team, so a team that arrives before
  your id is known still shows.
- A banner (`Blue wins!`, `Orange wins!` or `Draw` for -1) shows from `match_ended` until
  `match_started`. There is no "first to <n>": no signal carries the limit.
- Everything clears when you are not a client any more (`clear_match()`), so the next
  match starts from zero.
- The Hud keeps the last value of each event, and Overlay calls `listen()` when it is
  built (not on a headless run), before this client is ready. The late-join replay is
  therefore never missed, even while the HUD is still hidden.
- Team colors (`blue_color`, `orange_color`) are `@export` values on the Hud. They color
  the score names, `You are on ...` and the banner only, never a hero.
- Text sizes come from `main_theme.tres`: the HUD's text is the theme's default size
  (28 px at 1080p) and the banner is its `BannerLabel` (56 px). No HUD label sets a size
  of its own; the UI scale setting grows them all.
- On a headless run (the server, test bots) `Overlay` builds no HUD and no hit feedback
  and does no work each frame. The layer they draw on is `Overlay.HUD_LAYER`.
- The HUD does not show in an offline F6 run of a map or the practice range: `Net` is not
  a client there. T20 part 2 decides whether it should.
- Names stay on each hero's own label (#86); the HUD adds no name tags.
- Test: `game/ui/tools/test_hud.gd` (smoke runs it; by hand, point `APPDATA` at a temp
  folder). Preview without a server: F6 on `hud_preview.tscn`; B / O add Blue / Orange
  points, X switches your team, W shows the banner.

## Hit feedback (card T25)

`HitFeedback` (`hit_feedback.gd`, built by the `Overlay` autoload) listens to
`Events.hero_damaged` and `Events.hero_eliminated` and decides nothing.

- A hit shows its damage number and plays the hit sound. A hit on you flashes the screen
  edge; a hit on anyone else shows a puff at the hit. An amount of 0 (spawn protection)
  shows and plays nothing.
- An elimination shows a bigger puff at the hero (`eliminated_puff_scale`) and plays the
  elimination sound, lower than its file (`eliminated_pitch`) so it stands out from a hit.
  It takes over the voice of the killing hit's sound (`eliminated_replaces_hit_sec`), and
  is never dropped: with every voice busy it takes the oldest one. A hit sound is dropped
  when every voice is busy.
- The puff's look is the `puff_*` `@export` values (count, size, life, speed, fade).
- Sounds fade with distance from the middle of your screen (`silent_beyond_screens`). A
  headless run picks voices the same way but never starts a sound.
- A number ages at most `MAX_NUMBER_STEP_SEC` (0.1 s) in one frame, so one long frame
  right after a hit cannot hide it before it was drawn.
- Debug builds only: `-- --hit-shots=<folder>` saves a picture of the window 150 ms after
  a puff starts on screen (`hit_<n>_peer<id>.png`, `eliminated_<n>_peer<id>.png`), and
  after a hit of 0 (`absorbed_<n>_peer<id>.png`, which must show nothing at the hit), at
  most 3 of each. The picture is taken right after the next drawn frame, so it is never a
  stale one. It logs `[UI] hit shot saved: <file>` with how many numbers and puffs were
  going and the longest frame while the picture waited. It is for scripted checks.
- Test: `game/ui/tools/test_hit_feedback.gd` (smoke runs it; by hand, point `APPDATA` at a
  temp folder). Preview without a server: `hit_feedback_preview.tscn`, keys on screen.

## Ability sounds (card T32)

`AbilitySounds` (`ability_sounds.gd`, built by the `Overlay` autoload) listens to
`Events.ability_used`, which fires on every peer, and decides nothing.

- A Q use by any hero plays that ability's sound at the hero (`Heroes/<peer id>` in the
  current world). A hero that is not in the world plays nothing.
- Which sound each ability plays is `game/ui/data/ability_sounds.tres` (`AbilitySoundSet`),
  changed in the Inspector: `sounds` maps the ability's file name in `game/heroes/data`
  (without `.tres`, for example `blink`) to a file in `audio/ability`. Volume, pitch
  spread, voices and the silent distance are in the same file.
- The voice rules are HitFeedback's: a fixed pool (`max_voices`), quieter with distance
  from the middle of your screen (`silent_beyond_screens`), one more sound than voices is
  dropped, and a headless run picks a voice the same way but never starts a sound.
- Weapon shots have no sound yet: other players' shots have no Events signal (ask Gabe).
- Test: `game/ui/tools/test_ability_sounds.gd` (smoke runs it; by hand, point `APPDATA` at
  a temp folder). It fails when a hero on the roster has no ability sound.
