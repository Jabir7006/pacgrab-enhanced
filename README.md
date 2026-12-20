# pacgrab

> Paste a URL, get the app. A "Gear Lever"-style manager for local PKGBUILDs on Arch Linux.

`pacgrab` turns a GitHub release URL (or any direct download link) into a proper
local Arch package. It generates a PKGBUILD, builds it with `makepkg`, serves the
result from a local pacman repository, and keeps it up to date — so apps you
install from a URL install, update, and uninstall like any other package.

- **`pacgrab`** — the CLI (pure Bash, no runtime deps beyond `pacman`/`makepkg`).
- **`pacgrab-tui.sh`** — an optional [gum](https://github.com/charmbracelet/gum)-based TUI front-end.

## Why

Many desktop apps are only published as a GitHub release tarball, an AppImage,
a `.deb`, or a bare binary — there is no Arch package for them. `pacgrab`
bridges that gap: it wraps any of those into a real package backed by a local
repo, so you get version tracking, dependency handling, clean upgrades and
uninstalls — without hand-writing a PKGBUILD. It is just a local database of
URL-fetched apps: every recipe lives in `~/.local/share/pacgrab` and comes from a link you
paste.

## How it works

**Code and state are separate.** The code (`pacgrab`, `pacgrab-tui.sh`,
`contrib/`) lives in whatever checkout/directory the script sits in — the
script auto-detects it, or set `PACGRAB_CODE`. State (recipes, built packages,
repo db) lives in a stable data directory, default
`~/.local/share/pacgrab` (`PACGRAB_BASE`, or legacy `AUR_LOCAL`), so moving or
re-cloning the code folder never breaks `/etc/pacman.conf`'s `Server` path or
the pacman hook:

```
~/.local/share/pacgrab/          # state dir (PACGRAB_BASE)
├── <pkgname>/                   # one recipe dir per app (generated)
│   ├── PKGBUILD
│   ├── .SRCINFO
│   └── <pkgname>.desktop        # generated when the app ships none
├── pacgrab.db -> pacgrab.db.tar.gz
└── *.pkg.tar.zst                # the flat package "pool" served to pacman
```

`pacgrab repo` indexes the pool into a local database (`pacgrab.db`) that you add
to `/etc/pacman.conf`. From then on the apps are ordinary packages: `pacman -Syu`
upgrades them, `pacman -R` removes them.

```
[pacgrab]
SigLevel = Optional TrustAll
Server = file:///home/YOU/.local/share/pacgrab
```

## Install

One line, no git needed:

```sh
curl -fsSL https://raw.githubusercontent.com/Jabir7006/pacgrab-enhanced/main/install.sh | bash
```

This downloads `pacgrab`, `pacgrab-tui.sh` and `contrib/` into
`~/.local/share/pacgrab-code` (override with `PACGRAB_CODE`), symlinks the two
scripts into `~/.local/bin`, then runs **`pacgrab setup`**, which seeds the
state dir (`~/.local/share/pacgrab`, override with `PACGRAB_BASE`) and adds /
updates the `[pacgrab]` section in `/etc/pacman.conf` (asks for `sudo`
once). Moving the code dir afterwards is safe.

It then runs **`pacgrab install-hooks`**, which installs:

- `/usr/local/bin/pacman` — a thin wrapper that refreshes pacgrab packages
  before `sudo pacman -Syu` (see [Updates](#updates)), and
- `~/.config/fish/conf.d/pacgrab.fish` — the same refresh before
  `yay -Syu` / `paru -Syu` in fish.

Both steps are **idempotent** — re-running them is safe and won't duplicate the
config block. When it finishes, sync so pacman picks the repo up:

```sh
sudo pacman -Sy
```

### Manual install

Prefer to do it by hand? From a checkout (so `contrib/` sits next to the
scripts), symlink and run setup:

```sh
ln -sf "$PWD/pacgrab"        ~/.local/bin/pacgrab
ln -sf "$PWD/pacgrab-tui.sh" ~/.local/bin/pacgrab-tui.sh
pacgrab setup                 # seeds the state db + writes /etc/pacman.conf
pacgrab install-hooks         # pacman wrapper + fish yay/paru hook
sudo pacman -Sy
```

If the `[pacgrab]` section already exists with an old `Server = file://...`
path (e.g. the state directory was moved), `pacgrab setup` rewrites that line
to the current `PACGRAB_BASE` automatically.

If you'd rather edit `/etc/pacman.conf` yourself, `pacgrab repo` prints the
exact block to paste.

## Usage

```
pacgrab <url>             install or update app from a link (GitHub release or direct download)
pacgrab list              show managed packages and install status
pacgrab recipe [p ...]    look inside recipes: one line each, or print full PKGBUILD(s)
pacgrab build <name ...>  build and install one or more managed packages
pacgrab check             show which GitHub packages have updates
pacgrab sync [name ...]   install recipe desktops+icons directly, no rebuild
pacgrab refresh [name]    regenerate a recipe from its URL; no name = check + rebuild all outdated
pacgrab pre-sync          check + rebuild outdated recipes into the repo db (no install, no sudo)
pacgrab new <name> O/R    scaffold a recipe by hand from GitHub owner/repo
pacgrab fix-conflicts [--yes] delete unowned /usr or /opt files blocking pacgrab installs
pacgrab uninstall <name>  pacman -Rns a managed app + remove its recipe and built packages
pacgrab forget <pkg ...>  clean up recipes/built packages of already-removed packages
pacgrab prune [--yes]     delete recipes + built packages for apps that are not installed
pacgrab clean [--cache]   delete build leftovers and partial downloads; --cache prunes unused sources
pacgrab repo              regenerate the local pacman repo database
pacgrab setup             one-time: create repo db + add [pacgrab] to /etc/pacman.conf
```

Run `pacgrab help` for the same list. A bare URL short-circuits to install:

```sh
pacgrab https://github.com/owner/repo/releases/download/v1.2.3/app-linux-x86_64.tar.gz
```

### Updates

There is no background timer. GitHub-backed recipes are checked and rebuilt
when you run a system upgrade:

```sh
sudo pacman -Syu   # /usr/local/bin/pacman runs `pacgrab pre-sync` first
yay -Syu           # fish hook runs `pacgrab pre-sync` first
paru -Syu          # same
```

`pre-sync` runs as your user (no sudo), checks GitHub, bumps + rebuilds only
the outdated recipes and updates the local `[pacgrab]` repo database. Then the
real pacman (or yay/paru) syncs the databases and upgrades the pacgrab
packages in the **same transaction** as every other package. It is debounced
(60 s) so a nested call (yay → sudo pacman) does nothing the second time, and
a network failure never blocks the system upgrade.

Run the same check by hand any time:

```sh
pacgrab pre-sync  # check GitHub, bump + rebuild outdated recipes into the repo db (build-only)
pacgrab refresh   # same as pre-sync, forced (no 60 s debounce)
```

To remove the upgrade hooks:

```sh
sudo pacgrab uninstall-hooks
```

### Uninstall / cleanup

```sh
pacgrab uninstall skrin-bin            # sudo pacman -Rns + delete recipe, built package, repo entry
pacgrab uninstall skrin-bin --keep-recipe  # keep the recipe
```

Removing with plain pacman works too: the `/usr/local/bin/pacman` wrapper runs
`pacgrab forget <pkgs...>` as your user after a successful
`sudo pacman -Rns <pkg>`, which drops that package's recipe directory, its
built packages from the pool/PKGDEST and its repo db entry (packages that are
still installed are never touched). `pacgrab prune --yes` does the same for
every recipe whose packages are no longer installed, and `pacgrab forget <pkg>`
cleans up a specific already-removed package.

Pinned non-GitHub URLs have no version feed; update those by pasting the new
link: `pacgrab <new-url>`.

### The TUI

```sh
pacgrab-tui.sh          # interactive menu (requires gum)
pacgrab-tui.sh status   # plain-text status dump
```

## What it understands

`pacgrab install` inspects the download and picks a packaging strategy
automatically:

| Layout            | Detected from                                   | Result                          |
| ----------------- | ----------------------------------------------- | ------------------------------- |
| Structured tree   | `bin/` + `share/`                               | binaries → `/usr/bin`, data → `/usr/share` |
| AppImage          | `*.AppImage`                                     | → `/opt/<pkg>`, symlinked into `/usr/bin` |
| Debian package    | `*.deb`                                          | repacked from `data.tar.*`      |
| Opt tree          | launcher script / app binary deep in the tree    | whole tree → `/opt`             |
| Raw binary        | a bare ELF with no archive                       | straight to `/usr/bin`          |
| Cursor/icon theme | `index.theme`/`cursor.theme` + `cursors/`       | → `/usr/share/icons`            |

It also detects a `.desktop` and icon (falling back to the repo's own assets),
and probes whether the app is terminal vs GUI so the generated `.desktop` sets
`Terminal=` correctly.

### Supported formats

`pacgrab install` (and a bare URL) accept any of these, as a GitHub release URL
or a direct download link:

| Category          | Extensions                                                     | Handling                                          |
| ----------------- | -------------------------------------------------------------- | ------------------------------------------------- |
| Tarballs          | `.tar.gz` `.tgz` `.tar.xz` `.tar.bz2` `.tar.zst` `.tar.lzma`   | unpacked; layout auto-detected (see above)        |
| Zip               | `.zip`                                                         | unpacked; layout auto-detected                    |
| Other archives    | `.7z` `.cpio` `.rar` `.xz` `.bz2` `.zst` `.run`                | anything `bsdtar -tf` can list                    |
| AppImage          | `.AppImage`                                                    | `.desktop`/icons extracted → `/opt/<pkg>`         |
| Debian            | `.deb`                                                         | repacked from `data.tar.*`                        |
| RPM               | `.rpm`                                                         | read as a generic archive via `bsdtar`            |
| Bare binary       | *(no / unknown extension)*                                     | ELF magic (`\x7fELF`) detected → straight to `/usr/bin` |

Two things worth calling out:

- **GitHub asset picker** — when given a repo URL (`pacgrab https://github.com/owner/repo`),
  pacgrab lists the release assets that can actually be used on Arch Linux
  x86_64, with size and a short label, sorted by recommendation for a low-end
  machine, and marks the top one `(recommended)`: native archives unpacked
  straight into place rank first (`.tar.zst` > `.tar.gz`/`.tgz` > `.zip` >
  bare ELF > `.tar.xz`), then `.deb`, `.rpm`, and `.AppImage` is penalised
  (FUSE mount + squashfs decompression at every launch costs startup time and
  RAM). ARM/Windows/macOS, `.apk`/`.exe`/`.sh`, source snapshots and
  checksum/signature files are hidden by default — pass `--all` (or
  `PACGRAB_ALL=1`) to list every release asset anyway; if nothing usable is
  found pacgrab shows everything with a warning. Ties prefer the smaller
  download. Enter picks the recommended asset (`1`), or type any number to
  install that instead (`q` quits). Non-interactive runs (or `PACGRAB_AUTO=1`)
  take the first asset automatically.
- **Sniffing** — a file with no recognized extension isn't rejected: if `bsdtar`
  can list it, it's treated as a tarball; if the first bytes are `\x7fELF`, it's
  installed as a single binary (this is how `sonora-bin` and other bare-binary
  releases work).

## Requirements

- Arch Linux with `pacman` + `makepkg` (`base-devel`)
- `curl`, `bsdtar`; `runuser` (util-linux) for the pacman hook; `fish` for the
  optional yay/paru hook; `gum` for the TUI

## Notes

- The repo section **must not** be named `local` — libalpm reserves that name for
  the installed-packages database. `pacgrab` uses `[pacgrab]`.
- GitHub links autoupdate; other links install fine but you update them by pasting the new URL: `pacgrab <new-url>`.
- Generated recipes pin `COMPRESSZST=(zstd -c -T0 -1 -)` and `!debug` so local
  repacks stay fast on low-end machines (a local `file://` repo gains nothing
  from level-9 compression). `pacgrab repo` prunes superseded builds from the
  pool/PKGDEST, and GitHub API responses are cached for 4 h.

## License

MIT.
