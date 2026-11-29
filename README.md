# kulupulipu for YunoHost

[YunoHost](https://yunohost.org) package of [kulupulipu](https://github.com/nebocamin/kulupulipu): NomadNet nodes and LXMF group chats on the Reticulum mesh network, with a web UI.

**Version**: 0.1.0~ynh1. **Architectures**: amd64, arm64 (e.g. Raspberry Pi 4/5 with 64-bit system), armhf.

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

A group run with fwdsvc by hand (`fwdsvc -config ~/.fwdsvc/config.toml`) moves in with its identity, so its address, members, bans, history and pins stay:

```
sudo bash tools/import-fwdsvc-group.sh --check   # shows what it would do, changes nothing
sudo bash tools/import-fwdsvc-group.sh
```

Settings at the top of the script (or as environment variables): `SRC` (old folder, default `/home/stereo/.fwdsvc`), `OWNER`, `GID` (group id in kulupulipu), `RNS_PEER` (Reticulum to connect to, default `127.0.0.1:4242`). It stops the old fwdsvc, copies the files, restarts kulupulipu and checks that the group comes up with the same address; otherwise it puts everything back. The old folder is renamed `*.moved-to-kulupulipu-<date>` and kept.

## Documentation

- [Description](doc/DESCRIPTION.md)
- [Before installing](doc/PRE_INSTALL.md)
- [Administration](doc/ADMIN.md)

## Licence

The package (these scripts) is MIT licensed. kulupulipu itself uses the Reticulum License; fwdsvc (reticulum-group-chat) is by thatSFguy.
