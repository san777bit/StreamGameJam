"""voice_raw/<id>.mp3 (fal / ElevenLabs output) -> assets/audio/voice/<id>.mp3 for the game.

python -I tools/voice_process.py
Mono, 44.1 kHz, 48 kbit/s, leading/trailing silence trimmed, loudness -18 LUFS (one pass), so all
four voices sit at the same level. Skips files that are already up to date.
"""
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "voice_raw")
DST = os.path.join(ROOT, "assets", "audio", "voice")
FILTER = (
    "silenceremove=start_periods=1:start_threshold=-50dB:start_silence=0.05,"
    "areverse,silenceremove=start_periods=1:start_threshold=-50dB:start_silence=0.12,areverse,"
    "loudnorm=I=-18:TP=-1.5:LRA=11"
)


def main() -> int:
    os.makedirs(DST, exist_ok=True)
    done = 0
    failed = []
    for f in sorted(os.listdir(SRC)):
        if not f.endswith(".mp3"):
            continue
        src = os.path.join(SRC, f)
        dst = os.path.join(DST, f)
        if os.path.exists(dst) and os.path.getmtime(dst) >= os.path.getmtime(src):
            continue
        r = subprocess.run(
            ["ffmpeg", "-y", "-loglevel", "error", "-i", src, "-af", FILTER, "-ac", "1", "-ar", "44100", "-b:a", "48k", dst],
            capture_output=True, text=True,
        )
        if r.returncode != 0:
            failed.append(f)
        else:
            done += 1
    print("processed", done, "failed", failed)
    return 0 if not failed else 1


if __name__ == "__main__":
    sys.exit(main())
