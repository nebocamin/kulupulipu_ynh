### Files

| What | Where |
|---|---|
| Settings (`server.cfg`), nodes, groups, identities | `__DATA_DIR__/` |
| Reticulum config | `__DATA_DIR__/reticulum/config` |
| fwdsvc (group chats) | `__DATA_DIR__/bin/fwdsvc` |
| Log | `__DATA_DIR__/logs/server.log` |
| Program (Python venv) | `__INSTALL_DIR__/` |

The package manages these keys in `server.cfg` and sets them again at every upgrade: `[server] rns_config`, `log_to_file`; `[webui] host`, `port`; `[groups] bridge_port`. Everything else stays as you set it in the web UI.

### Reticulum

kulupulipu runs its own Reticulum instance (`instance_name = kulupulipu`), with AutoInterface for the local network. The config is written once at install; after that it is yours, and upgrades don't touch it.

- Over the Internet, add a `TCPClientInterface` to a node you trust.
- For an RNode on USB, add an `RNodeInterface` (port `/dev/ttyACM0` or `/dev/ttyUSB0`). The app user is in the `dialout` group, and the service may use serial devices.

After a change: `sudo systemctl restart __APP__`.

#### Reticulum already runs on this server (rnsd, lxmd...)

Two Reticulum instances cannot listen on the same port. If another program already has a `TCPServerInterface` (e.g. lxmd on `:4242`), don't copy it into kulupulipu's config. Connect kulupulipu to it as a client instead:

```
  [[Reticulum on this server]]
    type = TCPClientInterface
    enabled = yes
    target_host = 127.0.0.1
    target_port = 4242
```

The other program keeps the port and does the routing (`enable_transport`), and the start order does not matter. Group chats can also connect to it directly: in their settings, set *Reticulum connection* to `127.0.0.1:4242`.

#### Moving a group chat run by hand

`tools/import-fwdsvc-group.sh` in this package moves a group chat run by hand with fwdsvc (`fwdsvc -config ~/.fwdsvc/config.toml`) into kulupulipu. The group keeps its identity, so its address, members, bans, history and pins stay. Run it with `--check` first; see the package README.

### Group chats

Every group is one fwdsvc process, joined to kulupulipu's Reticulum through a local bridge on `127.0.0.1:__PORT_BRIDGE__`. **Update fwdsvc** in the Groups tab downloads a newer release into `__DATA_DIR__/bin/`. An upgrade of this package puts back the version that comes with the package.

### Access

nginx sends every request to the app from 127.0.0.1, so to kulupulipu every visitor counts as "this computer": access is controlled by the YunoHost permission alone. If you want, you can set a web UI password on top (Settings, Web UI password).

### Command line

```
sudo -u __APP__ __INSTALL_DIR__/venv/bin/kulupulipu --base __DATA_DIR__ --status
sudo -u __APP__ __INSTALL_DIR__/venv/bin/kulupulipu --base __DATA_DIR__ --log 50
```
