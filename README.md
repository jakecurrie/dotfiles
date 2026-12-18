# dotfiles

Managed with [chezmoi](https://chezmoi.io). Works on Fedora and Ubuntu (including WSL). macOS is planned but not supported yet.

## New machine

```sh
# Fedora: sudo dnf install -y chezmoi git   |   Ubuntu: sh -c "$(curl -fsLS get.chezmoi.io)" -- -b ~/.local/bin
git clone https://github.com/jakecurrie/dotfiles ~/dotfiles
chezmoi init --source ~/dotfiles   # asks the setup questions below (once)
chezmoi diff                       # see what will change
chezmoi apply -v                   # install packages, tools, configs
```

`chezmoi init` asks, per machine:

| question | options |
|---|---|
| git name / email | |
| Is this WSL (Linux only) | defaults to what it detects |
| Languages to install | node, python, dotnet, go, rust, lua |
| Extra tooling, for each chosen language | node: pnpm, bun · python: uv, ruff, pre-commit · dotnet: csharpier · go: golangci-lint · rust: cargo-nextest, cargo-binstall · lua: stylua |
| Cloud CLIs | aws, azure, cloudflare (wrangler) |

Answers are saved in `~/.config/chezmoi/chezmoi.toml`. Re-answer everything with `chezmoi init --data=false`, then `chezmoi apply`. The choices drive mise (`dot_config/mise/config.toml.tmpl`), the system packages a language needs, and which language servers/debuggers Neovim installs (`dot_config/nvim/lua/jcurrie/machine.lua.tmpl`). Azure CLI pulls in python, and wrangler pulls in node.

### Locked-down network (Zscaler and other TLS-inspecting proxies)

The proxy re-signs HTTPS with its own root CA, so `git clone`, the chezmoi installer, mise and every package manager fail with certificate errors until that CA is trusted. Do this first, before cloning. In WSL it copies the CA from the Windows store, where IT installs it:

```sh
ps=/mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe
"$ps" -NoProfile -Command 'Get-ChildItem Cert:\LocalMachine\Root, Cert:\CurrentUser\Root | Where-Object { $_.Subject -match "Zscaler" } | ForEach-Object { "-----BEGIN CERTIFICATE-----"; [Convert]::ToBase64String($_.RawData, "InsertLineBreaks"); "-----END CERTIFICATE-----" }' \
  | tr -d '\r' | sudo tee /usr/local/share/ca-certificates/zscaler.crt >/dev/null
sudo update-ca-certificates
curl -sI https://github.com | head -1   # should print HTTP/2 200
```

(Native Linux: get the CA's `.crt` from IT and copy it there instead.)

Then clone and `chezmoi init` as normal, and answer the "TLS-inspecting proxy root CA" question with `Zscaler` (`scripts/audit.sh` shows the exact issuer name). After that the repo handles it on every apply:
- `run_before_05-corp-ca` re-exports the CA from Windows (or `~/.config/corp-ca/*.crt` on native Linux) and updates the system store if it changed, e.g. when IT rotates it.
- `~/.config/zsh/tls.zsh` points tools that ignore the system store at it: node/npm, python/pip/requests, uv, mise, AWS and Azure CLIs, cargo.

Python 3.13+ verifies certificates strictly and rejects some corporate root CAs that don't mark Basic Constraints as critical (a known issue with some Zscaler setups). pip, requests and uv aren't affected; plain `urllib`/`ssl.create_default_context()` code is. If that hits you, it's the CA's problem, so ask IT for a compliant root.

If the network also needs an explicit proxy, put `export HTTPS_PROXY=...` and `NO_PROXY=...` in `~/.zshrc.local`. If GitHub release downloads are blocked outright, mise can fetch from an internal mirror instead via its `url_replacements` setting.

### Already set-up machine

Before the first `chezmoi apply` on a machine that already has its own config, run the read-only audit from your normal shell:

```sh
~/dotfiles/scripts/audit.sh
```

It changes nothing and never prints secret values. It shows:
- lines in your current `.zshrc`/`.zshenv` that the repo's version doesn't have → move them to `~/.zshrc.local`
- `~/.gitconfig` settings the repo doesn't set (signing key, proxy, URL rewrites) → move them to `~/.gitconfig.local`, which is included last
- tools installed more than once (apt, nvm, pyenv, …) and the shell lines that load other version managers
- where your logins live (gh, cloud CLIs, npm/NuGet feeds, ssh). chezmoi never touches these, so they survive.
- shell history and old Neovim data to carry over

It ends with a step-by-step order for that machine.

### Windows + WSL

On the Windows side, first:

- `wsl --install -d Ubuntu`
- `winget install wez.wezterm` (config and font are installed by `chezmoi apply`)
- Git for Windows (`winget install Git.Git`), so git in WSL can use its credential manager
- Caps Lock → Escape: PowerToys Keyboard Manager (can't be set from WSL)

Then inside WSL, clone into the Linux filesystem (`~/dotfiles`, not `/mnt/c`) and follow the steps above.

Run `chezmoi apply` a second time after the first apply. Some configs (e.g. delta in gitconfig) are only enabled once the tool exists, and mise installs those tools after the files are written. Then restart WezTerm.

`apply` runs these scripts (in `.chezmoiscripts/`):

| script | when | does |
|---|---|---|
| `10-packages` | package list changes | `dnf`/`apt` install of system-level packages from `packages/*.txt` |
| `20-tools` | once | mise, MesloLGS Nerd Font (WSL: win32yank for clipboard), `chsh` to zsh |
| `25-mise` | mise config changes | `mise install`: languages and all cli tools (nvim, fzf, rg, lazygit, …) |
| `30-wezterm-windows` | WSL, when wezterm config/theme changes | copies wezterm config to `%USERPROFILE%\.wezterm.lua`, downloads the font next to it |
| `35-podman` | podman installed, no docker | enables rootless `podman.socket` so lazydocker works |

Packages are split by layer: `packages/*.txt` holds only system-level things (zsh, tmux, git, compilers, headers); every cli tool and language comes from mise (`dot_config/mise/config.toml.tmpl`) so Fedora and Ubuntu/WSL get identical versions without sudo. Update tools with `mise upgrade`. mise's shims are on `PATH` in `.zshenv`, so tools also work outside interactive shells.

zsh plugins (autosuggestions, syntax-highlighting, fzf-tab) and tmux plugins (resurrect, continuum) are cloned by chezmoi via `.chezmoiexternal.toml`.

## Testing

`tests/ubuntu.sh` bootstraps the working tree in a fresh `ubuntu:24.04` container (podman, or `CONTAINER=docker`), answers the setup questions from env vars (`LANGS=go/rust CLOUD=aws TOOLS_rust=cargo-nextest`), and checks that exactly the chosen languages/tools end up installed. CI runs two different setups on every push (`.github/workflows/test.yml`).

## Day to day

chezmoi **copies** files into `~`, it doesn't symlink. So either:

- edit here in `~/dotfiles`, then `chezmoi apply` (alias `cza`), or
- edit the real file, then `chezmoi re-add <file>` to pull it back.

`chezmoi diff` (alias `czd`) shows drift either way.

## Themes

One theme drives ghostty, wezterm, tmux, starship, nvim, lazygit, gh-dash, fzf (via `~/.config/fzf/fzfrc`, so tmux popups and fzf-tab follow switches immediately), bat/delta syntax colours (`bat`/`bat_url` per theme) and file colours (vivid → `LS_COLORS`). lazydocker and yazi use the terminal's ANSI palette, so they follow along.

```sh
theme              # fzf picker
theme tokyonight   # switch directly
theme --list
```

- Palettes: `.chezmoidata/themes.toml` (16 ANSI colors + semantic colors + nvim colorscheme name)
- Active theme: saved per machine in `~/.config/chezmoi/chezmoi.toml` (not tracked, so switching never touches git); `.chezmoidata/theme.toml` is only the default for a new machine. Same for `font` and `statusbar`.
- nvim plugin per theme: `dot_config/nvim/lua/jcurrie/plugins/colorscheme.lua`
- `theme` applies only the files whose templates use the theme (plus the wezterm copy to Windows on WSL)

To add a theme, add a block to `themes.toml` and a plugin entry to `colorscheme.lua`.

## Clipboard

One path everywhere: `clip-copy` / `clip-paste` (aliased `pbcopy` / `pbpaste`) use win32yank on WSL (fixing CRLF both ways), wl-copy on Wayland, pbcopy on macOS, and OSC 52 over ssh.

| where | copy | paste |
|---|---|---|
| tmux | `y`/Enter in copy mode, or mouse drag | `prefix P` (system), `prefix ]` (tmux buffer) |
| nvim | `<leader>y` | `"+p` |
| shell | `… \| pbcopy` | `pbpaste`, Ctrl+Shift+V |
| WezTerm itself | Shift+drag (bypasses tmux's mouse) | Ctrl+Shift+V |

On WSL, nvim is pinned to win32yank (never WSLg's wl-copy), tmux pipes copies to the Windows clipboard, and WezTerm converts pasted CRLF.

## tmux status bar

```sh
statusbar          # picker: each style is applied live to tmux as you move; enter keeps, esc reverts
statusbar pills    # switch directly
statusbar --list   # classic, pills, powerline, centered, minimal
```

Styles live in `.chezmoitemplates/statusbar-*`, the choice per machine (default in `.chezmoidata/statusbar.toml`). All use the active theme and share the window icons and git branch from `tmux.conf`.

Segments come from `~/.local/bin/tmux-status`. Each appears only when there's something to show, and the network ones are cached and refreshed in the background so the bar never waits:
- **git**: branch of the *active pane's* repo, `●` uncommitted changes, `↑`/`↓` ahead/behind
- **pr** (pills): that branch's open PR and CI state, `✓` / `✗` / `●` running (via `gh`, cached 60s)
- **mode** (pills): `COPY` / `SYNC` while in copy mode or with synchronized panes
- **weather** (pills): place, conditions, temperature from wttr.in (cached 15m). It's located by IP, which behind a VPN or Zscaler can be another city, so put a city name in `~/.config/weather-location` to pin it.

## Updating

`update` upgrades everything this machine installs things with (system packages, flatpak/snap, mise and its tools, rustup, uv/pipx/npm/dotnet/gh extras, firmware check, and this repo + its plugins via `chezmoi update`), skipping what doesn't apply. `update --list`, `update --dry-run`, or `update <step>...`. Neovim plugins are left to `:Lazy`.

## Fonts

```sh
font              # fzf picker
font maple        # switch directly
font --list
font --size 14
font --install-all   # download every font (Regular/Bold/Italic/BoldItalic only, ~200 MB)
```

Ghostty only sees fonts that existed when it started (fontconfig loads its list once per process), so after installing new fonts quit and reopen Ghostty once. Otherwise it silently falls back to a default font. `font` warns when this applies. WezTerm (WSL) rescans `font_dirs` on every reload, so it doesn't need this.

14 Nerd Fonts in `.chezmoidata/fonts.toml` (Meslo, JetBrains Mono, Maple, Monaspace with Radon italics, Iosevka, Fira Code, Cascadia, Commit Mono, Geist Mono, Victor Mono, 0xProto, IBM Plex/Blex, Lilex, Zed Mono). Active font and size: per machine (defaults in `.chezmoidata/font.toml`). Only the chosen font is downloaded (`~/.local/bin/font-install`):
- Linux: `~/.local/share/fonts/dotfiles/<font>`
- WSL: the same path under the Windows home, loaded by WezTerm via `font_dirs`, so no admin install is needed

To add one, add a block with its `family` (check with `fc-scan`), download `url` and the `files` to keep.

## Layout

| source | target |
|---|---|
| `dot_zshrc`, `dot_zshenv`, `dot_config/zsh/` | zsh |
| `dot_config/nvim/` | neovim |
| `dot_config/tmux/` | tmux (prefix `` ` ``; `prefix f` = sesh picker; sessions auto-saved every 15 min and restored on start) |
| `dot_config/ghostty/`, `dot_config/wezterm/` | terminals |
| `dot_config/starship.toml.tmpl` | prompt |
| `dot_gitconfig.tmpl`, `dot_config/git/` | git |
| `dot_local/bin/` | `theme`, `sesh-pick` (`t`: tmux sessions + zoxide + `~/code` projects) |
| `dot_config/lazydocker/` | lazydocker (`lzd`); uses named ANSI colors so it follows `theme` |

Machine-local, untracked shell config goes in `~/.zshrc.local`.

## Neovim ↔ terminal

| keys | does |
|---|---|
| `<leader>gg` / `<leader>gP` / `<leader>D` | lazygit / gh-dash / lazydocker in a float |
| `<leader>gd` `<leader>gh` `<leader>gH` `<leader>gq` | diffview: working tree, file history, repo history, close |
| `<leader>gp` / `<leader>gi` | octo.nvim: PRs / issues (needs `gh auth login`) |
| `<leader>gw` / `<leader>gW` | git worktrees: switch (`<c-d>` deletes) / create |
| `<leader>gB` | open file/selection on GitHub |
| `<leader>sz` | zoxide picker (same history as the shell) |
| `<leader>qs` / `<leader>qd` | restore session / don't save this one |

- `nvim` with no arguments restores that directory's last session, so tmux-resurrect brings nvim back with its buffers.
- Running `nvim`, `git commit` etc. from nvim's `:terminal` opens in the outer nvim (flatten.nvim) instead of nesting.
- fzf (`Ctrl-R`/`Ctrl-T`, `sesh-pick`) uses the active theme's colors.

Neovim plugin versions are pinned in `nvim-lazy-lock.json`. `~/.config/nvim/lazy-lock.json` is a symlink to it, so `:Lazy update` writes straight into the repo: commit the diff, and other machines get the same versions with `:Lazy restore`.
