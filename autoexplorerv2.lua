-- Auto Explorer V2 by Kratos
setDefaultTab("main")

if script_bot and script_bot.autoexplorerv2_stop then
  script_bot.autoexplorerv2_stop()
end

local directory = "/scripts_storage/autoexplorerv2/"
local path = directory .. player:getName() .. ".json"
local config = type(storage.autoExplore) == "table" and storage.autoExplore or {}
local readable, saved = pcall(function()
  if g_resources.fileExists(path) then
    local data = json.decode(g_resources.readFileContents(path))
    assert(type(data) == "table", "invalid settings")
    return data
  end
end)
if not readable then
  print("[Auto Explorer] Could not read " .. path .. ". Keeping the original file untouched.")
elseif saved then
  config = saved
end

local limits = {
  speed = {50, 3000, 350}, range = {3, 30, 14},
  ignoreRadius = {1, 15, 4}, lureCount = {0, 30, 3}
}
local function validated(value, bounds)
  local n = tonumber(value)
  if n and n >= bounds[1] and n <= bounds[2] and n == math.floor(n) then return n end
end
for key, bounds in pairs(limits) do
  config[key] = validated(config[key], bounds) or bounds[3]
end
for key, default in pairs({
  enabled = false, momentum = true, frontierMode = true, avoidPz = true,
  showHeatmap = false, ignoreNonPathable = false
}) do
  if type(config[key]) ~= "boolean" then config[key] = default end
end
if type(config.avoidItems) ~= "table" then
  local legacy = tonumber(config.avoidId)
  config.avoidItems = {legacy and legacy > 0 and legacy or 1387}
end
if type(config.blockedTiles) ~= "table" then config.blockedTiles = {} end
if type(config.houses) ~= "table" then config.houses = {} end
storage.autoExplore = config

local active = true
local function saveSettings()
  if not active or not readable then return end
  local ok, err = pcall(function()
    if not g_resources.fileExists(directory) then
      g_resources.makeDir("/scripts_storage/")
      g_resources.makeDir(directory)
    end
    local bytes = json.encode(config, 2)
    assert(g_resources.writeFileContents(path, bytes) ~= false, "write failed")
  end)
  if not ok then print("[Auto Explorer] Cannot save " .. path .. " " .. tostring(err)) end
end
if not saved then saveSettings() end

local timers = {}
local function every(interval, callback)
  local timer = macro(interval, function()
    if active then callback() end
  end)
  if timer then table.insert(timers, timer) end
end

-- State and Memory
local visitedTiles = {}
local uninvitedHouseTiles = config.houses
local awkEffectPositions = {}
local pathFailCounts = {}
local blockedScanTries = {}
local datNonPathableCache = {}
local avoidItemLookup = {}
local currentTarget = nil
local lastPos = nil
local lastPosTime = 0
local lastMoveVector = nil
local stuckStreak = 0
local currentStatus = "Idle"
local currentFloor = nil
local lastMarkedPos = nil
local heatmapWasOn = false

for _, id in ipairs(config.avoidItems) do
  avoidItemLookup[id] = true
end

local hardBlacklistIds = {
  [1387] = true, [4380] = true, [6264] = true, [17125] = true, [17130] = true, [17695] = true, [3508] = true,
  [17100] = true, [1922] = true, [8682] = true, [1925] = true, [8683] = true, [1930] = true, [1931] = true,
  [3699] = true, [3681] = true, [4602] = true, [4600] = true, [4601] = true, [4599] = true, [4598] = true, [4597] = true
}

local function getTimeMs()
  if type(now) == "number" then return now end
  return math.floor(os.clock() * 1000)
end

local function copyPosition(p)
  return {x = p.x, y = p.y, z = p.z}
end

local function getTileKey(p)
  return p.x .. "," .. p.y .. "," .. p.z
end

local function isInAwkAvoidRadius(p)
  for _, effectPos in pairs(awkEffectPositions) do
    if p.z == effectPos.z and getDistanceBetween(p, effectPos) <= 5 then
      return true
    end
  end
  return false
end

local function stopCurrentWalk()
  if player and player.stopAutoWalk then
    pcall(function() player:stopAutoWalk() end)
  end
  if g_game and g_game.stop then
    pcall(function() g_game.stop() end)
  end
end

local function isTileProtectionZone(tile)
  if not tile then return false end
  local ok, res = pcall(function()
    if tile.isProtectionZone then
      return tile:isProtectionZone() == true
    end
    if tile.isPz then
      return tile:isPz() == true
    end
    return false
  end)
  return ok and res == true
end

local function isTileHouse(tile)
  if not tile then return false end
  local p = tile:getPosition()
  if p and uninvitedHouseTiles[getTileKey(p)] then
    return true
  end

  local ok, res = pcall(function()
    if tile.isHouseTile then
      return tile:isHouseTile() == true
    end
    if tile.isHouse then
      return tile:isHouse() == true
    end
    if tile.getHouse then
      return tile:getHouse() ~= nil
    end
    if tile.getHouseId then
      local hid = tile:getHouseId()
      return type(hid) == "number" and hid > 0
    end
    return false
  end)
  return ok and res == true
end

local function isPlayerInPz()
  if isInPz and isInPz() then return true end
  if player and player.isInPz and player:isInPz() then return true end
  return false
end

local labels = {}
local function clearAllTileTexts()
  for tile, label in pairs(labels) do
    pcall(function()
      if not tile.getText or tile:getText() == label then tile:setText("") end
    end)
  end
  labels = {}
end

local function markTile(tile, label, color)
  if not tile.setText then return end
  local existing = tile.getText and tile:getText()
  if existing and existing ~= "" and existing ~= labels[tile] then return end
  tile:setText(label, color)
  labels[tile] = label
end

local function countNearbyMonsters(p, maxDist)
  local count = 0
  for _, creature in ipairs(getSpectators()) do
    if creature:isMonster() and getDistanceBetween(p, creature:getPosition()) <= maxDist then
      count = count + 1
    end
  end
  return count
end

-- Inspects client .dat ThingType attributes via C++ g_things binding
local function isItemDatNonPathable(id, ignoreNonPathable)
  local cacheKey = id * 2 + (ignoreNonPathable and 1 or 0)
  local cached = datNonPathableCache[cacheKey]
  if cached ~= nil then
    return cached
  end

  local isNonPath = false
  if g_things and g_things.getThingType then
    local ok, thingType = pcall(function() return g_things.getThingType(id, 0) end)
    if ok and thingType then
      pcall(function()
        if (thingType.isNotWalkable and thingType:isNotWalkable() == true)
           or (thingType.isBlockSolid and thingType:isBlockSolid() == true) then
          isNonPath = true
        elseif not ignoreNonPathable then
          if (thingType.isNotPathable and thingType:isNotPathable() == true)
             or (thingType.isBlockPath and thingType:isBlockPath() == true) then
            isNonPath = true
          end
        end
      end)
    end
  end

  datNonPathableCache[cacheKey] = isNonPath
  return isNonPath
end

-- Checks if a tile is pathable using native C++ methods, avoided items, and client .dat attributes
local function isTilePathable(tile)
  if not tile then return false end
  local ground = tile:getGround()
  if not ground then return false end

  local ignoreNonPath = config.ignoreNonPathable == true

  -- 1. Native C++ Tile::isWalkable() (handles elevations, solid walls, mountains)
  if not tile:isWalkable() then
    return false
  end

  -- 2. Native C++ Tile::isPathable() from client .dat
  if not ignoreNonPath and tile.isPathable then
    local ok, pathable = pcall(function() return tile:isPathable() end)
    if ok and pathable == false then
      return false
    end
  end

  -- 3. House check
  if isTileHouse(tile) then
    return false
  end

  -- 4. Protection zone check
  if config.avoidPz and isTileProtectionZone(tile) then
    return false
  end

  -- 5. Inspect items against avoided items list, hard blacklists, and client .dat attributes
  local items = tile:getItems()
  if items then
    for i = 1, #items do
      local id = items[i]:getId()
      if avoidItemLookup[id] or hardBlacklistIds[id] then
        return false
      end
      if isItemDatNonPathable(id, ignoreNonPath) then
        return false
      end
    end
  end

  -- Check ground item ThingType
  local groundId = ground:getId()
  if hardBlacklistIds[groundId] or avoidItemLookup[groundId] or isItemDatNonPathable(groundId, ignoreNonPath) then
    return false
  end

  return true
end

local function markVisitedArea(p)
  local radius = config.ignoreRadius or 4
  local nowSec = os.time()
  local rSq = radius * radius
  for dx = -radius, radius do
    for dy = -radius, radius do
      if dx * dx + dy * dy <= rSq then
        local key = (p.x + dx) .. "," .. (p.y + dy) .. "," .. p.z
        visitedTiles[key] = nowSec
      end
    end
  end
end

-- Fallback helper: finds the nearest pathable walkable tile around the player to unblock choke points
local function occupied(tile)
  if tile.hasCreature then return tile:hasCreature() end
  return tile.getTopCreature and tile:getTopCreature() ~= nil
end

local function findNearestUnblockTile(p)
  local ignoreNonPath = config.ignoreNonPathable == true
  local nowSec = os.time()
  local bestTile = nil
  local bestScore = -math.huge

  local dirs = {
    -- Distance 1 (cardinal directions first, then diagonals)
    {dx = 0, dy = -1}, {dx = 1, dy = 0}, {dx = 0, dy = 1}, {dx = -1, dy = 0},
    {dx = 1, dy = -1}, {dx = 1, dy = 1}, {dx = -1, dy = 1}, {dx = -1, dy = -1},
    -- Distance 2
    {dx = 0, dy = -2}, {dx = 2, dy = 0}, {dx = 0, dy = 2}, {dx = -2, dy = 0},
    {dx = 1, dy = -2}, {dx = 2, dy = -1}, {dx = 2, dy = 1}, {dx = 1, dy = 2},
    {dx = -1, dy = 2}, {dx = -2, dy = 1}, {dx = -2, dy = -1}, {dx = -1, dy = -2}
  }

  for _, d in ipairs(dirs) do
    local tPos = {x = p.x + d.dx, y = p.y + d.dy, z = p.z}
    local key = getTileKey(tPos)

    local isTempBlocked = (blockedScanTries[key] and blockedScanTries[key] > 0)
    local isPermBlocked = (config.blockedTiles[key] == true)
    local isHouse = (uninvitedHouseTiles[key] == true)

    if not isPermBlocked and not isTempBlocked and not isHouse and not isInAwkAvoidRadius(tPos) then
      local tile = g_map.getTile(tPos)
      if tile and isTilePathable(tile) and not occupied(tile) then
        local path = findPath(p, tPos, 3, {ignoreCreatures = true, ignoreNonPathable = ignoreNonPath})
        if path and #path > 0 then
          local dist = math.abs(d.dx) + math.abs(d.dy)
          local vTime = visitedTiles[key] or 0
          local score = 0

          if vTime == 0 then
            score = 1000 -- Unvisited neighbor is top priority
          else
            score = nowSec - vTime -- Older visited tile is preferred over just-stepped-on tile
          end

          -- Prefer distance 1 over distance 2 for unblocking
          score = score - (dist * 10)

          -- Momentum alignment
          if lastMoveVector then
            if (lastMoveVector.x > 0 and d.dx > 0) or (lastMoveVector.x < 0 and d.dx < 0) then
              score = score + 15
            end
            if (lastMoveVector.y > 0 and d.dy > 0) or (lastMoveVector.y < 0 and d.dy < 0) then
              score = score + 15
            end
          end

          if score > bestScore then
            bestScore = score
            bestTile = tPos
          end
        end
      end
    end
  end

  return bestTile
end

-- Scans candidates around player
local function scanCandidates(p, scanRange, stuck)
  local candidates = {}
  local nowSec = os.time()
  local useMomentum = config.momentum
  local frontierMode = config.frontierMode ~= false
  local maxRangeSq = scanRange * scanRange

  -- Age out blocked scan tries across each scan cycle
  for k, tries in pairs(blockedScanTries) do
    if tries > 1 then
      blockedScanTries[k] = tries - 1
    else
      blockedScanTries[k] = nil
    end
  end

  for dx = -scanRange, scanRange do
    for dy = -scanRange, scanRange do
      local distSq = dx * dx + dy * dy
      -- Check any tile within scan radius except player's exact current tile (dx~=0 or dy~=0)
      if distSq <= maxRangeSq and (dx ~= 0 or dy ~= 0) then
        local tPos = {x = p.x + dx, y = p.y + dy, z = p.z}
        local key = getTileKey(tPos)

        local isTempBlocked = (blockedScanTries[key] and blockedScanTries[key] > 0)
        local isPermanentlyBlocked = (config.blockedTiles[key] == true)
        local isHouse = (uninvitedHouseTiles[key] == true)

        -- Only skip if manually blocked, house, or currently blocked for remaining tries
        if not isTempBlocked and not isPermanentlyBlocked and not isHouse
           and not isInAwkAvoidRadius(tPos) then
          local tile = g_map.getTile(tPos)
          if tile and isTilePathable(tile) then
            -- Destination must not currently be occupied by creatures
            if not occupied(tile) then
              local dist = math.sqrt(distSq)
              local score = 0

              -- 1. Visited penalty / decay
              local vTime = visitedTiles[key] or 0
              if vTime == 0 then
                score = score + 80 -- Unvisited: top exploration value
              else
                local elapsed = nowSec - vTime
                if elapsed < 120 then
                  score = score - (120 - elapsed) * 2.5
                else
                  score = score + 10
                end
              end

              -- 2. Frontier detection (bonus for unvisited neighbors)
              if frontierMode then
                local unvisitedNeighbors = 0
                local nDirs = {{1,0}, {-1,0}, {0,1}, {0,-1}}
                for _, d in ipairs(nDirs) do
                  local nKey = (tPos.x + d[1]) .. "," .. (tPos.y + d[2]) .. "," .. tPos.z
                  if not visitedTiles[nKey] then
                    unvisitedNeighbors = unvisitedNeighbors + 1
                  end
                end
                score = score + (unvisitedNeighbors * 15)
              end

              -- 3. Distance weighting
              if stuck then
                score = score + (scanRange - dist) * 4
              else
                score = score + (dist * 1.5)
              end

              -- 4. Momentum bonus
              if useMomentum and lastMoveVector and not stuck then
                local tdx = tPos.x - p.x
                local tdy = tPos.y - p.y
                if (lastMoveVector.x > 0 and tdx > 0) or (lastMoveVector.x < 0 and tdx < 0) then
                  score = score + 12
                end
                if (lastMoveVector.y > 0 and tdy > 0) or (lastMoveVector.y < 0 and tdy < 0) then
                  score = score + 12
                end
              end

              -- 5. Soft penalty if it previously had a single failure
              local prevFails = pathFailCounts[key] or 0
              if prevFails > 0 then
                score = score - (prevFails * 20)
              end

              -- 6. Tie breaker
              score = score + math.random(-2, 2)

              table.insert(candidates, {pos = tPos, score = score, key = key})
            end
          end
        end
      end
    end
  end

  return candidates
end

local function pruneMemory()
  local nowSec = os.time()
  for k, v in pairs(visitedTiles) do
    if nowSec - v > 300 then
      visitedTiles[k] = nil
    end
  end
end

-- ==================== UI DEFINITIONS ====================

g_ui.loadUIFromString([[
AvoidItemWidget < BotItem
  size: 24 24
  padding: 0
  focusable: false

AutoExplorerSettings < MainWindow
  !text: tr('Auto Explorer Settings')
  size: 350 425
  @onEscape: self:hide()

  FlatPanel
    id: statusBox
    anchors.top: parent.top
    anchors.left: parent.left
    anchors.right: parent.right
    height: 58
    margin-top: 1
    padding: 5

    Label
      id: lblStatus
      anchors.top: parent.top
      anchors.left: parent.left
      anchors.right: parent.right
      text: Status: Idle
      color: #dfdfdf

    Label
      id: lblTarget
      anchors.top: prev.bottom
      anchors.left: parent.left
      anchors.right: parent.right
      margin-top: 2
      text: Target: None
      color: #99ff99

    Label
      id: lblStats
      anchors.top: prev.bottom
      anchors.left: parent.left
      anchors.right: parent.right
      margin-top: 2
      text: Visited: 0 | Blocked: 0 | Houses: 0
      color: #aaaaaa

  FlatPanel
    id: settingsBox
    anchors.top: statusBox.bottom
    anchors.left: parent.left
    anchors.right: parent.right
    height: 110
    margin-top: 5
    padding: 6

    Label
      id: lblSpeed
      anchors.top: parent.top
      anchors.left: parent.left
      text: Step Delay (ms):
      margin-top: 2

    BotTextEdit
      id: speed
      anchors.top: parent.top
      anchors.right: parent.right
      width: 65
      height: 18

    Label
      id: lblRange
      anchors.top: lblSpeed.bottom
      anchors.left: parent.left
      text: Scan Radius (sqm):
      margin-top: 8

    BotTextEdit
      id: range
      anchors.top: prev.top
      anchors.right: parent.right
      width: 65
      height: 18

    Label
      id: lblIgnoreRadius
      anchors.top: lblRange.bottom
      anchors.left: parent.left
      text: Visit Mark Radius (sqm):
      margin-top: 8

    BotTextEdit
      id: ignoreRadius
      anchors.top: prev.top
      anchors.right: parent.right
      width: 65
      height: 18

    Label
      id: lblLure
      anchors.top: lblIgnoreRadius.bottom
      anchors.left: parent.left
      text: Lure Limit (0 = off):
      margin-top: 8

    BotTextEdit
      id: lureCount
      anchors.top: prev.top
      anchors.right: parent.right
      width: 65
      height: 18

  FlatPanel
    id: avoidBox
    anchors.top: settingsBox.bottom
    anchors.left: parent.left
    anchors.right: parent.right
    height: 52
    margin-top: 5
    padding: 5

    Label
      id: lblAvoidTitle
      anchors.top: parent.top
      anchors.left: parent.left
      text: Avoid Items (Drop in 1st box to add):
      color: #dfdfdf

    Button
      id: clearAvoidBtn
      anchors.top: parent.top
      anchors.right: parent.right
      size: 40 16
      text: Clear
      color: #ffaa55
      tooltip: Clear all avoided items

    BotItem
      id: avoidDropSlot
      anchors.top: lblAvoidTitle.bottom
      anchors.left: parent.left
      margin-top: 4
      size: 24 24
      tooltip: Drag & Drop an item here to add to avoid list

    ScrollablePanel
      id: avoidList
      anchors.top: prev.top
      anchors.left: prev.right
      anchors.right: parent.right
      anchors.bottom: prev.bottom
      margin-left: 6
      layout:
        type: horizontalBox
        spacing: 4

  FlatPanel
    id: switchesBox
    anchors.top: avoidBox.bottom
    anchors.left: parent.left
    anchors.right: parent.right
    height: 76
    margin-top: 5
    padding: 5

    BotSwitch
      id: momentum
      anchors.top: parent.top
      anchors.left: parent.left
      width: 144
      height: 19
      text: Momentum

    BotSwitch
      id: frontierMode
      anchors.top: parent.top
      anchors.right: parent.right
      width: 144
      height: 19
      text: Frontiers First

    BotSwitch
      id: avoidPz
      anchors.top: momentum.bottom
      anchors.left: parent.left
      width: 144
      height: 19
      margin-top: 4
      text: Avoid PZ

    BotSwitch
      id: ignoreNonPathable
      anchors.top: frontierMode.bottom
      anchors.right: parent.right
      width: 144
      height: 19
      margin-top: 4
      text: Ignore NonPath

    BotSwitch
      id: showHeatmap
      anchors.top: avoidPz.bottom
      anchors.left: parent.left
      anchors.right: parent.right
      height: 19
      margin-top: 4
      text: Show Heatmap Overlay

  HorizontalSeparator
    id: sepBottom
    anchors.bottom: close.top
    anchors.left: parent.left
    anchors.right: parent.right
    margin-bottom: 6

  Button
    id: resetHeatmap
    anchors.bottom: parent.bottom
    anchors.left: parent.left
    size: 72 22
    text: Reset
    color: #ffaa55
    tooltip: Reset visited memory, scan history, and learned effect avoidance

  Button
    id: clearBlocked
    anchors.bottom: parent.bottom
    anchors.left: prev.right
    margin-left: 5
    size: 72 22
    text: Unblock
    color: #ffaa55
    tooltip: Clear blocked tiles, unreachable tiles, and learned effect avoidance

  Button
    id: unstuckBtn
    anchors.bottom: parent.bottom
    anchors.left: prev.right
    margin-left: 5
    size: 72 22
    text: Unstuck
    color: #55aaff
    tooltip: Reset current target and attempt unstuck

  Button
    id: close
    anchors.bottom: parent.bottom
    anchors.right: parent.right
    size: 60 22
    !text: tr('Close')
    @onClick: self:getParent():hide()
]])

local ui = setupUI([[
Panel
  height: 20

  BotSwitch
    id: title
    anchors.top: parent.top
    anchors.left: parent.left
    text-align: center
    width: 130
    height: 18
    !text: tr('Auto Explorer')

  Button
    id: setup
    anchors.top: prev.top
    anchors.left: prev.right
    anchors.right: parent.right
    margin-left: 4
    height: 18
    text: Setup
]], getTab("Main"))

-- Single persistent settings window
local rootWidget = g_ui.getRootWidget()
local settingsWindow = UI.createWindow('AutoExplorerSettings', rootWidget)
settingsWindow:hide()

-- Forward declarations for avoid item list management
local refreshAvoidItemsList, addAvoidItem, removeAvoidItem

refreshAvoidItemsList = function()
  avoidItemLookup = {}
  for _, id in ipairs(config.avoidItems) do
    avoidItemLookup[id] = true
  end

  local listPanel = settingsWindow.avoidBox.avoidList
  listPanel:destroyChildren()

  for _, id in ipairs(config.avoidItems) do
    local itemWidget = g_ui.createWidget('AvoidItemWidget', listPanel)
    itemWidget:setItemId(id)
    itemWidget:setTooltip("Avoid ID: " .. id .. "\nClick to remove")
    itemWidget.onItemChange = function(w)
      if w:getItemId() ~= id then w:setItemId(id) end
    end
    itemWidget.onClick = function()
      removeAvoidItem(id)
    end
  end
end

addAvoidItem = function(id)
  if not id or id <= 0 then return end
  for _, existingId in ipairs(config.avoidItems) do
    if existingId == id then return end
  end
  table.insert(config.avoidItems, id)
  saveSettings()
  refreshAvoidItemsList()
end

removeAvoidItem = function(id)
  for i, existingId in ipairs(config.avoidItems) do
    if existingId == id then
      table.remove(config.avoidItems, i)
      break
    end
  end
  saveSettings()
  refreshAvoidItemsList()
end

-- Initialize window controls once
for key, bounds in pairs(limits) do
  local field = settingsWindow.settingsBox[key]
  field:setText(tostring(config[key]))
  field.onTextChange = function(_, text)
    local value = validated(text, bounds)
    if value and value ~= config[key] then
      config[key] = value
      saveSettings()
    end
  end
end

-- Avoid items drag & drop slot: automatically adds item and clears drop slot back to clean
settingsWindow.avoidBox.avoidDropSlot.onDrop = function(w, draggedWidget, mousePos)
  if w.canAcceptDrop and not w:canAcceptDrop(draggedWidget, mousePos) then
    return false
  end

  local item = draggedWidget.currentDragThing
  if not item or not item:isItem() then
    return false
  end

  if draggedWidget:getClassName() == "UIGameMap" then
    local sourcePos = item:getPosition()
    local sourceTile = sourcePos and g_map.getTile(sourcePos)
    local topThing = sourceTile and sourceTile:getTopThing()
    if topThing and topThing:isItem() then
      item = topThing
    end
  end

  local id = item:getId()
  if id and id > 0 then
    addAvoidItem(id)
    return true
  end
  return false
end

settingsWindow.avoidBox.avoidDropSlot.onItemChange = function(w)
  local id = w:getItemId()
  if id and id > 0 then
    addAvoidItem(id)
    schedule(20, function()
      if active then w:setItemId(0) end
    end)
  end
end

settingsWindow.avoidBox.clearAvoidBtn.onClick = function()
  config.avoidItems = {}
  saveSettings()
  refreshAvoidItemsList()
end

for _, key in ipairs({"momentum", "frontierMode", "avoidPz", "ignoreNonPathable", "showHeatmap"}) do
  local switch = settingsWindow.switchesBox[key]
  switch:setOn(config[key])
  switch.onClick = function(w)
    config[key] = not config[key]
    w:setOn(config[key])
    if key == "showHeatmap" and not config[key] then clearAllTileTexts() end
    saveSettings()
  end
end

settingsWindow.resetHeatmap.onClick = function()
  visitedTiles = {}
  lastMarkedPos = nil
  uninvitedHouseTiles = {}
  config.houses = uninvitedHouseTiles
  saveSettings()
  awkEffectPositions = {}
  pathFailCounts = {}
  blockedScanTries = {}
  datNonPathableCache = {}
  clearAllTileTexts()
  currentStatus = "Memory Reset"
end

settingsWindow.clearBlocked.onClick = function()
  config.blockedTiles = {}
  uninvitedHouseTiles = {}
  config.houses = uninvitedHouseTiles
  saveSettings()
  awkEffectPositions = {}
  pathFailCounts = {}
  blockedScanTries = {}
  datNonPathableCache = {}
  clearAllTileTexts()
  currentStatus = "Blocked Cleared"
end

settingsWindow.unstuckBtn.onClick = function()
  if currentTarget then stopCurrentWalk() end
  currentTarget = nil
  lastPosTime = getTimeMs()
  stuckStreak = 2
  currentStatus = "Manual Unstuck"
end

-- Main BotSwitch toggle
ui.title:setOn(config.enabled)
ui.title.onClick = function(widget)
  config.enabled = not config.enabled
  widget:setOn(config.enabled)
  saveSettings()
  if not config.enabled then
    currentTarget = nil
    currentStatus = "Disabled"
    clearAllTileTexts()
    stopCurrentWalk()
  else
    currentStatus = "Starting"
    lastPosTime = getTimeMs()
  end
end

ui.setup.onClick = function()
  settingsWindow.settingsBox.speed:setText(tostring(config.speed))
  settingsWindow.settingsBox.range:setText(tostring(config.range))
  settingsWindow.settingsBox.ignoreRadius:setText(tostring(config.ignoreRadius))
  settingsWindow.settingsBox.lureCount:setText(tostring(config.lureCount))
  settingsWindow.switchesBox.momentum:setOn(config.momentum)
  settingsWindow.switchesBox.frontierMode:setOn(config.frontierMode)
  settingsWindow.switchesBox.avoidPz:setOn(config.avoidPz)
  settingsWindow.switchesBox.ignoreNonPathable:setOn(config.ignoreNonPathable)
  settingsWindow.switchesBox.showHeatmap:setOn(config.showHeatmap)

  refreshAvoidItemsList()

  settingsWindow:show()
  settingsWindow:raise()
  settingsWindow:focus()
end

-- ==================== EXPLORER ENGINE ====================

every(200, function()
  if not config.enabled then
    currentStatus = "Disabled"
    return
  end

  -- If inside protection zone, stop immediately and freeze movement
  if config.avoidPz and isPlayerInPz() then
    if currentTarget then
      stopCurrentWalk()
      currentTarget = nil
    end
    currentStatus = "In Protection Zone (Idle)"
    return
  end

  local p = pos()
  if not p then return end

  -- Handle floor transitions
  if currentFloor ~= p.z then
    currentFloor = p.z
    lastMarkedPos, lastMoveVector, stuckStreak = nil, nil, 0
    clearAllTileTexts()
    currentTarget = nil
    pathFailCounts = {}
    blockedScanTries = {}
    lastPos = copyPosition(p)
    lastPosTime = getTimeMs()
  end

  -- Combat / Lure safety threshold:
  -- Only pause movement if actively attacking AND lure monster threshold is reached
  local maxLure = config.lureCount or 3
  local isAttacking = (g_game and g_game.isAttacking and g_game.isAttacking()) == true
  if maxLure > 0 and isAttacking then
    local monsters = countNearbyMonsters(p, 7)
    if monsters >= maxLure then
      if currentTarget then stopCurrentWalk() end
      currentTarget = nil
      currentStatus = "Waiting (Lure: " .. monsters .. " monsters)"
      return
    end
  end

  -- Mark visited area around player
  if not lastMarkedPos or getDistanceBetween(p, lastMarkedPos) >= 1 then
    markVisitedArea(p)
    lastMarkedPos = copyPosition(p)
  end

  local nowMs = getTimeMs()
  -- A short pause between steps does not mean the route has ended.

  -- Track progress
  if not lastPos or getDistanceBetween(p, lastPos) >= 1 then
    if lastPos then
      lastMoveVector = {x = p.x - lastPos.x, y = p.y - lastPos.y}
    end
    lastPos = copyPosition(p)
    lastPosTime = nowMs
    stuckStreak = 0
  end

  -- Target reached check
  if currentTarget and getDistanceBetween(p, currentTarget) == 0 then
    pathFailCounts[getTileKey(currentTarget)] = nil
    currentTarget = nil
  end

  -- Active walking progress and stuck detector
  if currentTarget then
    local elapsedStill = nowMs - lastPosTime
    if elapsedStill < 2000 then
      currentStatus = "Walking"
      return
    else
      -- 2.0s without moving while trying to walk = stuck
      stopCurrentWalk()
      currentStatus = "Stuck detected"
      local key = getTileKey(currentTarget)
      local fails = (pathFailCounts[key] or 0) + 1
      pathFailCounts[key] = fails
      if fails >= 2 then
        blockedScanTries[key] = 5 -- Block for next 5 tries after failing multiple times
        pathFailCounts[key] = nil
      end
      currentTarget = nil
      stuckStreak = stuckStreak + 1
      lastPosTime = nowMs
    end
  end

  -- Select next destination
  local isStuck = (stuckStreak > 0)
  local scanRange = isStuck and 5 or (config.range or 14)
  currentStatus = isStuck and ("Unstucking (try " .. stuckStreak .. ")") or "Scanning"

  -- If stuck multiple times in a row, step into an adjacent free walkable tile to wiggle loose
  if stuckStreak >= 2 then
    local unblockTile = findNearestUnblockTile(p)
    if unblockTile then
      lastPosTime = getTimeMs()
      currentTarget = copyPosition(unblockTile)
      currentStatus = "Unblocking"
      autoWalk(unblockTile, 3, {ignoreCreatures = true, ignoreNonPathable = config.ignoreNonPathable})
      delay(config.speed or 350)
      return
    end
  end

  local candidates = scanCandidates(p, scanRange, isStuck)

  -- Fallback 1: if no candidates found in range, try expanding scan radius
  if #candidates == 0 and not isStuck then
    scanRange = math.min(scanRange + 5, 30)
    candidates = scanCandidates(p, scanRange, true)
  end

  -- Fallback 2: if still no candidates, do NOT stand still! Step onto the nearest pathable tile around (even if timing)
  if #candidates == 0 then
    local unblockTile = findNearestUnblockTile(p)
    if unblockTile then
      lastPosTime = getTimeMs()
      currentTarget = copyPosition(unblockTile)
      currentStatus = "Unblocking choke"
      autoWalk(unblockTile, 3, {
        ignoreCreatures = true,
        ignoreNonPathable = config.ignoreNonPathable
      })
      delay(config.speed or 350)
      return
    end
    currentStatus = "No candidates in range"
    return
  end

  table.sort(candidates, function(a, b) return a.score > b.score end)

  local bestTile = nil
  local checks = math.min(#candidates, 10)
  for i = 1, checks do
    local cand = candidates[i]
    local path = findPath(p, cand.pos, scanRange, {
      ignoreCreatures = true,
      ignoreNonPathable = config.ignoreNonPathable
    })
    if path and #path > 0 then
      bestTile = cand.pos
      -- Only reaching the destination clears earlier movement failures.
      break
    else
      -- Failed pathfinding: count attempt
      local fails = (pathFailCounts[cand.key] or 0) + 1
      pathFailCounts[cand.key] = fails
      if fails >= 3 then
        -- Only after trying multiple times (3 attempts), block for next 5 tries
        blockedScanTries[cand.key] = 5
        pathFailCounts[cand.key] = nil
      end
    end
  end

  if bestTile then
    lastPosTime = getTimeMs()
    currentTarget = copyPosition(bestTile)
    currentStatus = "Exploring"
    autoWalk(bestTile, scanRange, {
      ignoreCreatures = true,
      ignoreNonPathable = config.ignoreNonPathable
    })
    delay(config.speed or 350)
  else
    -- Fallback 3: candidates existed but none could be pathfound to.
    -- Unblock immediately by stepping onto the nearest pathable tile around!
    local unblockTile = findNearestUnblockTile(p)
    if unblockTile then
      lastPosTime = getTimeMs()
      currentTarget = copyPosition(unblockTile)
      currentStatus = "Unblocking to neighbor"
      autoWalk(unblockTile, 3, {
        ignoreCreatures = true,
        ignoreNonPathable = config.ignoreNonPathable
      })
      delay(config.speed or 350)
    else
      currentStatus = "Pathfinding failed"
      currentTarget = nil
    end
  end
end)

if onAnimatedText then
onAnimatedText(function(thing, text)
  if not active then return end
  if not config.enabled or type(text) ~= "string"
     or not text:lower():find("%f[%a]awk%s+%d+%+") then
    return
  end

  local ok, effectPos = pcall(function() return thing.x and thing or thing:getPosition() end)
  if not ok or not effectPos or not effectPos.x or not effectPos.y or not effectPos.z then
    return
  end

  effectPos = {x = effectPos.x, y = effectPos.y, z = effectPos.z}
  awkEffectPositions[getTileKey(effectPos)] = effectPos

  if currentTarget and isInAwkAvoidRadius(currentTarget) then
    stopCurrentWalk()
    currentTarget = nil
    currentStatus = "Avoiding Awk effect"
  end
end)

end

-- Server unreachable / house uninvited messages
onTextMessage(function(mode, text)
  if not config.enabled then return end
  if not active or not currentTarget or type(text) ~= "string" then return end
  local lowText = text:lower()

  local isHouseMsg = lowText:find("not invited")
                  or lowText:find("only the house owner")

  local isBlockedMsg = lowText:find("there is no way")
                    or lowText:find("target is unreachable")
                    or lowText:find("cannot walk")

  if isHouseMsg or isBlockedMsg then
    stopCurrentWalk()

    local p = pos()
    if isHouseMsg then
      -- Learn that this tile is an uninvited house
      if currentTarget then
        uninvitedHouseTiles[getTileKey(currentTarget)] = true
      end
      if p then
        local dir = (player and player.getDirection and player:getDirection()) or 0
        local frontOffsets = {
          [0] = {x = 0, y = -1},
          [1] = {x = 1, y = 0},
          [2] = {x = 0, y = 1},
          [3] = {x = -1, y = 0}
        }
        local off = frontOffsets[dir]
        if off then
          local frontKey = (p.x + off.x) .. "," .. (p.y + off.y) .. "," .. p.z
          uninvitedHouseTiles[frontKey] = true
        end
      end
      saveSettings()
    elseif currentTarget then
      local key = getTileKey(currentTarget)
      local fails = (pathFailCounts[key] or 0) + 1
      pathFailCounts[key] = fails
      if fails >= 2 then
        blockedScanTries[key] = 5
        pathFailCounts[key] = nil
      end
    end

    currentTarget = nil
    lastPosTime = getTimeMs()
    stuckStreak = stuckStreak + 1
    currentStatus = isHouseMsg and "House entry rejected" or "Unreachable blocked"
  end
end)

-- Housekeeping & UI Status Updater (every 500ms)
every(500, function()
  if not settingsWindow or not settingsWindow:isVisible() then return end
  local p = pos()
  local targetStr = "None"
  if currentTarget and p then
    targetStr = currentTarget.x .. "," .. currentTarget.y .. "," .. currentTarget.z .. " (" .. getDistanceBetween(p, currentTarget) .. "m)"
  end

  local visitedCount = 0
  for _ in pairs(visitedTiles) do visitedCount = visitedCount + 1 end
  local houseCount = 0
  for _ in pairs(uninvitedHouseTiles) do houseCount = houseCount + 1 end
  local blockedCount = 0
  for _, count in pairs(blockedScanTries) do
    if count > 0 then blockedCount = blockedCount + 1 end
  end
  for _ in pairs(config.blockedTiles) do
    blockedCount = blockedCount + 1
  end

  settingsWindow.statusBox.lblStatus:setText("Status: " .. currentStatus)
  settingsWindow.statusBox.lblTarget:setText("Target: " .. targetStr)
  settingsWindow.statusBox.lblStats:setText("Visited: " .. visitedCount .. " | Blocked: " .. blockedCount .. " | Houses: " .. houseCount)
end)

-- Periodic memory maintenance (every 30s)
every(30000, function()
  pruneMemory()
end)

-- Heatmap Overlay
every(1000, function()
  local isHeatmapOn = config.enabled and config.showHeatmap
  if not isHeatmapOn then
    if heatmapWasOn then
      clearAllTileTexts()
      heatmapWasOn = false
    end
    return
  end

  clearAllTileTexts()
  heatmapWasOn = true
  local p = pos()
  if not p then return end

  local nowSec = os.time()
  local radius = 8

  for dx = -radius, radius do
    for dy = -radius, radius do
      local tPos = {x = p.x + dx, y = p.y + dy, z = p.z}
      local tile = g_map.getTile(tPos)
      if tile then
        local key = getTileKey(tPos)
        local isPermanentlyBlocked = (config.blockedTiles[key] == true)
        local isTempBlocked = (blockedScanTries[key] and blockedScanTries[key] > 0)
        local isHse = (uninvitedHouseTiles[key] == true) or isTileHouse(tile)
        local isPz = isTileProtectionZone(tile)
        local isPathable = isTilePathable(tile)
        local vTime = visitedTiles[key]

        if isPermanentlyBlocked or isTempBlocked then
          markTile(tile, "BLOCKED", "#FF4444")
        elseif isHse then
          markTile(tile, "HOUSE", "#FF3399")
        elseif isPz then
          markTile(tile, "PZ", "#00FFAA")
        elseif not isPathable then
          markTile(tile, "NON-PATH", "#FF8800")
        elseif currentTarget and tPos.x == currentTarget.x and tPos.y == currentTarget.y then
          markTile(tile, "TARGET", "#00FFFF")
        elseif vTime then
          local diff = nowSec - vTime
          if diff < 60 then
            markTile(tile, diff .. "s", "#FFFF55")
          else
            markTile(tile, diff .. "s", "#888888")
          end
        else
          markTile(tile, "NEW", "#44FF44")
        end
      end
    end
  end
end)

if script_bot then
  script_bot.autoexplorerv2_stop = function()
    if not active then return end
    saveSettings()
    active = false
    for _, timer in ipairs(timers) do
      if timer.setOff then pcall(function() timer:setOff() end) end
    end
    if currentTarget then stopCurrentWalk() end
    clearAllTileTexts()
    settingsWindow:destroy()
    ui:destroy()
    script_bot.autoexplorerv2_stop = nil
  end
end
