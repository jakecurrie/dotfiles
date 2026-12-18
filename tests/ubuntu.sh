#!/usr/bin/env bash
# Bootstrap the repo's *working tree* in a fresh Ubuntu container as a non-root
# sudo user, the way a new machine (or WSL) would, answering the installer
# questions from env vars, then check the result. WSL-only bits (cmd.exe,
# Windows home) can't run here, so "Is this WSL" is answered no.
#
#   tests/ubuntu.sh
#   LANGS=go/rust/lua TOOLS_rust=cargo-nextest CLOUD=aws tests/ubuntu.sh
#   CONTAINER=docker tests/ubuntu.sh
#
# Multichoice answers are /-separated. Unset = choose nothing.
set -euo pipefail

engine=${CONTAINER:-podman}
image=${IMAGE:-ubuntu:24.04}
repo=$(cd "$(dirname "$0")/.." && pwd)

envs=(-e LANGS="${LANGS:-python/dotnet}" -e CLOUD="${CLOUD:-azure}" -e GITHUB_TOKEN="${GITHUB_TOKEN:-}")
for l in node python dotnet go rust lua; do
  v="TOOLS_$l"
  envs+=(-e "$v=${!v:-}")
done

# label=disable: read the repo under SELinux without relabeling it
exec "$engine" run --rm -i --security-opt label=disable \
  -v "$repo:/src:ro" "${envs[@]}" \
  "$image" bash -s <<'OUTER'
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq sudo curl git ca-certificates xz-utils locales >/dev/null
useradd -m -s /bin/bash dev
echo 'dev ALL=(ALL) NOPASSWD:ALL' >/etc/sudoers.d/dev

sudo -iu dev env LANGS="$LANGS" CLOUD="$CLOUD" GITHUB_TOKEN="$GITHUB_TOKEN" \
  TOOLS_node="$TOOLS_node" TOOLS_python="$TOOLS_python" TOOLS_dotnet="$TOOLS_dotnet" \
  TOOLS_go="$TOOLS_go" TOOLS_rust="$TOOLS_rust" TOOLS_lua="$TOOLS_lua" bash -s <<'INNER'
set -euo pipefail
cp -a /src ~/dotfiles
sh -c "$(curl -fsLS get.chezmoi.io)" -- -b ~/.local/bin >/dev/null
export PATH="$HOME/.local/bin:$PATH"

prompts=(
  --promptString "Git name=Test User"
  --promptString "Git email for this machine=test@example.com"
  --promptBool "Is this WSL=false"
)
[[ -n $LANGS ]] && prompts+=(--promptMultichoice "Languages to install=$LANGS")
[[ -n $CLOUD ]] && prompts+=(--promptMultichoice "Cloud CLIs to install=$CLOUD")
for l in node python dotnet go rust lua; do
  v="TOOLS_$l"
  [[ -n ${!v} ]] && prompts+=(--promptMultichoice "Extra $l tooling=${!v}")
done

echo "::group::chezmoi init + apply (langs=$LANGS cloud=$CLOUD)"
chezmoi init --source ~/dotfiles --no-tty "${prompts[@]}"
cat ~/.config/chezmoi/chezmoi.toml
chezmoi apply --no-tty
echo "::endgroup::"

echo "::group::second apply (from zsh, with mise tools on PATH)"
zsh -i -c 'chezmoi apply --no-tty'
echo "::endgroup::"

fail=0
check() { if zsh -i -c "$1" >/dev/null 2>&1; then echo "ok   $2"; else echo "FAIL $2"; fail=1; fi; }
chosen() { [[ "/$1/" == */"$2"/* ]]; }

for t in zsh tmux nvim git fzf rg fd bat zoxide direnv gh jq mise starship \
         eza delta lazygit atuin tree-sitter yazi lazydocker sesh sesh-pick gh-dash; do
  check "command -v $t" "$t on PATH"
done

# languages: present iff chosen (or pulled in by a cloud CLI that needs them)
declare -A exe=([node]=node [python]=python [dotnet]=dotnet [go]=go [rust]=cargo [lua]=lua)
for l in "${!exe[@]}"; do
  implied=false
  [[ $l == node ]] && chosen "$CLOUD" cloudflare && implied=true
  [[ $l == python ]] && chosen "$CLOUD" azure && implied=true
  if chosen "$LANGS" "$l" || $implied; then
    check "command -v ${exe[$l]}" "$l installed"
  else
    check "! command -v ${exe[$l]}" "$l not installed"
  fi
done
for l in node python dotnet go rust lua; do
  v="TOOLS_$l"; val=${!v}
  for t in ${val//\// }; do
    check "command -v $t" "$l tool $t"
  done
done
declare -A cloudbin=([aws]=aws [azure]=az [cloudflare]=wrangler)
for c in aws azure cloudflare; do
  if chosen "$CLOUD" "$c"; then check "command -v ${cloudbin[$c]}" "$c cli"; else check "! command -v ${cloudbin[$c]}" "no $c cli"; fi
done

# shims in .zshenv: tools must resolve without an interactive shell too
for t in nvim fzf sesh delta; do
  if zsh -c "command -v $t" >/dev/null 2>&1; then echo "ok   $t non-interactive"; else echo "FAIL $t non-interactive"; fail=1; fi
done
check '! dpkg -l fzf ripgrep neovim >/dev/null 2>&1' "cli tools not from apt"
check 'nvim --version | grep -qE "v0\.(1[1-9]|[2-9][0-9])"' "nvim >= 0.11"
check 'nvim --headless -c "lua print(vim.inspect(require(\"jcurrie.machine\").languages))" -c qa 2>&1 | grep -q .' "nvim reads machine choices"
check '[[ $(git config core.pager) == delta ]]' "gitconfig uses delta after 2nd apply"
check 'tmux -f ~/.config/tmux/tmux.conf start-server \; show -gv @continuum-restore | grep -qx on' "tmux.conf loads (+ continuum)"
check '[[ -f ~/.local/share/tmux/plugins/tmux-resurrect/resurrect.tmux ]]' "tmux plugins cloned"
check '[[ $(getent passwd dev | cut -d: -f7) == */zsh ]]' "login shell is zsh"
check '[[ -L ~/.config/nvim/lazy-lock.json ]]' "lazy-lock.json symlinked into repo"
exit $fail
INNER
OUTER
