#!/usr/bin/env bash
# Подготовка озвучки: прислать mp3 → нормализовать громкость под соцсети (−16 LUFS, пик −1.5 dBTP)
# и положить в public/audio/vo.mp3. Печатает длительность и паузы — для сверки с таймингами дубля B.
set -euo pipefail
src="$1"
cd "$(dirname "$0")/.."
ffmpeg -v error -y -i "$src" -af "loudnorm=I=-16:TP=-1.5:LRA=11" -ar 44100 -ac 1 -b:a 192k public/audio/vo.mp3
echo "duration: $(ffprobe -v error -show_entries format=duration -of csv=p=0 public/audio/vo.mp3)"
ffmpeg -hide_banner -i public/audio/vo.mp3 -af "silencedetect=noise=-36dB:d=0.18" -f null - 2>&1 | grep -E "silence_(start|end)" | sed 's/.*\] //'
