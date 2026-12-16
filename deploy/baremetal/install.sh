#!/usr/bin/env bash
# OutcomeGo bare-metal installer for Debian 13 (no Docker).
# Written from scratch against the upstream interface facts in
# deploy/compose.yaml, docker/app.Dockerfile, docker/computer.Dockerfile and
# apps/cli/src/{config,setup}.ts of jingyi0605/OutcomeGo (GPL-3.0).
# Idempotent: re-running upgrades in place; secrets and data are preserved.
set -euo pipefail

OG_VERSION="${OUTCOMEGO_VERSION:-0.1.9}"
# Build from this repository (izerok/OutcomeGo-baremetal), not upstream
# and not the feature fork: the image must contain upstream product +
# bare-metal + first-boot setup only. OUTCOMEGO_REF pins the exact
# commit/tag/branch to build; the qcow2 workflow passes the commit it is
# building from, so images are reproducible and bake this repo's own
# source. The default follows this repo's default branch.
REPO_URL="${OUTCOMEGO_REPO_URL:-https://github.com/izerok/OutcomeGo-baremetal.git}"
OG_REF="${OUTCOMEGO_REF:-OutcomeGo}"
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
BUN_VERSION="1.4.2"          # packageManager in upstream package.json
NODE_VERSION="22.14.0"       # worker image is node:22-bookworm-slim
PREFIX=/opt/outcomego
ETC=/etc/outcomego
ENV_FILE="$ETC/outcomego.env"
RELEASE_DIR="$PREFIX/releases/$OG_VERSION"
SRC_DIR="$PREFIX/src-$OG_VERSION"
PUBLIC_HOST="${OUTCOMEGO_PUBLIC_HOST:-}"
WITH_OFFICE=0
RESET_ACCOUNT=0
NO_ACCOUNT=0
DEFER_PROVISION=0

for arg in "$@"; do
  case "$arg" in
    --with-office) WITH_OFFICE=1 ;;
    --reset-account) RESET_ACCOUNT=1 ;;
    # Skip the interactive owner-account step (automation / image builds).
    --no-account) NO_ACCOUNT=1 ;;
    # Image-build mode: install everything but generate no secrets, create
    # no database and start no services. First boot provisions the machine
    # (outcomego-firstboot.service); see firstboot.sh.
    --defer-provision) DEFER_PROVISION=1; NO_ACCOUNT=1 ;;
    --host=*) PUBLIC_HOST="${arg#--host=}" ;;
    *) echo "unknown argument: $arg" >&2; exit 2 ;;
  esac
done

[ "$(id -u)" -eq 0 ] || { echo "run as root" >&2; exit 1; }
. /etc/os-release
[ "${ID:-}" = debian ] || { echo "Debian only (found ${ID:-unknown})" >&2; exit 1; }

log() { printf '\n==> %s\n' "$*"; }

# ---------------------------------------------------------------- packages
# Desktop stack mirrors the apt list in docker/computer.Dockerfile;
# libopus0 is the server image's only extra library (docker/app.Dockerfile).
log "Installing apt packages"
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y --no-install-recommends \
  ca-certificates curl git unzip xz-utils sudo tini tzdata \
  postgresql postgresql-client libopus0 \
  chromium dbus-x11 dbus-user-session \
  fonts-dejavu-core fonts-liberation fonts-noto-core fonts-noto-cjk \
  fonts-noto-cjk-extra fonts-noto-color-emoji fonts-wqy-zenhei \
  fonts-wqy-microhei fonts-arphic-ukai fonts-arphic-uming \
  fonts-lxgw-wenkai fonts-crosextra-carlito fonts-crosextra-caladea \
  fonts-urw-base35 \
  antiword ffmpeg gcc gh imagemagick iproute2 jq \
  libreoffice-writer libreoffice-calc libreoffice-impress libreoffice-draw \
  mousepad mupdf file novnc poppler-utils \
  python3 python3-pip python3-venv python-is-python3 \
  ripgrep thunar tesseract-ocr tesseract-ocr-eng \
  unzip zip websockify wget x11-xserver-utils x11vnc xclip xdotool \
  xdg-utils xfce4-panel xfce4-settings xfce4-terminal xfconf \
  xfdesktop4 xfwm4 xvfb
systemctl enable --now postgresql

# ------------------------------------------------------------------- users
# Upstream runs everything as uid 1000 ("box"); the computer supervisor runs
# as root and drops bot processes to box (apps/computer/src/agent-process.ts).
log "Creating box user and directory layout"
if ! id box >/dev/null 2>&1; then
  useradd --uid 1000 --create-home --home-dir /home/box --shell /bin/bash box
fi
# Bots get passwordless sudo upstream (docker/computer-entrypoint.sh);
# the VM boundary is the isolation layer, there is none inside the VM.
printf 'box ALL=(ALL:ALL) NOPASSWD: ALL\n' > /etc/sudoers.d/outcomego-box
chmod 0440 /etc/sudoers.d/outcomego-box

install -d -m 0755 "$PREFIX/releases" "$ETC" /usr/lib/outcomego/bin /usr/lib/outcomego/lib
install -d -o box -g box -m 0700 /home/box /home/box/sand-data /home/box/.pi/agent
install -d -o box -g box -m 0755 /home/box/Downloads /home/box/Documents /workspace /workspace/slides
install -d -o box -g box -m 0700 /box-store /asset-store
ln -sfn /home/box/sand-data /home/box/agent-data
chown -h box:box /home/box/agent-data

# ------------------------------------------------------------- bun + node
if [ ! -x /usr/lib/outcomego/bin/bun ] || \
   [ "$(/usr/lib/outcomego/bin/bun --version 2>/dev/null)" != "$BUN_VERSION" ]; then
  log "Installing Bun $BUN_VERSION"
  tmp=$(mktemp -d)
  curl -fsSL "https://github.com/oven-sh/bun/releases/download/bun-v$BUN_VERSION/bun-linux-x64.zip" -o "$tmp/bun.zip"
  unzip -q "$tmp/bun.zip" -d "$tmp"
  install -m 0755 "$tmp/bun-linux-x64/bun" /usr/lib/outcomego/bin/bun
  rm -rf "$tmp"
fi
ln -sfn bun /usr/lib/outcomego/bin/bunx

if [ ! -x /usr/lib/outcomego/bin/node ] || \
   [ "$(/usr/lib/outcomego/bin/node --version 2>/dev/null)" != "v$NODE_VERSION" ]; then
  log "Installing Node $NODE_VERSION"
  tmp=$(mktemp -d)
  curl -fsSL "https://nodejs.org/dist/v$NODE_VERSION/node-v$NODE_VERSION-linux-x64.tar.xz" -o "$tmp/node-v$NODE_VERSION-linux-x64.tar.xz"
  curl -fsSL "https://nodejs.org/dist/v$NODE_VERSION/SHASUMS256.txt" -o "$tmp/SHASUMS256.txt"
  (cd "$tmp" && grep " node-v$NODE_VERSION-linux-x64.tar.xz\$" SHASUMS256.txt | sha256sum -c -)
  tar -xJf "$tmp/node-v$NODE_VERSION-linux-x64.tar.xz" -C "$tmp"
  install -m 0755 "$tmp/node-v$NODE_VERSION-linux-x64/bin/node" /usr/lib/outcomego/bin/node
  rm -rf "$tmp"
fi

# ------------------------------------------------------------------ source
log "Fetching OutcomeGo $OG_VERSION source ($REPO_URL @ $OG_REF)"
if [ ! -d "$SRC_DIR/.git" ]; then
  git init -q "$SRC_DIR"
  git -C "$SRC_DIR" remote add origin "$REPO_URL"
else
  git -C "$SRC_DIR" remote set-url origin "$REPO_URL"
fi
git -C "$SRC_DIR" fetch -q --depth 1 origin "$OG_REF"
git -C "$SRC_DIR" checkout -q FETCH_HEAD
ACTUAL_REF=$(git -C "$SRC_DIR" rev-parse HEAD)
# Fail loud on a wrong source: a full-SHA pin must match exactly, and the
# tree must carry the first-boot setup route plus the upstream plugin set
# (a wrong tree silently ships a different product).
case "$OG_REF" in
  *[!0-9a-f]*|'') ;;
  *) [ "${#OG_REF}" -eq 40 ] && { [ "$ACTUAL_REF" = "$OG_REF" ] || { echo "source ref mismatch: $ACTUAL_REF != $OG_REF" >&2; exit 1; }; } ;;
esac
[ -f "$SRC_DIR/apps/server/src/setup-route.ts" ] || { echo "missing first-boot setup route in source tree" >&2; exit 1; }
PLUGIN_COUNT=$(find "$SRC_DIR/packages/plugins" -mindepth 2 -maxdepth 2 -name plugin.json | wc -l)
# Upstream 0.1.9 ships 33 plugins; the feature fork adds Bark (34).
[ "$PLUGIN_COUNT" -ge 33 ] || { echo "plugin set incomplete: $PLUGIN_COUNT < 33" >&2; exit 1; }
for plugin in dingtalk-notify feishu-notify; do
  [ -f "$SRC_DIR/packages/plugins/$plugin/plugin.json" ] || { echo "missing plugin $plugin in source tree" >&2; exit 1; }
done
echo "SOURCE_REF_OK $ACTUAL_REF plugins=$PLUGIN_COUNT"

# ------------------------------------------------------------------- build
# Same filters/build commands as docker/app.Dockerfile + computer.Dockerfile.
log "Building server, worker, computer, db (this takes a while)"
cd "$SRC_DIR"
export PATH="/usr/lib/outcomego/bin:$PATH"
bun install --frozen-lockfile --production \
  --filter @outcomego/server --filter @outcomego/worker \
  --filter @outcomego/computer --filter @outcomego/db
bun --filter @outcomego/db db:generate
bun --filter @outcomego/server build
bun --filter @outcomego/worker build
bun --filter @outcomego/computer build
# v0.1.9: server hosts the web UI on 8787 when OUTCOMEGO_WEB_ROOT points at
# the desktop renderer build (docker/app.Dockerfile web-build stage).
ELECTRON_SKIP_BINARY_DOWNLOAD=1 bun install --frozen-lockfile --filter @outcomego/desktop
bun packages/plugins/scripts/generate.ts
bun --filter @outcomego/desktop build:web
rm -f apps/desktop/dist/manifest.json apps/desktop/dist/screenbot.html apps/desktop/dist/botdock.html

log "Assembling release $OG_VERSION"
rm -rf "$RELEASE_DIR.new"
install -d "$RELEASE_DIR.new/server" "$RELEASE_DIR.new/worker" \
  "$RELEASE_DIR.new/apps/computer/dist"
cp apps/server/dist/main.js "$RELEASE_DIR.new/server/main.js"
cp -a apps/desktop/dist "$RELEASE_DIR.new/server/web"
cp apps/worker/dist/main.js apps/worker/dist/healthcheck.js "$RELEASE_DIR.new/worker/"
# computer bundle keeps pi-coding-agent/pi-ai/playwright-core external
# (apps/computer/package.json build script), so node_modules ships with it.
cp apps/computer/dist/main.js apps/computer/dist/provider-cli.js \
   apps/computer/dist/installs-cli.js apps/computer/dist/browser-network-worker.mjs \
   "$RELEASE_DIR.new/apps/computer/dist/"
cp apps/computer/package.json "$RELEASE_DIR.new/apps/computer/package.json"
cp -a node_modules "$RELEASE_DIR.new/node_modules"
cp -a apps/computer/node_modules "$RELEASE_DIR.new/apps/computer/node_modules"
# migrate runs from the source tree layout (packages/db/scripts/deploy-schema.ts
# resolves paths relative to itself), so keep a pruned copy of it.
install -d "$RELEASE_DIR.new/db/packages/db"
cp -a packages/db/prisma packages/db/scripts packages/db/prisma.config.ts \
      packages/db/package.json "$RELEASE_DIR.new/db/packages/db/"
# Bun's isolated workspace layout puts db-only deps (dotenv, prisma, pg) in
# packages/db/node_modules, not the root one (migrate image copies all /app).
[ -d packages/db/node_modules ] && cp -a packages/db/node_modules "$RELEASE_DIR.new/db/packages/db/node_modules"
cp package.json bun.lock "$RELEASE_DIR.new/db/"
# bun --filter needs every workspace manifest present (the upstream migrate
# image copies them all for the same reason).
for manifest in apps/*/package.json packages/*/package.json; do
  install -d "$RELEASE_DIR.new/db/$(dirname "$manifest")"
  cp "$manifest" "$RELEASE_DIR.new/db/$manifest"
done
ln -sfn ../node_modules "$RELEASE_DIR.new/db/node_modules"
chown -R box:box "$RELEASE_DIR.new"
rm -rf "$RELEASE_DIR.old"
[ -d "$RELEASE_DIR" ] && mv "$RELEASE_DIR" "$RELEASE_DIR.old"
mv "$RELEASE_DIR.new" "$RELEASE_DIR"
ln -sfn "$RELEASE_DIR" "$PREFIX/current"
rm -rf "$RELEASE_DIR.old"

# ------------------------------------------- hardcoded upstream path layout
# apps/computer/src/screen-broker.ts hardcodes /usr/share/outcomego-desktop,
# /usr/share/novnc/utils/novnc_proxy and /workspace; agent-process.ts expects
# /usr/lib/outcomego/bin/outcomego-desktop-exec (only used with per-desktop
# memory limits, which bare metal leaves off - see README).
log "Installing desktop assets to upstream paths"
install -d /usr/share/outcomego-desktop
cp -a "$SRC_DIR/docker/desktop/." /usr/share/outcomego-desktop/
convert -size 1280x800 'gradient:#35383c-#151719' \
  /usr/share/outcomego-desktop/wallpaper.png 2>/dev/null || true
install -m 0644 "$SRC_DIR/docker/outcomego-vnc.html" /usr/share/novnc/outcomego.html
install -m 0644 "$SRC_DIR/docker/fonts/64-outcomego-cjk-aliases.conf" \
  /etc/fonts/conf.d/64-outcomego-cjk-aliases.conf
install -m 0755 "$SRC_DIR/docker/outcomego-screen-launch" \
  /usr/lib/outcomego/bin/outcomego-screen-launch
install -m 0755 "$SRC_DIR/docker/outcomego-pi-auth" /usr/lib/outcomego/bin/outcomego-pi-auth
install -m 0755 "$SRC_DIR/docker/outcomego-installs" /usr/lib/outcomego/bin/outcomego-installs
install -m 0755 "$SRC_DIR/docker/outcomego-box-timezone" /usr/lib/outcomego/bin/outcomego-box-timezone
ln -sfn /usr/bin/chromium /usr/lib/outcomego/bin/google-chrome
for tool in /usr/lib/outcomego/bin/*; do
  [ -e "/usr/bin/${tool##*/}" ] || ln -s "$tool" /usr/bin/
done

if [ "$WITH_OFFICE" -eq 1 ]; then
  log "Installing office toolkit (optional, mirrors computer.Dockerfile)"
  install -d /opt/sand/sand-host
  cp -a "$SRC_DIR/docker/officekit-ts" /opt/sand/sand-host/officekit-ts
  (cd /opt/sand/sand-host/officekit-ts && \
    /usr/lib/outcomego/bin/node -e 'process.exit(0)' && \
    PATH="/usr/lib/outcomego/bin:$PATH" bun install --production || true)
  pip install --break-system-packages --target /usr/lib/outcomego/python \
    python-pptx==1.0.2 python-docx==1.2.0 openpyxl==3.1.5 xlsxwriter==3.2.9 \
    "markitdown[pptx,docx,xlsx]==0.1.7" pandas==3.0.6 pillow==12.3.0 lxml==6.1.3
fi

# ------------------------------------------------------------ env + secrets
# Variable names mirror deploy/compose.yaml; secrets are 32 random bytes hex,
# the same shape apps/cli/src/config.ts generates. Existing values are kept.
if [ "$DEFER_PROVISION" -eq 0 ]; then
log "Generating environment and secrets"
if [ -z "$PUBLIC_HOST" ]; then
  PUBLIC_HOST=$(hostname -I | awk '{print $1}')
fi
get_env() { [ -f "$ENV_FILE" ] && sed -n "s/^$1=//p" "$ENV_FILE" | head -1 || true; }
gen_secret() { openssl rand -hex 32; }

PG_PASSWORD=$(get_env OUTCOMEGO_POSTGRES_PASSWORD); [ -n "$PG_PASSWORD" ] || PG_PASSWORD=$(gen_secret)
CONTROL_TOKEN=$(get_env OUTCOMEGO_CONTROL_TOKEN);   [ -n "$CONTROL_TOKEN" ] || CONTROL_TOKEN=$(gen_secret)
AUTH_SECRET=$(get_env OUTCOMEGO_AUTH_SECRET);       [ -n "$AUTH_SECRET" ] || AUTH_SECRET=$(gen_secret)
PROXY_SECRET=$(get_env OUTCOMEGO_PROXY_SECRET);     [ -n "$PROXY_SECRET" ] || PROXY_SECRET=$(gen_secret)
# One-time first-boot setup code for browser owner creation. Kept while no
# owner exists (banner.sh also generates/clears it per boot); never written
# once the account-created marker is present.
# shellcheck source=/dev/null
. "$SCRIPT_DIR/common.sh"
SETUP_TOKEN=$(get_env OUTCOMEGO_SETUP_TOKEN)
if [ -f "$ETC/.account-created" ]; then
  SETUP_TOKEN=""
elif [ -z "$SETUP_TOKEN" ]; then
  SETUP_TOKEN=$(og_gen_setup_token)
fi
SETUP_TOKEN_LINE=""
[ -n "$SETUP_TOKEN" ] && SETUP_TOKEN_LINE="OUTCOMEGO_SETUP_TOKEN=$SETUP_TOKEN"

umask 077
cat > "$ENV_FILE" <<EOF
OUTCOMEGO_VERSION=$OG_VERSION
OUTCOMEGO_POSTGRES_PASSWORD=$PG_PASSWORD
DATABASE_URL=postgresql://outcomego:$PG_PASSWORD@127.0.0.1:5432/outcomego
OUTCOMEGO_CONTROL_TOKEN=$CONTROL_TOKEN
OUTCOMEGO_AUTH_SECRET=$AUTH_SECRET
OUTCOMEGO_PROXY_SECRET=$PROXY_SECRET
OUTCOMEGO_AUTH_MODE=required
$SETUP_TOKEN_LINE
OUTCOMEGO_ACCESS_MODE=local
OUTCOMEGO_PUBLIC_HOST=$PUBLIC_HOST
OUTCOMEGO_PUBLIC_URL=http://$PUBLIC_HOST:8787
OUTCOMEGO_AUTH_URL=http://$PUBLIC_HOST:8787
OUTCOMEGO_PORT=8787
OUTCOMEGO_WEB_ROOT=/opt/outcomego/current/server/web
OUTCOMEGO_SCREEN_VIEWER_HOST=$PUBLIC_HOST
OUTCOMEGO_SERVER_HOST=0.0.0.0
OUTCOMEGO_SERVER_URL=http://127.0.0.1:8787
OUTCOMEGO_COMPUTER_URL=http://127.0.0.1:8790
OUTCOMEGO_COMPUTER_PORT=8790
OUTCOMEGO_WORKSPACE_ROOT=/workspace
OUTCOMEGO_AGENT_DATA_ROOT=/home/box/agent-data
OUTCOMEGO_AGENT_DATA_CANONICAL_ROOT=/home/box/sand-data
OUTCOMEGO_ASSET_ROOT=/asset-store
OUTCOMEGO_BOX_STORE_ROOT=/box-store
OUTCOMEGO_PI_AGENT_DIR=/home/box/.pi/agent
OUTCOMEGO_WORKER_CONCURRENCY=8
OUTCOMEGO_OUTCOMES_ENABLED=true
HOME=/home/box
LANG=C.UTF-8
PATH=/usr/lib/outcomego/bin:/usr/sbin:/usr/bin:/sbin:/bin
EOF
chmod 0600 "$ENV_FILE"
umask 022

# ---------------------------------------------------------------- database
log "Creating PostgreSQL role and database"
if ! runuser -u postgres -- psql -tAc "SELECT 1 FROM pg_roles WHERE rolname='outcomego'" | grep -q 1; then
  runuser -u postgres -- psql -c "CREATE ROLE outcomego LOGIN PASSWORD '$PG_PASSWORD'"
else
  runuser -u postgres -- psql -c "ALTER ROLE outcomego PASSWORD '$PG_PASSWORD'"
fi
if ! runuser -u postgres -- psql -tAc "SELECT 1 FROM pg_database WHERE datname='outcomego'" | grep -q 1; then
  runuser -u postgres -- createdb -O outcomego outcomego
fi

log "Running schema deploy (packages/db db:deploy)"
set -a; . "$ENV_FILE"; set +a
runuser -u box -- env DATABASE_URL="$DATABASE_URL" HOME=/home/box \
  PATH="/usr/lib/outcomego/bin:/usr/bin:/bin" \
  sh -c 'cd /opt/outcomego/current/db && bun --filter @outcomego/db db:deploy'
fi

# ----------------------------------------------------------------- systemd
log "Installing systemd units"
for unit in outcomego-firstboot outcomego-banner outcomego-computer outcomego-server outcomego-worker outcomego-fixperms; do
  install -m 0644 "$SCRIPT_DIR/systemd/$unit.service" "/etc/systemd/system/$unit.service"
done
install -m 0644 "$SCRIPT_DIR/systemd/outcomego-fixperms.timer" /etc/systemd/system/outcomego-fixperms.timer
# SSH host keys are stripped from the image; ssh.service must not race
# first-boot provisioning and give up before keys exist. Generate any
# missing keys right before sshd starts, and retry on failure.
install -d -m 0755 /etc/systemd/system/ssh.service.d
cat > /etc/systemd/system/ssh.service.d/10-outcomego-hostkeys.conf <<'DROPIN'
[Service]
ExecStartPre=/bin/sh -c 'ls /etc/ssh/ssh_host_*_key >/dev/null 2>&1 || ssh-keygen -A'
Restart=on-failure
RestartSec=2
DROPIN
install -m 0755 "$SCRIPT_DIR/common.sh" /usr/lib/outcomego/bin/outcomego-common.sh
install -m 0755 "$SCRIPT_DIR/firstboot.sh" /usr/lib/outcomego/bin/outcomego-firstboot
install -m 0755 "$SCRIPT_DIR/banner.sh" /usr/lib/outcomego/bin/outcomego-banner
install -m 0755 "$SCRIPT_DIR/create-account.sh" /usr/local/bin/outcomego-create-account
install -m 0755 "$SCRIPT_DIR/reset-password.sh" /usr/local/bin/outcomego-reset-password
install -m 0755 "$SCRIPT_DIR/setup-token.sh" /usr/local/bin/outcomego-setup-token
systemctl daemon-reload
systemctl enable outcomego-firstboot outcomego-banner outcomego-computer outcomego-server outcomego-worker outcomego-fixperms.timer
if [ "$DEFER_PROVISION" -eq 1 ]; then
  log "Deferred provisioning: services enabled, first boot will provision"
else
systemctl restart outcomego-computer
for _ in $(seq 1 30); do
  curl -fsS http://127.0.0.1:8790/health >/dev/null 2>&1 && break
  sleep 2
done
systemctl restart outcomego-server outcomego-worker

log "Waiting for server health"
healthy=0
for _ in $(seq 1 45); do
  if curl -fsS http://127.0.0.1:8787/api/v0/health 2>/dev/null | grep -q '"ready"'; then
    healthy=1; break
  fi
  sleep 2
done
[ "$healthy" -eq 1 ] || { echo "server not healthy; see: journalctl -u outcomego-server -n 100" >&2; exit 1; }
fi

# ----------------------------------------------------------------- account
# First account is created through the server bundle's owner-credentials
# subcommand (apps/server/src/owner-credentials.ts), JSON on stdin - the same
# path apps/cli/src/setup.ts uses inside the container.
if [ "$NO_ACCOUNT" -eq 0 ] && { [ "$RESET_ACCOUNT" -eq 1 ] || [ ! -f "$ETC/.account-created" ]; }; then
  log "Creating the owner account"
  printf 'OutcomeGo username: '
  read -r OWNER_USERNAME
  printf 'OutcomeGo password (8-128 chars): '
  read -rs OWNER_PASSWORD; echo
  printf 'Confirm password: '
  read -rs OWNER_PASSWORD2; echo
  [ "$OWNER_PASSWORD" = "$OWNER_PASSWORD2" ] || { echo "passwords do not match" >&2; exit 1; }
  OPERATION=setup; [ "$RESET_ACCOUNT" -eq 1 ] && OPERATION=reset
  python3 -c 'import json,sys; print(json.dumps({"operation":sys.argv[1],"username":sys.argv[2],"password":sys.argv[3]}))' \
    "$OPERATION" "$OWNER_USERNAME" "$OWNER_PASSWORD" | \
  runuser -u box -- env DATABASE_URL="$DATABASE_URL" \
    OUTCOMEGO_AUTH_SECRET="$AUTH_SECRET" OUTCOMEGO_AUTH_URL="http://$PUBLIC_HOST:8787" \
    HOME=/home/box PATH="/usr/lib/outcomego/bin:/usr/bin:/bin" \
    bun "$PREFIX/current/server/main.js" owner-credentials
  unset OWNER_PASSWORD OWNER_PASSWORD2
  touch "$ETC/.account-created"
  # The setup code is spent once an owner exists.
  og_unset_env OUTCOMEGO_SETUP_TOKEN
  og_refresh_banner
fi

log "Done"
if [ "$DEFER_PROVISION" -eq 1 ]; then
  echo "Image mode: no secrets, database or account baked in."
  echo "First boot runs outcomego-firstboot; the console banner then shows"
  echo "the web UI address and a one-time setup code for browser owner creation."
  exit 0
fi
cat <<EOF
OutcomeGo $OG_VERSION is running bare-metal (no Docker).
  App server : http://$PUBLIC_HOST:8787
  First boot : if no owner account exists yet, open the address above and
               create it with the setup code on the console banner
               (re-issue with: sudo outcomego-setup-token)
  Bot screens: http://$PUBLIC_HOST:6200-6299 (per-bot noVNC, password protected)
  Services   : systemctl status outcomego-{computer,server,worker}
  Logs       : journalctl -u outcomego-server -f
  Upgrade    : OUTCOMEGO_VERSION=<new> $0   (secrets/data preserved)
Keep 8787 and 6200-6299 on the LAN / Tailscale only; do not port-forward
them to the public internet without HTTPS in front.
EOF
