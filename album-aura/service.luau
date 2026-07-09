-- Album Aura v0.2.1
-- Headless Noctalia v5 service.
--
-- Data sources, in order:
--   1. Nocky's native runtime bridge, when the active player/track matches.
--   2. Generic MPRIS metadata through playerctl.
--
-- The service generates or imports a complete Noctalia palette, activates it,
-- and restores the previous palette when playback ends or the plugin is paused.

local PLUGIN_ID = "maylton/album-aura"
local SERVICE_ID = PLUGIN_ID .. ":service"
local PALETTE_NAME = "AlbumAura"
local FIELD_SEPARATOR = "<<<ALBUM_AURA_FIELD>>>"
local BRIDGE_VERSION = 1

local function cfg(key, fallback)
  local value = noctalia.getConfig(key)
  if value == nil then
    return fallback
  end
  return value
end

local function trim(value)
  if value == nil then
    return ""
  end
  return (tostring(value):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function lower(value)
  return string.lower(trim(value))
end

local function shellQuote(value)
  return "'" .. tostring(value):gsub("'", "'\"'\"'") .. "'"
end

local function joinPath(left, right)
  if left:sub(-1) == "/" then
    return left .. right
  end
  return left .. "/" .. right
end

local function debugLog(message)
  if cfg("debug_logging", false) == true then
    noctalia.log("album-aura: " .. tostring(message))
  end
end

local home = noctalia.getenv("HOME") or "/tmp"
local xdgConfigHome = noctalia.getenv("XDG_CONFIG_HOME") or joinPath(home, ".config")
local xdgStateHome = noctalia.getenv("XDG_STATE_HOME") or joinPath(home, ".local/state")
local xdgCacheHome = noctalia.getenv("XDG_CACHE_HOME") or joinPath(home, ".cache")
local xdgRuntimeDir = noctalia.getenv("XDG_RUNTIME_DIR") or "/tmp"
local noctaliaConfigBase = noctalia.getenv("NOCTALIA_CONFIG_HOME")
local noctaliaStateBase = noctalia.getenv("NOCTALIA_STATE_HOME")

local configDir
if noctaliaConfigBase ~= nil and noctaliaConfigBase ~= "" then
  configDir = joinPath(noctaliaConfigBase, "noctalia")
else
  configDir = joinPath(xdgConfigHome, "noctalia")
end

local stateDir
if noctaliaStateBase ~= nil and noctaliaStateBase ~= "" then
  stateDir = joinPath(noctaliaStateBase, "noctalia/album-aura")
else
  stateDir = joinPath(xdgStateHome, "noctalia/album-aura")
end

local cacheDir = joinPath(xdgCacheHome, "noctalia/album-aura")
local coverDir = joinPath(cacheDir, "covers")
local paletteDir = joinPath(configDir, "palettes")
local palettePath = joinPath(paletteDir, PALETTE_NAME .. ".json")
local previousSchemePath = joinPath(stateDir, "previous-color-scheme.txt")
local metadataPath = joinPath(stateDir, "last-track.json")
local runtimeEnabledPath = joinPath(stateDir, "runtime-enabled.txt")
local nockyBridgePath = joinPath(xdgRuntimeDir, "nocky/album-aura.json")
local templatePath = joinPath(noctalia.pluginDir(), "palette.template.json")

local bootstrapped = false
local metadataPending = false
local workPending = false
local restorePending = false
local currentInterval = 0
local workGeneration = 0
local runtimeEnabled = true
local manualHold = false
local nockyFollowShellActive = false
local currentTrackKey = ""
local lastAppliedTrackKey = ""
local previousScheme = ""
local paletteActive = false
local stoppedSince = nil
local missingDependencyNotified = false
local lastBridgeRevision = ""

local status = {
  state = "starting",
  available = false,
  enabled = false,
  player = "",
  title = "",
  artist = "",
  album = "",
  art_url = "",
  scheme = "",
  source = "",
  bridge_state = "unknown",
  error = "",
}

local function publishStatus()
  status.enabled = cfg("enabled", true) == true and runtimeEnabled
  noctalia.state.set("status", status)
end

local function setStatus(nextState, errorMessage)
  status.state = nextState
  status.error = errorMessage or ""
  status.scheme = cfg("scheme", "m3-content")
  publishStatus()
end

local function notificationMode()
  return tostring(cfg("notification_mode", "important"))
end

local function notifyFallback(title, body, isError)
  if isError then
    noctalia.notifyError(title, body)
  else
    noctalia.notify(title, body)
  end
end

local function sendSystemNotification(title, body, isError)
  if isError then
    notifyFallback(title, body, true)
    return
  end

  if notificationMode() == "off" then
    return
  end

  if not noctalia.commandExists("notify-send") then
    notifyFallback(title, body, false)
    return
  end

  local urgency = isError and "critical" or "normal"
  local command = table.concat({
    "notify-send",
    "--app-name", shellQuote("Album Aura"),
    "--urgency", urgency,
    "--hint", shellQuote("string:x-canonical-private-synchronous:album-aura"),
    shellQuote(title),
    shellQuote(body),
  }, " ")

  local started = noctalia.runAsync(command)
  if not started then
    notifyFallback(title, body, isError)
  end
end

local function notifyDetailed(body)
  if notificationMode() == "detailed" then
    sendSystemNotification("Album Aura", body, false)
  end
end

local function notifyImportant(body)
  local mode = notificationMode()
  if mode == "important" or mode == "detailed" then
    sendSystemNotification("Album Aura", body, false)
  end
end

local function notifyError(body)
  sendSystemNotification("Album Aura", body, true)
end

local function effectiveEnabled()
  return cfg("enabled", true) == true and runtimeEnabled
end

local function readRuntimeEnabled()
  if not noctalia.fileExists(runtimeEnabledPath) then
    runtimeEnabled = true
    return
  end
  runtimeEnabled = trim(noctalia.readFile(runtimeEnabledPath)) ~= "false"
end

local function writeRuntimeEnabled()
  noctalia.writeFile(runtimeEnabledPath, runtimeEnabled and "true\n" or "false\n")
  publishStatus()
end

local function splitExact(value, separator)
  local parts = {}
  local startIndex = 1
  while true do
    local first, last = string.find(value, separator, startIndex, true)
    if first == nil then
      table.insert(parts, string.sub(value, startIndex))
      break
    end
    table.insert(parts, string.sub(value, startIndex, first - 1))
    startIndex = last + 1
  end
  return parts
end

local function uriDecode(value)
  return (value:gsub("%%(%x%x)", function(hex)
    return string.char(tonumber(hex, 16))
  end))
end

local function localPathFromArtUrl(url)
  if url:sub(1, 7) ~= "file://" then
    return nil
  end

  local path = url:sub(8)
  if path:sub(1, 10) == "localhost/" then
    path = path:sub(10)
  end
  if path:sub(1, 1) ~= "/" then
    path = "/" .. path
  end
  return uriDecode(path)
end

local function sourceAndName(scheme)
  local source, name = tostring(scheme):match("^(%S+)%s+(.+)$")
  if source ~= "builtin"
      and source ~= "wallpaper"
      and source ~= "community"
      and source ~= "custom" then
    return nil, nil
  end

  name = trim(name)
  if name == "" or (source == "custom" and name == PALETTE_NAME) then
    return nil, nil
  end
  return source, name
end

local function loadPreviousScheme()
  if not noctalia.fileExists(previousSchemePath) then
    return
  end
  local source, name = sourceAndName(trim(noctalia.readFile(previousSchemePath)))
  if source ~= nil then
    previousScheme = source .. " " .. name
  end
end

local function savePreviousScheme(scheme)
  local source, name = sourceAndName(scheme)
  if source == nil then
    return false
  end
  previousScheme = source .. " " .. name
  return noctalia.writeFile(previousSchemePath, previousScheme .. "\n") == true
end

local function capturePreviousScheme(callback)
  if previousScheme ~= "" then
    callback()
    return
  end

  local started = noctalia.runAsync("noctalia msg color-scheme-get", function(result)
    local scheme = trim(result.stdout)
    if scheme == "" or scheme == "custom " .. PALETTE_NAME then
      scheme = "builtin Noctalia"
    end
    savePreviousScheme(scheme)
    callback()
  end)

  if not started then
    previousScheme = "builtin Noctalia"
    callback()
  end
end

local function cancelPendingWork()
  workGeneration = workGeneration + 1
  workPending = false
end

local function restoredThemeDescription(source, name)
  return source .. " " .. name
end

local function restorePreviousScheme(reason)
  if restorePending then
    return
  end

  cancelPendingWork()
  restorePending = true

  local source, name = sourceAndName(previousScheme)
  if source == nil then
    loadPreviousScheme()
    source, name = sourceAndName(previousScheme)
  end
  if source == nil then
    source = "builtin"
    name = "Noctalia"
  end

  setStatus("restoring")
  notifyDetailed("Restoring " .. restoredThemeDescription(source, name) .. "…")

  local command = "noctalia msg color-scheme-set " .. source .. " " .. shellQuote(name)
  local started = noctalia.runAsync(command, function(result)
    restorePending = false
    if result.exitCode ~= 0 then
      setStatus("error", "Could not restore the previous palette")
      notifyError("Could not restore the previous Noctalia palette.")
      return
    end

    paletteActive = false
    lastAppliedTrackKey = ""
    stoppedSince = nil
    status.source = ""
    setStatus(manualHold and "manual-hold" or "idle")
    notifyImportant(
      "Restored " .. restoredThemeDescription(source, name)
        .. " (" .. tostring(reason or "request") .. ")."
    )
    debugLog("restored previous scheme after " .. tostring(reason or "request"))
  end)

  if not started then
    restorePending = false
    setStatus("error", "Could not start palette restoration")
    notifyError("Could not start palette restoration.")
  end
end

local function writeTrackMetadata(track, imagePath, source)
  local encoded = noctalia.json.encode({
    player = track.player,
    title = track.title,
    artist = track.artist,
    album = track.album,
    art_url = track.art_url,
    image_path = imagePath,
    source = source,
    scheme = status.scheme,
    updated_at = os.time(),
  }, true)

  if encoded ~= nil then
    noctalia.writeFile(metadataPath, encoded .. "\n")
  end
end

local function paletteLooksValid(value)
  if type(value) ~= "table" then
    return false
  end

  local dark = value.dark
  local light = value.light or dark
  if type(dark) ~= "table" or type(light) ~= "table" then
    return false
  end

  return type(dark.mPrimary) == "string"
    and type(dark.mSurface) == "string"
    and type(dark.mOnSurface) == "string"
    and type(light.mPrimary) == "string"
    and type(light.mSurface) == "string"
    and type(light.mOnSurface) == "string"
end

local function writeImportedPalette(value)
  if not paletteLooksValid(value) then
    return false
  end

  local encoded = noctalia.json.encode(value, true)
  if encoded == nil then
    return false
  end

  return noctalia.writeFile(palettePath, encoded .. "\n") == true
end

local function activatePalette(track, imagePath, source, token)
  capturePreviousScheme(function()
    if token ~= workGeneration or not effectiveEnabled() or currentTrackKey ~= track.key then
      workPending = false
      return
    end

    setStatus("applying")
    notifyDetailed("Applying palette for " .. track.title .. "…")

    local started = noctalia.runAsync(
      "noctalia msg color-scheme-set custom " .. PALETTE_NAME,
      function(result)
        if token ~= workGeneration then
          return
        end

        workPending = false
        if not effectiveEnabled() or currentTrackKey ~= track.key then
          return
        end

        if result.exitCode ~= 0 then
          setStatus("error", "Noctalia rejected the Album Aura palette")
          notifyError("Noctalia rejected the generated Album Aura palette.")
          return
        end

        paletteActive = true
        lastAppliedTrackKey = track.key
        stoppedSince = nil
        status.source = source
        writeTrackMetadata(track, imagePath, source)
        setStatus("active")

        if cfg("apply_app_templates", false) == true then
          noctalia.runAsync("noctalia msg templates-apply")
        end

        local description = track.title
        if track.artist ~= "" then
          description = description .. " — " .. track.artist
        end
        notifyImportant(description .. " · " .. source .. " · " .. status.scheme)
        debugLog("activated palette for " .. track.key .. " from " .. source)
      end
    )

    if not started then
      workPending = false
      setStatus("error", "Could not activate Album Aura")
      notifyError("Could not activate the Album Aura palette.")
    end
  end)
end

local function generatePalette(track, imagePath, source, scheme)
  if workPending or not effectiveEnabled() then
    return
  end

  if not noctalia.fileExists(imagePath) then
    setStatus("waiting-for-cover", "Album artwork file does not exist")
    return
  end

  workPending = true
  local token = workGeneration
  status.scheme = scheme
  setStatus("generating")
  notifyDetailed("Generating " .. scheme .. " colors from " .. track.title .. "…")

  local renderSpec = templatePath .. ":" .. palettePath
  local command = table.concat({
    "noctalia theme",
    shellQuote(imagePath),
    "--scheme", shellQuote(scheme),
    "--both",
    "--default-mode", noctalia.isDarkMode() and "dark" or "light",
    "-r", shellQuote(renderSpec),
  }, " ")

  local started = noctalia.runAsync(command, function(result)
    if token ~= workGeneration then
      return
    end

    if not effectiveEnabled() then
      workPending = false
      return
    end

    if result.exitCode ~= 0 or not noctalia.fileExists(palettePath) then
      workPending = false
      local message = trim(result.stderr)
      if message == "" then
        message = "Palette generation failed"
      end
      setStatus("error", message)
      notifyError("Palette generation failed for " .. track.title .. ".")
      return
    end

    if currentTrackKey ~= track.key then
      workPending = false
      lastAppliedTrackKey = ""
      return
    end

    activatePalette(track, imagePath, source, token)
  end, 60000)

  if not started then
    workPending = false
    setStatus("error", "Could not start Noctalia's theme generator")
    notifyError("Could not start Noctalia's theme generator.")
  end
end

local function downloadArtwork(track, url, source, scheme)
  if workPending then
    return
  end

  workPending = true
  local token = workGeneration
  local destination = joinPath(
    coverDir,
    "cover-" .. tostring(os.time()) .. "-" .. tostring(workGeneration) .. ".img"
  )

  setStatus("downloading-cover")
  notifyDetailed("Downloading artwork for " .. track.title .. "…")

  local started = noctalia.download(url, destination, function()
    if token ~= workGeneration then
      return
    end

    workPending = false
    if not effectiveEnabled() or currentTrackKey ~= track.key then
      return
    end

    if not noctalia.fileExists(destination) then
      setStatus("waiting-for-cover", "Album artwork download failed")
      notifyError("Could not download the artwork for " .. track.title .. ".")
      return
    end

    generatePalette(track, destination, source, scheme)
  end)

  if not started then
    workPending = false
    setStatus("error", "Could not start album artwork download")
    notifyError("Could not start the artwork download.")
  end
end

local function normalizedPlayerIsNocky(player)
  return lower(player):find("nocky", 1, true) ~= nil
end

local function bridgeMatchesTrack(bridge, track)
  if type(bridge) ~= "table" or bridge.active ~= true then
    return false
  end

  if tonumber(bridge.version) ~= BRIDGE_VERSION then
    status.bridge_state = "unsupported-version"
    return false
  end

  if not normalizedPlayerIsNocky(track.player) then
    status.bridge_state = "player-mismatch"
    return false
  end

  local bridgeTrackId = trim(bridge.mpris_track_id or bridge.track_id)
  if bridgeTrackId ~= "" and track.track_id ~= "" and bridgeTrackId == track.track_id then
    return true
  end

  local sameTitle = lower(bridge.title) ~= "" and lower(bridge.title) == lower(track.title)
  local sameArtist = lower(bridge.artist) == "" or lower(bridge.artist) == lower(track.artist)
  if sameTitle and sameArtist then
    return true
  end

  status.bridge_state = "track-mismatch"
  return false
end

local function readJsonFile(path)
  if not noctalia.fileExists(path) then
    return nil
  end
  local decoded = noctalia.json.decode(noctalia.readFile(path) or "")
  if type(decoded) ~= "table" then
    return nil
  end
  return decoded
end

local function schemeFor(track, bridge)
  local configured = tostring(cfg("scheme", "m3-content"))
  if cfg("follow_nocky_scheme", true) ~= true or type(bridge) ~= "table" then
    return configured
  end

  local exported = trim(bridge.scheme)
  if exported == "" then
    return configured
  end

  return exported
end

local function nockyVisualTheme(bridge)
  if type(bridge) ~= "table" then
    return ""
  end

  local theme = lower(bridge.visual_theme)
  if theme == "noctalia"
      or theme == "material_expressive"
      or theme == "frosted_glass" then
    return theme
  end

  return ""
end

local function nockyPalettePolicy(bridge)
  if type(bridge) ~= "table" then
    return "publish_album"
  end

  local policy = lower(bridge.palette_policy)
  if policy == "follow_shell" or policy == "publish_album" then
    return policy
  end

  return "publish_album"
end

local function nockyBridgeWantsShellPalette(bridge)
  return nockyPalettePolicy(bridge) == "follow_shell"
end

local function useArtwork(track, artUrl, source, scheme)
  if artUrl == "" then
    setStatus("waiting-for-cover", "The active player did not provide album artwork")
    return
  end

  local localPath = localPathFromArtUrl(artUrl)
  if localPath ~= nil then
    generatePalette(track, localPath, source, scheme)
    return
  end

  if artUrl:sub(1, 7) == "http://" or artUrl:sub(1, 8) == "https://" then
    downloadArtwork(track, artUrl, source, scheme)
    return
  end

  if noctalia.fileExists(artUrl) then
    generatePalette(track, artUrl, source, scheme)
    return
  end

  setStatus("waiting-for-cover", "Unsupported album artwork URL")
end

local function tryNockyBridge(track)
  if cfg("native_nocky", true) ~= true or not normalizedPlayerIsNocky(track.player) then
    return false
  end

  local bridge = readJsonFile(nockyBridgePath)
  if bridge == nil then
    status.bridge_state = nockyFollowShellActive and "follow-shell" or "missing"
    publishStatus()
    return nockyFollowShellActive
  end

  if not bridgeMatchesTrack(bridge, track) then
    publishStatus()
    return nockyFollowShellActive
  end

  local revision = tostring(
    bridge.palette_hash or bridge.revision or bridge.updated_at or ""
  )

  if nockyBridgeWantsShellPalette(bridge) then
    nockyFollowShellActive = true
    lastBridgeRevision = revision
    status.bridge_state = "follow-shell"
    status.source = ""

    if workPending then
      cancelPendingWork()
    end

    if paletteActive then
      restorePreviousScheme("Nocky follow_shell policy")
    else
      setStatus("idle")
    end

    return true
  end

  nockyFollowShellActive = false

  if revision ~= "" and revision == lastBridgeRevision
      and track.key == lastAppliedTrackKey and paletteActive then
    status.bridge_state = "ready"
    setStatus("active")
    return true
  end

  local imported = false
  if type(bridge.palette) == "table" then
    imported = writeImportedPalette(bridge.palette)
  elseif type(bridge.palette_path) == "string" then
    local palette = readJsonFile(bridge.palette_path)
    imported = writeImportedPalette(palette)
  end

  if imported then
    lastBridgeRevision = revision
    status.bridge_state = "ready"
    status.scheme = trim(bridge.scheme) ~= "" and trim(bridge.scheme) or "Nocky exact palette"
    workPending = true
    local token = workGeneration
    notifyDetailed("Importing Nocky's exact palette for " .. track.title .. "…")
    activatePalette(track, "", "Nocky exact palette", token)
    return true
  end

  if bridge.palette ~= nil or bridge.palette_path ~= nil then
    status.bridge_state = "palette-invalid"
  else
    status.bridge_state = "ready-artwork"
  end

  local bridgeArtwork = trim(bridge.artwork_path)
  if bridgeArtwork == "" then
    bridgeArtwork = trim(bridge.artwork_url or bridge.art_url)
  end

  if bridgeArtwork ~= "" then
    lastBridgeRevision = revision
    useArtwork(track, bridgeArtwork, "Nocky artwork", schemeFor(track, bridge))
    return true
  end

  publishStatus()
  return false
end

local function handleTrack(track)
  stoppedSince = nil
  status.available = true
  status.player = track.player
  status.title = track.title
  status.artist = track.artist
  status.album = track.album
  status.art_url = track.art_url
  publishStatus()

  if not normalizedPlayerIsNocky(track.player) then
    nockyFollowShellActive = false
  end

  if manualHold then
    setStatus("manual-hold")
    return
  end

  if track.key == lastAppliedTrackKey and paletteActive then
    setStatus("active")
    return
  end

  if tryNockyBridge(track) then
    return
  end

  useArtwork(
    track,
    track.art_url,
    normalizedPlayerIsNocky(track.player) and "Nocky MPRIS fallback" or "MPRIS artwork",
    tostring(cfg("scheme", "m3-content"))
  )
end

local function parseTrackOutput(output)
  local pausedTrack = nil

  for line in tostring(output):gmatch("[^\r\n]+") do
    local fields = splitExact(line, FIELD_SEPARATOR)
    if #fields >= 7 then
      local track = {
        player = trim(fields[1]),
        playback_status = trim(fields[2]),
        track_id = trim(fields[3]),
        title = trim(fields[4]),
        album = trim(fields[5]),
        artist = trim(fields[6]),
        art_url = trim(fields[7]),
      }

      track.key = table.concat({
        track.player,
        track.track_id,
        track.title,
        track.album,
        track.art_url,
      }, "|")

      if track.playback_status == "Playing" then
        return track
      end
      if pausedTrack == nil and track.playback_status == "Paused" then
        pausedTrack = track
      end
    end
  end

  return pausedTrack
end

local function handleNoPlayback()
  status.available = false
  status.player = ""
  status.title = ""
  status.artist = ""
  status.album = ""
  status.art_url = ""
  status.bridge_state = "inactive"
  nockyFollowShellActive = false

  if stoppedSince == nil then
    stoppedSince = os.time()
  end

  if cfg("restore_on_stop", true) == true and paletteActive then
    local delay = tonumber(cfg("restore_delay_seconds", 15)) or 15
    if os.time() - stoppedSince >= delay then
      restorePreviousScheme("playback stopped")
      return
    end
  end

  setStatus(paletteActive and "holding" or "idle")
end

local function pollMetadata()
  if metadataPending or not bootstrapped then
    return
  end
  metadataPending = true

  local format = table.concat({
    "{{playerName}}",
    "{{status}}",
    "{{mpris:trackid}}",
    "{{xesam:title}}",
    "{{xesam:album}}",
    "{{xesam:artist}}",
    "{{mpris:artUrl}}",
  }, FIELD_SEPARATOR)

  local preferredPlayer = trim(cfg("preferred_player", ""))
  local playerOption
  if preferredPlayer == "" then
    playerOption = "--all-players"
  else
    playerOption = "--player=" .. shellQuote(preferredPlayer)
  end

  local command = "playerctl " .. playerOption
    .. " metadata --format " .. shellQuote(format)
    .. " 2>/dev/null || true"

  local started = noctalia.runAsync(command, function(result)
    metadataPending = false

    local track = parseTrackOutput(result.stdout)
    if track == nil then
      currentTrackKey = ""
      handleNoPlayback()
      return
    end

    if currentTrackKey ~= track.key then
      debugLog("track changed to " .. track.key)
      currentTrackKey = track.key
      lastBridgeRevision = ""
      manualHold = false
      cancelPendingWork()
    end

    handleTrack(track)
  end)

  if not started then
    metadataPending = false
    setStatus("error", "Could not query playerctl")
    notifyError("Could not query playerctl.")
  end
end

local function bootstrap()
  if not noctalia.commandExists("playerctl") then
    status.available = false
    setStatus("missing-dependency", "playerctl is not installed")
    if not missingDependencyNotified then
      missingDependencyNotified = true
      notifyError("playerctl is required by Album Aura.")
    end
    return
  end

  local mkdirCommand = table.concat({
    "mkdir -p",
    shellQuote(paletteDir),
    shellQuote(stateDir),
    shellQuote(coverDir),
  }, " ")

  local started = noctalia.runAsync(mkdirCommand, function(result)
    if result.exitCode ~= 0 then
      setStatus("error", "Could not create Album Aura directories")
      notifyError("Could not create Album Aura directories.")
      return
    end

    readRuntimeEnabled()
    loadPreviousScheme()

    noctalia.runAsync("noctalia msg color-scheme-get", function(themeResult)
      paletteActive = trim(themeResult.stdout) == "custom " .. PALETTE_NAME
      bootstrapped = true
      setStatus(effectiveEnabled() and (paletteActive and "holding" or "idle") or "disabled")
      pollMetadata()
    end)
  end)

  if not started then
    setStatus("error", "Could not initialize Album Aura")
    notifyError("Could not initialize Album Aura.")
  end
end

local function setRuntimeEnabled(value)
  runtimeEnabled = value == true
  writeRuntimeEnabled()

  if effectiveEnabled() then
    manualHold = false
    setStatus("idle")
    pollMetadata()
  else
    manualHold = false
    cancelPendingWork()
    if paletteActive then
      restorePreviousScheme("Album Aura paused")
    else
      setStatus("disabled")
    end
  end
end

function update()
  local interval = tonumber(cfg("poll_interval_ms", 1000)) or 1000
  if interval < 500 then
    interval = 500
  end

  if interval ~= currentInterval then
    currentInterval = interval
    noctalia.setUpdateInterval(interval)
  end

  if not effectiveEnabled() then
    if paletteActive and not restorePending then
      restorePreviousScheme("plugin disabled")
    else
      setStatus("disabled")
    end
    return
  end

  pollMetadata()
end

function onIpc(event, payload)
  if event == "refresh" or event == "apply" then
    manualHold = false
    lastAppliedTrackKey = ""
    lastBridgeRevision = ""
    cancelPendingWork()
    metadataPending = false
    pollMetadata()
  elseif event == "restore" then
    manualHold = true
    restorePreviousScheme("manual request")
  elseif event == "toggle" then
    setRuntimeEnabled(not runtimeEnabled)
  elseif event == "enable" then
    setRuntimeEnabled(true)
  elseif event == "disable" then
    setRuntimeEnabled(false)
  elseif event == "status" then
    noctalia.log("album-aura status: " .. (noctalia.json.encode(status, false) or "{}"))
  elseif event == "nocky-status" then
    local bridge = readJsonFile(nockyBridgePath)
    noctalia.log("album-aura nocky bridge: " .. (noctalia.json.encode({
      path = nockyBridgePath,
      exists = bridge ~= nil,
      state = status.bridge_state,
      revision = lastBridgeRevision,
      visual_theme = nockyVisualTheme(bridge),
      palette_policy = nockyPalettePolicy(bridge),
      payload = bridge,
    }, false) or "{}"))
  else
    noctalia.log("album-aura: unknown IPC event '" .. tostring(event) .. "'")
  end
end

if rawget(_G, "__ALBUM_AURA_TEST_MODE") == true then
  return {
    nockyVisualTheme = nockyVisualTheme,
    nockyPalettePolicy = nockyPalettePolicy,
    nockyBridgeWantsShellPalette = nockyBridgeWantsShellPalette,
    normalizedPlayerIsNocky = normalizedPlayerIsNocky,
  }
end

noctalia.setUpdateInterval(1000)
publishStatus()
bootstrap()
