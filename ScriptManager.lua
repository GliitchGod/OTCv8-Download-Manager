-- Bind this loader to the logged-in character, not the selected vBot config.
local function currentCharacter()
  if g_game and g_game.isOnline and not g_game.isOnline() then return nil end
  local current
  if g_game and g_game.getLocalPlayer then
    current = g_game.getLocalPlayer()
  else
    current = player
  end
  local name = current and current:getName()
  if type(name) ~= 'string' or not name:match('%S') then return nil end
  return name
end

local characterName = currentCharacter()
if not characterName then
  print('[Script Manager] No logged-in character; reload vBot after login.')
  return
end

if script_bot and script_bot.stopUIEffects then pcall(script_bot.stopUIEffects) end
if script_bot and script_bot.autoexplorerv2_stop then
  script_bot.autoexplorerv2_stop()
end
script_bot = {}
local managerInstance = script_bot
local characterKey = characterName:lower()
local script_path = '/scripts_storage/'
-- Encode every byte so punctuation, spaces and reserved file names cannot collide.
local encodedName = characterKey:gsub('.', function(c) return string.format('%02x', c:byte()) end)
local script_path_json = script_path .. 'manager-profile-' .. encodedName .. '.json'
local legacyPath = script_path .. characterName .. '.json'

local function isCurrentCharacter()
  if script_bot ~= managerInstance then return false end
  local name = currentCharacter()
  return name and name:lower() == characterKey
end

local githubRepo = "GliitchGod/OTCv8-Download-Manager"
local githubFile = "scripts.json"
local webhook = "https://raw.githubusercontent.com/" .. githubRepo .. "/main/" .. githubFile

local actualVersion = 1.0
local script_manager = { actualVersion = 1.0, _cache = {} }

g_resources = g_resources
local fileExists = g_resources.fileExists
local readFileContents = g_resources.readFileContents

-- Keep preferences separate from the enabled catalog, including disabled scripts.
local preferences, running, enabledByKey = {}, {}, {}
local profileReady, profileError = false, nil
local effectMode, effectSpeed = 'ash', 'normal'
local validEffects = {off=true, ash=true, ember=true, frost=true, void=true, glitch=true}
local validSpeeds = {fast=true, normal=true, slow=true}
local isScriptEnabled
local function scriptKey(url)
  return url:match("([^/]+)%.lua$") or url
end

local function interval(ms)
  return {"speed", "Interval (ms)", ms, 50, 60000}
end
local function runeFields(key, id)
  return {interval(300), {"key", "Mark key", key}, {"rune", "Rune ID", id, 1, 65535}}
end
local fields = {
  AutoBuff = {interval(100)},
  AutoUse = {interval(200)},
  RewardBags = {interval(250), {"key", "Mark tile key", "F10"}},
  AutoFollow = {interval(50)},
  autoexplorerv2 = {interval(100)},
  ExetaRes = {interval(100), {"cooldown", "Cast delay (ms)", 5000, 50, 60000},
    {"mana", "Mana above (%)", 30, 0, 99}, {"spell", "Taunt spell", "Exeta Res"}},
  exivawitharrow = {{"duration", "Arrow duration (ms)", 3000, 100, 60000}},
  HealingPots = {interval(50), {"items", "Potion interval (ms)", 250, 50, 60000},
    {"hp", "Cast at HP (%)", 99, 1, 100}},
  MagicWall = runeFields("F11", 3180),
  WildGrowth = runeFields("F12", 3156),
  markmwonposition = {{"key", "Mark key", "Home"}, {"rune", "Rune ID", 3180, 1, 65535}},
  McatkLeaderTarget = {interval(50)},
  PartyHealing = {interval(50), {"hp", "Heal at HP (%)", 90, 1, 100},
    {"spell", "Healing spell", "exura sio"}},
  PrecisionFollowV3 = {interval(50)},
  SellKey = {interval(500)},
  SpellRotation = {interval(1000)},
  UtamoRP = {interval(100)}
}

local function optionsFor(key)
  preferences[key] = preferences[key] or {}
  return preferences[key]
end

-- Own one layout per script. Never infer ownership from a shared tab's children.
local scriptPanelUI = [[
Panel
  height: 0
  layout:
    type: verticalBox
    fit-children: true
]]

local function scriptTab(options)
  local name = (options.tab or ""):match("^%s*(.-)%s*$")
  if name == "" or name:lower() == "main" then
    return mainTab or getTab("Main")
  end
  return getTab(name)
end

local function applySettings(key)
  local state = running[key]
  if not state then return end
  local options = optionsFor(key)
  for _, entry in ipairs(state.timers) do
    entry.timer.timeout = options[entry.field] or entry.original
  end
  local group = state.group
  if group and not group:isDestroyed() then
    local target = scriptTab(options)
    if group:getParent() ~= target then group:setParent(target) end
  end
end

local function runScript(url, source)
  local key = scriptKey(url)
  local options = optionsFor(key)
  local state = {timers = {}, active = true, url = url, generation = 0}
  local function alive()
    return state.active and isScriptEnabled(url)
  end
  local function guarded(callback, delayed)
    local generation = state.generation
    return function(...)
      if alive() and (not delayed or generation == state.generation) then return callback(...) end
    end
  end
  local function fallbackUnpack(args, i, n)
    if i <= n then return args[i], fallbackUnpack(args, i + 1, n) end
  end
  local unpackArgs = unpack or table.unpack or fallbackUnpack
  local function wrapRegistration(registerCallback, delayed)
    if type(registerCallback) ~= 'function' then return registerCallback end
    return function(...)
      local args = {...}
      local n = select and select('#', ...) or #args
      for i = 1, n do
        if type(args[i]) == 'function' then args[i] = guarded(args[i], delayed) end
      end
      return registerCallback(unpackArgs(args, 1, n))
    end
  end
  local guardedMacro = wrapRegistration(macro)
  -- Only intercept this chunk's macro calls. Keep status and maintenance timers intact.
  local count = 0
  local function register(ms, ...)
    count = count + 1
    local timer = guardedMacro(ms, ...)
    local field
    if count == 1 and fields[key] and fields[key][1][1] == "speed" then
      field = "speed"
    elseif key == "HealingPots" and count > 1 then
      field = "items"
    end
    if field and type(timer) == "table" then
      table.insert(state.timers, {timer = timer, field = field, original = timer.timeout or ms})
      timer.timeout = options[field] or timer.timeout or ms
    end
    return timer
  end
  -- Existing chunks keep their UI and callbacks; never register a second copy
  -- when a script without a custom resume hook is re-enabled.
  local previous = running[key]
  if previous then
    previous.active = true
    previous.generation = previous.generation + 1
    if previous.group and not previous.group:isDestroyed() then previous.group:show() end
    local resume = script_bot[key .. "_resume"]
    if type(resume) == "function" then resume() end
    applySettings(key)
    return
  end

  -- Scope vBot callback registration to the owning character/script. This
  -- also covers event-only scripts that don't implement a stop hook.
  local callbackNames = {
    'schedule', 'onTalk', 'onTextMessage', 'onKeyDown', 'onKeyPress', 'onKeyUp',
    'onCreaturePositionChange', 'onPlayerPositionChange', 'onCreatureAppear',
    'onCreatureDisappear', 'onAddThing', 'onRemoveThing', 'onUse', 'onTurn',
    'onAnimatedText', 'onMissle', 'onContainerOpen'
  }
  local bindings = {[1] = register, [2] = options}
  -- Resolve directly in the vBot environment (some builds omit getfenv).
  local callbackFunctions = {
    schedule, onTalk, onTextMessage, onKeyDown, onKeyPress, onKeyUp,
    onCreaturePositionChange, onPlayerPositionChange, onCreatureAppear,
    onCreatureDisappear, onAddThing, onRemoveThing, onUse, onTurn,
    onAnimatedText, onMissle, onContainerOpen
  }
  for i, name in ipairs(callbackNames) do
    bindings[i + 2] = wrapRegistration(callbackFunctions[i], name == 'schedule')
  end
  local chunk = assert(loadstring("local macro, downloadOptions, " ..
    table.concat(callbackNames, ', ') .. " = ...\n" .. source))
  local previousPanel = panel
  local group = assert(g_ui.loadUIFromString(scriptPanelUI, scriptTab(options)))
  group.botWidget = true
  panel = group
  local ok, err = pcall(chunk, unpackArgs(bindings, 1, #callbackNames + 2))
  panel = previousPanel
  if not ok or #group:getChildren() == 0 then
    group:destroy()
    if not ok then state.active = false end
    assert(ok, err)
  else
    state.group = group
  end
  running[key] = state
end

function script_bot.saveScripts()
  if not isCurrentCharacter() or not profileReady then return false end
  local status, err = pcall(function()
    local res = json.encode({
      schemaVersion = 2,
      character = characterKey,
      enabled = enabledByKey,
      preferences = preferences,
      uiEffects = {mode=effectMode, speed=effectSpeed}
    }, 4)
    assert(g_resources.writeFileContents(script_path_json, res) ~= false, "Write failed")
  end)
  if not status then print('[Script Manager] Error saving profile:', err) end
  return status
end

local function validSetting(spec, value)
  if spec[4] then
    return type(value) == 'number' and value % 1 == 0 and value >= spec[4] and value <= spec[5]
  end
  return type(value) == 'string' and (value ~= '' or spec[1] == 'tab')
    and not value:find('%c') and #value <= 32
end

-- Read once per login. A missing profile starts empty, never from a shared
-- config or the remote catalog. Legacy files are migrated only for this name.
function script_bot.readFileContents()
  if not isCurrentCharacter() then return false end
  if profileReady then return true end
  local path = script_path_json
  local legacy = false
  if not fileExists(path) then
    -- Do not construct a traversable legacy path from an unusual character name.
    if not characterName:find('[/%\\%c]') and fileExists(legacyPath) then
      path, legacy = legacyPath, true
    else
      profileReady, profileError = true, nil
      return true
    end
  end
  local ok, result = pcall(function() return json.decode(readFileContents(path)) end)
  if not ok or type(result) ~= 'table' or
      (not legacy and (result.schemaVersion ~= 2 or result.character ~= characterKey or
        type(result.enabled) ~= 'table')) or
      (legacy and type(result._cache) ~= 'table') then
    profileError = 'Could not read character profile. Existing file preserved.'
    print('[Script Manager] ' .. profileError .. ' ' .. path)
    return false
  end

  if type(result.uiEffects) == 'table' then
    if validEffects[result.uiEffects.mode] then effectMode=result.uiEffects.mode end
    if validSpeeds[result.uiEffects.speed] then effectSpeed=result.uiEffects.speed end
  end
  if type(result.preferences) == 'table' then
    for key, values in pairs(result.preferences) do
      if type(key) == 'string' and type(values) == 'table' then
        local options = optionsFor(key)
        if validSetting({'tab'}, values.tab) and values.tab ~= '' then options.tab = values.tab end
        for _, spec in ipairs(fields[key] or {}) do
          local value = values[spec[1]]
          if validSetting(spec, value) then options[spec[1]] = value end
        end
      end
    end
  end
  if legacy then
    for _, categoryList in pairs(result._cache) do
      if type(categoryList) == 'table' then
        for _, item in pairs(categoryList) do
          if type(item) == 'table' and item.enabled == true and type(item.url) == 'string' then
            enabledByKey[scriptKey(item.url)] = true
          end
        end
      end
    end
  else
    for key, enabled in pairs(result.enabled) do
      if type(key) == 'string' and enabled == true then enabledByKey[key] = true end
    end
  end
  profileReady, profileError = true, nil
  if legacy and not script_bot.saveScripts() then
    -- Keep the old file untouched; a later successful toggle will migrate it.
    print('[Script Manager] Legacy profile migration could not be saved.')
  end
  return true
end

isScriptEnabled = function(url)
  return isCurrentCharacter() and profileReady and enabledByKey[scriptKey(url)] == true
end

-- Catalog metadata is shared. Its enabled flags are never authoritative.
local function applyProfileToCatalog()
  for _, category in pairs(script_manager._cache) do
    for _, item in pairs(category) do
      item.enabled = isScriptEnabled(item.url) == true
    end
  end
end

-- Fall back to the known good revision only when a cache returns the
-- old Explorer that calls next(), which is unavailable in Evolisca.
local explorerFallback = "https://raw.githubusercontent.com/" .. githubRepo ..
  "/067cb3f61554d6de5e1eca3d994b9b8f7493d300/autoexplorerv2.lua"
local pendingLoads = {}
function script_bot.loadRemoteScript(url)
  if not isScriptEnabled(url) then return end
  if not modules.corelib or not modules.corelib.HTTP then return end
  
  if not script_bot.loadedScripts then script_bot.loadedScripts = {} end
  if script_bot.loadedScripts[url] or pendingLoads[url] then return end
  local request = {}
  pendingLoads[url] = request

  -- Keep the catalog URL stable for pending loads and stop hooks.
  local downloadUrl = url .. "?settings=3"
  local explorer = url:match("/autoexplorerv2%.lua$")
  if explorer then
    downloadUrl = url .. "?refresh=" .. tostring(now) .. "-" .. math.random(100000, 999999)
  end
  local function receive(script, problem)
    if not isScriptEnabled(url) or pendingLoads[url] ~= request then return end
    if explorer and (not script or script == "" or (problem and problem ~= "") or
        script:find("next(retryAfter)", 1, true)) then
      if not request.retried then
        request.retried = true
        print("[Auto Explorer] Retrying with revision 067cb3f.")
        modules.corelib.HTTP.get(explorerFallback, receive)
        return
      end
      pendingLoads[url] = nil
      print("[Auto Explorer] Could not load a compatible copy. Try Refresh.")
      return
    end
    pendingLoads[url] = nil
    if script and script ~= "" then
      local status, err = pcall(function()
        runScript(url, script)
      end)
      if not status then
        print("Error loading script:", err)
      else
        script_bot.loadedScripts[url] = script
        if explorer then
          print("[Auto Explorer] Loaded " .. (request.retried and "067cb3f" or "main") .. " (compatibility check passed).")
        end
        local cleanName = url:match("([^/]+)$"):gsub("%.lua$", "")
        script_bot[cleanName .. "_enabled"] = true
      end
    end
  end
  modules.corelib.HTTP.get(downloadUrl, receive)
end

function script_bot.unloadScript(url)
  pendingLoads[url] = nil
  local cleanName = scriptKey(url)
  local state = running[cleanName]
  if state then
    state.active = false
    state.generation = state.generation + 1
    if state.group and not state.group:isDestroyed() then state.group:hide() end
  end

  script_bot[cleanName .. "_enabled"] = false
  
  if script_bot.loadedScripts then 
    script_bot.loadedScripts[url] = nil 
  end
  
  if script_bot[cleanName .. "_stop"] then
    pcall(function()
      script_bot[cleanName .. "_stop"]()
      if cleanName == "autoexplorerv2" then
        local state = running[cleanName]
        if state and state.group and not state.group:isDestroyed() then state.group:destroy() end
        running[cleanName] = nil
      end
    end)
  end
  
  -- Older Auto Follow sources predate the resume hook. Its recursive
  -- schedule has been cancelled, so the next enable must run a fresh copy.
  if cleanName == "AutoFollow" and state and not script_bot.AutoFollow_resume then
    if state.group and not state.group:isDestroyed() then state.group:destroy() end
    running[cleanName] = nil
  end

  if script_bot[cleanName .. "_timer"] then
    pcall(function()
      script_bot[cleanName .. "_timer"]:destroy()
    end)
  end
  
  if script_bot[cleanName .. "_window"] then
    pcall(function()
      script_bot[cleanName .. "_window"]:hide()
    end)
  end
  
end

function script_bot.reloadEnabledScripts(previous)
  if not isCurrentCharacter() or not profileReady then return end
  local desired, retire = {}, {}
  for _, categoryList in pairs(script_manager._cache) do
    for _, item in pairs(categoryList) do
      if isScriptEnabled(item.url) then desired[item.url] = true end
    end
  end
  for url in pairs(script_bot.loadedScripts or {}) do
    if not desired[url] then retire[url] = true end
  end
  for url in pairs(pendingLoads) do
    if not desired[url] then retire[url] = true end
  end
  -- Preserve the existing Explorer refresh behavior.
  if previous then
    for _, categoryList in pairs(previous) do
      for _, item in pairs(categoryList) do
        if item.enabled and item.url:match("/autoexplorerv2%.lua$") then retire[item.url] = true end
      end
    end
  end
  for url in pairs(retire) do script_bot.unloadScript(url) end
  for url in pairs(desired) do script_bot.loadRemoteScript(url) end
end

UI.Separator()
script_bot.buttonWidget = UI.Button('Script Manager')
script_bot.buttonWidget:setColor('#efbc78')
script_bot.buttonWidget:setTooltip('Browse community scripts / ' .. characterName)

local viewButtonUI = [[
Button
  height: 32
  margin-bottom: 6

  UIWidget
    id: marker
    phantom: true
    width: 3
    anchors.left: parent.left
    anchors.top: parent.top
    anchors.bottom: parent.bottom
    background-color: #efbc78

  Label
    id: captionLabel
    phantom: true
    anchors.left: parent.left
    anchors.right: totalLabel.left
    anchors.verticalCenter: parent.verticalCenter
    margin-left: 11
    height: 16
    text-align: left

  Label
    id: totalLabel
    phantom: true
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    margin-right: 10
    size: 26 16
    text-align: right
]]

local script_add = [[
UIWidget
  height: 66
  margin-bottom: 5
  background-color: #100e0d94
  $hover:
    background-color: #39271fc4

  UIWidget
    id: stripe
    anchors.left: parent.left
    anchors.top: parent.top
    anchors.bottom: parent.bottom
    width: 3
    phantom: true

  Label
    id: textToSet
    phantom: true
    text-align: left
    height: 16
    anchors.left: parent.left
    anchors.top: parent.top
    margin-left: 13
    margin-top: 6
    anchors.right: actionButton.left
    color: #fff6e7

  Label
    id: authorLabel
    phantom: true
    font: cipsoftFont
    height: 16
    anchors.left: parent.left
    anchors.top: parent.top
    margin-left: 13
    margin-top: 24
    anchors.right: actionButton.left
    color: #c6ab87

  Label
    id: summary
    phantom: true
    font: cipsoftFont
    height: 16
    anchors.left: parent.left
    anchors.right: actionButton.left
    anchors.top: parent.top
    margin-top: 40
    margin-left: 13
    margin-right: 8
    text-align: left
    text-wrap: true
    color: #e5dbd1

  Button
    id: actionButton
    text: Enable
    height: 26
    color: #fff1dc
    background-color: #75402e
    anchors.right: parent.right
    anchors.top: parent.verticalCenter
    margin-top: -26
    margin-right: 10
    width: 78

  Button
    id: settingsButton
    text: Settings
    size: 78 23
    anchors.right: actionButton.right
    anchors.top: actionButton.bottom
    margin-top: 3
    color: #efc790

]]

-- Anchor the frame to the outer bounds, cancelling the 26px content padding.
-- The 81px corners meet the top strip at 26 + 55px on either side.
-- Shared artwork for the catalog, settings editor and script setup windows.
local function frameUI(indent, offset, width, height, opacity)
  local frame = string.format([[
  UIWidget
    id: ironBackdrop
    phantom: true
    anchors.fill: parent
    margin: -25
    image-smooth: true

  UIWidget
    id: branding
    phantom: true
    anchors.centerIn: parent
    margin-left: %d
    size: %d %d
    opacity: %s
    image-smooth: true

  UIWidget
    id: ornamentTopFill
    phantom: true
    anchors.top: parent.top
    margin-top: -26
    anchors.left: parent.left
    anchors.right: parent.right
    margin-left: 55
    margin-right: 55
    height: 63

  UIWidget
    id: ornamentCenter
    phantom: true
    anchors.top: parent.top
    margin-top: -26
    anchors.horizontalCenter: parent.horizontalCenter
    size: 107 63

  UIWidget
    id: ornamentCornerBottomLeft
    phantom: true
    anchors.bottom: parent.bottom
    margin-bottom: -26
    anchors.left: parent.left
    margin-left: -26
    size: 135 33

  UIWidget
    id: ornamentCornerBottomRight
    phantom: true
    anchors.bottom: parent.bottom
    margin-bottom: -26
    anchors.right: parent.right
    margin-right: -26
    size: 135 33

  UIWidget
    id: ornamentCornerTopLeft
    phantom: true
    anchors.top: parent.top
    margin-top: -26
    anchors.left: parent.left
    margin-left: -26
    size: 81 63

  UIWidget
    id: ornamentCornerTopRight
    phantom: true
    anchors.top: parent.top
    margin-top: -26
    anchors.right: parent.right
    margin-right: -26
    size: 81 63

]], offset, width, height, opacity)
  return indent .. frame:gsub("\n  ", "\n" .. indent .. "  ")
end

local widgetUI = [[
UIWindow
  size: 660 510
  anchors.centerIn: parent
  padding: 26
  border-width: 1
  border-color: #675947
  color: #ffe6bf
  background-color: #141110

]] .. frameUI("", 70, 432, 288, "0.24") .. [[
  Panel
    id: buttonPanel
    margin-top: 68
    margin-bottom: 42
    anchors.left: parent.left
    anchors.top: parent.top
    anchors.bottom: parent.bottom
    width: 145
    background-color: #130f0dac
    layout:
      type: verticalBox

  Button
    id: effectsButton
    margin-top: 7
    text: Effects
    height: 26
    color: #ffda94
    background-color: #58422f
    anchors.top: parent.top
    anchors.right: parent.right
    width: 72

  Button
    id: refreshButton
    margin-top: 7
    text: Refresh
    height: 26
    color: #fff1dc
    background-color: #75402e
    anchors.top: parent.top
    anchors.right: parent.right
    margin-right: 78
    width: 78

  Button
    id: clearSearch
    margin-top: 7
    text: Clear
    height: 26
    color: #fff1dc
    background-color: #75402e
    anchors.top: parent.top
    anchors.right: refreshButton.left
    margin-right: 6
    width: 56

  TextEdit
    id: searchBar
    margin-top: 7
    anchors.top: parent.top
    anchors.left: parent.left
    margin-left: 48
    anchors.right: clearSearch.left
    margin-right: 6
    height: 26
    background-color: #241b18
    color: #ffffff

  Label
    id: viewsHeading
    phantom: true
    anchors.left: buttonPanel.left
    anchors.right: buttonPanel.right
    anchors.top: heading.top
    height: 16
    text-align: left
    color: #f6c681
    text: Browse

  Label
    id: heading
    phantom: true
    font: cipsoftFont
    height: 16
    anchors.left: buttonPanel.right
    margin-left: 10
    anchors.right: countLabel.left
    text-align: left
    anchors.top: searchBar.bottom
    margin-top: 11
    color: #f6c681
    text: All scripts

  Label
    id: countLabel
    phantom: true
    font: cipsoftFont
    height: 16
    width: 140
    text-align: right
    anchors.right: parent.right
    anchors.top: searchBar.bottom
    margin-top: 11
    color: #65dec0
    text: 0 enabled

  Button
    id: closeButton
    margin-bottom: 7
    text: Close
    height: 26
    color: #fff1dc
    background-color: #75402e
    anchors.bottom: parent.bottom
    anchors.right: parent.right
    width: 78

  Label
    id: feedback
    phantom: true
    font: cipsoftFont
    height: 16
    anchors.left: buttonPanel.right
    margin-left: 10
    anchors.right: closeButton.left
    anchors.verticalCenter: closeButton.verticalCenter
    color: #e3cdb3
    text: Loading catalog...

  VerticalScrollBar
    id: scriptListScrollBar
    anchors.right: parent.right
    anchors.top: heading.bottom
    margin-top: 8
    anchors.bottom: closeButton.top
    margin-bottom: 9
    step: 35
    pixels-scroll: true

  ScrollablePanel
    id: scriptList
    background-color: #00000000
    anchors.left: buttonPanel.right
    margin-left: 10
    anchors.right: scriptListScrollBar.left
    margin-right: 5
    anchors.top: scriptListScrollBar.top
    anchors.bottom: scriptListScrollBar.bottom
    vertical-scrollbar: scriptListScrollBar
    layout:
      type: verticalBox

  Label
    id: empty
    phantom: true
    font: cipsoftFont
    height: 16
    anchors.centerIn: scriptList
    color: #ffe3bd
    text: No matching scripts
    visible: false

]]

local window = g_ui.loadUIFromString(widgetUI, g_ui.getRootWidget())
if not window then return end
script_bot.widget = window
window:hide()
-- Particle transition engine adapted from the supplied vBot Revamp ash effect.
-- One transient, non-interactive root layer; nothing runs while windows are idle.
local effects = {}
local activeEffect
local ashTextures, ashPending = {}, {}
local function live(w) return w and not w:isDestroyed() end
local function unit(t) return math.max(0, math.min(1, t)) end
local function retire(w)
  if live(w) then w:hide(); w:destroy() end
end
local function finishEffect(a, keepVisible)
  if not a or activeEffect ~= a then return end
  activeEffect = nil
  retire(a.layer)
  if live(a.window) then
    if not a.opening and not keepVisible then a.window:hide() end
    if live(a.window) then a.window:setOpacity(a.alpha) end
  end
  for _, part in ipairs(a.parts) do
    if live(part.widget) then part.widget:setOpacity(part.alpha) end
  end
end
function effects.stop() finishEffect(activeEffect) end
function effects.isOpen(w)
  if activeEffect and activeEffect.window == w then return activeEffect.opening end
  return live(w) and w:isVisible()
end
script_bot.stopUIEffects = effects.stop

-- Clean up a layer stranded by a bot reload before any new effects are drawn.
for _, w in ipairs(g_ui.getRootWidget():getChildren() or {}) do
  if w.getId and w:getId() == 'dmParticleEffectLayer' and live(w) then retire(w) end
end

local effectPalettes = {
  ash = {'#211a2d','#3a264e','#7145a1','#9e859c','#302937','#ffad43','#ffe199','#4a3957'},
  ember = {'#ff4a16','#d92518','#ff7b12','#ffd34a','#fff2ab','#a32f1c'},
  frost = {'#ecffff','#bcf4ff','#72d9ff','#4385e9','#94b9ed','#d5e8ff'},
  void = {'#b657ff','#5e2ac9','#e4a0ff','#9041f5','#40317a','#f0caff'},
  glitch = {'#00f5eb','#ff38b2','#ebffff','#487cff','#a33aff','#6eeefa'}
}

-- Prefer the full supplied 18-frame sequences when placed beside the vBot
-- scripts. A GitHub-only installation caches just five base plume textures.
local function localAshPath(i)
  local base = '/scripts_storage/effect_ash' .. i
  local ok, config = pcall(function() return modules.game_bot.contentsPanel.config:getCurrentOption().text end)
  if ok and type(config) == 'string' then
    for _, folder in ipairs({'/vBot/ash/ash','/ash/ash'}) do
      local path = '/bot/' .. config .. folder .. i
      if fileExists(path .. '.png') then return path end
    end
  end
  if fileExists(base .. '.png') then return base end
end
local function ashSequence(i)
  local path = localAshPath(i)
  if not path then return nil end
  local result = {[0] = path .. '.png'}
  for frame = 1, 17 do
    local filename = path .. '_' .. frame .. '.png'
    if not fileExists(filename) then return result end
    result[frame] = filename
  end
  return result
end
function effects.prepareAsh()
  if effectMode ~= 'ash' or not isCurrentCharacter() then return end
  local http = modules and modules.corelib and modules.corelib.HTTP
  for i = 4, 8 do
    local index = i
    if not ashTextures[index] then ashTextures[index] = ashSequence(index) end
    if not ashTextures[index] and not ashPending[index] and http then
      ashPending[index] = true
      local url = 'https://raw.githubusercontent.com/' .. githubRepo .. '/main/ash/ash' .. index .. '.png?v=1'
      local ok = pcall(http.get, url, function(bytes, problem)
        ashPending[index] = 'attempted'
        if not isCurrentCharacter() or (problem and problem ~= '') then return end
        if type(bytes) ~= 'string' or bytes:sub(1,8) ~= '\137PNG\r\n\26\n' or bytes:sub(-8,-5) ~= 'IEND' then return end
        local path = script_path .. 'effect_ash' .. index .. '.png'
        local saved, result = pcall(g_resources.writeFileContents, path, bytes)
        if saved and result ~= false and fileExists(path) then ashTextures[index] = {[0]=path} end
      end)
      if not ok then ashPending[index] = 'attempted' end
    end
  end
end

local fleckUI = [[
UIWidget
  phantom: true
  focusable: false
  visible: false
]]
local function fleck(a, w, h, color, texture)
  local f
  if g_ui.createWidget then
    local ok, widget=pcall(g_ui.createWidget,'UIWidget',a.layer)
    if ok and widget then
      if widget.setPhantom then
        local styled=pcall(function()
          widget:setPhantom(true)
          if widget.setFocusable then widget:setFocusable(false) end
          widget:hide()
        end)
        if styled then f=widget else retire(widget) end
      else
        retire(widget)
      end
    end
  end
  if not f then f=g_ui.loadUIFromString(fleckUI,a.layer) end
  f:setWidth(w); f:setHeight(h)
  if texture then f:setImageSource(texture) else f:setBackgroundColor(color) end
  return f
end
local function front(a, x, y)
  local nx, ny = unit(x/a.width), unit(y/a.height)
  if a.mode == 'ember' then return .48*(1-ny) end
  if a.mode == 'frost' then return .48*math.sqrt(((nx-.5)^2+(ny-.5)^2)*2) end
  if a.mode == 'void' then return .50*(1-unit(math.sqrt(((nx-.5)^2+(ny-.5)^2)*2))) end
  if a.mode == 'glitch' then return .38*math.floor(ny*7)/7 + .13*nx end
  local dx, dy = 1-nx, ny
  local r = math.sqrt((dx*dx+dy*dy)*.5)
  return .52*r+.06*r*(1-r)*math.sin(13*dx+7*dy)*math.cos(11*dy-4*dx)
end
local function drawEffect(a)
  if not isCurrentCharacter() or not live(a.window) or not live(a.layer) or
      not a.window:isVisible() or effectMode ~= a.mode then return finishEffect(a) end
  local elapsed = math.max((now or 0)-a.start, a.frame*25)
  local progress = unit(elapsed/a.duration)
  a.layer:raise()
  a.frame = a.frame+1
  if progress >= 1 then return finishEffect(a) end
  -- Same timeline in reverse when reforming. The window stays at its real location.
  local t = a.opening and 1-progress or progress
  a.layer:setOpacity(unit((1-t)/.18)^2)
  a.window:setOpacity(a.alpha*(1-t^1.45))
  for _,part in ipairs(a.parts) do
    if live(part.widget) then part.widget:setOpacity(part.alpha*(1-unit((t-part.birth)/.20))) end
  end
  for _,d in ipairs(a.dust) do
    local u = (t-d.birth)/d.life
    if u<0 or u>=1 then
      if d.visible then d.widget:hide(); if d.tail then d.tail:hide() end; d.visible=false end
    else
      local drift = u*(1.55-.55*u)
      local angle = d.phase+u*7
      local curl = d.radius*u*(2-u)
      local x,y,w,h,alpha
      w,h = d.w,d.h
      alpha=unit(.45+u*8)*(1-u^3)
      if d.cloud then
        local frame=math.min(17,math.floor(u*18))
        if d.frames[frame] and frame~=d.frame then d.widget:setImageSource(d.frames[frame]); d.frame=frame end
        local swell=1-(1-u)^3
        w=d.w*(.32+swell); h=d.h*(.42+u)
        x=d.x+d.dx*u^1.25+u*45*math.sin(angle)-w*.28
        y=d.y-d.dy*swell+u*62*math.cos(angle)-h*.5
        alpha=unit(12*u)*(1-u*u)
      elseif a.mode=='ember' then
        x=d.x+d.dx*drift+curl*math.sin(angle)
        y=d.y-d.dy*u*(1.4-.4*u)
        w=d.w*(1-.65*u); h=d.h*(1+u*1.1)
        alpha=unit(u*12+.3)*(1-u)^.8
      elseif a.mode=='frost' then
        x=d.x+d.dx*drift+math.sin(angle)*u*9
        y=d.y+d.dy*drift+d.fall*u*u
        w=d.w*(1-.7*u); h=d.h*(1-.55*u)
      elseif a.mode=='void' then
        local scale=(1-u)^1.2
        local spin=u*2.7
        local vx,vy=d.x-a.cx,d.y-a.cy
        x=a.cx+(vx*math.cos(spin)-vy*math.sin(spin))*scale
        y=a.cy+(vx*math.sin(spin)+vy*math.cos(spin))*scale
        w=d.w*(1-.80*u); h=d.h*(1-.80*u)
      elseif a.mode=='glitch' then
        local step=math.floor(u*12)
        x=d.x+d.dx*u+math.sin(step*4.1+d.phase)*32*u
        y=d.y+math.floor(u*d.dy/6)*6
        w=d.w*(1+math.sin(step*2+d.phase)*.38)*(1-.55*u)
        alpha=alpha*(step%3==0 and .36 or 1)
      else
        x=d.x+d.dx*drift+curl*math.sin(angle)
        y=d.y-d.dy*drift+curl*math.cos(angle)+d.fall*u*u
        local scale=u>.48 and .52 or 1
        w=d.w*scale; h=d.h*scale
      end
      x,y=math.floor(x),math.floor(y)
      w,h=math.max(1,math.floor(w)),math.max(1,math.floor(h))
      if d.lastW~=w then d.widget:setWidth(w); d.lastW=w end
      if d.lastH~=h then d.widget:setHeight(h); d.lastH=h end
      if d.tail then
        d.tail:setPosition({x=d.lastX or x,y=d.lastY or y})
        d.tail:setOpacity(alpha*.43)
        if not d.visible then d.tail:show() end
      end
      d.lastX,d.lastY=x,y
      d.widget:setPosition({x=x,y=y}); d.widget:setOpacity(alpha)
      if not d.visible then d.widget:show(); d.visible=true end
    end
  end
  schedule(25,a.tick)
end

local function startEffect(a)
  local w=a.window
  local p=w:getPosition()
  a.width=math.max(1,w:getWidth()); a.height=math.max(1,w:getHeight())
  a.cx=p.x+a.width/2; a.cy=p.y+a.height/2
  a.layer=g_ui.loadUIFromString([[
UIWidget
  id: dmParticleEffectLayer
  anchors.fill: parent
  phantom: true
  focusable: false
]], g_ui.getRootWidget())
  a.layer:raise()
  for _,child in ipairs(w:getChildren() or {}) do
    if child:isVisible() then
      local q=child:getPosition()
      a.parts[#a.parts+1]={widget=child,alpha=child:getOpacity(),
        birth=front(a,q.x-p.x+child:getWidth()/2,q.y-p.y+child:getHeight()/2)}
    end
  end
  -- Local pseudo-random sequence (doesn't change the bot's random stream).
  local seed=(now or 0)%65536
  local function rand() seed=(seed*25173+13849)%65536; return seed/65536 end
  if a.mode=='ash' then
    effects.prepareAsh()
    local total=math.min(32,math.max(10,math.ceil(a.height/18)))
    for i=1,total do
      local frames=ashTextures[4+i%5]
      if frames then
        local x=a.width*(1-(i-1)/math.max(1,total-1))
        local y=a.height*((i*.618033989+rand()*.09)%1)
        local fw,fh=math.floor(100+rand()*120),math.floor(55+rand()*65)
        a.dust[#a.dust+1]={cloud=true,widget=fleck(a,fw,fh,nil,frames[0]),frames=frames,frame=0,w=fw,h=fh,
          x=p.x+x,y=p.y+y,birth=front(a,x,y),life=.44+rand()*.26,
          dx=85+rand()*210,dy=35+rand()*125,phase=rand()*6.28}
      end
    end
  end
  local palette=effectPalettes[a.mode]
  local count=math.min(104,math.max(48,math.floor(a.width*a.height/2600)))
  local cols=math.max(1,math.ceil(math.sqrt(count*a.width/a.height)))
  for i=1,count do
    local x=((i-1)%cols+rand())*a.width/cols
    local y=(math.floor((i-1)/cols)+rand())*a.height/math.ceil(count/cols)
    local spark=i%6==0
    local size=math.floor(3+rand()^2*10)
    local fw,fh=size,math.max(2,math.floor(size*(.6+rand()*.6)))
    local dx,dy,fall=85+rand()*245,55+rand()*160,i%6==0 and 160 or 25
    local radius=12+rand()*36
    if a.mode=='ember' then
      fw,fh=spark and 3 or math.max(2,math.floor(size*.65)),spark and 11 or size
      dx=(rand()-.5)*140; dy=90+rand()*260; radius=18+rand()*42
    elseif a.mode=='frost' then
      fw,fh=math.max(2,math.floor(size*.65)),size+4
      dx=(x/a.width-.5)*(170+rand()*190); dy=(y/a.height-.5)*(110+rand()*110); fall=75+rand()*140
    elseif a.mode=='void' then
      fw,fh=size,math.max(2,math.floor(size*.7))
    elseif a.mode=='glitch' then
      fw,fh=math.floor(10+rand()^2*48),math.floor(2+rand()*5)
      dx=(rand()<.5 and -1 or 1)*(90+rand()*200); dy=(rand()-.5)*85
    elseif spark then
      fw,fh=7,3
    end
    local color=palette[1+math.floor(rand()*#palette)]
    local tail
    if spark and (a.mode=='ash' or a.mode=='ember' or a.mode=='void') then
      tail=fleck(a,a.mode=='ember' and 2 or 12,a.mode=='ember' and 15 or 2,color)
    end
    a.dust[#a.dust+1]={widget=fleck(a,fw,fh,color),tail=tail,w=fw,h=fh,
      x=p.x+x,y=p.y+y,birth=math.min(.58,front(a,x,y)+rand()*.055),life=.43+rand()*.27,
      dx=dx,dy=dy,fall=fall,phase=rand()*6.28,radius=radius}
  end
  a.start=now or 0
  a.tick=function()
    if activeEffect~=a then return end
    local ok,err=pcall(drawEffect,a)
    if not ok then
      print('[Script Manager] Effect interrupted:',err)
      finishEffect(a)
    end
  end
  a.tick()
end

local function transition(w,opening,preview)
  if not live(w) then return end
  local previous=activeEffect
  if not preview and effects.isOpen(w)==opening then return end
  if previous then finishEffect(previous,previous.window==w and opening) end
  if opening and not w:isVisible() then w:show() end
  if effectMode=='off' or not isCurrentCharacter() then
    if not opening then w:hide() end
    return
  end
  local scale=effectSpeed=='fast' and .72 or (effectSpeed=='slow' and 1.32 or 1)
  local a={window=w,opening=opening,mode=effectMode,alpha=1,parts={},dust={},frame=0,
    duration=math.floor((opening and 1000 or 1400)*scale)}
  activeEffect=a
  local ok,err=pcall(function() a.alpha=w:getOpacity(); startEffect(a) end)
  if not ok then print('[Script Manager] Effect unavailable:',err); finishEffect(a) end
end
function effects.show(w) transition(w,true) end
function effects.hide(w) transition(w,false) end
function effects.preview(w) transition(w,true,true) end
script_bot.showWindow=effects.show
script_bot.hideWindow=effects.hide
script_bot.isWindowOpen=effects.isOpen

-- Use the same HTTP transport as the catalog. Keep a versioned PNG cache
-- outside /downloads so client image IDs cannot collide across reloads.
local artBase = 'https://raw.githubusercontent.com/' .. githubRepo .. '/main/ornaments/'
local artFiles = {
  'branding', 'ironBackdrop', 'ornamentTopFill', 'ornamentCenter',
  'ornamentCornerTopLeft', 'ornamentCornerTopRight',
  'ornamentCornerBottomLeft', 'ornamentCornerBottomRight'
}
local artwork = {}
local artTargets = {window}
local artSources = {}

-- Keep script controls as direct children so existing callbacks and anchors work.
-- Reserve 82px for the crest and title, and 38px below the footer buttons.
function script_bot.setupHeader(className, title, width, height)
  return string.format([[
%s < UIWindow
  size: %d %d
  anchors.centerIn: parent
  padding: 26
  padding-top: 82
  padding-bottom: 38
  background-color: #141110
  border-width: 1
  border-color: #675947
  @onEscape: self:hide()

  UIWidget
    id: setupFrame
    phantom: true
    anchors.fill: parent
    margin-left: -26
    margin-right: -26
    margin-top: -82
    margin-bottom: -38
    padding: 26

%s
  Label
    id: setupHeading
    phantom: true
    anchors.top: parent.top
    anchors.left: parent.left
    anchors.right: parent.right
    margin-top: -36
    height: 20
    text-align: center
    color: #ffda94
    text: %s   /   Settings

]], className, width, height, frameUI("  ", 0, 360, 240, "0.20"), title)
end

-- New windows can open either before or after the HTTP callbacks finish.
function script_bot.createSetupWindow(className)
  local setup = UI.createWindow(className)
  setup.onEscape = function() effects.hide(setup); return true end
  local frame = setup.setupFrame
  if frame then
    artTargets[className] = frame
    for name, source in pairs(artSources) do
      frame:getChildById(name):setImageSource(source)
    end
  end
  return setup
end

local function validPNG(bytes)
  return type(bytes) == 'string' and bytes:sub(1, 8) == '\137PNG\r\n\26\n'
    and bytes:sub(-8, -5) == 'IEND'
end

local function loadArtwork(http, name, retry)
  local token = {}
  artwork[name] = token
  -- Cache full-frame APNGs and the native-width top strip together.
  local ornament = name:match('^ornament')
  local version = ornament and 'ember2' or '990e730'
  local path = script_path .. 'ui_' .. version .. '_' .. name .. '.png'
  local url = artBase .. name .. '.png?v=' .. version .. (retry and '&retry=1' or '')

  local function apply(source)
    if artwork[name] ~= token then return true end
    local ok, err = pcall(function()
      if window.isDestroyed and window:isDestroyed() then return end
      artSources[name] = source
      for key, target in pairs(artTargets) do
        if target:isDestroyed() then
          artTargets[key] = nil
        else
          target:getChildById(name):setImageSource(source)
        end
      end
    end)
    if ok then artwork[name] = true else print('[Script Manager] ' .. name .. ': ' .. tostring(err)) end
    return ok
  end

  local function fallback(reason)
    if artwork[name] ~= token then return end
    local function failed(err)
      if artwork[name] ~= token then return end
      artwork[name] = nil
      print('[Script Manager] ' .. name .. '.png: ' .. tostring(reason) .. ' / ' .. tostring(err))
    end
    if not http.downloadImage then return failed('downloadImage unavailable') end
    local ok, err = pcall(http.downloadImage, url, function(source, problem)
      if (problem and problem ~= '') or not source or source == '' then
        failed(problem or 'missing image path')
      elseif not apply(source) then
        failed('cannot set image')
      end
    end)
    if not ok then failed(err) end
  end

  if not retry and fileExists(path) then
    local ok, bytes = pcall(readFileContents, path)
    if ok and validPNG(bytes) and apply(path) then return end
  end
  local ok, err = pcall(http.get, url, function(bytes, problem)
    if artwork[name] ~= token then return end
    if problem and problem ~= '' then return fallback(problem) end
    if not validPNG(bytes) then return fallback('incomplete or non-PNG response') end
    local saved, result = pcall(g_resources.writeFileContents, path, bytes)
    if not saved or result == false or not fileExists(path) then
      return fallback('could not cache PNG')
    end
    if not apply(path) then fallback('could not display cached PNG') end
  end)
  if not ok then fallback(err) end
end

local function decorateWindow(retry)
  local http = (modules.corelib and modules.corelib.HTTP) or HTTP
  if not http then return print('[Script Manager] HTTP unavailable for images') end
  for _, name in ipairs(artFiles) do
    if artwork[name] ~= true or retry then loadArtwork(http, name, retry) end
  end
end

local rows, navigation = {}, {}
local selected = 'all'
local busy = false
local failure, refreshNotice
local requestNumber = 0

local function sortedKeys(data)
  local keys = {}
  for key in pairs(data) do table.insert(keys, key) end
  table.sort(keys)
  return keys
end

local function render()
  local query = window.searchBar:getText():lower()
  local enabled, shown = 0, 0
  local counts = {all = #rows}
  for _, row in ipairs(rows) do
    local item, card = row.item, row.card
    local active = item.enabled
    if active then enabled = enabled + 1 end
    counts[row.group] = (counts[row.group] or 0) + 1
    card.stripe:setBackgroundColor(active and '#59e2bc' or '#886244')
    card.actionButton:setText(active and 'Disable' or 'Enable')
    card.actionButton:setBackgroundColor(active and '#286353' or '#844431')
    card.textToSet:setColor(active and '#72edca' or '#fff6e7')
    local match = selected == 'all' or selected == row.group or (selected == 'enabled' and active)
    if match and row.search:find(query, 1, true) then
      card:show()
      shown = shown + 1
    else
      card:hide()
    end
  end
  counts.enabled = enabled
  for key, nav in pairs(navigation) do
    local current = selected == key
    nav.button.marker:setVisible(current)
    nav.button.captionLabel:setColor(current and '#ffda94' or '#e4dbcf')
    nav.button.totalLabel:setText(tostring(counts[key] or 0))
    nav.button.totalLabel:setColor(current and '#ffda94' or '#c4b5a2')
    if current then window.heading:setText(nav.title .. '   /   ' .. shown .. ' shown') end
  end
  window.countLabel:setText(enabled .. ' of ' .. #rows .. ' enabled')
  window.countLabel:setTooltip('Character: ' .. characterName)
  window.empty:setVisible(shown == 0 and not busy and not (failure and #rows == 0))
  window.feedback:setColor((failure or profileError) and '#ffac97' or '#e3cdb3')
  window.feedback:setText(failure or profileError or (busy and 'Refreshing catalog...' or
    refreshNotice or 'Profile: ' .. characterName))
end

local function addView(key, title)
  local button = g_ui.loadUIFromString(viewButtonUI, window.buttonPanel)
  button.captionLabel:setText(title)
  navigation[key] = {button = button, title = title}
  button.onClick = function()
    selected = key
    render()
    window.scriptListScrollBar:setValue(0)
  end
end

-- A child overlay follows the manager when it is hidden or moved.
local editor = g_ui.loadUIFromString([[
UIWidget
  anchors.fill: parent
  background-color: #090707dd
  focusable: true
  visible: false

  Panel
    id: sheet
    anchors.centerIn: parent
    size: 448 360
    padding: 26
    background-color: #141110
    border-width: 1
    border-color: #675947

]] .. frameUI("  ", 0, 360, 240, "0.20") .. [[
    Label
      id: titleLabel
      height: 20
      margin-top: 20
      anchors.top: parent.top
      anchors.left: parent.left
      anchors.right: parent.right
      color: #ffda94
      text-align: center

    Label
      id: hint
      anchors.top: titleLabel.bottom
      anchors.left: parent.left
      anchors.right: parent.right
      height: 20
      font: cipsoftFont
      color: #d3bda5
      text: Leave the tab blank to use Main.
      text-align: center

    Panel
      id: fields
      anchors.top: hint.bottom
      margin-top: 10
      anchors.left: parent.left
      anchors.right: parent.right
      height: 144
      layout:
        type: verticalBox

    Label
      id: message
      anchors.top: fields.bottom
      anchors.left: parent.left
      anchors.right: parent.right
      height: 28
      font: cipsoftFont
      color: #ffac97
      text-align: left
      text-wrap: true

    Button
      id: defaults
      anchors.bottom: parent.bottom
      margin-bottom: 12
      anchors.left: parent.left
      size: 86 26
      text: Defaults

    Button
      id: saveButton
      anchors.bottom: parent.bottom
      margin-bottom: 12
      anchors.right: parent.right
      size: 86 26
      color: #72edca
      text: Save

    Button
      id: cancelButton
      anchors.bottom: parent.bottom
      margin-bottom: 12
      anchors.right: saveButton.left
      margin-right: 6
      size: 80 26
      text: Cancel
]], window)
table.insert(artTargets, editor.sheet)
-- Local settings overlay; the selector itself is instant so Off is always reachable.
local effectMenu=g_ui.loadUIFromString([[
UIWidget
  id: dmEffectsMenu
  anchors.fill: parent
  background-color: #090707dd
  focusable: true
  visible: false

  Panel
    id: sheet
    anchors.centerIn: parent
    size: 430 415
    padding: 18
    background-color: #171210
    border-width: 1
    border-color: #675947

    Label
      id: titleLabel
      anchors.top: parent.top
      anchors.left: parent.left
      anchors.right: parent.right
      height: 22
      text-align: center
      color: #ffda94
      text: UI Effects

    Label
      id: statusLabel
      anchors.top: titleLabel.bottom
      anchors.left: parent.left
      anchors.right: parent.right
      height: 18
      color: #c5b19e
      text-align: center

    Panel
      id: choices
      anchors.top: statusLabel.bottom
      anchors.left: parent.left
      anchors.right: parent.right
      margin-top: 8
      height: 252
      layout:
        type: verticalBox

    Label
      id: speedLabel
      anchors.top: choices.bottom
      margin-top: 8
      anchors.left: parent.left
      size: 145 26
      color: #f5ce99
      text: Animation speed

    Button
      id: speedButton
      anchors.top: speedLabel.top
      anchors.right: parent.right
      size: 130 26
      color: #72edca

    Button
      id: previewButton
      anchors.bottom: parent.bottom
      anchors.left: parent.left
      size: 112 28
      text: Preview

    Button
      id: doneButton
      anchors.bottom: parent.bottom
      anchors.right: parent.right
      size: 90 28
      text: Done
]],window)
local effectChoices={
  {'off','Off','Instant opening and closing'},
  {'ash','Ash','Wind-blown dust and glowing embers'},
  {'ember','Ember','Rising sparks and burning fragments'},
  {'frost','Frost Shatter','Icy shards burst outward'},
  {'void','Void Collapse','Violet fragments spiral into the center'},
  {'glitch','Glitch Fragmentation','Neon strips break apart in digital steps'}
}
local effectRows={}
local effectRowUI=[[
Button
  height: 39
  margin-bottom: 3
  background-color: #2a211d

  Label
    id: nameLabel
    phantom: true
    anchors.left: parent.left
    anchors.top: parent.top
    margin-left: 9
    margin-top: 3
    height: 16
    color: #f7e8d2

  Label
    id: detailLabel
    phantom: true
    anchors.left: nameLabel.left
    anchors.top: nameLabel.bottom
    anchors.right: indicator.left
    margin-right: 5
    height: 15
    font: cipsoftFont
    color: #bcab98

  Label
    id: indicator
    phantom: true
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    margin-right: 10
    size: 48 16
    text-align: right
    color: #72edca
]]
local function refreshEffectMenu(message)
  local caption='Off'
  for _,choice in ipairs(effectChoices) do
    local key=choice[1]
    local row=effectRows[key]
    local selected=key==effectMode
    if selected then caption=choice[2] end
    row:setBackgroundColor(selected and '#315348' or '#2a211d')
    row.nameLabel:setColor(selected and '#a3f4dc' or '#f7e8d2')
    row.indicator:setText(selected and 'Active' or '')
  end
  effectMenu.sheet.statusLabel:setText(message or ('Profile: '..characterName))
  effectMenu.sheet.speedButton:setText(effectSpeed=='fast' and 'Fast' or (effectSpeed=='slow' and 'Slow' or 'Normal'))
  effectMenu.sheet.speedButton:setEnabled(effectMode~='off')
  effectMenu.sheet.previewButton:setEnabled(effectMode~='off')
  window.effectsButton:setTooltip('UI Effects: '..caption)
end
local function chooseEffect(mode,speed)
  if not profileReady or not isCurrentCharacter() then return end
  local oldMode,oldSpeed=effectMode,effectSpeed
  -- Finish an active animation before changing its preset or turning it off.
  effects.stop()
  effectMode,effectSpeed=mode,speed
  if not script_bot.saveScripts() then
    effectMode,effectSpeed=oldMode,oldSpeed
    refreshEffectMenu('Could not save your effect preference.')
    return
  end
  effects.prepareAsh()
  refreshEffectMenu()
end
for _,choice in ipairs(effectChoices) do
  local mode=choice[1]
  local row=g_ui.loadUIFromString(effectRowUI,effectMenu.sheet.choices)
  row.nameLabel:setText(choice[2]); row.detailLabel:setText(choice[3])
  row.onClick=function() chooseEffect(mode,effectSpeed) end
  effectRows[mode]=row
end
effectMenu.sheet.speedButton.onClick=function()
  local speeds={normal='slow',slow='fast',fast='normal'}
  chooseEffect(effectMode,speeds[effectSpeed] or 'normal')
end
effectMenu.sheet.previewButton.onClick=function() effects.preview(effectMenu.sheet) end
local function closeEffectMenu()
  effects.stop()
  effectMenu:hide()
end
effectMenu.sheet.doneButton.onClick=closeEffectMenu
window.effectsButton.onClick=function()
  if not isCurrentCharacter() then return end
  if effectMenu:isVisible() then closeEffectMenu(); return end
  effects.stop()
  editor:hide()
  refreshEffectMenu()
  effectMenu:show(); effectMenu:raise(); effectMenu:focus()
end


local fieldUI = [[
Panel
  height: 28
  margin-bottom: 8

  Label
    id: fieldLabel
    anchors.left: parent.left
    anchors.verticalCenter: parent.verticalCenter
    size: 156 20
    text-align: left
    color: #f5ce99

  TextEdit
    id: valueEdit
    anchors.left: fieldLabel.right
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    height: 25
    color: #fff6e7
    background-color: #241b18
]]

local function openSettings(name, url)
  if not isCurrentCharacter() or not profileReady then return end
  local key = scriptKey(url)
  local options = optionsFor(key)
  local sheet = editor.sheet
  local inputs = {}
  sheet.titleLabel:setText(name .. '   /   Settings')
  sheet.fields:destroyChildren()
  sheet.message:setText('')
  local function addField(spec)
    local row = g_ui.loadUIFromString(fieldUI, sheet.fields)
    row.fieldLabel:setText(spec[2])
    row.valueEdit:setText(tostring(options[spec[1]] or spec[3]))
    if spec[4] then row.valueEdit:setTooltip(spec[4] .. ' - ' .. spec[5]) end
    table.insert(inputs, {spec = spec, edit = row.valueEdit})
  end
  if key ~= 'markmwonposition' then addField({'tab', 'Tab name', ''}) end
  for _, spec in ipairs(fields[key] or {}) do addField(spec) end
  -- Each row uses 28 pixels plus an 8-pixel gap.
  local extraHeight = math.max(0, #inputs - 4) * 36
  sheet:setHeight(360 + extraHeight)
  sheet.fields:setHeight(144 + extraHeight)
  local hasTimer = fields[key] and fields[key][1][1] == 'speed'
  sheet.hint:setText(key == 'markmwonposition' and 'Hotkey only. This script has no tab controls.' or
    (hasTimer and 'Blank tab uses Main. Minimum interval is 50 ms.' or
      'Event driven. Leave the tab blank to use Main.'))
  sheet.defaults.onClick = function()
    for _, input in ipairs(inputs) do input.edit:setText(tostring(input.spec[3])) end
    sheet.message:setText('Save to restore defaults.')
  end
  sheet.cancelButton.onClick = function() effects.hide(editor) end
  sheet.saveButton.onClick = function()
    if not isCurrentCharacter() or not profileReady then return end
    local changes = {}
    for _, input in ipairs(inputs) do
      local spec = input.spec
      local value = input.edit:getText():match('^%s*(.-)%s*$')
      if spec[4] then
        value = tonumber(value)
        if not validSetting(spec, value) then
          sheet.message:setText(spec[2] .. ' must be a whole number from ' .. spec[4] .. ' to ' .. spec[5] .. '.')
          return
        end
      elseif not validSetting(spec, value) then
        sheet.message:setText('Check ' .. spec[2] .. ' (maximum 32 characters).')
        return
      end
      if value ~= spec[3] then changes[spec[1]] = value end
    end
    -- Keep the same table for callbacks already running in the client.
    preferences[key] = changes
    local saved = script_bot.saveScripts()
    preferences[key] = options
    if not saved then
      sheet.message:setText('Could not save settings. Try again.')
      return
    end
    for _, input in ipairs(inputs) do
      local field = input.spec[1]
      options[field] = changes[field]
    end
    local applied = pcall(applySettings, key)
    effects.hide(editor)
    refreshNotice = applied and (name .. ' settings saved.') or 'Settings saved. Reload vBot to apply.'
    render()
  end
  effects.show(editor)
  editor:raise()
  editor:focus()
end

local function addCard(category, name, item)
  local card = g_ui.loadUIFromString(script_add, window.scriptList)
  local author = item.author or 'Unknown'
  local description = item.description or ''
  card.textToSet:setText(name)
  local groupTitle = category == 'PartyStuff' and 'Party' or category
  card.authorLabel:setText(groupTitle .. '   /   ' .. author)
  -- Reserve a second line for longer descriptions beside the action button.
  if #description > 60 then
    card:setHeight(80)
    card.summary:setHeight(32)
  end
  card.summary:setText(description)
  card:setTooltip(name .. '\n' .. description)
  table.insert(rows, {card = card, item = item, group = 'category:' .. category,
    search = table.concat({name, category, author, description}, ' '):lower()})
  card.settingsButton.onClick = function() openSettings(name, item.url) end
  card.actionButton.onClick = function()
    if not isCurrentCharacter() or not profileReady then return end
    local key = scriptKey(item.url)
    local previous = enabledByKey[key]
    enabledByKey[key] = not previous or nil
    if not script_bot.saveScripts() then
      enabledByKey[key] = previous
      refreshNotice = 'Could not save character profile. Selection unchanged.'
      render()
      return
    end
    applyProfileToCatalog()
    if enabledByKey[key] then
      script_bot.loadRemoteScript(item.url)
    else
      script_bot.unloadScript(item.url)
    end
    refreshNotice = 'Profile: ' .. characterName
    render()
  end
end

function script_bot.onLoading(previous)
  if not isCurrentCharacter() then return end
  editor:hide()
  script_bot.readFileContents()
  applyProfileToCatalog()
  window.scriptList:destroyChildren()
  window.buttonPanel:destroyChildren()
  rows, navigation = {}, {}
  addView('all', 'All scripts')
  addView('enabled', 'Enabled')
  local added, existing = {}, {}
  for _, category in ipairs(sortedKeys(script_manager._cache)) do
    addView('category:' .. category, category == 'PartyStuff' and 'Party' or category)
    local items = script_manager._cache[category]
    for _, name in ipairs(sortedKeys(items)) do
      local isNew = previous and not (previous[category] and previous[category][name])
      table.insert(isNew and added or existing, {category, name, items[name]})
    end
  end
  for _, group in ipairs({added, existing}) do
    for _, entry in ipairs(group) do addCard(entry[1], entry[2], entry[3]) end
  end
  if previous then
    selected = 'all'
    window.searchBar:setText('')
    refreshNotice = 'GitHub: ' .. #rows .. ' scripts loaded. ' .. #added .. ' new.'
    window.scriptListScrollBar:setValue(0)
  end
  if not navigation[selected] then selected = 'all' end
  render()
  script_bot.reloadEnabledScripts(previous)
end

function script_bot.fetchFromGithub(manual)
  if not isCurrentCharacter() or busy then return end
  if not modules.corelib or not modules.corelib.HTTP then
    failure = 'HTTP unavailable. Try Refresh again later.'
    render()
    return
  end
  busy, failure = true, nil
  window.refreshButton:setEnabled(false)
  render()
  -- Give each catalog request a distinct cache key, including on startup.
  requestNumber = requestNumber + 1
  local url = webhook .. '?refresh=' .. tostring(now) .. '-' .. requestNumber .. '-' .. math.random(100000, 999999)
  modules.corelib.HTTP.get(url, function(data, err)
    if not isCurrentCharacter() then return end
    busy = false
    window.refreshButton:setEnabled(true)
    local ok, result = pcall(json.decode, data or '')
    if (err and err ~= '') or not ok or type(result) ~= 'table' or type(result._cache) ~= 'table' then
      failure = 'Could not refresh the catalog. Try Refresh again.'
      render()
      return
    end
    local previous = manual and script_manager._cache or nil
    script_manager._cache = result._cache
    script_manager.actualVersion = result.actualVersion or actualVersion
    script_bot.onLoading(previous)
  end)
end

window.searchBar.onTextChange = function()
  render()
  window.scriptListScrollBar:setValue(0)
end
window.clearSearch.onClick = function() window.searchBar:setText('') end
local function closeManager()
  effects.stop()
  editor:hide()
  effectMenu:hide()
  effects.hide(window)
end
window.closeButton.onClick = function() closeManager() end
window.onEscape = function()
  if effectMenu:isVisible() then closeEffectMenu()
  elseif effects.isOpen(editor) then effects.hide(editor)
  else closeManager() end
  return true
end
window.onDestroy = function() effects.stop() end
window.refreshButton.onClick = function()
  script_bot.fetchFromGithub(true)
  decorateWindow(true)
end
script_bot.buttonWidget.onClick = function()
  if not isCurrentCharacter() then return end
  if effects.isOpen(window) then
    closeManager()
  else
    effects.show(window)
    window:raise()
    window:focus()
    script_bot.reloadEnabledScripts()
  end
end

if not fileExists(script_path) then
  g_resources.makeDir(script_path)
end

script_bot.readFileContents()
refreshEffectMenu()
effects.prepareAsh()
script_bot.fetchFromGithub()
decorateWindow()
