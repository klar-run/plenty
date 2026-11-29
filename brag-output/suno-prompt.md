# Suno prompt: Headroom intro sting

Use **Custom** mode with **Instrumental** on. Paste each block into its field.

## Style of Music

```
cinematic tech logo sting, instrumental, 120 BPM, D minor, fast reversed riser into one deep sub bass impact, crisp transient, glassy pluck arpeggio after the hit, airy shimmer, bright resolve chord, clean reverb tail, minimal, premium, modern, Apple keynote style, polished mix, no vocals
```

## Exclude Styles

```
vocals, choir, lyrics, guitar, dubstep, EDM drop, trap hi-hats, lo-fi, vinyl noise, comedy, horror, long intro
```

## Lyrics (structure only, no words)

```
[Instrumental]
[Intro: very short reversed whoosh riser, half a second]
[Hit: one deep sub bass impact with a bright transient]
[Shimmer: fast glassy pluck arpeggio rising]
[Resolve: warm major chord, sustained]
[Outro: clean reverb tail, fade]
[End]
```

## Settings

- Model: the newest available (v4.5 or later follows BPM and structure tags best)
- Style influence high, weirdness low. You want obedient, not surprising.
- Generate 4–6 takes. Pick the one whose **first strong hit** is clean and comes early, with a
  quiet, short tail.

## What the picture does (so you can judge a take)

120 BPM, one beat = 0.5 s. The intro is 3.2 s.

| Time | On screen | Ideal sound |
|---|---|---|
| 0.00–0.22 | Level line slashes open from the centre | Reversed riser / whoosh |
| **0.50** | **The H lands, light ripple** | **The main hit** |
| 0.42–0.80 | Headroom blocks cascade up | Pluck arpeggio, fast |
| 0.72–1.10 | Light glints across the H | Shimmer |
| 1.00–1.50 | Logo glides, letters rise one by one | Resolve chord |
| 1.45–2.00 | Tagline settles | Sparkle |
| 2.0–3.2 | Hold, then the app appears | Tail fades to silence |

## Add it to the app and the video

Suno makes longer tracks. Find the time of the main hit in your take (in any audio editor, or by
ear), then:

```
cd brag-output
./add-music.sh ~/Downloads/your-suno-track.mp3 <time-of-the-hit-in-the-track>
cd .. && scripts/build-app.sh
```

The script lines the hit up with the impact at 0.5 s, cuts 3.2 s, fades the tail, sets the level
to −16 LUFS, writes `brag-with-music.mp4`, and writes `Resources/Sounds/intro.m4a` for the app.
