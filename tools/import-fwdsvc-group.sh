#!/bin/bash
# Moves a group chat run by hand with fwdsvc (reticulum-group-chat) into kulupulipu
# on YunoHost: same identity (same address), members, bans, history, pins.
#
#   sudo bash import-fwdsvc-group.sh --config ~/flurpi-group/flurpi/config.toml --check
#   sudo bash import-fwdsvc-group.sh --config ~/flurpi-group/flurpi/config.toml
#
# Options:
#   --config PATH   the old group's config.toml (default /home/stereo/.fwdsvc/config.toml)
#   --id ID         folder name of the group in kulupulipu (default: from the config's folder)
#   --peer ADDR     Reticulum to connect to: host:port[,host:port], or "bridge" for kulupulipu's
#                   own Reticulum (default: the tcp_client interfaces of the old config)
#   --check         only show what would happen, change nothing
#
# The files are found where the old config says (identity_path, state_path, history_path,
# "~" is the home of the config's owner), also when they are not next to the config.
#
# Order: checks, old fwdsvc stopped, files copied, kulupulipu restarted, address checked.
# If the group does not come up with the same address and a Reticulum connection,
# everything goes back as it was and the old fwdsvc is started again.
# On success the old config.toml is renamed, so the old command cannot start a second
# copy of the group (that would deliver every message twice); the old files stay as a backup.
set -euo pipefail

CONFIG="/home/stereo/.fwdsvc/config.toml"
GID=""
PEER=""
CHECK=0
while [ $# -gt 0 ]; do
    case "$1" in
        --config) CONFIG="$2"; shift 2 ;;
        --config=*) CONFIG="${1#*=}"; shift ;;
        --id) GID="$2"; shift 2 ;;
        --id=*) GID="${1#*=}"; shift ;;
        --peer) PEER="$2"; shift 2 ;;
        --peer=*) PEER="${1#*=}"; shift ;;
        --check) CHECK=1; shift ;;
        -h|--help) sed -n '2,24p' "$0"; exit 0 ;;
        *) echo "unknown option $1 (see --help)" >&2; exit 2 ;;
    esac
done

DATA="${DATA:-/home/yunohost.app/kulupulipu}"
PY="${PY:-/var/www/kulupulipu/venv/bin/python}"
APPUSER="${APPUSER:-kulupulipu}"
RESTART="${RESTART:-systemctl restart kulupulipu}"

say() { echo "==> $*"; }
die() { echo "ERROR: $*" >&2; exit 1; }

[ "$(id -u)" = 0 ] || [ -n "${NOROOT:-}" ] || die "run it with sudo"
[ -f "$CONFIG" ] || die "$CONFIG not found"
CONFIG="$(realpath "$CONFIG")"
OWNER="${OWNER:-$(stat -c %U "$CONFIG")}"
OWNER_HOME="${OWNER_HOME:-$(getent passwd "$OWNER" | cut -d: -f6)}"
if [ -z "$GID" ]; then
    GID="$(basename "$(dirname "$CONFIG")" | sed 's/^\.*//' | tr 'A-Z' 'a-z' | sed 's/[^a-z0-9]\+/-/g; s/^-//; s/-$//')"
fi
[[ "$GID" =~ ^[a-z0-9][a-z0-9-]*$ ]] || die "group id '$GID': use --id with letters, digits and -"
DEST="$DATA/groups/$GID"
LOG="$DATA/logs/server.log"

[ -x "$PY" ] || die "kulupulipu's python not found: $PY"
[ -d "$DATA/groups" ] || die "$DATA/groups not found: is kulupulipu installed?"
[ -e "$DEST" ] && die "$DEST exists already (another --id?)"
[ -x "$DATA/bin/fwdsvc" ] || die "$DATA/bin/fwdsvc not found"

# ---- the running fwdsvc of this config: its -config argument, resolved in its folder ----
OLDPID=""; OLDCWD=""; OLDEXE=""; OLDHOME=""; OLDARGS=()
for p in $(pgrep -x fwdsvc || true); do
    mapfile -d '' args < "/proc/$p/cmdline" || continue
    cwd="$(readlink "/proc/$p/cwd" || true)"
    cfg=""
    for ((k = 0; k < ${#args[@]}; k++)); do
        case "${args[$k]}" in
            -config|--config) cfg="${args[$((k + 1))]:-}" ;;
            -config=*|--config=*) cfg="${args[$k]#*=}" ;;
        esac
    done
    [ -n "$cfg" ] || continue
    [[ "$cfg" == /* ]] || cfg="$cwd/$cfg"
    if [ "$(realpath -m "$cfg")" = "$CONFIG" ]; then
        OLDPID="$p"; OLDCWD="$cwd"; OLDEXE="$(readlink "/proc/$p/exe")"; OLDARGS=("${args[@]:1}")
        # "~" in its config means this HOME: a restart must get the same one
        OLDHOME="$(tr '\0' '\n' < "/proc/$p/environ" 2>/dev/null | sed -n 's/^HOME=//p' | head -1)"
    fi
done

# ---- config.toml -> group.cfg; where the files are; the address from the identity ----
OUT="$("$PY" - "$CONFIG" "${OLDHOME:-$OWNER_HOME}" "${OLDCWD:-$(dirname "$CONFIG")}" "$PEER" <<'PYEOF'
import base64, json, os, re, sys, tomllib
import RNS
config, home, base, peer = sys.argv[1:5]
with open(config, "rb") as f:
    c = tomllib.load(f)
s, rp, pr = c.get("service", {}), c.get("replay", {}), c.get("propagation", {})

def where(p, default):
    # as fwdsvc does: "~" is the home of the user running it, relative paths are in its folder
    p = str(p or default)
    if p == "~" or p.startswith("~/"):
        p = home + p[1:]
    return os.path.normpath(p if os.path.isabs(p) else os.path.join(base, p))

identity = where(s.get("identity_path"), "~/.fwdsvc/identity")
state = where(s.get("state_path"), "~/.fwdsvc/state.json")
history = where(s.get("history_path"), "~/.fwdsvc/history.json")
b64 = s.get("identity_b64", "")
if b64:
    key = base64.b64decode(b64)
    ident = RNS.Identity(create_keys=False)
    ident.load_private_key(key)
else:
    if not os.path.isfile(identity):
        sys.exit("identity not found: %s" % identity)
    ident = RNS.Identity.from_file(identity)
addr = RNS.Destination.hash_from_name_and_identity("lxmf.delivery", ident).hex()
if not os.path.isfile(state):
    sys.exit("state not found: %s" % state)
with open(state) as f:
    members = len(json.load(f).get("users") or {})

def days(v, default):
    m = re.fullmatch(r"(\d+)([dwhm])", str(v or default))
    if not m:
        sys.exit("cannot read duration %r" % v)
    n, u = int(m.group(1)), m.group(2)
    return {"w": n * 7, "d": n, "h": max(1, round(n / 24)), "m": max(1, round(n / 1440))}[u]

def minutes(v, default):
    m = re.fullmatch(r"(\d+)([hms])", str(v or default))
    if not m:
        sys.exit("cannot read duration %r" % v)
    n, u = int(m.group(1)), m.group(2)
    return {"h": n * 60, "m": n, "s": max(1, round(n / 60))}[u]

if peer == "bridge":
    peer = ""
elif not peer:
    peer = ", ".join(i["addr"] for i in c.get("interfaces", []) if i.get("type", "tcp_client") == "tcp_client" and i.get("addr"))
fields = set(s.get("forwarded_fields", [6, 48, 49, 64, 65, 66]))
extra = fields - {5, 6, 7, 48, 49, 64, 65, 66}
if extra:
    print("WARN forwarded_fields %s are not kept (kulupulipu forwards 6, 48, 49, 64, 65, 66, plus 5 and 7 if allowed)" % sorted(extra), file=sys.stderr)
yn = lambda b: "yes" if b else "no"
cfg = {
    "name": s.get("display_name", "Group"), "enabled": "yes", "locked": yn(s.get("locked", False)),
    "admins": ", ".join(c.get("admins", [])), "mods": ", ".join(c.get("mods", [])),
    "max_members": s.get("max_members", 512), "max_inbound_chars": s.get("max_inbound_chars", 500),
    "announce_interval": minutes(s.get("announce_interval"), "10m"),
    "forward_attachments": yn(s.get("forward_attachments", True)),
    "allow_files": yn(5 in fields), "allow_audio": yn(7 in fields),
    "max_attachment_kb": round(s.get("max_attachment_bytes", 1024000) / 1024),
    "replay_count": rp.get("count", 100), "replay_days": days(rp.get("max_age"), "7d"),
    "pins_on_join": yn(rp.get("pins_on_join", True)),
    "prune_after_days": days(s.get("prune_after"), "4w"), "prune_silent_days": days(s.get("prune_silent_after"), "6w"),
    "inbound_stamp_cost": s.get("inbound_stamp_cost", 0), "enforce_inbound_stamps": yn(s.get("enforce_inbound_stamps", False)),
    "propagation": yn(pr.get("enabled", False)), "propagation_mode": pr.get("mode", "fallback"),
    "propagation_node": pr.get("node", ""), "interfaces": peer, "log_level": s.get("log_level", "info"),
}
for k, v in (("ADDRESS", addr), ("MEMBERS", members), ("IDENTITY", identity), ("IDB64", b64), ("STATE", state),
             ("HISTORY", history), ("FILESDIR", os.path.dirname(state)), ("PEERS", peer or "bridge")):
    print("%s=%s" % (k, v))
print("# Group chat run by kulupulipu with fwdsvc, imported from %s" % config)
print("[group]")
for k, v in cfg.items():
    print("%s = %s" % (k, str(v).replace("\n", " ")))
PYEOF
)" || die "could not read $CONFIG"
val() { sed -n "s/^$1=//p" <<<"$OUT"; }
ADDRESS="$(val ADDRESS)"; IDENTITY="$(val IDENTITY)"; IDB64="$(val IDB64)"; STATE="$(val STATE)"
HISTORY="$(val HISTORY)"; FILESDIR="$(val FILESDIR)"; PEERS="$(val PEERS)"
CFG="$(grep -v -E '^(ADDRESS|MEMBERS|IDENTITY|IDB64|STATE|HISTORY|FILESDIR|PEERS)=' <<<"$OUT")"

say "group $GID: address $ADDRESS, $(val MEMBERS) members"
say "files: identity ${IDB64:+(identity_b64 in the config)}${IDB64:-$IDENTITY}, state $STATE, history $HISTORY"
say "Reticulum connection: $PEERS"
say "group.cfg for kulupulipu:"; sed 's/^/      /' <<<"$CFG"

# the lock file of the state names the process that holds these files
LOCKPID="$(cat "$STATE.lock" 2>/dev/null | tr -dc 0-9 || true)"
if [ -n "$LOCKPID" ] && [ "$LOCKPID" != "$OLDPID" ] && [ "$(cat "/proc/$LOCKPID/comm" 2>/dev/null)" = fwdsvc ]; then
    die "$STATE is held by fwdsvc pid $LOCKPID, started with another config: stop it first"
fi
if [ -n "$OLDPID" ]; then
    say "old fwdsvc running: pid $OLDPID ($OLDEXE ${OLDARGS[*]}, in $OLDCWD, HOME=$OLDHOME)"
else
    say "old fwdsvc not running"
fi
if [ "$CHECK" = 1 ]; then say "check only: nothing changed"; exit 0; fi

# ---- the move ----
if [ -n "$OLDPID" ]; then
    say "stopping the old fwdsvc (it saves its files)"
    kill -TERM "$OLDPID"
    for i in $(seq 1 40); do kill -0 "$OLDPID" 2>/dev/null || break; sleep 0.5; done
    kill -0 "$OLDPID" 2>/dev/null && { kill -KILL "$OLDPID"; sleep 1; }
fi

as_owner() { if [ "$(id -un)" = "$OWNER" ]; then "$@"; else sudo -u "$OWNER" "$@"; fi; }

rollback() {
    # a fresh output file: the address check below reads only this start
    [ -n "$OLDEXE" ] && : > "$FILESDIR/fwdsvc.out" 2>/dev/null; chown "$OWNER": "$FILESDIR/fwdsvc.out" 2>/dev/null || true
    echo "!! $1: going back" >&2
    rm -rf "$DEST"
    $RESTART || true
    if [ -n "$OLDEXE" ]; then
        (cd "$OLDCWD" && as_owner env HOME="${OLDHOME:-$OWNER_HOME}" setsid "$OLDEXE" "${OLDARGS[@]}" \
            >>"$FILESDIR/fwdsvc.out" 2>&1 </dev/null &) || true
        local back=""
        for i in $(seq 1 30); do
            back="$(sed -n 's/.*delivery destination : \([0-9a-f]\{32\}\).*/\1/p' "$FILESDIR/fwdsvc.out" 2>/dev/null | tail -1)"
            [ -n "$back" ] && break; sleep 1
        done
        if [ "$back" = "$ADDRESS" ]; then
            echo "!! old fwdsvc runs again with its address $ADDRESS (output in $FILESDIR/fwdsvc.out)" >&2
        else
            echo "!! WARNING: the old fwdsvc did not come back with $ADDRESS (got '${back:-nothing}'): start it by hand:" >&2
            echo "!!   cd $OLDCWD && $OLDEXE ${OLDARGS[*]}" >&2
        fi
    fi
    exit 1
}

say "copying into $DEST"
TMP="$DATA/groups/.$GID.import"
rm -rf "$TMP"; mkdir "$TMP"
if [ -n "$IDB64" ]; then
    base64 -d <<<"$IDB64" > "$TMP/identity"
else
    cp "$IDENTITY" "$TMP/identity"
fi
cp "$STATE" "$TMP/state.json"
[ -f "$HISTORY" ] && cp "$HISTORY" "$TMP/history.json"
# kept next to the state by fwdsvc
for f in groupinfo.json outbound.json announces.json; do
    [ -f "$FILESDIR/$f" ] && cp "$FILESDIR/$f" "$TMP/$f"
done
printf '%s\n' "$CFG" > "$TMP/group.cfg"
chown -R "$APPUSER:$APPUSER" "$TMP"; chmod 700 "$TMP"; chmod 600 "$TMP"/*
mv "$TMP" "$DEST"

say "restarting kulupulipu"
START="$(wc -l < "$LOG" 2>/dev/null || echo 0)"
$RESTART || rollback "kulupulipu did not restart"
got=""
for i in $(seq 1 60); do
    got="$(tail -n +"$((START + 1))" "$LOG" 2>/dev/null | sed -n "s/.*\[group:$GID\] delivery destination : \([0-9a-f]\{32\}\).*/\1/p" | tail -1)"
    [ -n "$got" ] && break; sleep 1
done
[ -n "$got" ] || rollback "the group did not start within 60 s (see $LOG)"
[ "$got" = "$ADDRESS" ] || rollback "the group came up with $got instead of $ADDRESS"
sleep 8
tail -n +"$((START + 1))" "$LOG" | grep -q "\[group:$GID\] .*no Reticulum connection" && rollback "no Reticulum connection ($PEERS)"

STAMP="$(date +%Y%m%d-%H%M%S)"
mv "$CONFIG" "$CONFIG.moved-to-kulupulipu-$STAMP"
printf 'This group moved into kulupulipu on %s (%s).\nThe files here are the backup of that moment; kulupulipu has its own copy.\nDo not start fwdsvc on them again: the group would run twice and deliver every message twice.\n' \
    "$(date '+%Y-%m-%d %H:%M')" "$DEST" > "$FILESDIR/MOVED-TO-KULUPULIPU.txt"
chown "$OWNER": "$FILESDIR/MOVED-TO-KULUPULIPU.txt" 2>/dev/null || true
say "done: the group runs in kulupulipu with its address $ADDRESS"
say "the old config is now $CONFIG.moved-to-kulupulipu-$STAMP; the old files stay in $FILESDIR as a backup"
