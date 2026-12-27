# doppio-mcp

The Doppio agent tools as a local command. The app has the same tools built in; use this one
for desktop agents that prefer a command, and for automated tests.

```bash
npm ci
claude mcp add doppio -- node "$PWD/src/main.js"         # simulated dongle, touches nothing real
claude mcp add doppio -- node "$PWD/src/main.js" --ble   # real dongle over Bluetooth
```

Bluetooth mode has not been tried on hardware yet. npm may ask you to approve the install
scripts of its native Bluetooth packages (`npm install-scripts ls`).

Tools: `get_status`, `get_log`, `set_profile`, `load_custom_profile`, `type_text`,
`press_keys`, `move_mouse`, `click_mouse`, `gamepad`, `play_reports`, `release_all`.
