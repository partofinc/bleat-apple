# The demo host

A disposable Linux machine on Fly (`Demo/`, app `bleat-demo`, personal org,
`sjc`) that runs herdr-core (`hc`), so App Review, or anyone evaluating Bleat without a
computer of their own, has something to pair with. The App Review notes point at
it; `~/.appstoreconnect/bin/bleat_review_notes.py` writes them.

- **https://bleat-demo.fly.dev**: the pairing page, behind a password (HTTP
  Basic; any user name; the Fly secret `DEMO_PASSWORD`). It shows a single-use
  `bleat://pair?d=…` link as an **Open in Bleat** button and a QR. Verified on a
  real iPhone 15 Oct 2026: Safari, the button, the app paired (Bleat 1.x). On `bleat` 2.0.0 the page's
  link was redeemed with `bleat redeem` (20 Dec 2026); the 2.0 app on a real
  iPhone is still to be tried. Bleat 1.x can no longer use this host.
- **bleat-demo.fly.dev:22**: SSH, the address every pairing code names.

## What is on it

Five hc terminals running real programs (`Demo/populate.sh`): `web-app`, a web
server; `traffic`, a script polling it; `tests`, a test suite that reruns;
`system`, `htop`; and `notes`, a shell. `WELCOME.txt`, which `notes` opens on,
lists them by those names.

- **Each is named with `hc run --name`**, and sets no terminal title. The app
  titles a row by the program's title and falls back to the name, so the names
  show. The shell is started without `.bashrc`, because Debian's sets the title
  to `demo@bleat-demo: ~`, which would win.
- **No AI agent runs here, on purpose.** An agent needs an API key, and a paired
  device has a full shell, so anyone given the pairing password could read it.
  A stand-in would have to imitate a real product, which a demo shown to App
  Review must not do. Adding a real agent later means a spending-capped key as a
  Fly secret and an outbound allowance for that provider's API.

## Why it is safe to hand out

A paired device can run anything as `demo`. Each property below was checked on
the deployed machine (15 Oct 2026) after a review found the first version's
holes, and again after the move to herdr-core (20 Dec 2026).

- **Nowhere to go.** New outbound connections are refused machine-wide, DNS
  included: an open port 53 is a way out (the first version allowed it), and
  nothing resolves a name once the machine is up. Machine-wide because Fly's
  kernel has no iptables `owner` match ("Extension owner revision 0 not
  supported"). Side effect: `fly ssh console` hangs; use `fly machine exec <id>
  "<command>"`, which goes through Fly's API.
- **Fails closed.** If the block, the mounts or the limits cannot be put in
  place, `entrypoint.sh` exits and the machine does not come up.
- **Limits reach the terminals.** `limits.conf` is applied by pam_limits to
  logins; a terminal is a child of the core, not a login. So `entrypoint.sh`
  sets `ulimit -u 256 -n 4096 -f 1048576` on the loop that starts the core,
  before `su`, and the core and every terminal inherit it, whatever demo puts in
  its `~/.profile`.
- **Fixed sizes.** `/home/demo` is a 512 MB ext4 image, made fresh at every boot
  (which is also the reset); `/tmp` 64 MB, `/var/tmp` and `/dev/shm` 16 MB,
  `/run/lock` 1 MB. Anything else on the root filesystem that anyone can write to
  stops the boot: `find / -xdev -perm -0002 -type d`, skipping mount points,
  which `-xdev` still lists. A new base image could add such a directory.
- **herdr-core is pinned** (`HC_VERSION` in the Dockerfile, 0.1.23), because
  `populate.sh` reads its JSON. Its installer takes the version and checks the
  download against that version's manifest. It runs at build time, into
  `/usr/local/bin`: the home is wiped at every boot, with no network to reinstall
  from. `populate.sh` reads the terminals back at the end and fails if they are
  not the five it starts.
- **demo cannot take the machine down for others.** The pairing page runs as
  `pairpage`, which demo cannot signal or inspect (its environment holds the
  password), and runs `bleat pair` as demo through one sudo rule. The core
  is demo's own and demo can stop it; it is started again and refilled, instead
  of the machine restarting and unpairing everyone (next section). Only
  sshd or the page exiting restarts the machine. `fly.toml` sets the restart
  policy to `always`, because the daily reset is the entrypoint exiting.
- **Nothing lasts.** The home, and with it every pairing, is rebuilt at every
  boot, and the machine restarts daily (`DEMO_RESET_SECONDS`). Only the SSH host
  key persists, on the volume, because the app pins it: a new one would look like
  an impostor to every paired device.
- **Key-only SSH** for `demo` alone; no root, no forwarding.

## Keeping the core up

There is no systemd here, so `core_loop` in `entrypoint.sh` stands in for it:
it runs `hc serve`, which stays in the foreground, and `populate.sh` each time.
Measured with hc 0.1.23 in this image (20 Dec 2026):

- **Almost any `hc` command starts a core when none runs**, `hc server status`
  and a phone's `hc connect` included; `hc server stop` does not. `hc serve`
  beside a running core exits 0 at once. So the loop stops any stray core before
  it serves, and `populate.sh` waits on the core's socket, not on an `hc` command,
  which would start a second one.
- **`hc server restart` leaves a detached core** and ends the foreground one. The
  loop replaces it with its own, which ends the terminals and refills them.
- **A stopped core ends its terminals** and lists them as finished;
  `populate.sh` removes those. **A killed one does not**: a separate `hold`
  process keeps them, and the next core takes them back, so `populate.sh` starts
  only what is missing.

## Pairing, one at a time

Every `bleat pair` removes other pending enrollment keys first, so the page keeps
at most one running. A visitor while one is pending gets that same link; **get a
new code** (`/new`) cancels it, which makes `bleat pair` remove its key, and
starts another. It is stopped with SIGTERM, never SIGKILL first: sudo relays
SIGTERM, but SIGKILL kills only sudo and orphans `bleat pair` with its key live,
and `pairpage` cannot signal demo's processes to finish the job. The QR is made
before anything is stored, so a failed QR never leaves a new link beside the last
code's QR. `/healthz` is unauthenticated and backs Fly's HTTP check.
`bleat pair` gets 30 seconds to print its link, read on a thread
so a stall cannot hold the lock and with it every request. The endpoint is
given with `--endpoint bleat-demo.fly.dev:22`, because the machine's own
addresses are private to Fly. Known gap: `bleat pair` still lists those
private addresses ahead of it, so the phone tries them first; skipping them
needs a `bleat pair` option and a release of the tool.

## Cost

One shared-cpu-1x machine with 512 MB, always on; a 1 GB volume; a dedicated
IPv4 ($2/month), because SSH is raw TCP and Fly's shared IPv4 carries only HTTP.
