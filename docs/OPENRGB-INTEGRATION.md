# OpenRGB integration

Related project: **[OpenRGB Noctalia](https://github.com/maylton/openrgb-noctalia)**.

Album Aura does not talk to RGB controllers directly. It activates a normal
Noctalia custom palette named `AlbumAura`. The independent OpenRGB Noctalia
plugin observes the active Noctalia primary color and sends it to all supported
OpenRGB devices.

```text
Nocky / MPRIS artwork
        ↓
Album Aura palette
        ↓
Noctalia active primary color
        ↓
OpenRGB Noctalia
        ↓
Physical RGB devices
```

This separation avoids duplicated controller logic and synchronization loops.
Users can pause OpenRGB synchronization without disabling Album Aura, or pause
Album Aura while continuing to synchronize RGB with their normal Noctalia
palette.
