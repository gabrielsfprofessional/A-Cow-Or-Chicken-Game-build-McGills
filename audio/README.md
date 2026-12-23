# audio

Owner: John

Sound effects and music, CC0 only. Log every source in CREDITS.md. Cards: T25, T32.

Only the owner's cards change this folder. See CLAUDE.md, "Folders and owners".

## Buses (`default_bus_layout.tres`)

- Master, with Music and SFX feeding it. The Settings sliders set each bus's volume.
- Master ends in a hard limiter (`AudioEffectHardLimiter`, Godot's default ceiling of
  -0.3 dB), so sounds played above 0 dB (some ability sounds, #125) or many sounds at
  once never crackle. `game/ui/tools/test_ability_sounds.gd` fails without it.
