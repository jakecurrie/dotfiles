#!/usr/bin/env bash
# Bootstrap the repo's *working tree* in a fresh Ubuntu container as a non-root
# sudo user, the way a new machine (or WSL) would, answering the installer
# questions from env vars, then check the result. WSL-only bits (cmd.exe,
# Windows home) can't run here, so "Is this WSL" is answered no.
#
#   tests/ubuntu.sh
#   LANGS=go/rust/lua TOOLS_rust=cargo-nextest CLOUD=aws tests/ubuntu.sh
#   CONTAINER=docker tests/ubuntu.sh
#   CORP_CA=1 LANGS=node/python tests/ubuntu.sh   # simulate a TLS-inspecting proxy
#
# Multichoice answers are /-separated. Unset = choose nothing.
set -euo pipefail

engine=${CONTAINER:-podman}
image=${IMAGE:-ubuntu:24.04}
repo=$(cd "$(dirname "$0")/.." && pwd)

envs=(-e LANGS="${LANGS:-python/dotnet}" -e CLOUD="${CLOUD:-azure}" -e CORP_CA="${CORP_CA:-}" -e GITHUB_TOKEN="${GITHUB_TOKEN:-}")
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
apt-get install -y -qq sudo curl git ca-certificates xz-utils locales openssl >/dev/null
useradd -m -s /bin/bash dev
echo 'dev ALL=(ALL) NOPASSWD:ALL' >/etc/sudoers.d/dev

sudo -iu dev env LANGS="$LANGS" CLOUD="$CLOUD" CORP_CA="$CORP_CA" GITHUB_TOKEN="$GITHUB_TOKEN" \
  TOOLS_node="$TOOLS_node" TOOLS_python="$TOOLS_python" TOOLS_dotnet="$TOOLS_dotnet" \
  TOOLS_go="$TOOLS_go" TOOLS_rust="$TOOLS_rust" TOOLS_lua="$TOOLS_lua" bash -s <<'INNER'
set -euo pipefail
cp -a /src ~/dotfiles
sh -c "$(curl -fsLS get.chezmoi.io)" -- -b ~/.local/bin >/dev/null
export PATH="$HOME/.local/bin:$PATH"

if [[ -n $CORP_CA ]]; then
  # a fake TLS-inspecting proxy CA, and a localhost server cert it signed
  mkdir -p ~/.config/corp-ca ~/fakeproxy && cd ~/fakeproxy
  # proper v3 extensions: python 3.13's strict verification rejects bare-bones certs
  openssl req -x509 -newkey rsa:2048 -nodes -keyout ca.key -out ca.crt -days 2 -subj "/O=Test Corp/CN=Test Corp Root CA" \
    -addext "basicConstraints=critical,CA:TRUE" -addext "keyUsage=critical,keyCertSign,cRLSign" -addext "subjectKeyIdentifier=hash" 2>/dev/null
  openssl req -newkey rsa:2048 -nodes -keyout srv.key -out srv.csr -subj "/CN=localhost" 2>/dev/null
  printf 'subjectAltName=DNS:localhost\nauthorityKeyIdentifier=keyid,issuer\nbasicConstraints=CA:FALSE\nkeyUsage=critical,digitalSignature,keyEncipherment\nextendedKeyUsage=serverAuth\n' > leaf.ext
  openssl x509 -req -in srv.csr -CA ca.crt -CAkey ca.key -CAcreateserial -out srv.crt -days 2 -extfile leaf.ext 2>/dev/null
  cp ca.crt ~/.config/corp-ca/test-corp.crt
  cd ~
fi

prompts=(
  --promptString "TLS-inspecting proxy root CA to trust (e.g. Zscaler; leave blank if none)=${CORP_CA:+Test Corp}"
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
# --promptDefaults: questions not answered above take their default (none);
# </dev/null: a prompt must never read this script from stdin
chezmoi init --source ~/dotfiles --no-tty --promptDefaults "${prompts[@]}" </dev/null
cat ~/.config/chezmoi/chezmoi.toml
chezmoi apply --no-tty </dev/null
echo "::endgroup::"

echo "::group::second apply (from zsh, with mise tools on PATH)"
zsh -i -c 'chezmoi apply --no-tty' </dev/null
echo "::endgroup::"

fail=0 ran=0
check() { ran=$((ran + 1)); _check "$@"; }
_check() { if zsh -i -c "$1" >/dev/null 2>&1; then echo "ok   $2"; else echo "FAIL $2"; fail=1; fi; }
chosen() { [[ "/$1/" == */"$2"/* ]]; }

for t in zsh tmux nvim git fzf rg fd bat zoxide direnv gh jq mise starship \
         eza delta lazygit atuin tree-sitter yazi lazydocker sesh sesh-pick gh-dash vivid font font-install clip-copy clip-paste statusbar tmux-status update chezmoi-set; do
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

if [[ -n $CORP_CA ]]; then
  check 'openssl verify -CAfile /etc/ssl/certs/ca-certificates.crt ~/fakeproxy/srv.crt' "corp CA in system trust store"
  check '[[ -n $SSL_CERT_FILE && -n $NODE_EXTRA_CA_CERTS && -n $REQUESTS_CA_BUNDLE ]]' "CA env vars set (interactive)"
  if zsh -c '[[ -n $SSL_CERT_FILE && -n $NODE_EXTRA_CA_CERTS ]]'; then echo "ok   CA env vars set (non-interactive)"; else echo "FAIL CA env vars set (non-interactive)"; fail=1; fi
  # serve https with a cert signed by the fake proxy CA, then fetch it the way tools would
  (cd ~/fakeproxy && zsh -c 'python -c "
import http.server, ssl
s = http.server.HTTPServer((\"localhost\", 8443), http.server.SimpleHTTPRequestHandler)
c = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); c.load_cert_chain(\"srv.crt\", \"srv.key\")
s.socket = c.wrap_socket(s.socket, server_side=True); s.serve_forever()"' >/dev/null 2>&1 &)
  sleep 2
  check 'curl -fsS -o /dev/null https://localhost:8443/' "curl trusts proxy-signed https"
  if zsh -c 'python -c "import urllib.request; urllib.request.urlopen(\"https://localhost:8443/\")"' 2>/dev/null; then echo "ok   mise python trusts proxy-signed https"; else echo "FAIL mise python trusts proxy-signed https"; fail=1; fi
  if zsh -c 'node -e "require(\"https\").get(\"https://localhost:8443/\", r => process.exit(r.statusCode === 200 ? 0 : 1)).on(\"error\", () => process.exit(1))"' 2>/dev/null; then echo "ok   node trusts proxy-signed https"; else echo "FAIL node trusts proxy-signed https"; fail=1; fi
fi
if ((ran < 20)); then echo "FAIL only $ran checks ran"; fail=1; fi
exit $fail
INNER
OUTER
