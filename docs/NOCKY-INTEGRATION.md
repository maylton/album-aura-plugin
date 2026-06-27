# Nocky ↔ Album Aura integration

Related project: **[Nocky](https://github.com/maylton/nocky)**.

Contract version: **1**.

Nocky publishes playback and palette information atomically to:

```text
$XDG_RUNTIME_DIR/nocky/album-aura.json
```

Album Aura accepts the bridge only when the active MPRIS player is Nocky and
the track identity still matches.

## Resolution priority

1. inline `palette`;
2. `palette_path`;
3. `artwork_path`;
4. `artwork_url` or `art_url`;
5. generic MPRIS `mpris:artUrl`.

## Artwork payload

```json
{
  "version": 1,
  "active": true,
  "player": "Nocky",
  "mpris_track_id": "/io/github/maylton/Nocky/track/123",
  "track_id": "local:123",
  "title": "Song title",
  "artist": "Artist",
  "album": "Album",
  "source": "local",
  "playback_status": "Playing",
  "artwork_path": "/home/user/.cache/nocky/covers/123.webp",
  "scheme": "m3-content",
  "revision": 12,
  "updated_at": 1782230400
}
```

## Exact palette

Provide `palette` or `palette_path` using Noctalia's custom-palette JSON format.
Add `palette_hash` or increment `revision` when the palette changes.

## Avoiding loops

Publishing Nocky colors and following Noctalia colors must remain separate
features. When Nocky stops controlling the shell, remove the bridge or publish
`"active": false`.
