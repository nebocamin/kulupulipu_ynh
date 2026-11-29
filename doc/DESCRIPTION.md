kulupulipu runs [NomadNet](https://github.com/markqvist/NomadNet) nodes and LXMF group chats on the [Reticulum](https://reticulum.network) mesh network, with a web interface to manage them.

### Features

- **NomadNet nodes**: pages in micron (`.mu`), files and Python pages, served like NomadNet. Includes visit counters, statistics and blocking of visitors.
- **Group chats**: each group is an LXMF address. People add it as a contact in Sideband, MeshChat, Columba or NomadNet and send `/join`; from then on, every message goes to all members. You manage members, roles, bans, pins and settings in the web UI. The group chats are run by [reticulum-group-chat](https://github.com/thatSFguy/reticulum-group-chat) (fwdsvc), which this package installs too.
- **Reticulum**: its own instance, with peers on the local network (AutoInterface). Optionally it also connects to a node on the Internet, and RNode radios on USB are supported.
- Page editor, node backups, identity export and import, honeypot nodes against crawlers.

kulupulipu is based on [nomad-server](https://github.com/fr33n0w/nomad-server) by fr33n0w.
