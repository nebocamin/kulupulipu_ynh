# kulupulipu for YunoHost

<img src="conf/logo.png" alt="kulupulipu" width="96">

[YunoHost](https://yunohost.org) package of [kulupulipu](https://github.com/nebocamin/kulupulipu): NomadNet nodes and LXMF group chats on the Reticulum mesh network, with a web UI.

**Version**: 0.1.0~ynh2. **Architectures**: amd64, arm64 (e.g. Raspberry Pi 4/5 with 64-bit system), armhf.

![Groups](doc/screenshots/groups.png)

## Install

```
sudo yunohost app install https://github.com/nebocamin/kulupulipu_ynh
```

Upgrade:

```
sudo yunohost app upgrade kulupulipu -u https://github.com/nebocamin/kulupulipu_ynh
```

kulupulipu is not in the YunoHost catalogue (its licence restricts some uses), so YunoHost asks you to confirm the install of an app from outside the catalogue.

## Moving a group chat run by hand into kulupulipu

A group run with fwdsvc by hand moves into kulupulipu with its identity, so its address, members, bans, history and pins stay:

```
sudo bash tools/import-fwdsvc-group.sh --config ~/flurpi-group/flurpi/config.toml --check
sudo bash tools/import-fwdsvc-group.sh --config ~/flurpi-group/flurpi/config.toml
```

- `--check` shows what would happen and changes nothing.
- `--id NAME` sets the group's folder name in kulupulipu (default: the config's folder name).
- `--peer host:port` sets the Reticulum to connect to; `--peer bridge` uses kulupulipu's own Reticulum (default: the `tcp_client` interfaces of the old config).

The script finds the files where the old config says, also outside its folder (`~` is the home of the running fwdsvc). Then it:

1. Stops the old fwdsvc and copies the files.
2. Restarts kulupulipu and checks that the group comes up with the same address and a Reticulum connection. If not, it puts everything back and starts the old fwdsvc again.
3. On success, renames the old `config.toml`, so the old command cannot start a second copy. The old files stay as a backup.

## Documentation

- [Description](doc/DESCRIPTION.md)
- [Before installing](doc/PRE_INSTALL.md)
- [Administration](doc/ADMIN.md)

## Licence

The package (these scripts) is MIT licensed. kulupulipu itself uses the Reticulum License; fwdsvc (reticulum-group-chat) is by thatSFguy.
