#!/bin/bash
# Moves a group chat run by hand with fwdsvc (reticulum-group-chat) into kulupulipu
# on YunoHost: same identity (same address), members, bans, history, pins.
#
#   sudo bash import-fwdsvc-group.sh --check    only check, change nothing
#   sudo bash import-fwdsvc-group.sh            move it
#
# Order: checks, old fwdsvc stopped, files copied, kulupulipu restarted, address checked.
# If the group does not come up with the same address, everything goes back as it was.
set -euo pipefail

SRC="${SRC:-/home/stereo/.fwdsvc}"                  # the old group: config.toml, identity, state.json...
OWNER="${OWNER:-stereo}"                            # user the old fwdsvc ran as
GID="${GID:-freiburg-social}"                       # folder name of the group in kulupulipu
DATA="${DATA:-/home/yunohost.app/kulupulipu}"
PY="${PY:-/var/www/kulupulipu/venv/bin/python}"
APPUSER="${APPUSER:-kulupulipu}"
RESTART="${RESTART:-systemctl restart kulupulipu}"
RNS_PEER="${RNS_PEER:-127.0.0.1:4242}"              # lxmd's Reticulum on this server
CHECK=0; [ "${1:-}" = "--check" ] && CHECK=1

say() { echo "==> $*"; }
die() { echo "ERROR: $*" >&2; exit 1; }

[ "$(id -u)" = 0 ] || [ -n "${NOROOT:-}" ] || die "run it with sudo"
DEST="$DATA/groups/$GID"
LOG="$DATA/logs/server.log"

# ---- checks: nothing has changed yet ----
for f in config.toml identity state.json; do [ -f "$SRC/$f" ] || die "$SRC/$f is missing"; done
[ -x "$PY" ] || die "kulupulipu's python not found: $PY"
[ -d "$DATA/groups" ] || die "$DATA/groups not found: is kulupulipu installed?"
[ -e "$DEST" ] && die "$DEST exists already"
[ -x "$DATA/bin/fwdsvc" ] || die "$DATA/bin/fwdsvc not found"

# settings of config.toml -> group.cfg (and the expected address from the identity)
CFG="$("$PY" - "$SRC" "$RNS_PEER" <<'PYEOF'
import os, re, sys, tomllib
import RNS
src, peer = sys.argv[1:3]
with open(os.path.join(src, "config.toml"), "rb") as f:
    c = tomllib.load(f)
s, rp, pr = c.get("service", {}), c.get("replay", {}), c.get("propagation", {})
if s.get("identity_b64"):
    sys.exit("identity_b64 is set in config.toml: not handled here")
ident = RNS.Identity.from_file(os.path.join(src, "identity"))
addr = RNS.Destination.hash_from_name_and_identity("lxmf.delivery", ident).hex()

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
print("ADDRESS=" + addr)
print("# Group chat run by kulupulipu with fwdsvc, imported from %s/config.toml" % src)
print("[group]")
for k, v in cfg.items():
    print("%s = %s" % (k, str(v).replace("\n", " ")))
PYEOF
)" || die "could not read $SRC/config.toml"
ADDRESS="$(sed -n 's/^ADDRESS=//p' <<<"$CFG")"
CFG="$(grep -v '^ADDRESS=' <<<"$CFG")"
say "group address $ADDRESS, $(grep -c . <<<"$("$PY" -c "import json,sys;[print(u) for u in json.load(open(sys.argv[1]))['users']]" "$SRC/state.json")") members"
say "group.cfg for kulupulipu:"; sed 's/^/      /' <<<"$CFG"

OLDPID=""
for p in $(pgrep -u "$OWNER" -x fwdsvc || true); do
    tr '\0' ' ' < "/proc/$p/cmdline" | grep -q -- "$SRC/config.toml" && OLDPID="$p"
done
OLDEXE=""; OLDCWD=""
if [ -n "$OLDPID" ]; then
    OLDEXE="$(readlink "/proc/$OLDPID/exe")"; OLDCWD="$(readlink "/proc/$OLDPID/cwd")"
    say "old fwdsvc running: pid $OLDPID ($OLDEXE)"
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
    echo "!! $1: going back" >&2
    rm -rf "$DEST"
    $RESTART || true
    if [ -n "$OLDEXE" ]; then
        (cd "$OLDCWD" && as_owner setsid "$OLDEXE" -config "$SRC/config.toml" >>"$SRC/fwdsvc.out" 2>&1 </dev/null &) || true
        echo "!! old fwdsvc started again (output in $SRC/fwdsvc.out)" >&2
    fi
    exit 1
}

say "copying into $DEST"
TMP="$DATA/groups/.$GID.import"
rm -rf "$TMP"; mkdir "$TMP"
for f in identity identity.b64.txt state.json history.json groupinfo.json outbound.json announces.json; do
    [ -f "$SRC/$f" ] && cp "$SRC/$f" "$TMP/$f"
done
printf '%s\n' "$CFG" > "$TMP/group.cfg"
chown -R "$APPUSER:$APPUSER" "$TMP"; chmod 700 "$TMP"; chmod 600 "$TMP"/*
mv "$TMP" "$DEST"

say "restarting kulupulipu"
START="$(wc -l < "$LOG" 2>/dev/null || echo 0)"
$RESTART || rollback "kulupulipu did not restart"
for i in $(seq 1 60); do
    got="$(tail -n +"$((START + 1))" "$LOG" 2>/dev/null | sed -n "s/.*\[group:$GID\] delivery destination : \([0-9a-f]\{32\}\).*/\1/p" | tail -1)"
    [ -n "$got" ] && break; sleep 1
done
[ -n "${got:-}" ] || rollback "the group did not start within 60 s (see $LOG)"
[ "$got" = "$ADDRESS" ] || rollback "the group came up with $got instead of $ADDRESS"
sleep 8
tail -n +"$((START + 1))" "$LOG" | grep -q "\[group:$GID\] .*no Reticulum connection" && rollback "no Reticulum connection to $RNS_PEER"

STAMP="$(date +%Y%m%d-%H%M%S)"
mv "$SRC" "$SRC.moved-to-kulupulipu-$STAMP"
say "done: the group runs in kulupulipu with its address $ADDRESS"
say "the old folder is now $SRC.moved-to-kulupulipu-$STAMP (kept as a backup; starting the old fwdsvc on it again would duplicate every message)"
