# Hue Controller for KDE Plasma 6

> A KDE Plasma 6 Plasmoid for controlling Philips Hue lights via the local Bridge API. 

![](huecontroller.png)


![Plasma 6](https://img.shields.io/badge/Plasma-6.0-blue)
![Qt 6](https://img.shields.io/badge/Qt-6-green)
![License: MIT](https://img.shields.io/badge/License-MIT-yellow)

## Features

- **System Tray Integration** — Status & Notifications entry with connection status
- **Tabbed Popup** — Rooms, Lights, Scenes, Entertainment Areas and Settings views
- **Controls** — Toggle, adjust brightness, color, and temperature settings across lights, rooms, zones, scenes, and entertainment areas
- **Bridge Discovery** — Auto-discovery or manual IP entry

## Quick Start

### Installation

```bash
# Install the plasmoid package from the repo root
kpackagetool6 --type Plasma/Applet --install ./com.github.mtorn.huecontroller

# Or upgrade an existing installation
kpackagetool6 --type Plasma/Applet --upgrade ./com.github.mtorn.huecontroller
```
## Requirements

- KDE Plasma 6
- Qt 6
- Philips Hue Bridge with local API access (CLIP v1)

## License

MIT
