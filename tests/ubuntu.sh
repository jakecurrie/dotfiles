#!/usr/bin/env bash
# Bootstrap the repo's *working tree* in a fresh Ubuntu container as a non-root
# sudo user, the way a new work/WSL machine would, then check the result.
# WSL-only bits (cmd.exe, Windows home) can't run here; isWSL is false.
#
#   tests/ubuntu.sh                 # podman, work machine
#   CONTAINER=docker WORK=false tests/ubuntu.sh
set -euo pipefail

engine=${CONTAINER:-podman}
image=${IMAGE:-ubuntu:24.04}
work=${WORK:-true}
repo=$(cd "$(dirname "$0")/.." && pwd)

# label=disable: read the repo under SELinux without relabeling it
exec "$engine" run --rm -i --security-opt label=disable \
  -v "$repo:/src:ro" \
  -e WORK="$work" -e GITHUB_TOKEN="${GITHUB_TOKEN:-}" \
  "$image" bash -s <<'OUTER'
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq sudo curl git ca-certificates xz-utils locales >/dev/null
useradd -m -s /bin/bash dev
echo 'dev ALL=(ALL) NOPASSWD:ALL' >/etc/sudoers.d/dev

sudo -iu dev env WORK="$WORK" GITHUB_TOKEN="$GITHUB_TOKEN" bash -s <<'INNER'
set -euo pipefail
cp -a /src ~/dotfiles
sh -c "$(curl -fsLS get.chezmoi.io)" -- -b ~/.local/bin >/dev/null
export PATH="$HOME/.local/bin:$PATH"

echo "::group::chezmoi init + apply"
chezmoi init --source ~/dotfiles --no-tty \
  --promptString "Git name=Test User" \
  --promptString "Git email (work email on a work machine)=test@example.com" \
  --promptBool "Work machine (skips personal-only languages)=$WORK"
chezmoi apply --no-tty
echo "::endgroup::"

echo "::group::second apply (from zsh, with mise tools on PATH)"
zsh -i -c 'chezmoi apply --no-tty'
echo "::endgroup::"

fail=0
check() { if zsh -i -c "$1" >/dev/null 2>&1; then echo "ok   $2"; else echo "FAIL $2"; fail=1; fi; }
for t in zsh tmux nvim git fzf rg fd bat zoxide direnv gh jq mise starship \
         eza delta lazygit atuin tree-sitter yazi lazydocker sesh sesh-pick node python dotnet; do
  check "command -v $t" "$t on PATH"
done
if [[ $WORK == true ]]; then
  for t in go cargo lua uv; do check "! command -v $t" "$t absent (work)"; done
fi
# shims in .zshenv: tools must resolve without an interactive shell too
for t in nvim fzf sesh delta; do
  if zsh -c "command -v $t" >/dev/null 2>&1; then echo "ok   $t non-interactive"; else echo "FAIL $t non-interactive"; fail=1; fi
done
check '! dpkg -l fzf ripgrep neovim >/dev/null 2>&1' "cli tools not from apt"
check 'nvim --version | grep -qE "v0\.(1[1-9]|[2-9][0-9])"' "nvim >= 0.11"
check '[[ $(git config core.pager) == delta ]]' "gitconfig uses delta after 2nd apply"
check 'tmux -f ~/.config/tmux/tmux.conf start-server \; show -gv @continuum-restore | grep -qx on' "tmux.conf loads (+ continuum)"
check '[[ -f ~/.local/share/tmux/plugins/tmux-resurrect/resurrect.tmux ]]' "tmux plugins cloned"
check '[[ $(getent passwd dev | cut -d: -f7) == */zsh ]]' "login shell is zsh"
exit $fail
INNER
OUTER
