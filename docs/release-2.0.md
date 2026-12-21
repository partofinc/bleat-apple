# Releasing 2.0 (Phase D)

The steps from a met Phase B gate to 2.0 on the App Store. Written 20 Dec
2026, after Ravil cleared the gate and decided the listing stays as it is
and 1.x's unbuilt Control items are dropped. Tick items here as they land.

Order matters in one place: **the demo host comes first**, because App Review
pairs with it and the review notes describe it, and **`bleat` 2.0.0 is
promoted only once the 2.0 app is live**, because the 2.0 tool cannot pair
with the 1.x app that is on the App Store until then.

## 1. Rebuild the demo host on hc

Today `Demo/` runs the herdr TUI and `bleat` 1.0.1 ([demo host](demo-host.md)).
The Bleat 2 app cannot use that host at all: it lands on "Install herdr-core".
Every safety property in `demo-host.md` stays; only what runs inside changes.

- [x] **Dockerfile: herdr-core instead of herdr, pinned.** Drop
  `HERDR_VERSION`/`HERDR_SHA256` and the herdr download. Install herdr-core
  with its installer and `HC_VERSION` (it reads
  `releases.herdr.dev/core/<version>/manifest.json`, which carries each
  build's `sha256`; latest is 0.1.23 today). Fetch the script to a file
  first, never `curl | sh`: piped, a failed download is an empty script that
  exits 0 ([hc facts](hc-facts.md#installing-source-installsh-read-12-nov-2026-live-in-a-fresh-debian-container)).
  The installer writes into `~/.local/bin`, and `/home/demo` is wiped at every
  boot with no network to reinstall, so install it at build time and put
  `herdr-core` and an `hc` link in `/usr/local/bin`, where a login shell
  finds it. Check `hc --version` in the build.
- [x] **Dockerfile: `BLEAT_VERSION=2.0.0`.** `install.sh` takes the version,
  so the pre-release installs without being promoted. The demo is x86_64,
  and the x86_64 Linux build is the "less tried" one: this is its first real
  use, so `bleat --version` in the build and a real pairing (step 1's last
  item) are the test.
- [x] **entrypoint.sh: start the core, not herdr.** The container has no
  systemd user manager, so a core "ends with whatever started it" (hc facts).
  Replace `herdr_loop` with a loop that runs the core in the foreground as
  `demo` under the same `ulimit -u 256 -n 4096 -f 1048576`, so every terminal
  inherits the limits, and runs `populate.sh` once the core answers. If demo
  stops the core, the loop starts it again and refills it, as now. Which
  command keeps a core in the foreground (`hc server`, `herdr-core serve`) is
  to be read from `hc --help` in the image, not assumed.
- [x] **populate.sh: the same five programs as hc terminals.** One
  `hc run --bg --no-parent --no-notify --name <title> --cwd <dir> -- <cmd>`
  each: web server, traffic, test suite, htop, and a shell showing
  `WELCOME.txt`. `--cwd` must be absolute (`~` is not expanded). Read the
  list back with `hc ls --json` and fail unless it is those five. Whether the
  terminal title escape is still needed, given `--name`, is to be checked on
  the phone: the app should show five named rows, not five
  `demo@bleat-demo: ~`.
- [x] **No agent, still.** Unchanged, and the reason stands.
- [x] **Pairing page:** no change expected. `bleat pair` 2.0 finds `hc` and
  pairs; it offers to install hc only on a terminal, and the page has none.
  The known gap (private addresses listed ahead of `--endpoint`) stays.
- [x] **Docs:** `demo-host.md` and `Demo/README.md` say herdr-core, its
  pinned version, how the core is kept up, and drop the herdr-only notes
  (`pane rename`, agent-detection manifests).
- [x] **Deploy and check on a real iPhone with the 2.0 TestFlight build**:
  the page's button pairs; the list shows the five terminals; opening one
  draws it and typing reaches it; the watch shows them too. Re-run the
  safety checks from `demo-host.md` on the deployed machine (outbound refused
  including DNS, world-writable check, limits inside a terminal:
  `ulimit -u` in the shell terminal says 256).

Done in #112 (deployed to `bleat-demo`, safety checks re-run there). The
real-iPhone pairing it left open is not recorded here; what stands for it is
2.0's approval on 21 Dec 2026, with the review notes sending App Review to
this host.

Deploying needs `fly` and the account's login, which adam does not have.

## 2. README and docs

- [x] `README.md`: hosts run herdr-core (`hc`), not the herdr TUI; install
  line for `bleat` 2.0.0; a Pi with only `hc` is a host.
- [x] `CLAUDE.md`: phase line moves to D in progress, then done.
- [x] `docs/console-tool.md` and `docs/releasing.md`: anything still saying
  1.x for the tool.
  Done: README in #113, the CLAUDE.md line in #114; what still says 1.x in
  `console-tool.md` and `releasing.md` is marked as 1.x history, and `--promote` is recorded as run.

## 3. App Store listing and review notes

- [x] Listing: name and promise unchanged (decided 20 Dec 2026). Description
  and "What's New" revised for hc; screenshots retaken if the screens
  changed. Draft here or in the PR for Ravil to approve.
- [x] Review notes: regenerate with
  `~/.appstoreconnect/bin/bleat_review_notes.py` (on Ravil's Mac) after the
  demo host is up, so they describe what App Review will see.
  Done for the submission: both live in App Store Connect, not here, and 2.0
  was approved on 21 Dec 2026 with the same listing.

## 4. The build and the submission (Ravil approves each)

- [x] Final TestFlight build: move `v2.0` to the release commit
  ([releasing](releasing.md)). Needs Ravil's yes.
- [x] Submit 2.0 for review. Needs Ravil's yes.
- [x] After approval and release: promote `bleat` 2.0.0 from pre-release to
  latest, and the Homebrew formula with it (`release-cli.sh`), so
  `curl … | sh` and `brew` give 2.0 users the matching tool. Then a GitHub
  release for `v2.0` with `--latest=false`, and `MARKETING_VERSION` moves to
  the next version.
  Done 21 Dec 2026: 2.0 is on the App Store, `bleat` 2.0.0 is the latest
  release and the formula is on it, the `v2.0` GitHub release is out (not
  latest), and `MARKETING_VERSION` is 2.1.
