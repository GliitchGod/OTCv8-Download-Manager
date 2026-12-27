if script_bot and script_bot.autoexplorerv2_stop then
  script_bot.autoexplorerv2_stop()
end
script_bot = {}
local managerInstance = script_bot
script_path = '/scripts_storage/'
script_path_json = script_path .. player:getName() .. '.json'

local githubRepo = "GliitchGod/OTCv8-Download-Manager"
local githubFile = "scripts.json"
local webhook = "https://raw.githubusercontent.com/" .. githubRepo .. "/main/" .. githubFile

local actualVersion = 1.0
local script_manager = { actualVersion = 1.0, _cache = {} }

g_resources = g_resources
fileExists = g_resources.fileExists
readFileContents = g_resources.readFileContents
listDirectoryFiles = g_resources.listDirectoryFiles

-- Keep preferences separate from the enabled catalog, including disabled scripts.
local preferences, running = {}, {}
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
  local state = {timers = {}}
  -- Only intercept this chunk's macro calls. Keep status and maintenance timers intact.
  local count = 0
  local function register(ms, ...)
    count = count + 1
    local timer = macro(ms, ...)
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
  local chunk = assert(loadstring("local macro, downloadOptions = ...\n" .. source))
  -- Resume scripts that retain their own controls and timers on disable.
  local resume = script_bot[key .. "_resume"]
  if running[key] and type(resume) == "function" then
    resume()
    applySettings(key)
    return
  end
  local previousPanel = panel
  local group = assert(g_ui.loadUIFromString(scriptPanelUI, scriptTab(options)))
  group.botWidget = true
  panel = group
  local ok, err = pcall(chunk, register, options)
  panel = previousPanel
  if not ok or #group:getChildren() == 0 then
    group:destroy()
    assert(ok, err)
  else
    state.group = group
  end
  running[key] = state
end

function script_bot.saveScripts()
  local enabledScripts = {
    actualVersion = script_manager.actualVersion,
    preferences = preferences,
    _cache = {}
  }
  
  for categoryName, categoryList in pairs(script_manager._cache) do
    local hasEnabled = false
    local enabledCategory = {}
    
    for scriptName, scriptData in pairs(categoryList) do
      if scriptData.enabled then
        enabledCategory[scriptName] = scriptData
        hasEnabled = true
      end
    end
    
    if hasEnabled then
      enabledScripts._cache[categoryName] = enabledCategory
    end
  end
  
  local status, err = pcall(function()
    local res = json.encode(enabledScripts, 4)
    assert(g_resources.writeFileContents(script_path_json, res) ~= false, "Write failed")
  end)
  
  if not status then
    print("Error saving file:", err)
  end
  return status
end

local function validSetting(spec, value)
  if spec[4] then
    return type(value) == 'number' and value % 1 == 0 and value >= spec[4] and value <= spec[5]
  end
  return type(value) == 'string' and (value ~= '' or spec[1] == 'tab')
    and not value:find('%c') and #value <= 32
end

function script_bot.readFileContents()
  if not fileExists(script_path_json) then return script_bot.saveScripts() end
  local ok, result = pcall(json.decode, readFileContents(script_path_json))
  if not ok or type(result) ~= 'table' then
    print("Error decoding JSON:", result)
    return
  end
  if type(result.preferences) == 'table' then
    for key, values in pairs(result.preferences) do
      if type(values) == 'table' and not preferences[key] then
        local options = optionsFor(key)
        if validSetting({'tab'}, values.tab) and values.tab ~= '' then options.tab = values.tab end
        for _, spec in ipairs(fields[key] or {}) do
          local value = values[spec[1]]
          if validSetting(spec, value) then options[spec[1]] = value end
        end
      end
    end
  end
  for categoryName, categoryList in pairs(result._cache or {}) do
    local category = script_manager._cache[categoryName]
    if category then
      for scriptName, scriptData in pairs(categoryList) do
        if category[scriptName] then category[scriptName].enabled = scriptData.enabled end
      end
    end
  end
end

-- Fall back to the known good revision only when a cache returns the
-- old Explorer that calls next(), which is unavailable in Evolisca.
local explorerFallback = "https://raw.githubusercontent.com/" .. githubRepo ..
  "/067cb3f61554d6de5e1eca3d994b9b8f7493d300/autoexplorerv2.lua"
local pendingLoads = {}
function script_bot.loadRemoteScript(url)
  if script_bot ~= managerInstance then return end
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
    if script_bot ~= managerInstance or pendingLoads[url] ~= request then return end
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
  local cleanName = (url:match("([^/]+)$") or "unknown"):gsub("%.lua$", "")
  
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
  -- Auto Explorer owns a stop hook, so Refresh can retire its old timers
  -- even when the catalog has changed the script URL.
  if previous then
    for _, categoryList in pairs(previous) do
      for _, item in pairs(categoryList) do
        if item.enabled and item.url:match("/autoexplorerv2%.lua$") then
          script_bot.unloadScript(item.url)
        end
      end
    end
  end
  for _, categoryList in pairs(script_manager._cache) do
    for _, scriptData in pairs(categoryList) do
      if scriptData.enabled then
        script_bot.loadRemoteScript(scriptData.url)
      end
    end
  end
end

UI.Separator()
script_bot.buttonWidget = UI.Button('Script Manager')
script_bot.buttonWidget:setColor('#efbc78')
script_bot.buttonWidget:setTooltip('Browse community scripts')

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
  window.empty:setVisible(shown == 0 and not busy and not (failure and #rows == 0))
  window.feedback:setColor(failure and '#ffac97' or '#e3cdb3')
  window.feedback:setText(failure or (busy and 'Refreshing catalog...' or
    refreshNotice or 'Search by name, author, category or description'))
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
  sheet.cancelButton.onClick = function() editor:hide() end
  sheet.saveButton.onClick = function()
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
    editor:hide()
    refreshNotice = applied and (name .. ' settings saved.') or 'Settings saved. Reload vBot to apply.'
    render()
  end
  editor:show()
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
    item.enabled = not item.enabled
    if item.enabled then
      script_bot.loadRemoteScript(item.url)
    else
      script_bot.unloadScript(item.url)
    end
    script_bot.saveScripts()
    render()
  end
end

function script_bot.onLoading(previous)
  editor:hide()
  script_bot.readFileContents()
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
  if busy then return end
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
    if script_bot ~= managerInstance then return end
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
window.closeButton.onClick = function() window:hide() end
window.onEscape = function()
  if editor:isVisible() then editor:hide() else window:hide() end
end
window.refreshButton.onClick = function()
  script_bot.fetchFromGithub(true)
  decorateWindow(true)
end
script_bot.buttonWidget.onClick = function()
  if window:isVisible() then
    window:hide()
  else
    window:show()
    window:raise()
    window:focus()
    script_bot.reloadEnabledScripts()
  end
end

if not fileExists(script_path) then
  g_resources.makeDir(script_path)
end

script_bot.fetchFromGithub()
decorateWindow()
