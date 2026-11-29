kulupulipu is running at https://__DOMAIN____PATH__/ for the allowed users (admins by default).

- **Nodes**: Overview, *Create new node*, then *Edit pages* and *Start*.
- **Group chats**: tab **Groups**, *Create group*, check its settings (invite only, admins...), then *Start*. Share the group address: people send `/join` to it from their LXMF app.
- **Reticulum** config: `__DATA_DIR__/reticulum/config`. Add interfaces there, for example a TCPClientInterface or an RNode, then run `sudo systemctl restart __APP__`.
- **Log**: `__DATA_DIR__/logs/server.log`; or in the web UI, tab Logs.
