# Headroom: Brand

## Name

**Headroom**: the free space you keep above what you use. In audio, headroom is the margin
that keeps a signal from distorting. For a Mac, it's the free disk, free memory, and spare CPU
that keep it from slowing down. The name describes the outcome, not the act of "cleaning", and it
doesn't promise speed it can't deliver.

> Working name. Check for trademarks before any public release. "Headroom" is used by other
> products in unrelated categories.

**Tagline:** *Space and speed, measured.*

## Voice

| Do | Don't |
|---|---|
| State what was measured: "12.4 GB available" | Scores, percentages of "health", "junk" counts |
| Say when nothing is wrong: "Nothing is slowing this Mac down" | Create urgency: "Your Mac is at risk!" |
| Name the cost: "Pages load slower until the cache refills" | Hide trade-offs |
| Plain words: "background items", "settings files" | Jargon or fear words: "infections", "garbage", "boost" |
| Short sentences, sentence case | Exclamation marks, ALL CAPS, emoji |

## Visual identity

The look comes from the name. In audio, headroom is the space between the signal and the
ceiling where it starts to distort. Headroom draws every measurement as a **segmented level
meter**: lit segments are what's used, dark segments are the headroom you keep free. The UI is
custom rather than stock macOS, but every meter shows a real measurement, never a score.

| Token | Value | Use |
|---|---|---|
| Night | `#0B0D13` | Dark base. Page colours are mixed into it, never laid over system grey |
| Paper | `#F7F8FB` | Light base |
| Signal | `#6CF7DB` → `#10AE9C` | The mark's lit half, the icon |
| Headroom Teal | `#0F8F80` | Tint, primary actions |
| Page hues | `Palette` in `DesignSystem.swift` | One pair per section (Overview cyan/blue, Memory violet/magenta, …) |
| Status | Green, amber, red | Severity only, never decoration |

**Typography:** SF Pro *Expanded* (bold/semibold) for measured readouts and the wordmark, like
the legend on a hardware meter. SF Pro for everything else, in sentence case. Numbers use
`monospacedDigit()` so values don't jitter when they update.

**Logo:** an H built from two level meters. The lower half is lit, with the crossbar at the
level: what you use. The upper half is unlit, tinted teal like a dark LED: the headroom.
`scripts/make-icon.swift` draws the app icon and, with a second argument, the brand files in
`Resources/Brand/` (`mark.svg`, `logo-on-dark.png`, `logo-on-light.png`, `app-icon.png`,
`brand-sheet.png`). The same geometry is `HeadroomMarkShape` in `Meters.swift`.

    swift scripts/make-icon.swift build/icon-1024.png Resources/Brand
