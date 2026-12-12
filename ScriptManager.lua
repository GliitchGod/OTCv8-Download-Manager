setDefaultTab('main')
script_bot = {}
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

function script_bot.saveScripts()
  local enabledScripts = {
    actualVersion = script_manager.actualVersion,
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
  
  local res = json.encode(enabledScripts, 4)
  local status, err = pcall(function()
    g_resources.writeFileContents(script_path_json, res)
  end)
  
  if not status then
    print("Error saving file:", err)
  end
end

function script_bot.readFileContents()
    if fileExists(script_path_json) then
        local content = readFileContents(script_path_json)
        local status, result = pcall(json.decode, content)
        if status then
      for categoryName, categoryList in pairs(result._cache or {}) do
        if script_manager._cache[categoryName] then
          for scriptName, scriptData in pairs(categoryList) do
            if script_manager._cache[categoryName][scriptName] then
              script_manager._cache[categoryName][scriptName].enabled = scriptData.enabled
            end
          end
        end
      end
    else
      print("Error decoding JSON:", result)
    end
  else
        script_bot.saveScripts()
  end
end

function script_bot.loadRemoteScript(url)
  if not modules.corelib or not modules.corelib.HTTP then return end
  
  if not script_bot.loadedScripts then script_bot.loadedScripts = {} end
  if script_bot.loadedScripts[url] then return end

  modules.corelib.HTTP.get(url, function(script)
    if script and script ~= "" then
      local status, err = pcall(function()
        assert(loadstring(script))()
      end)
      if not status then
        print("Error loading script:", err)
      else
        script_bot.loadedScripts[url] = script
        local cleanName = url:match("([^/]+)$"):gsub("%.lua$", "")
        script_bot[cleanName .. "_enabled"] = true
      end
    end
  end)
end

function script_bot.unloadScript(url)
  local cleanName = (url:match("([^/]+)$") or "unknown"):gsub("%.lua$", "")
  
  script_bot[cleanName .. "_enabled"] = false
  
  if script_bot.loadedScripts then 
    script_bot.loadedScripts[url] = nil 
  end
  
  if script_bot[cleanName .. "_stop"] then
    pcall(function()
      script_bot[cleanName .. "_stop"]()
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

function script_bot.reloadEnabledScripts()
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
script_bot.buttonWidget:setColor('#c8a9ff')
script_bot.buttonWidget:setTooltip('Browse community scripts')

local script_add = [[
UIWidget
  height: 66
  margin-bottom: 5
  background-color: #211e30
  $hover:
    background-color: #302944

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
    font: cipsoftFont
    height: 16
    anchors.left: parent.left
    anchors.top: parent.top
    margin-left: 13
    margin-top: 6
    anchors.right: actionButton.left
    color: #f6f3ff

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
    color: #c1a6f9

  Label
    id: summary
    phantom: true
    font: cipsoftFont
    height: 16
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    margin-left: 13
    margin-right: 8
    margin-bottom: 6
    color: #bcb8cf

  Button
    id: actionButton
    text: Enable
    height: 26
    color: #f3edff
    background-color: #675092
    anchors.right: parent.right
    anchors.top: parent.top
    margin-right: 9
    margin-top: 8
    width: 82

]]

local widgetUI = [[
MainWindow
  text: Community Scripts
  size: 716 568
  color: #eee8ff
  background-color: #14121f

  UIWidget
    id: ornamentTopFill
    phantom: true
    anchors.top: parent.top
    anchors.left: parent.left
    anchors.right: parent.right
    margin-left: 81
    margin-right: 81
    height: 63

  UIWidget
    id: ornamentCenter
    phantom: true
    anchors.top: parent.top
    anchors.horizontalCenter: parent.horizontalCenter
    size: 107 63

  UIWidget
    id: ornamentCornerBottomLeft
    phantom: true
    anchors.bottom: parent.bottom
    anchors.left: parent.left
    size: 135 33

  UIWidget
    id: ornamentCornerBottomRight
    phantom: true
    anchors.bottom: parent.bottom
    anchors.right: parent.right
    size: 135 33

  UIWidget
    id: ornamentCornerTopLeft
    phantom: true
    anchors.top: parent.top
    anchors.left: parent.left
    size: 81 63

  UIWidget
    id: ornamentCornerTopRight
    phantom: true
    anchors.top: parent.top
    anchors.right: parent.right
    size: 81 63

  Panel
    id: buttonPanel
    margin-left: 29
    margin-top: 37
    margin-bottom: 36
    anchors.left: parent.left
    anchors.top: parent.top
    anchors.bottom: parent.bottom
    width: 145
    background-color: #1c192a
    layout:
      type: verticalBox

  Button
    id: refreshButton
    margin-top: 37
    margin-right: 29
    text: Refresh
    height: 26
    color: #f3edff
    background-color: #675092
    anchors.top: parent.top
    anchors.right: parent.right
    width: 78

  Button
    id: clearSearch
    margin-top: 37
    text: Clear
    height: 26
    color: #f3edff
    background-color: #675092
    anchors.top: parent.top
    anchors.right: refreshButton.left
    margin-right: 6
    width: 56

  TextEdit
    id: searchBar
    margin-top: 37
    anchors.top: parent.top
    anchors.left: buttonPanel.right
    margin-left: 10
    anchors.right: clearSearch.left
    margin-right: 6
    height: 26
    background-color: #262237
    color: #ffffff

  Label
    id: heading
    phantom: true
    font: cipsoftFont
    height: 16
    anchors.left: searchBar.left
    anchors.top: searchBar.bottom
    margin-top: 11
    color: #c7acff
    text: All scripts

  Label
    id: countLabel
    margin-right: 29
    phantom: true
    font: cipsoftFont
    height: 16
    anchors.right: parent.right
    anchors.top: heading.top
    color: #65dec0
    text: 0 enabled

  Button
    id: closeButton
    margin-bottom: 36
    margin-right: 29
    text: Close
    height: 26
    color: #f3edff
    background-color: #675092
    anchors.bottom: parent.bottom
    anchors.right: parent.right
    width: 78

  Label
    id: feedback
    phantom: true
    font: cipsoftFont
    height: 16
    anchors.left: searchBar.left
    anchors.right: closeButton.left
    anchors.verticalCenter: closeButton.verticalCenter
    color: #c2bcd6
    text: Loading catalog...

  VerticalScrollBar
    id: scriptListScrollBar
    margin-right: 29
    anchors.right: parent.right
    anchors.top: heading.bottom
    margin-top: 8
    anchors.bottom: closeButton.top
    margin-bottom: 9
    step: 35
    pixels-scroll: true

  ScrollablePanel
    id: scriptList
    anchors.left: searchBar.left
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
    color: #ccc4df
    text: No matching scripts
    visible: false

]]

local window = g_ui.loadUIFromString(widgetUI, g_ui.getRootWidget())
if not window then return end
script_bot.widget = window
window:hide()
-- Optional artwork uses the client's image cache independently of the catalog.
local ornamentBase = 'https://raw.githubusercontent.com/' .. githubRepo .. '/main/ornaments/'
local function loadOrnament(http, name)
  local function applyImage(path, err)
    if err or not path or window:isDestroyed() then return end
    window[name]:setImageSource(path)
  end
  pcall(http.downloadImage, ornamentBase .. name .. '.png', applyImage)
end

local function decorateWindow()
  local http = modules.corelib and modules.corelib.HTTP
  if not http or not http.downloadImage then return end
  for _, name in ipairs({
    'ornamentTopFill', 'ornamentCenter',
    'ornamentCornerTopLeft', 'ornamentCornerTopRight',
    'ornamentCornerBottomLeft', 'ornamentCornerBottomRight'
  }) do
    loadOrnament(http, name)
  end
end

local rows, navigation = {}, {}
local selected = 'all'
local busy = false
local failure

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
    card.stripe:setBackgroundColor(active and '#59e2bc' or '#62557e')
    card.actionButton:setText(active and 'Disable' or 'Enable')
    card.actionButton:setBackgroundColor(active and '#286353' or '#7353ac')
    card.textToSet:setColor(active and '#72edca' or '#f6f3ff')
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
    nav.button:setText(nav.title .. '  (' .. (counts[key] or 0) .. ')')
    nav.button:setBackgroundColor(selected == key and '#8054c4' or '#302940')
    if selected == key then window.heading:setText(nav.title .. '   /   ' .. shown .. ' shown') end
  end
  window.countLabel:setText(enabled .. ' of ' .. #rows .. ' enabled')
  window.empty:setVisible(shown == 0 and not busy and not (failure and #rows == 0))
  window.feedback:setColor(failure and '#ffac97' or '#c2bcd6')
  window.feedback:setText(failure or (busy and 'Refreshing catalog...' or
    'Search by name, author, category or description'))
end

local function addView(key, title)
  local button = g_ui.createWidget('Button', window.buttonPanel)
  button:setHeight(32)
  button:setMarginBottom(4)
  button:setColor('#f2ebff')
  navigation[key] = {button = button, title = title}
  button.onClick = function()
    selected = key
    render()
    window.scriptListScrollBar:setValue(0)
  end
end

local function addCard(category, name, item)
  local card = g_ui.loadUIFromString(script_add, window.scriptList)
  local author = item.author or 'Unknown'
  local description = item.description or ''
  card.textToSet:setText(name)
  card.authorLabel:setText(category .. '   /   by ' .. author)
  card.summary:setText(description)
  card:setTooltip(name .. '\n' .. description .. '\n' .. item.url)
  table.insert(rows, {card = card, item = item, group = 'category:' .. category,
    search = table.concat({name, category, author, description}, ' '):lower()})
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

function script_bot.onLoading()
  script_bot.readFileContents()
  window.scriptList:destroyChildren()
  window.buttonPanel:destroyChildren()
  rows, navigation = {}, {}
  addView('all', 'All scripts')
  addView('enabled', 'Enabled')
  for _, category in ipairs(sortedKeys(script_manager._cache)) do
    addView('category:' .. category, category)
    local items = script_manager._cache[category]
    for _, name in ipairs(sortedKeys(items)) do
      addCard(category, name, items[name])
    end
  end
  if not navigation[selected] then selected = 'all' end
  window:setText('Community Scripts  /  v' .. tostring(script_manager.actualVersion))
  render()
  script_bot.reloadEnabledScripts()
end

function script_bot.fetchFromGithub()
  if busy then return end
  if not modules.corelib or not modules.corelib.HTTP then
    failure = 'HTTP unavailable. Try Refresh again later.'
    render()
    return
  end
  busy, failure = true, nil
  window.refreshButton:setEnabled(false)
  render()
  modules.corelib.HTTP.get(webhook, function(data, err)
    busy = false
    window.refreshButton:setEnabled(true)
    local ok, result = pcall(json.decode, data or '')
    if err or not ok or type(result) ~= 'table' or type(result._cache) ~= 'table' then
      failure = 'Could not refresh the catalog. Try Refresh again.'
      render()
      return
    end
    script_manager._cache = result._cache
    script_manager.actualVersion = result.actualVersion or actualVersion
    script_bot.onLoading()
  end)
end

window.searchBar.onTextChange = function()
  render()
  window.scriptListScrollBar:setValue(0)
end
window.clearSearch.onClick = function() window.searchBar:setText('') end
window.closeButton.onClick = function() window:hide() end
window.onEscape = window.closeButton.onClick
window.refreshButton.onClick = script_bot.fetchFromGithub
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
