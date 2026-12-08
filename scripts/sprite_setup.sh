#!/bin/bash
# One-time (and safe to re-run) provisioning of a Fly.io sprite for the
# weekly run. Run it on the sprite from the repo checkout:
#
#   sprite exec -s sermon-shorts -- bash -lc 'git clone https://github.com/pshouse/sermon-shorts.git; sermon-shorts/scripts/sprite_setup.sh'
#
# Then copy the secrets in from a machine that has them:
#   for f in .env church.json youtube_client_secret.json .youtube_token.json; do
#     sprite file push -s sermon-shorts "$f" "/home/sprite/sermon-shorts/$f"; done
set -euo pipefail
DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$DIR"

# OpenCV's wheel links against X/GL libraries the base image lacks. The
# sprite also ships with no fonts at all, and libass then renders captions
# and the cover title as *nothing*, silently — Arial Black (the font the ASS
# styles name) comes from the Microsoft core fonts package.
echo "ttf-mscorefonts-installer msttcorefonts/accepted-mscorefonts-eula select true" \
    | sudo debconf-set-selections
sudo apt-get -qq update
sudo DEBIAN_FRONTEND=noninteractive apt-get -qq install -y \
    libxcb1 libgl1 libglib2.0-0 fontconfig ttf-mscorefonts-installer >/dev/null
# grep without -q: -q exits at the first match, fc-list then dies of SIGPIPE
# mid-list, and pipefail reports the font as missing even though it was found.
fc-list | grep -i "arial black" >/dev/null || { echo "Arial Black did not install"; exit 1; }

[ -d .venv ] || python3 -m venv .venv
.venv/bin/pip install -q --upgrade pip
.venv/bin/pip install -q -r requirements.txt

# Pre-cache the whisper model: sprite_weekly.sh runs with HF_HUB_OFFLINE=1
# because the shared egress IP gets rate-limited by the Hugging Face Hub.
for i in $(seq 1 10); do
    .venv/bin/python -c 'from faster_whisper.utils import download_model; download_model("medium")' && break
    echo "model download failed (attempt $i), retrying in 30s"; sleep 30
done

mkdir -p "$HOME/Downloads" "$HOME/logs"
chmod +x scripts/*.sh

# The review app and its API (python -m sermon_shorts serve) on port 8080, the
# port the sprite URL routes to. Every request but sign-in needs a token,
# clip files included (served by the API with byte-range support for iOS).
API_ARGS="-lc,cd $DIR && exec .venv/bin/python -m sermon_shorts serve --host 0.0.0.0 --port 8080"
if sprite-env services list | grep '"name":"clips"' >/dev/null; then
    # Sprites set up before 0.7 ran Caddy as 'clips' in front of a localhost
    # API, serving ~/Downloads with no sign-in. Replace both.
    sprite-env services delete clips
    sprite-env services delete api
fi
sprite-env services list | grep '"name":"api"' >/dev/null || sprite-env services create api \
    --cmd /bin/bash --args "$API_ARGS" --http-port 8080 --no-stream

echo "sprite ready"
