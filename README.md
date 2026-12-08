# Sermon Shorts

Turn a full church service recording into vertical, captioned social clips —
like CapCut's "long video to shorts," but built for church services.

![The widescreen service recording next to the vertical captioned clip produced from it](docs/before-after.png)

*Left: the full service recording. Right: the same moment in the finished
clip — auto-cropped to the speaker, captions burned in.*

**Watch it being built:** [Sermon Shorts in the cloud: Jev + Claude Code + Fly.io Sprites](https://youtu.be/Bb60gg05D3w)
(22-minute highlights of the live stream that moved this pipeline onto a Fly.io Sprite)

Give it the Sunday service MP4 and it will:

1. **Transcribe** the whole service locally with Whisper (word-level timestamps)
2. **Pick the best sermon moments** with Claude — complete, self-contained thoughts
   that work for someone who has never attended your church. It deliberately skips
   worship music (CCLI/music licensing generally does **not** cover social media),
   announcements, and offering segments.
3. **Reframe to 9:16** — tracks the speaker's face through the clip (a bundled
   YuNet detector that still sees a small face in a wide, dim stage shot) and
   crops the vertical frame around them, panning when they walk
4. **Burn in pop-style captions** from the transcript
5. **Render** 1080x1920 MP4s ready for Reels / Shorts / TikTok. Speech is
   leveled in two measured passes — compressed so a peaky room mic doesn't
   sound thin, then brought to −13 LUFS with a true-peak limiter — and each
   cut is settled on the actual gap between words so a clip never ends on
   the first syllable of the next sentence
6. **Design a cover thumbnail** (`<clip>.jpg`) for each clip — a clean,
   caption-free frame centered on the speaker with the headline in bold —
   so the platform doesn't auto-pick an awkward mid-clip frame

Everything runs locally except the highlight-picking step, which sends the
*text transcript only* (never the video) to the Claude API.

## Requirements

- Python 3.10+ (Windows or macOS — no other installs needed; ffmpeg is bundled)
- An Anthropic API key: https://platform.claude.com/

## Setup

```
cd sermon-shorts
python -m venv .venv

# Windows
.venv\Scripts\activate
# Mac
source .venv/bin/activate

pip install -r requirements.txt
```

Set your API key — easiest is a `.env` file in the project folder:

```
# in sermon-shorts/, copy the template and edit it
copy .env.example .env    (Windows)
cp .env.example .env      (Mac)
```

Then put your key in `.env`:

```
ANTHROPIC_API_KEY=sk-ant-...
```

(Setting the `ANTHROPIC_API_KEY` environment variable also works and takes
precedence over the `.env` file.)

## Usage

```
python -m sermon_shorts "C:\videos\sunday-service.mp4" --clips 3
```

### The whole Sunday in one command

If your church is on Subsplash, you can skip the manual download entirely:

```
python -m sermon_shorts --weekly
```

This fetches the newest service recording straight from your church's public
Subsplash media feed (no login or API key needed), trims it to just the
sermon, and cuts clips from the sermon — the full weekly routine in one
command. Add `"subsplash": "yourchurchname"` to `church.json` first — it's
the `<name>` part of your `subsplash.com/u/<name>` media page URL.

The download lands in `~/Downloads` (change with `--download-dir`), and a
recording that's already there is not downloaded again — so re-running is
cheap. `--latest` does just the fetch part, composable with any other mode:

```
python -m sermon_shorts --latest --sermon-only
```

When the Subsplash media item lists a speaker, it's used automatically, so
clip descriptions name whoever actually preached that week — no `--speaker`
needed.

`--weekly` is idempotent: if the newest service's clips already exist it
exits without doing anything (add `--force` to redo), so it's safe to run
on a schedule. `scripts/weekly_cron.sh` is a ready-made scheduled entry
point — it logs to `~/Library/Logs/sermon-shorts.log` and posts a macOS
notification when new clips are ready — meant to be triggered by launchd
(see the example LaunchAgent in the script's comments or point one at the
script on Sunday afternoons).

Output lands in `sunday-service_clips/` next to the video, along with a
`clips.json` manifest (titles, timestamps, and why each moment was chosen) and
a `.txt` file per clip with a ready-to-paste title + description, and a
`.jpg` cover thumbnail per clip to upload as the video's thumbnail.

### Trim a service down to just the sermon

```
python -m sermon_shorts "C:\videos\sunday-service.mp4" --sermon-only
```

Finds where the message starts and ends (skipping worship, announcements,
offering, and the closing) and saves `sunday-service_sermon.mp4` next to the
video — full resolution, no quality loss, done in seconds. The default cut
lands on the nearest keyframe (within a few seconds, absorbed by padding);
add `--reencode` if you need it frame-accurate.

Options:

| Flag | Default | Meaning |
|---|---|---|
| `--clips N` | 3 | how many clips to produce |
| `--out DIR` | `<video>_clips` | output directory |
| `--whisper-model` | `small` | `tiny`/`base`/`small`/`medium`/`large-v3` — bigger is more accurate, slower |
| `--language` | auto | e.g. `en`, `es` |
| `--no-captions` | off | skip burned-in captions |
| `--caption-position` | `auto` | where captions sit: `auto`, `bottom`, `top`, or `center`. `auto` reads the tracked face and keeps captions clear of it — bottom normally, but lifted to the top when the speaker sits low in the frame (e.g. a zoomed-in camera). Force a side to override |
| `--no-thumbnails` | off | skip the designed `.jpg` cover image per clip |
| `--sermon-only` | off | trim the service to just the sermon instead of making clips |
| `--reencode` | off | with `--sermon-only`: frame-accurate cut (slower) |
| `--from-manifest` | off | re-render the exact clips in `clips.json` (no new Claude call) |
| `--only N` | all | with `--from-manifest`: re-render only clip N |
| `--latest` | off | fetch the newest service from your Subsplash feed instead of giving a file |
| `--download-dir DIR` | `~/Downloads` | where `--latest` saves the recording |
| `--weekly` | off | `--latest` + sermon trim + clips, in one run; no-op if already done |
| `--force` | off | with `--weekly`: redo even if this service's clips exist |

### Optional: church profile

Copy `church.example.json` to `church.json` in the project folder and fill in
your details:

```json
{
  "church_name": "Example Community Church",
  "speaker": "Pastor John Smith",
  "footer": "Join us Sundays at 10:00 AM - https://examplechurch.org"
}
```

Clip descriptions will then mention your church and speaker naturally, and
every description ends with your footer line (service times, website — whatever
you want on every post). All fields are optional; without a `church.json` the
descriptions stay generic. Like `.env`, this file stays on your machine and is
never committed.

If your speaker rotates, leave `speaker` out of the config and pass it per
service instead:

```
python -m sermon_shorts sunday.mp4 --speaker "Pastor Mike Jones"
```

### Trying Jev to find the sermon

`--labeler jev` (with `--sermon-only` or `--weekly`) finds the sermon with
[TypeSafe's Jev](https://docs.typesafe.ai/introduction) model instead of
Claude: it labels the transcript in ~45-second windows (worship,
announcements, sermon, prayer...) and keeps the longest stretch of sermon.
Put `JEV_API_KEY=...` in `.env`. Each labeler's answer is saved to
`<video>.sermon-windows.json`, so running both on the same service lets you
compare them.

### Running in the cloud

The weekly run can live on a [Fly.io sprite](https://docs.fly.io/sprites)
instead of a home computer. `.github/workflows/weekly.yml` wakes the sprite
on Sunday afternoons and runs `scripts/sprite_weekly.sh` there (add a
`SPRITES_TOKEN` repository secret); it can also be started by hand from the
repository's Actions tab, choosing the labeler. Provision a new sprite with
`scripts/sprite_setup.sh` (see the comments at its top), then copy `.env`, `church.json`
and the YouTube files onto the sprite with `sprite file push` — they never
go in git. Publish from there the same way:

```
sprite exec -s sermon-shorts -- bash -lc 'cd ~/sermon-shorts && .venv/bin/python -m sermon_shorts approve 1 3 --as pshouse'
sprite exec -s sermon-shorts -- bash -lc 'cd ~/sermon-shorts && .venv/bin/python -m sermon_shorts publish 1 3 --yes --as pshouse'
```

(`sprite exec` gives no terminal to answer the confirmation prompt, so
`publish` there always needs `--yes`; check with `--dry-run` first.)
Queued posts (`publish --spread`) go out from the sprite on their day
through `.github/workflows/posting.yml`.

## Publishing

Nothing is posted automatically — the weekly run only renders clips. Watch
them, approve the ones that should go out (an approver or owner; see
[People and roles](#people-and-roles)), then post them by number:

```
export SERMON_SHORTS_USER=pshouse            # or --as pshouse on each command
python -m sermon_shorts approve "~/Downloads/Kings and Kingdoms_sermon_clips" 1 3
python -m sermon_shorts publish "~/Downloads/Kings and Kingdoms_sermon_clips" 1 3
```

Leave the folder off to use the newest `*_clips` folder in `~/Downloads`
(`publish` with no numbers lists its clips). You'll see what's about to go
out and confirm with `y`; clips post **publicly, right away** to YouTube
Shorts, Instagram Reels and Facebook Reels, using the title, description and
cover image already generated. Each post is recorded in the folder's
`published.json` and the database, so running the same command again never
double-posts.

An approval covers the clip **exactly as it is on disk**: video, cover,
title and description. If any of them changes afterwards (a re-render, an
edited description), `publish` skips the clip until someone approves it
again. A clip nobody approved is skipped with the reason. When one person
does both, `publish --approve` records the approval and posts in one step.

| Flag | Meaning |
|---|---|
| `--to youtube instagram facebook` | post only to these (default: every connected platform) |
| `--dry-run` | show what would be posted, post nothing (no name needed) |
| `--yes` | skip the confirmation prompt |
| `--as LOGIN` | who is posting (default: `$SERMON_SHORTS_USER`) |
| `--approve` | also approve the named clips that aren't yet, once you confirm |
| `--spread` | queue the clips one a day over the week instead of posting now (below) |
| `--due` | post the queued clips whose day has come (what the posting workflow runs) |
| `--queue` | list the queued posts |
| `--cancel` | take the named clips out of the queue |
| `--connect youtube` / `--connect meta` | one-time account setup (below) |

### Spreading posts over the week

Clips posted together compete with each other: each platform shows a
channel's newest short ahead of the ones before it, so most of a Sunday
batch is seen by almost nobody. `--spread` queues them one clip a day
instead:

```
python -m sermon_shorts publish 1 2 3 --spread      # Mon, Wed, Fri at 12:00
python -m sermon_shorts publish --queue             # what's waiting, and the next check
python -m sermon_shorts publish 2 --cancel          # take clip 2 out again
```

The days are Monday to Saturday at 12:00 in the church's timezone, spread
evenly over the days left before Sunday (queue three clips on a Sunday
evening and they go out Monday, Wednesday and Friday); more clips than days
continue into the next week, still one a day. The Studio does the same:
Preview on the Publish page shows each clip's day next to **Spread over the
week**, and a queued clip shows **Take out of the queue** on its row and in
the Schedule page's **Queued posts** list.

Nothing posts itself: `publish --due` posts whatever is due, and on the
sprite `.github/workflows/posting.yml` runs it (`scripts/sprite_posting.sh`)
Monday to Saturday at 16:00 and 17:00 UTC, which is noon US Eastern in both
summer and winter time, so each clip goes out at noon on its day. It needs
the same `SPRITES_TOKEN` secret as the weekly run. On a home computer, run
`publish --due` yourself (or from a daily launchd/cron entry). A queued post
goes through the same gate as any other when its day comes: if the clip was
re-rendered, rejected or posted by hand in the meantime it is held with the
reason and shows as owed again. Each post is made as the person who queued
it; if they are no longer a member, it is held too.

Reviewing and following up:

```
python -m sermon_shorts note 2 "The verse on screen is wrong"        # anyone: a note, no decision
python -m sermon_shorts reject 2 --note "Wrong verse reference"       # approvers: a reason is required
python -m sermon_shorts mark-posted 1 instagram --url https://...     # record a post made in the app
python -m sermon_shorts unmark-posted 1 instagram --reason "wrong link" # take a hand record back
python -m sermon_shorts retry-cover 2                                 # YouTube cover failed: try again
python -m sermon_shorts services show                                 # status, posts and what needs you
```

### One-time setup: YouTube

1. At https://console.cloud.google.com create a project and enable the
   **YouTube Data API v3**.
2. Set up the OAuth consent screen (External), then **publish the app to
   "In production"** — while it's in "Testing" the login expires every 7 days.
   You'll get an "unverified app" warning when you log in; for a tool only
   you use, click *Advanced → continue*.
3. Create an **OAuth client ID** of type *Desktop app*, download the JSON, and
   save it in the project folder as `youtube_client_secret.json`.
4. Run `python -m sermon_shorts publish --connect youtube` and log in as the
   church channel.
5. **Request YouTube's API audit** (the "YouTube API Services — Audit and
   Quota Extension" form). Google's docs say unaudited projects' uploads are
   locked private; ours have gone up public anyway, but the audit protects
   against that changing. It takes weeks, not minutes, and doesn't block
   posting in the meantime.

The Google login that runs `--connect youtube` may own more than one channel —
pick the church channel in the chooser, and check the first upload landed
there.

The default quota allows about six uploads a day. YouTube's Shorts feed may
still pick its own frame even when the cover image is set.

### One-time setup: Instagram + Facebook

1. The Instagram account must be a **Professional** (Business or Creator)
   account **linked to the church's Facebook Page**.
2. At https://developers.facebook.com create an app (Business type) with
   Facebook Login for Business. No App Review is needed (you're an admin of the
   app), but the app **must be switched to Live**: in development mode its
   Facebook posts are hidden from everyone without a role on the app. Going Live
   needs a privacy policy URL, a data deletion instructions URL, an app icon and
   a category under *App settings → Basic*.
3. Copy the App ID and App Secret (*App settings → Basic*) into `.env` as
   `META_APP_ID` and `META_APP_SECRET`.
4. Under Facebook Login for Business, create a **configuration** (User access
   token; Pages and Instagram assets) with the permissions below — it may first
   ask you to switch `public_profile` to advanced access, which is one click.
   Then in the **Graph API Explorer**, pick your app and that configuration to get a User token with
   `pages_show_list`, `pages_read_engagement`, `pages_manage_posts`,
   `instagram_basic`, `instagram_content_publish` and `business_management`,
   and grant it the church Page and Instagram account.
5. Run `python -m sermon_shorts publish --connect meta` and paste that
   token. It is exchanged for a Page token that doesn't expire and saved to
   `.env`.

Instagram's API only accepts a cover image from a public URL, so Reels get
the first frame as their cover — change it in the Instagram app if you like.
Facebook Reels get the designed cover.

Instagram's API also rejects Reels longer than about 65 seconds (measured
2026-10-07: 65s accepted, 70s rejected, regardless of file size). `publish`
skips Instagram for longer clips and says so — post those from the Instagram
app. For a shorter Reel, Meta's upload host often answers HTTP 400
`ProcessingFailedError` after it has already taken the file (the noon posts
on Nov 13, 16 and 18). `publish` waits for that container to finish instead
of stopping there. A container that really ends in an error still shows the
hand-post helpers on the Publish page, and the clip can be tried again.

### Posting a Reel to Instagram by hand

Instagram only takes uploads from its phone app, so do this on a phone:

1. Open the Studio's Publish page on the phone and, on the clip's Instagram
   row, tap **Download video** and **Download cover**. Save both to the camera
   roll (on iPhone: Share, then Save Video / Save Image).
2. In Instagram, tap **+**, choose **Reel**, pick the video and tap Next. The
   clip is already cut, so skip trimming and effects.
3. On the final screen tap **Edit cover**, then **Add from camera roll**, and
   pick the cover image.
4. Tap **Copy caption** in the Studio and paste it into the caption box. Leave
   "Also share to feed" on, which is what the API does.
5. Tap **Share**. Open the posted reel, tap the three dots, choose **Copy
   link**, paste it into the Studio's field and tap **Mark as posted** (or run
   `mark-posted N instagram --url ...`). That records who posted it and keeps
   `publish` from trying the clip again.

The Studio shows these steps under "How to post it from the Instagram app" on
every row that needs a hand post, with shorter equivalents for Facebook and
YouTube.

The link has to come from the platform being recorded (an Instagram row
refuses a facebook.com link). If a hand record is wrong anyway, **Remove this
record** on that row (or `unmark-posted N PLATFORM`) takes it back: the post
itself is untouched, the removal is in the audit log, and the clip is owed
again so the right link can be recorded. Posts the API made can't be taken
back, because they are live.

## People and roles

The review web app (in progress, see `docs/api-design.md`) needs to know who
is approving and posting. Accounts and the audit log live in
`sermon_shorts.db` in the project folder (gitignored).

Roles escalate: a **reviewer** can see everything and leave notes, an
**approver** can also approve, reject and publish clips, and an **owner**
can also start runs and manage people.

Once, on the machine that runs the service, create the root owner:

```
python -m sermon_shorts users init --login pshouse --name "Patrick S."
export SERMON_SHORTS_USER=pshouse      # who you act as from now on
```

It prints an API token once; keep it in a password manager. Then invite
people (owners only) and send each one their code privately:

```
python -m sermon_shorts users invite approver --note "Sarah, comms team"
python -m sermon_shorts users accept <code> --login sarah --name "Sarah K."   # they run this
python -m sermon_shorts users list
python -m sermon_shorts users role sarah owner     # promote / demote
python -m sermon_shorts users remove sarah         # also revokes their tokens
```

The root owner is always an owner and can't be removed. Every change is in
the audit log, which can't be edited:

```
python -m sermon_shorts audit                # newest 50 events
python -m sermon_shorts audit --csv --limit 0 > audit.csv
python -m sermon_shorts audit --verify       # check nothing was altered
```

Every render run is recorded too, along with what it produced, including the
candidate clips that didn't make it and Claude's note on each:

```
python -m sermon_shorts runs                 # run history: who started it, status, time
python -m sermon_shorts runs show            # the newest run, step by step
python -m sermon_shorts services             # one line per service
python -m sermon_shorts services show        # clips, fingerprints, every candidate
python -m sermon_shorts services import "~/Downloads/Live_2026-10-18_7am_sermon_clips" \
    --title "The Spirit of God Uses the Word of God"   # folders made before this existed
```

Only one run can happen at a time; a second one stops with "Not started" and
names the run in progress.

### The Studio (review web app)

Everything above also works from a browser: **Sermon Shorts Studio**, at
`<sprite URL>/app/` (sign in with your API token once per browser). It has
five screens:

- **This week:** the newest service, what needs someone, the latest run's
  steps, and the clips with their status. Owners can start a run here.
- **Review:** watch each clip as it will post, read Claude's review and the
  moments that didn't make the cut, leave notes, approve or reject.
- **Publish:** pick approved clips, preview exactly what will go out, then
  post; follow it live. Record Instagram posts made by hand and retry a
  YouTube cover from here.
- **History & audit:** every run (including GitHub runs that never reached
  the sprite) and the audit log, filterable, with CSV export and a
  verify check.
- **People:** who has which role; owners invite (a one-time link), change
  roles and remove people.

| | |
|---|---|
| ![This week: the newest service, what needs someone, and the clips with their status](docs/studio/this-week.png) | ![Review: a clip playing as it will post, with its description and the approve and reject buttons](docs/studio/review.png) |
| *This week* | *Review* |
| ![Publish: approved clips ready to post, with each platform's status](docs/studio/publish.png) | ![History and audit: every decision and post, with who made it and when](docs/studio/history.png) |
| *Publish* | *History & audit* |

*Screenshots use a real service's clips; the reviewers and their notes are
made up.*

New people join from their invite link and pick a login; they're signed in
on that browser and shown their API token once.

To try it on your own machine: `python -m sermon_shorts serve`, then open
http://127.0.0.1:8000/app/ (add `SERMON_SHORTS_INSECURE_COOKIE=1` to sign in
over plain http). The clips play from `/api/v1/files/...`, which, like the
rest of the API, needs you signed in.

### The schedule

Scheduled runs happen on the days and times in
`.github/workflows/weekly.yml` (Sundays, every half hour from 16:00 to
20:30 UTC, which covers 12:00-15:30 US Eastern in both summer and winter time). The Studio's **Schedule** page shows the coming checks in your
own timezone and the recent scheduled runs; owners can pause all scheduled
runs or skip a date there. From the command line:

```
python -m sermon_shorts schedule                         # what's coming
python -m sermon_shorts schedule pause --reason "Holiday break"
python -m sermon_shorts schedule resume
python -m sermon_shorts schedule skip 2026-12-27 --reason "No service"
python -m sermon_shorts schedule unskip 2026-12-27
```

A held run is recorded as skipped. Run now, manual GitHub runs and the
command line always go ahead. The same page lists the queued posts (see
[Spreading posts over the week](#spreading-posts-over-the-week)); pausing
the Sunday runs does not hold them, take them out of the queue instead.

### Versions

`python -m sermon_shorts --version` prints the version and the git commit,
e.g. `sermon-shorts 0.2.0 (39d0a25)`. The Studio shows the same in its footer
(with a link to [CHANGELOG.md](CHANGELOG.md)), every run records the version
that made it, and owners see a "Restart needed" notice when new Python code
has been pulled onto the sprite but the `api` service is still running the
old code. The notice gives the command to copy; it's usually:

```
sprite exec -s sermon-shorts -- bash -lc 'sprite-env services restart api'
```

When `requirements.txt` changed too, install first:
`.venv/bin/pip install -q -r requirements.txt` in `~/sermon-shorts`, then
restart. Changes to the Studio's own files (`sermon_shorts/web/`) need no
restart, only a `git pull`.

### The review app's API

`python -m sermon_shorts serve` runs the API the review web app talks to
(localhost:8000; on the sprite it runs on port 8080, behind the sprite URL,
and also serves the clip files to signed-in people). Everything the commands above do is there,
under the same roles, and every change lands in the same audit log. The
endpoint reference is at `/api/docs` on a running server. Sign in by sending
your API token (`users token` makes a new one) as
`Authorization: Bearer ssk_...`, or once to `POST /api/v1/session`.

## Notes

- **First run downloads the Whisper model** (~500 MB for `small`) — after that it
  works offline except for the Claude call.
- **Transcripts are cached** next to the video (`*.transcript-small.json`), so
  re-running with different `--clips` values is fast and only re-asks Claude.
- **Speed:** transcription is the slow step. A 90-minute service takes roughly
  15–45 minutes on a typical laptop CPU with the `small` model. Use `tiny` for a
  quick test pass.
- **Camera assumptions:** built for typical church footage — a static or slow
  camera on the speaker, wide stage shots included. The speaker is picked by
  who is on screen most of the clip, not by who has the biggest face, so
  front-row heads and faces on the slides don't steal the crop. The crop holds
  still while the speaker stays put and pans smoothly when they walk.
  Multi-camera switched feeds work too; fast-moving handheld footage is not
  the target.
- **Audio level:** clips are leveled to −13 LUFS, true peak −1 dB (constants
  at the top of `sermon_shorts/render.py` if your platform wants something
  else). YouTube turns loud uploads down to −14 itself; Reels/TikTok mostly
  play what you give them.
- **Cost:** two Claude calls per run (Fable 5.1, text only): one to pick
  candidate clips and one to check each candidate stands on its own as a
  whole idea. Typically about 60 cents per service, plus about 30 cents more
  when Claude also finds the sermon.
