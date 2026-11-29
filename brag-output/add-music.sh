#!/bin/bash
# Adds a Suno track to the Headroom intro.
# Usage: ./add-music.sh <track.mp3|wav> [time of the main hit in the track, seconds]
# The track's main hit is lined up with the impact at 0.5 s in the video (the H landing).
set -euo pipefail
cd "$(dirname "$0")"

TRACK="${1:?usage: ./add-music.sh <track> [hit-time-seconds]}"
HIT="${2:-0.5}"
VIDEO_HIT=0.5
DURATION=3.2

# Where to start reading the track so its hit lands at 0.5 s in the video.
START=$(echo "$HIT - $VIDEO_HIT" | bc -l)
PAD=0
if (( $(echo "$START < 0" | bc -l) )); then
  # The hit comes earlier in the track than in the video: delay the track instead.
  PAD=$(echo "-1000 * $START" | bc -l | cut -d. -f1)
  START=0
fi

ffmpeg -y -loglevel error -i brag.mp4 -ss "$START" -i "$TRACK" \
  -filter_complex "[1:a]adelay=${PAD}|${PAD},atrim=0:${DURATION},afade=t=in:st=0:d=0.02,afade=t=out:st=2.5:d=0.7,loudnorm=I=-16:TP=-1.5:LRA=11[a]" \
  -map 0:v -map "[a]" -c:v copy -c:a aac -b:a 256k -t "$DURATION" -movflags +faststart brag-with-music.mp4

echo "Wrote $(pwd)/brag-with-music.mp4"

# The same 3.2 s of audio for the in-app intro (IntroView plays Resources/Sounds/intro.m4a).
mkdir -p ../Resources/Sounds
ffmpeg -y -loglevel error -i brag-with-music.mp4 -vn -c:a copy ../Resources/Sounds/intro.m4a
echo "Wrote $(cd ../Resources/Sounds && pwd)/intro.m4a (rebuild the app to include it)"
