# Hue Controller for Plasma 6

Plasma 6 widget for Philips Hue, with desktop sync. Fork of mtorn's Hue
controller plasmoid; desktop-sync features ported from the GNOME
[vchlum/smart-home](https://github.com/vchlum/smart-home) Hue Lights extension.

## Features

- Bridge discovery (discovery.meethue.com) + manual IP, link-button pairing
- Rooms/groups, lights on/off + brightness + colour + temperature
- Scenes per room, entertainment areas, all on/off, polling
- **Desktop sync** (Sync tab, via the `hue-sync` daemon):
  - Screen/display sync to an entertainment area
  - Music sync (PipeWire monitor, per-band FFT + beat pulse)
  - Cursor position sync (white spotlight follows the cursor)
  - Optionally only while media plays (MPRIS/sink-inputs); lights return to
    their previous state afterwards (snapshot/restore)
  - Start synchronizing on login (systemd user service)

Sync uses the Hue REST API (~3 fps). DTLS HueStream is not used, so no
clientkey is required.

## Install

Widget:

```sh
cp -r com.github.mtorn.huecontroller ~/.local/share/plasma/plasmoids/
```

Then add "Hue Controller" to a panel/tray and pair with your bridge
(press the bridge link button when prompted). Bridge IP and API username
are stored only in your local Plasma config — never commit them.

Sync daemon:

```sh
install -Dm755 daemon/hue-sync.py ~/.local/bin/hue-sync.py
ln -sf hue-sync.py ~/.local/bin/hue-syncctl
install -Dm644 daemon/hue-sync.service ~/.config/systemd/user/hue-sync.service
systemctl --user daemon-reload
systemctl --user enable --now hue-sync.service   # optional: start on login
```

The daemon reads the bridge IP/username from the widget's Plasma config.
Set your entertainment group id (default `200`) in
`~/.config/hue-sync/config.json`, or:

```sh
hue-syncctl set group_id <id>
hue-syncctl set mode screen|music|cursor|off
hue-syncctl set media_gate on|off
hue-syncctl set autostart on|off
hue-syncctl status
```

Requirements: Plasma 6 / KWin (Wayland), `spectacle`, `parec` (PipeWire),
`qdbus6`, Python 3 with `dbus` bindings for cursor sync.
