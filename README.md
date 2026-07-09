# Album Aura for Noctalia v5

**Album Aura** makes the Noctalia Shell palette follow the album currently
playing through MPRIS.

It works with generic Linux music players and has a native integration with
**[Nocky](https://github.com/maylton/nocky)**. Its generated palettes can also
drive physical RGB hardware through the independent
**[OpenRGB Noctalia plugin](https://github.com/maylton/openrgb-noctalia)**.

> Noctalia v5 plugins are experimental and their APIs may change.

## Ecosystem

| Project | Role |
|---|---|
| **[Album Aura](https://github.com/maylton/album-aura-plugin)** | Generates and activates a Noctalia palette from album artwork |
| **[Nocky](https://github.com/maylton/nocky)** | Publishes native track, artwork and optional exact-palette data |
| **[OpenRGB Noctalia](https://github.com/maylton/openrgb-noctalia)** | Applies the active Noctalia primary color to OpenRGB devices |

```text
Nocky or another MPRIS player
             ↓
          Album Aura
             ↓
       Noctalia palette
             ↓
 OpenRGB Noctalia (optional)
```

## Version 0.2.2

- generic MPRIS detection through `playerctl`;
- local and remote album artwork;
- dark and light Noctalia palette generation;
- previous-palette restoration;
- native Nocky bridge with strict track matching;
- Nocky palette ownership policy support;
- inline exact palette and `palette_path` import;
- artwork and MPRIS fallback chain;
- Off, Important and Detailed notification modes;
- Control Center pause/resume shortcut;
- English and Brazilian Portuguese settings.


## Requirements

- Noctalia v5 with Luau plugins enabled;
- `playerctl`;
- an MPRIS-compatible player;
- optional `notify-send` from `libnotify`.

On Arch/CachyOS:

```bash
sudo pacman -S playerctl libnotify
```

## Install through Noctalia

```bash
noctalia msg plugins source add album-aura git \
  https://github.com/maylton/album-aura-plugin

noctalia msg plugins update album-aura
noctalia msg plugins enable maylton/album-aura
```

The same source can be added through:

```text
Noctalia Settings → Plugins → Add source
```

## Install with the script

```bash
git clone https://github.com/maylton/album-aura-plugin.git
cd album-aura-plugin
./install.sh
```

For local development:

```bash
./install.sh --local
```

## Settings

Open:

```text
Noctalia Settings → Plugins → Album Aura
```

Available controls include:

- master enable switch;
- native Nocky integration;
- generation style;
- preferred MPRIS player;
- restoration behavior and delay;
- application-template refresh;
- notification detail;
- polling interval and debug logging.

## Control Center shortcut

Add `maylton/album-aura:toggle` in the Control Center shortcut settings.

- left click: pause or resume Album Aura;
- right click: refresh the current track.

## Nocky

Album Aura reads Nocky's native bridge at:

```text
$XDG_RUNTIME_DIR/nocky/album-aura.json
```

See [the complete Nocky integration contract](docs/NOCKY-INTEGRATION.md) and
the **[Nocky repository](https://github.com/maylton/nocky)**.

## OpenRGB

Install **[OpenRGB Noctalia](https://github.com/maylton/openrgb-noctalia)** to
make RGB devices follow Album Aura automatically. No direct Album Aura setting
is required: OpenRGB Noctalia follows the active Noctalia palette.

See [OpenRGB integration](docs/OPENRGB-INTEGRATION.md).

## IPC

```bash
noctalia msg plugin maylton/album-aura:service all refresh
noctalia msg plugin maylton/album-aura:service all restore
noctalia msg plugin maylton/album-aura:service all toggle
noctalia msg plugin maylton/album-aura:service all status
noctalia msg plugin maylton/album-aura:service all nocky-status
```

## Runtime files

```text
~/.config/noctalia/palettes/AlbumAura.json
~/.local/state/noctalia/album-aura/
~/.cache/noctalia/album-aura/
$XDG_RUNTIME_DIR/nocky/album-aura.json
```

All paths honor their XDG environment variables.

## Update

```bash
./update-album-aura.sh
```

## Uninstall

```bash
./uninstall.sh
```

Remove generated palette, cache and state as well:

```bash
./uninstall.sh --purge
```

## Validate

```bash
./scripts/validate.sh
```

## License

MIT.
