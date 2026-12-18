#!/usr/bin/env bash
# Read-only pre-flight for adopting these dotfiles on an already set-up machine.
# Run it from your normal shell BEFORE `chezmoi apply`:
#
#   ~/dotfiles/scripts/audit.sh
#
# It changes nothing and never prints secret values (only whether something
# exists). It reports:
#   1. files chezmoi will overwrite, and what in them to move to *.local
#   2. tools installed more than once / outside mise
#   3. other version managers and the shell lines that load them
#   4. auth/credentials and package registries (kept: chezmoi never touches these)
#   5. network: TLS-inspecting proxies (Zscaler etc.) and proxy settings
#   6. shell history and editor data that would look "lost"
set -uo pipefail

if [[ -t 1 ]]; then B=$'\e[1m' Y=$'\e[33m' G=$'\e[32m' D=$'\e[2m' R=$'\e[0m'; else B= Y= G= D= R=; fi
h() { printf '\n%s== %s ==%s\n' "$B" "$1" "$R"; }
warn() { printf '  %s!%s %s\n' "$Y" "$R" "$*"; }
ok() { printf '  %s✓%s %s\n' "$G" "$R" "$*"; }
note() { printf '  %s%s%s\n' "$D" "$*" "$R"; }
before=() after=()
add_todo() { before+=("$*"); }      # do before `chezmoi apply`
add_after() { after+=("$*"); }      # do after it

repo=$(cd "$(dirname "$0")/.." && pwd)
initialised=false
[[ -f ~/.config/chezmoi/chezmoi.toml ]] && command -v chezmoi >/dev/null && initialised=true

rc_files=(~/.zshrc ~/.zshenv ~/.zprofile ~/.bashrc ~/.bash_profile ~/.profile)
existing_rcs=()
for f in "${rc_files[@]}"; do [[ -f $f && ! -L $f ]] && existing_rcs+=("$f"); done

# lines in $1 that the repo's version ($2) doesn't have, minus blanks/comments
extra_lines() {
  grep -nvxFf <(sed 's/^[[:space:]]*//; s/[[:space:]]*$//' "$2") <(sed 's/^[[:space:]]*//; s/[[:space:]]*$//' "$1") 2>/dev/null |
    grep -vE '^[0-9]+:(#|$)'
}

# --- 0 ------------------------------------------------------------------------
h "machine"
os=$(uname -s)
distro=$( (. /etc/os-release 2>/dev/null && echo "$PRETTY_NAME") || sw_vers -productName 2>/dev/null || echo "$os")
wsl=no; grep -qi microsoft /proc/sys/kernel/osrelease 2>/dev/null && wsl=yes
note "$distro, WSL: $wsl, login shell: ${SHELL:-?}"
command -v chezmoi >/dev/null && note "chezmoi: $(chezmoi --version | awk '{print $3}')" || note "chezmoi: not installed yet"
command -v mise >/dev/null && note "mise: $(mise --version | awk '{print $1}')" || note "mise: not installed yet"

# --- 1 ------------------------------------------------------------------------
h "1. files chezmoi will replace"
if $initialised; then
  changed=$(chezmoi status --exclude=scripts,externals 2>/dev/null | awk '$1 ~ /M|A/ {print "~/" $2}')
  if [[ -n $changed ]]; then
    note "chezmoi status (modified/added on apply):"
    printf '    %s\n' $changed
  else
    ok "nothing differs from the repo"
  fi
else
  note "chezmoi not initialised yet; these managed files already exist and would be replaced:"
  for f in ~/.zshrc ~/.zshenv ~/.gitconfig ~/.config/nvim ~/.config/tmux ~/.config/starship.toml \
           ~/.config/mise/config.toml ~/.config/atuin/config.toml ~/.config/wezterm ~/.config/ghostty \
           ~/.config/lazydocker/config.yml ~/.config/uv/uv.toml ~/.config/git/ignore; do
    [[ -e $f ]] && printf '    %s\n' "${f/#$HOME/\~}"
  done
fi

# shell lines the repo's version doesn't have (go in ~/.zshrc.local, which the new .zshrc sources)
show_extra() { # file repo-version label
  local lines
  lines=$(extra_lines "$1" "$2" | head -40)
  [[ -z $lines ]] && return
  warn "${1/#$HOME/\~}: $3"
  printf '%s\n' "$lines" | sed -E 's/(TOKEN|SECRET|PASSWORD|PASS|KEY)=[^ ]*/\1=<hidden>/Ig; s/^/      /'
  add_todo "move what you need from ${1/#$HOME/\~} (section 1) into ~/.zshrc.local"
}
[[ -f ~/.zshrc ]] && show_extra ~/.zshrc "$repo/dot_zshrc" "lines not in the repo's .zshrc (will be lost; move what you need to ~/.zshrc.local):"
[[ -f ~/.zshenv ]] && show_extra ~/.zshenv "$repo/dot_zshenv" "lines not in the repo's .zshenv (will be lost; move what you need to ~/.zshrc.local):"
[[ -f ~/.zprofile ]] && show_extra ~/.zprofile /dev/null "not managed by the repo (kept), but check it doesn't load another version manager:"
if [[ $(basename "${SHELL:-}") == bash ]]; then
  for f in ~/.bashrc ~/.bash_profile ~/.profile; do
    [[ -f $f ]] && show_extra "$f" /dev/null "your current shell is bash; zsh won't read this, so port what you need to ~/.zshrc.local:"
  done
fi
[[ -f ~/.zshrc.local ]] && ok "~/.zshrc.local exists (kept, sourced by the new .zshrc)"

if git config --global --list >/dev/null 2>&1 && [[ ! -L ~/.gitconfig ]]; then
  # keys the repo's gitconfig sets itself (rendered if chezmoi is set up)
  if $initialised; then
    repo_keys=$(chezmoi cat ~/.gitconfig 2>/dev/null | git config -f /dev/stdin --list --name-only 2>/dev/null | sort -u)
  else
    repo_keys=$(printf '%s\n' user.name user.email credential.https://github.com.helper credential.https://gist.github.com.helper)
  fi
  gl=$(git config --global --list --name-only 2>/dev/null | sort -u | grep -vxFf <(printf '%s\n' "$repo_keys") |
    grep -vE '^include\.path$')
  if [[ -n $gl ]]; then
    warn "~/.gitconfig settings that the repo's gitconfig won't have (move to ~/.gitconfig.local):"
    printf '      %s\n' $gl
    add_todo "copy the ~/.gitconfig settings listed in section 1 into ~/.gitconfig.local"
  fi
fi
[[ -f ~/.gitconfig.local ]] && ok "~/.gitconfig.local exists (kept, included last)"

# --- 2 ------------------------------------------------------------------------
h "2. tools: duplicates and where they come from"
origin() {
  case $1 in
    "$HOME"/.local/share/mise/*) echo mise ;;
    "$HOME"/.nvm/*) echo nvm ;;
    "$HOME"/.pyenv/*) echo pyenv ;;
    "$HOME"/.asdf/*) echo asdf ;;
    "$HOME"/.volta/*) echo volta ;;
    "$HOME"/.cargo/bin/*) echo "cargo/rustup" ;;
    "$HOME"/.dotnet/*) echo "dotnet-install" ;;
    "$HOME"/go/bin/*) echo "go install" ;;
    "$HOME"/.local/bin/*) echo "~/.local/bin (manual/pipx)" ;;
    /mnt/[a-z]/*) echo "Windows (via WSL PATH)" ;;
    /snap/*) echo snap ;;
    /home/linuxbrew/* | /opt/homebrew/* | /usr/local/Cellar/*) echo homebrew ;;
    /usr/local/*) echo "/usr/local (manual)" ;;
    /usr/* | /bin/* | /sbin/*)
      if command -v dpkg >/dev/null; then dpkg -S "$1" 2>/dev/null | head -1 | cut -d: -f1 | sed 's/^/apt: /' || echo system
      elif command -v rpm >/dev/null; then rpm -qf "$1" --qf '%{NAME}' 2>/dev/null | sed 's/^/dnf: /' || echo system
      else echo system; fi ;;
    *) echo "?" ;;
  esac
}
tools="nvim starship fzf rg fd fdfind bat batcat eza zoxide direnv atuin delta lazygit lazydocker yazi gh gh-dash jq tree-sitter sesh tmux
node npm npx pnpm bun python python3 pip pip3 uv pipx dotnet go cargo rustc rustup lua luarocks aws az wrangler"
dupes=0
for t in $tools; do
  paths=$(type -ap "$t" 2>/dev/null | while IFS= read -r p; do
    printf '%s\t%s\n' "$(cd -P "$(dirname "$p")" 2>/dev/null && pwd)/${p##*/}" "$p"
  done | awk -F'\t' '!seen[$1]++ {print $2}')
  [[ -z $paths ]] && continue
  # one entry per origin: mise's shim + install dir are one copy, and rustup's
  # ~/.cargo/bin is what mise's rust uses
  srcs="" origins=""
  while IFS= read -r p; do
    o=$(origin "$p")
    [[ $o == cargo/rustup && " $origins " == *" mise "* && $t =~ ^(cargo|rustc|rustup)$ ]] && continue
    [[ " $origins " == *" $o "* ]] && continue
    origins+=" $o"
    srcs+="${p/#$HOME/\~} [$o]; "
  done <<<"$paths"
  n=$(grep -o '; ' <<<"$srcs" | wc -l | tr -d ' ')
  if ((n > 1)) && [[ $t =~ ^(python|python3|pip|pip3)$ ]]; then
    note "$t: ${srcs%; }"
    note "    (the system python belongs to the OS package manager: leave it installed)"
  elif ((n > 1)); then
    warn "$t: $n copies -> ${srcs%; }"; dupes=$((dupes + 1))
  else
    note "$t: ${srcs%; }"
  fi
done
((dupes)) && add_after "once everything works, remove the old copies of the $dupes duplicated tools in section 2 (mise's copies are first on PATH)"
note "(after apply, mise-managed tools come first on PATH; system copies are just unused)"

# --- 3 ------------------------------------------------------------------------
h "3. other version managers"
found_vm=0
check_vm() { # name dir hook-regex how-to-list-globals
  local name=$1 dir=$2 re=$3 globals=$4
  [[ -e $dir ]] || return 0
  found_vm=1
  warn "$name at ${dir/#$HOME/\~}"
  local hooks
  hooks=$(grep -nE "$re" "${existing_rcs[@]}" /dev/null 2>/dev/null | sed "s|$HOME|~|")
  [[ -n $hooks ]] && note "    loaded by: $(echo "$hooks" | cut -d: -f1,2 | tr '\n' ' ')" \
    && note "    (the new .zshrc won't load it, so things installed through it stop being on PATH)"
  [[ -n $globals ]] && note "    reinstall under mise if needed: $globals"
}
check_vm nvm ~/.nvm 'nvm' "global npm packages: \`ls ~/.nvm/versions/node/*/lib/node_modules\`"
check_vm fnm ~/.local/share/fnm 'fnm' ""
check_vm volta ~/.volta 'volta|VOLTA' "\`volta list\`"
check_vm pyenv ~/.pyenv 'pyenv' "\`pyenv versions\`, pip packages per version"
check_vm conda ~/miniconda3 'conda' "conda envs: \`conda env list\`"
check_vm conda ~/anaconda3 'conda' "conda envs: \`conda env list\`"
check_vm asdf ~/.asdf 'asdf' "\`asdf list\` (mise reads .tool-versions files, so projects keep working)"
check_vm sdkman ~/.sdkman 'sdkman' ""
check_vm rbenv ~/.rbenv 'rbenv' ""
check_vm "dotnet (dotnet-install)" ~/.dotnet/dotnet 'DOTNET|dotnet' "SDKs: \`~/.dotnet/dotnet --list-sdks\`"
for d in /usr/share/dotnet /usr/lib/dotnet /usr/local/go; do [[ -d $d ]] && { found_vm=1; note "system install: $d (fine; mise's comes first on PATH)"; }; done
[[ -d ~/.rustup ]] && ok "rustup at ~/.rustup: mise's rust reuses it, no duplicate"
command -v pipx >/dev/null && [[ -n $(pipx list --short 2>/dev/null) ]] && note "pipx apps (keep working): $(pipx list --short 2>/dev/null | awk '{print $1}' | tr '\n' ' ')"
[[ -d ~/.dotnet/tools ]] && ok "dotnet global tools in ~/.dotnet/tools stay on PATH"
((found_vm)) || ok "none found"

# --- 4 ------------------------------------------------------------------------
h "4. auth, credentials and package registries (presence only; chezmoi never touches these)"
present() { [[ -e $1 ]] && ok "$2 (${1/#$HOME/\~})"; }
if command -v gh >/dev/null; then
  gh auth status >/dev/null 2>&1 && ok "gh: logged in ($(gh auth status 2>&1 | grep -oE 'account [^ ]+' | head -1))" || note "gh: not logged in"
fi
present ~/.config/gh/hosts.yml "gh hosts config"
present ~/.aws/credentials "AWS credentials"; present ~/.aws/config "AWS config"
present ~/.azure/azureProfile.json "Azure CLI login"
for w in ~/.wrangler ~/.config/.wrangler; do present "$w" "wrangler login"; done
present ~/.docker/config.json "docker registry logins"
present ~/.git-credentials "git plain-text credential store"
[[ -f ~/.npmrc ]] && { grep -q '_authToken\|_auth' ~/.npmrc && ok "~/.npmrc contains registry auth" || ok "~/.npmrc"; }
for n in ~/.nuget/NuGet/NuGet.Config ~/.config/NuGet/NuGet.Config; do present "$n" "NuGet feeds config"; done
for p in ~/.config/pip/pip.conf ~/.pip/pip.conf; do present "$p" "pip config"; done
if [[ -f ~/.config/uv/uv.toml ]]; then
  grep -q '\[\[index\]\]\|index-url' ~/.config/uv/uv.toml && ok "uv.toml with package indexes (~/.config/uv/uv.toml; the repo no longer manages this file)" \
    || ok "~/.config/uv/uv.toml (the repo no longer manages this file)"
fi
present ~/.cargo/config.toml "cargo config (registries/proxy)"
present ~/.cargo/credentials.toml "cargo registry tokens"
present ~/.yarnrc.yml "yarn config"
present ~/.netrc "~/.netrc (go/private git over https)"
reg_env=$(env | cut -d= -f1 | grep -E '^(NPM_TOKEN|NODE_AUTH_TOKEN|UV_INDEX|UV_EXTRA_INDEX|PIP_INDEX|PIP_EXTRA_INDEX|GOPRIVATE|GOPROXY|GONOSUMDB|GOFLAGS|NUGET_|CARGO_REGISTRIES_|ARTIFACTORY|JFROG)' | sort -u | tr '\n' ' ')
[[ -n $reg_env ]] && warn "registry env vars set in this shell: $reg_env(names only; keep their exports in ~/.zshrc.local)"
present ~/.config/github-copilot "Copilot login"
keys=$(ls ~/.ssh/*.pub 2>/dev/null | xargs -n1 basename 2>/dev/null | tr '\n' ' ')
[[ -n $keys ]] && ok "ssh keys: $keys"
helper=$(git config --global credential.helper 2>/dev/null)
[[ -n $helper ]] && note "current git credential.helper: $helper (keep it via ~/.gitconfig.local if it isn't GCM/gh)"

# --- 5 ------------------------------------------------------------------------
h "5. network: TLS inspection and proxies"
proxy_env=$(env | cut -d= -f1 | grep -iE '^(https?_proxy|all_proxy|no_proxy)$' | sort -u | tr '\n' ' ')
[[ -n $proxy_env ]] && warn "proxy env vars set: $proxy_env(keep them in ~/.zshrc.local; mise, git and curl all honour them)"
if command -v openssl >/dev/null; then
  issuer=$(timeout 10 openssl s_client -connect github.com:443 -servername github.com </dev/null 2>/dev/null |
    openssl x509 -noout -issuer 2>/dev/null | sed 's/^issuer= *//')
  if [[ -z $issuer ]]; then
    warn "couldn't reach github.com:443 (blocked, or a proxy is required)"
  elif grep -qiE 'zscaler|netskope|palo alto|forcepoint|fortinet|bluecoat|symantec web|mcafee web|corp|proxy' <<<"$issuer"; then
    warn "HTTPS is being intercepted. github.com's certificate is issued by: $issuer"
    note "    answer the 'TLS-inspecting proxy root CA' question at chezmoi init with a name from that issuer (e.g. Zscaler)"
    add_todo "note the proxy CA name from section 5 for the 'TLS-inspecting proxy' question at chezmoi init"
  else
    ok "no TLS interception detected (github.com issued by: $issuer)"
  fi
fi
if command -v curl >/dev/null; then
  if curl -fsS -o /dev/null --max-time 10 https://github.com 2>/dev/null; then
    ok "curl trusts the github.com certificate (system CA store is fine)"
  else
    warn "curl can't verify https://github.com: the proxy's root CA isn't in the system trust store yet"
    note "    the README's 'locked-down network' steps get it in before cloning/applying"
  fi
fi
tls_env=$(env | cut -d= -f1 | grep -E '^(SSL_CERT_FILE|SSL_CERT_DIR|REQUESTS_CA_BUNDLE|NODE_EXTRA_CA_CERTS|PIP_CERT|AWS_CA_BUNDLE|CURL_CA_BUNDLE|GIT_SSL_CAINFO|CARGO_HTTP_CAINFO)$' | sort -u | tr '\n' ' ')
[[ -n $tls_env ]] && note "CA env vars already set: $tls_env(the repo sets these itself when a proxy CA is configured)"
[[ -d /usr/local/share/ca-certificates && -n $(ls /usr/local/share/ca-certificates 2>/dev/null) ]] && note "extra CAs already installed: $(ls /usr/local/share/ca-certificates | tr '\n' ' ')"

if [[ $wsl == yes ]]; then
  command -v win32yank.exe >/dev/null && ok "win32yank.exe: $(command -v win32yank.exe)" \
    || note "win32yank.exe not installed yet (the repo installs it; it's what clip-copy/nvim use)"
  for t in wl-copy xclip xsel; do
    command -v $t >/dev/null && warn "$t is installed: WSLg/X clipboard bridges are flaky; the repo routes nvim/tmux/shell through win32yank instead"
  done
  for f in ~/.tmux.conf ~/.config/tmux/tmux.conf; do
    [[ -f $f && ! -L $f ]] && grep -qE 'clip\.exe|win32yank|xclip|wl-copy|set-clipboard|copy-pipe' "$f" &&
      note "${f/#$HOME/\~} has clipboard settings: replaced by the repo's (copy-pipe -> clip-copy)"
  done
fi

# --- 6 ------------------------------------------------------------------------
h "6. history and editor data"
for hf in ~/.zsh_history ~/.histfile; do
  if [[ -s $hf ]]; then
    warn "${hf/#$HOME/\~}: $(wc -l <"$hf" | tr -d ' ') lines. The new config keeps history in ~/.local/state/zsh/history,"
    note "    so import it after apply:  atuin import zsh   (with HISTFILE=$hf)"
    add_after "HISTFILE=${hf/#$HOME/\~} atuin import zsh"
  fi
done
[[ -s ~/.bash_history ]] && note "~/.bash_history: $(wc -l <~/.bash_history | tr -d ' ') lines (atuin import bash)"
if [[ -d ~/.config/nvim && ! -f ~/.config/nvim/lua/jcurrie/init.lua ]]; then
  warn "an existing nvim config lives in ~/.config/nvim and will be replaced"
  remote=$(git -C ~/.config/nvim remote get-url origin 2>/dev/null) && note "    it's a git repo ($remote)"
  add_todo "back up ~/.config/nvim and move ~/.local/share/nvim ~/.local/state/nvim aside so plugins/mason start clean"
fi
[[ -d ~/.local/share/nvim/lazy ]] && note "nvim plugin data: ~/.local/share/nvim ($(du -sh ~/.local/share/nvim 2>/dev/null | cut -f1))"
[[ -d ~/.local/share/tmux/resurrect || -d ~/.tmux/resurrect ]] && note "existing tmux-resurrect saves found"

# ------------------------------------------------------------------------------
h "suggested order"
note "1. back up:  tar czf ~/pre-dotfiles-\$(date +%F).tgz ${existing_rcs[*]/#$HOME/\~} ~/.gitconfig ~/.config/nvim 2>/dev/null"
i=2
for t in ${before[@]+"${before[@]}"}; do note "$i. $t"; i=$((i + 1)); done
note "$i. chezmoi init --source ~/dotfiles && chezmoi diff, then chezmoi apply (twice)"; i=$((i + 1))
for t in ${after[@]+"${after[@]}"}; do note "$i. $t"; i=$((i + 1)); done
note "$i. check auth still works: gh auth status, az account show / aws sts get-caller-identity, git fetch in a work repo"
