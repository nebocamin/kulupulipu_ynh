# kulupulipu for YunoHost

[YunoHost](https://yunohost.org) package of [kulupulipu](https://github.com/nebocamin/kulupulipu): NomadNet nodes and LXMF group chats on the Reticulum mesh network, with a web UI.

**Version**: 0.1.0~ynh1. **Architectures**: amd64, arm64 (e.g. Raspberry Pi 4/5 with 64-bit system), armhf.

## Install

```
sudo yunohost app install https://github.com/nebocamin/kulupulipu_ynh
```

Upgrade:

```
sudo yunohost app upgrade kulupulipu -u https://github.com/nebocamin/kulupulipu_ynh
```

kulupulipu is not in the YunoHost catalogue (its licence restricts some uses), so YunoHost asks you to confirm the install of an app from outside the catalogue.

## Documentation

- [Description](doc/DESCRIPTION.md)
- [Before installing](doc/PRE_INSTALL.md)
- [Administration](doc/ADMIN.md)

## Licence

The package (these scripts) is MIT licensed. kulupulipu itself uses the Reticulum License; fwdsvc (reticulum-group-chat) is by thatSFguy.
