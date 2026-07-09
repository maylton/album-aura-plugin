_G.__ALBUM_AURA_TEST_MODE = true

_G.noctalia = {
  getenv = function(_)
    return nil
  end,
  getConfig = function(_)
    return nil
  end,
  pluginDir = function()
    return "album-aura"
  end,
  log = function(_) end,
  json = {
    encode = function(_)
      return "{}"
    end,
  },
}

local service = dofile("album-aura/service.luau")

local function assertEqual(actual, expected, label)
  if actual ~= expected then
    error(label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
  end
end

assertEqual(
  service.nockyVisualTheme({ visual_theme = "noctalia" }),
  "noctalia",
  "Noctalia visual theme"
)
assertEqual(
  service.nockyVisualTheme({ visual_theme = "material_expressive" }),
  "material_expressive",
  "Material Expressive visual theme"
)
assertEqual(
  service.nockyVisualTheme({ visual_theme = "frosted_glass" }),
  "frosted_glass",
  "Frosted Glass visual theme"
)
assertEqual(service.nockyVisualTheme({ visual_theme = "unknown" }), "", "unknown visual theme")

assertEqual(
  service.nockyPalettePolicy({ visual_theme = "noctalia", palette_policy = "follow_shell" }),
  "follow_shell",
  "follow_shell policy"
)
assertEqual(
  service.nockyPalettePolicy({
    visual_theme = "material_expressive",
    palette_policy = "publish_album",
  }),
  "publish_album",
  "publish_album policy"
)
assertEqual(
  service.nockyPalettePolicy({ visual_theme = "noctalia" }),
  "publish_album",
  "older Nocky payload default"
)
assertEqual(
  service.nockyPalettePolicy({ palette_policy = "unexpected" }),
  "publish_album",
  "unknown policy default"
)
assertEqual(service.nockyPalettePolicy(nil), "publish_album", "missing bridge default")

assertEqual(
  service.nockyBridgeWantsShellPalette({
    visual_theme = "noctalia",
    palette_policy = "follow_shell",
  }),
  true,
  "follow_shell suppresses Album Aura publishing"
)
assertEqual(
  service.nockyBridgeWantsShellPalette({
    visual_theme = "frosted_glass",
    palette_policy = "publish_album",
  }),
  false,
  "publish_album allows Album Aura publishing"
)

assertEqual(service.normalizedPlayerIsNocky("Nocky"), true, "Nocky player match")
assertEqual(service.normalizedPlayerIsNocky("Spotify"), false, "other player mismatch")

print("Nocky palette policy tests passed.")
