#!/bin/bash

#=================================================
# COMMON VARIABLES AND CUSTOM HELPERS
#=================================================

# Reticulum version this package is tested with
rns_version="1.6.2"

# The app in a venv. Debian's cryptography and pyserial come from the system
# (--system-site-packages), so nothing is compiled, also on a Raspberry Pi.
_kulupulipu_install_python() {
    ynh_safe_rm "$install_dir/venv"
    python3 -m venv --system-site-packages "$install_dir/venv"
    ynh_hide_warnings "$install_dir/venv/bin/pip" install --quiet --disable-pip-version-check \
        "$install_dir/src" "rns==$rns_version"
}

# fwdsvc (reticulum-group-chat) for this architecture, where kulupulipu looks for it
_kulupulipu_install_fwdsvc() {
    mkdir -p "$data_dir/bin"
    ynh_safe_rm "$data_dir/bin/fwdsvc"
    ynh_setup_source --source_id="fwdsvc" --dest_dir="$data_dir/bin"
    chmod 750 "$data_dir/bin/fwdsvc"
}

# server.cfg: kulupulipu writes it from its template, then only the keys the package
# manages are set (the rest stays as changed in the web UI)
_kulupulipu_configure() {
    "$install_dir/venv/bin/python" - "$data_dir/server.cfg" "$data_dir/reticulum" "$port" "$port_bridge" <<'PYEOF'
import sys
from kserver import config
path, rns, port, bridge = sys.argv[1:5]
c = config.Config(path, config.SERVER_DEFAULTS, config.SERVER_TEMPLATE)
c.set({"server": {"rns_config": rns, "log_to_file": "yes"},
       "webui": {"enabled": "yes", "host": "127.0.0.1", "port": port},
       "groups": {"bridge_port": bridge}})
PYEOF
}

# Reticulum config of the app's own instance: written once, then it is the admin's
_kulupulipu_reticulum_config() {
    local cfg="$data_dir/reticulum/config"
    [ -f "$cfg" ] && return 0
    mkdir -p "$data_dir/reticulum"
    ynh_config_add --template="reticulum.config" --destination="$cfg"
    if [ -n "${tcp_peer:-}" ]; then
        local host="${tcp_peer%:*}" tcp_port="${tcp_peer##*:}"
        cat >> "$cfg" <<CFGEOF

  [[Internet peer]]
    type = TCPClientInterface
    enabled = yes
    target_host = $host
    target_port = $tcp_port
CFGEOF
    fi
}

_kulupulipu_permissions() {
    chown -R root:"$app" "$install_dir"
    chmod -R u=rwX,g=rX,o= "$install_dir"
    chown -R "$app:$app" "$data_dir"
    chmod 750 "$data_dir"
    # RNodes and other serial radios: /dev/ttyUSB*, /dev/ttyACM* belong to dialout
    usermod --append --groups dialout "$app"
}

# Logo of the app in the webadmin and of its tile in the user portal
# (apps outside the catalogue have none otherwise). Not fatal: an older
# YunoHost without --logo just shows no logo.
_kulupulipu_logo() {
    yunohost user permission update "$app.main" --logo "$YNH_APP_BASEDIR/conf/logo.png" >/dev/null \
        || ynh_print_warn "Could not set the app logo"
}
