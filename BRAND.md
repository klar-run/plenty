# Plenty: Brand

## Name

**Plenty**: as in plenty of room. It names what you're after, a Mac with space and speed to
spare, not the act of "cleaning", and it promises nothing the app can't measure. It's one
everyday word, easy to read and say in any language.

Plenty was called Headroom until version 0.2. That name was shared by several other Mac apps,
including another open-source cleaner.

**Tagline:** *Space and speed, measured.*

**By:** Qtech.ee. Free and open source under the MIT licence.

## Voice

| Do | Don't |
|---|---|
| State what was measured: "12.4 GB available" | Scores, percentages of "health", "junk" counts |
| Say when nothing is wrong: "Nothing is slowing this Mac down" | Create urgency: "Your Mac is at risk!" |
| Name the cost: "Pages load slower until the cache refills" | Hide trade-offs |
| Plain words: "background items", "settings files" | Jargon or fear words: "infections", "garbage", "boost" |
| Short sentences, sentence case | Exclamation marks, ALL CAPS, emoji |

## Logo

A **cleared meter**: two lit bars at the bottom (what you use), a short dim bar and open space
above them (the room to spare), and a four-point sparkle in that cleared space. It says the
three things Plenty is: measured, cleaned, with room to spare. It's a symbol rather than a
letter, so it also works as an app icon, a favicon and a menu-bar glyph.

- Mark on its own: `Resources/Brand/mark.svg` (the dim part uses `currentColor`)
- Lockups: `logo-on-dark.png`, `logo-on-light.png` (mark + wordmark)
- App icon: `app-icon.png`; review sheet at every size: `brand-sheet.png`

The geometry lives in one place, `PlentyMarkGeometry` in `Sources/Plenty/Views/Meters.swift`,
used by the app and the intro, and mirrored in `scripts/make-icon.swift`. To redraw every file:

    swift scripts/make-icon.swift build/icon-1024.png Resources/Brand

Give the mark clear space of at least a quarter of its width. Don't recolour the lit parts,
rotate the sparkle, add bars or outlines, or use the sparkle on its own as the logo.

## Colour

| Token | Value | Use |
|---|---|---|
| Lit | `#FF7AD9` → `#8B5CFF` | The mark's lit part, primary buttons, brand moments |
| Ghost | `#A98BFF` at 20–30% | The mark's dim part |
| Night | `#0B0D13` | Dark base. Page colours are mixed into it, never laid over system grey |
| Icon night | `#0B0814` | App icon and intro background |
| Paper | `#F7F8FB` | Light base |
| Page hues | `Palette` in `DesignSystem.swift` | One pair per section (Overview cyan/blue, Memory violet/magenta, Cleanup green, …) |
| Status | Green, amber, red | Severity only, never decoration |

## Type

**Hubot Sans Expanded** (Bold, SemiBold, Medium; SIL Open Font License, bundled in
`Resources/Fonts`) for the wordmark and measured readouts, like the legend on a hardware meter.
SF Pro for everything else, in sentence case. Numbers use `monospacedDigit()` so values don't
jitter when they update.

## Visual language

Every measurement is drawn as a **segmented level meter**: lit segments are what's used, dark
segments are the room to spare. The UI is custom rather than stock macOS, but every meter shows
a real measurement, never a score. Custom glyphs (`BrandGlyph`) are built from the same
segments.

## Motion

The intro (`IntroView.swift`) builds the mark: a line slashes open and swells into the lower bar,
the upper bar stacks on top, the dim bar slides out, the sparkle bursts into the cleared space on
the beat, and the wordmark rises into place. It's timed to 120 BPM with the main hit at 0.5 s,
and it never plays with Reduce Motion on.
