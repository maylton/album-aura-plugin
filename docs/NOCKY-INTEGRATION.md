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

1. `palette_policy: "follow_shell"`;
2. inline `palette`;
3. `palette_path`;
4. `artwork_path`;
5. `artwork_url` or `art_url`;
6. generic MPRIS `mpris:artUrl`.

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
  "visual_theme": "material_expressive",
  "palette_policy": "publish_album",
  "artwork_path": "/home/user/.cache/nocky/covers/123.webp",
  "scheme": "m3-content",
  "revision": 12,
  "updated_at": 1782230400
}
```

## Palette ownership policy

Nocky may publish optional, backward-compatible palette ownership fields:

```json
{
  "visual_theme": "noctalia",
  "palette_policy": "follow_shell"
}
```

Supported values:

| `visual_theme` | `palette_policy` | Album Aura behavior |
| --- | --- | --- |
| `noctalia` | `follow_shell` | restore the previous/default Noctalia palette and do not apply Nocky's artwork |
| `material_expressive` | `publish_album` | apply Nocky's bridge palette or artwork normally |
| `frosted_glass` | `publish_album` | apply Nocky's bridge palette or artwork normally |

When `palette_policy` is `follow_shell`, Album Aura treats the Nocky bridge as
handled and suppresses Nocky's generic MPRIS artwork fallback while that policy
remains active. This prevents Album Aura from immediately reapplying the same
album palette after Nocky switches to a theme that follows the Shell palette.

Payloads that omit `visual_theme` or `palette_policy` keep the previous behavior
and default to `publish_album`.

## Exact palette

Provide `palette` or `palette_path` using Noctalia's custom-palette JSON format.
Add `palette_hash` or increment `revision` when the palette changes.

## Avoiding loops

Publishing Nocky colors and following Noctalia colors must remain separate
features. When Nocky stops controlling the shell, remove the bridge or publish
`"active": false`.
