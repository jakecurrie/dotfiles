# dotfiles

Managed with [chezmoi](https://chezmoi.io). Works on Fedora and Ubuntu (including WSL).

## New machine

```sh
# Fedora: sudo dnf install -y chezmoi git   |   Ubuntu: sh -c "$(curl -fsLS get.chezmoi.io)" -- -b ~/.local/bin
git clone https://github.com/jakecurrie/dotfiles ~/dotfiles
chezmoi init --source ~/dotfiles   # prompts for git name/email (once)
chezmoi diff                       # see what will change
chezmoi apply -v                   # install packages, tools, configs
```

`apply` runs these scripts (in `.chezmoiscripts/`):

| script | when | does |
|---|---|---|
| `10-packages` | package list changes | `dnf`/`apt` install from `packages/*.txt` (+ nvim tarball on Ubuntu) |
| `20-tools` | once | starship, MesloLGS Nerd Font, `chsh` to zsh |
| `30-wezterm-windows` | WSL, when wezterm config/theme changes | copies wezterm config to `%USERPROFILE%\.wezterm.lua` |

zsh plugins (autosuggestions, syntax-highlighting, fzf-tab) are cloned by chezmoi via `.chezmoiexternal.toml`.

## Day to day

chezmoi **copies** files into `~`, it doesn't symlink. So either:

- edit here in `~/dotfiles`, then `chezmoi apply` (alias `cza`), or
- edit the real file, then `chezmoi re-add <file>` to pull it back.

`chezmoi diff` (alias `czd`) shows drift either way.

## Themes

One theme drives ghostty, wezterm, tmux, starship and nvim.

```sh
theme              # fzf picker
theme tokyonight   # switch directly
theme --list
```

- Palettes: `.chezmoidata/themes.toml` (16 ANSI colors + semantic colors + nvim colorscheme name)
- Active theme: `.chezmoidata/theme.toml`
- nvim plugin per theme: `dot_config/nvim/lua/jcurrie/plugins/colorscheme.lua`

To add a theme, add a block to `themes.toml` and a plugin entry to `colorscheme.lua`.

## Layout

| source | target |
|---|---|
| `dot_zshrc`, `dot_zshenv`, `dot_config/zsh/` | zsh |
| `dot_config/nvim/` | neovim |
| `dot_config/tmux/` | tmux (prefix `C-space`; `prefix f` = project picker) |
| `dot_config/ghostty/`, `dot_config/wezterm/` | terminals |
| `dot_config/starship.toml.tmpl` | prompt |
| `dot_gitconfig.tmpl`, `dot_config/git/` | git (work email under `~/code/work/`) |
| `dot_local/bin/` | `theme`, `tmux-sessionizer` |

Machine-local, untracked shell config goes in `~/.zshrc.local`.
