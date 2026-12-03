# Bag Bouncer

Auto looting with rules for World of Warcraft. Leave the trash you choose on the corpse, get junk handed to you to destroy (the player always confirms in the game's own prompt), protect what you care about, and see what you loot as toasts.
Everything is under Options > AddOns > Bag Bouncer, or `/bb`.

## Layout

| Path | What |
| --- | --- |
| `BagBouncer.toc`, `*.lua` | The addon (what ships) |
| `.pkgmeta` | BigWigs packager settings (what's left out of the zip, changelog) |
| `.github/workflows/release.yml` | Builds and uploads a release when a `v*` tag is pushed |
| `scripts/build.ps1` | Builds the same zip locally |
| `scripts/check.ps1`, `.luacheckrc` | Lint (luacheck) |
| `scripts/test.ps1`, `spec/`, `.busted` | Unit tests (busted, through WSL) |
| `scripts/make-icon.ps1` | Draws the logo, `media/icon-400.png` |
| `CHANGELOG.md` | Release notes shown on CurseForge |
| `RELEASING.md` | How to release |
| `CLAUDE.md` | Notes for Claude Code: how the addon works, and the rules that follow |
| `docs/`, `media/` | CurseForge project page text and logo |

## Developing

Build and copy straight into the game:

```powershell
.\scripts\build.ps1 -InstallTo "<game folder>\Interface\AddOns"
```

Then `/reload` in game (a full restart the first time, or after adding a file).

Lint before building (needs [luacheck](https://github.com/lunarmodules/luacheck/releases) on the PATH):

```powershell
.\scripts\check.ps1
```

Settings are in `.luacheckrc`. When the addon starts using a new game function, add it to `read_globals` there. Releases run the same check and stop on any warning.

Unit tests (`spec/`) cover the rules, which don't need the game: what's kept, trash or destroyed, what happens to each item on a corpse, exchanges, skinning mode, old quest items, loot message parsing and settings defaults. A smoke test also loads every file against stand-ins for the game. They run with [busted](https://lunarmodules.github.io/busted/) under Lua 5.1, through WSL. One-time setup in the Ubuntu terminal:

```
sudo apt install lua5.1 luarocks
sudo luarocks install busted
```

Then:

```powershell
.\scripts\test.ps1
```

Logic that's testable outside the game goes in `Rules.lua`, which uses no game API.

## Releasing to CurseForge

Push a version tag (`git tag v0.1.0`, then `git push origin v0.1.0`). GitHub Actions lints, tests, builds and uploads it.
The full process, versioning, and what to do when a release fails are in [RELEASING.md](RELEASING.md).
