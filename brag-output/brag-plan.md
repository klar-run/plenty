# Headroom: app-opening intro

**What it is:** a logo sting that plays when Headroom opens (SwiftUI, `IntroView.swift`), and the
same animation as a 3.2 s video.
**Angle:** the brand idea as one physical gesture. A level line slashes open, the lit half of the
H pours down from it (what you use), the headroom shoots up above it (what you keep free), and the
wordmark rises into place.
**Tone:** polished, fast, physical. Springs with natural overshoot, overlapping actions, light
that reacts to impact. No linear fades, no dead time.
**Format:** 1920×1080, 60 fps, 3.2 s. Music from Suno (`suno-prompt.md`), 120 BPM, main hit at 0.5 s.

## One source of truth

The video is rendered by the app itself: `HEADROOM_EXPORT_INTRO=<folder>` (debug build) writes
PNG frames from `IntroFrame.draw`, the same code the app plays. `work/render.swift` is the first,
retired version.

## Visual identity (from the project)

- Base `#0B0814`, glow violet `#8B5CFF`
- Lit gradient `#FF7AD9` → `#8B5CFF`, starting white-hot and cooling
- Headroom lavender `#A98BFF` at 27%
- Mark geometry: `HeadroomMarkShape` (stems 0.24, level 0.50)
- Type: Hubot Sans Expanded Bold (wordmark), Medium (tagline)

## Storyboard

| Time | Event | Motion |
|---|---|---|
| 0.00–0.22 | Level line opens from the centre, flares on its ends | expo-out |
| 0.15 | Lit half drops from the line, white-hot | spring, 0.42 s, damping 0.55 (≈12% overshoot) |
| 0.50 | Impact: soft light ripple, glow pulse | expo-out ripple, 0.6 s |
| 0.42 / 0.47 | Headroom blocks shoot up, left then right, as LED segments | spring, 0.36 s, damping 0.6 |
| 0.66–0.91 | Segments fuse into solid blocks | expo-out |
| 0.00–0.90 | Camera eases in from 114% | spring, 0.85 s, damping 0.92 |
| 0.72–1.12 | Light glint sweeps across the lit half | in-out cubic |
| 1.00 | Mark glides left and shrinks | spring, 0.55 s, damping 0.86 |
| 1.06–1.80 | Letters rise out of a slot, 35 ms apart | expo-out, 0.5 s each |
| 1.45–2.00 | Tagline settles as tracking tightens | expo-out |
| 2.70 | App: intro fades into the window (video holds to 3.2) | ease-in-out, 0.45 s |
