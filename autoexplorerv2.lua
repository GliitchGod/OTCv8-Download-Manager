local function showAnimated(w)
  if script_bot and script_bot.showWindow then script_bot.showWindow(w) else w:show() end
end
local function hideAnimated(w)
  if script_bot and script_bot.hideWindow then script_bot.hideWindow(w) else w:hide() end
end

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
    local at = creature:isMonster() and creature:getPosition()
    if at and at.z == p.z and getDistanceBetween(p, at) <= maxDist then
      count = count + 1
    end
  end
  return count
end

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

local function isTilePathable(tile)
  if not tile then return false end
  local ground = tile:getGround()
  if not ground then return false end

  local ignoreNonPath = config.ignoreNonPathable == true

  if not tile:isWalkable() then
    return false
  end

  if not ignoreNonPath and tile.isPathable then
    local ok, pathable = pcall(function() return tile:isPathable() end)
    if ok and pathable == false then
      return false
    end
  end

  if isTileHouse(tile) then
    return false
  end

  if config.avoidPz and isTileProtectionZone(tile) then
    return false
  end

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

local function occupied(tile)
  if tile.hasCreature then return tile:hasCreature() end
  return tile.getTopCreature and tile:getTopCreature() ~= nil
end

local offsets = {
  [0] = {0,-1}, {1,0}, {0,1}, {-1,0}

}
local route, routeIndex
local retryAfter = {}

local trail = {}

local function recentStep(key)
  for i, previous in ipairs(trail) do
    if previous == key then return i end
  end
end

local function stepPosition(p, dir)
  local d = offsets[dir]
  return {x = p.x + d[1], y = p.y + d[2], z = p.z}
end

local nextDecision = 0
local function syncRoute(p)
  if not route or not currentTarget or not lastPos or not p or lastPos.z ~= p.z then return end
  local cursor = lastPos
  for i = routeIndex, #route + 1 do
    if cursor.x == p.x and cursor.y == p.y then return i end
    if route[i] then cursor = stepPosition(cursor, route[i]) end
  end
end

local function rejectStep()
  local p = pos()
  local i = syncRoute(p)
  local key = i and route[i] and getTileKey(stepPosition(p, route[i]))
  if key then retryAfter[key] = getTimeMs() + 4000 end
  route = nil
  nextDecision = getTimeMs() + 200
  return key
end

local function freeStep(p, dir)
  if not offsets[dir] then return end
  local dest = stepPosition(p, dir)
  local key = getTileKey(dest)
  if (retryAfter[key] or 0) > getTimeMs() then return end
  if config.blockedTiles[key] or blockedScanTries[key] or isInAwkAvoidRadius(dest) then return end
  local tile = g_map.getTile(dest)
  if isTilePathable(tile) and not occupied(tile) then return dest end
end

local function routeClear(p, first)
  if not first then return false end
  for i = first, #route do
    p = freeStep(p, route[i])
    if not p then return false end
  end
  return true
end

local function startWalk(dest, dirs)
  route, routeIndex = dirs, 1
  currentTarget = copyPosition(dest)
  lastPosTime = getTimeMs()
  local accepted
  if #dirs == 1 and type(walk) == "function" then

    accepted = walk(dirs[1])
  else

    accepted = autoWalk(dirs)
  end
  if not currentTarget then return end
  if accepted == false then
    rejectStep()
    currentTarget = nil
    stuckStreak = stuckStreak + 1
    currentStatus = "Walk rejected"
  else
    currentStatus = "Starting walk"
  end
  nextDecision = getTimeMs() + config.speed
end

local function planRoute(p)
  local radius = config.range
  local start = getTileKey(p)
  local seen = {[start] = true}
  local queue = {{pos = p, depth = 0}}
  local head, best, bestScore = 1, nil, -math.huge
  local stamp = os.time()
  while head <= #queue do
    local node = queue[head]
    head = head + 1
    for dir = 0, 3 do
      local dest = stepPosition(node.pos, dir)
      local key = getTileKey(dest)
      if not seen[key] then
        seen[key] = true
        local dx, dy = dest.x - p.x, dest.y - p.y
        local sq = dx * dx + dy * dy
        if sq <= radius * radius and freeStep(node.pos, dir) then
          local child = {pos=dest, parent=node, dir=dir, depth=node.depth+1,
                         first=node.first or key}
          queue[#queue+1] = child
          local age = recentStep(key)

          if not (age == 1 and trail[2] == start) then
            local visited = visitedTiles[key]
            local score = visited and math.min(120, stamp-visited)*2 or 320
            if config.frontierMode then
              for n=0,3 do
                local near = stepPosition(dest,n)
                if not visitedTiles[getTileKey(near)] then score = score + 15 end
              end
            end
            local dist = math.sqrt(sq)
            score = score + dist*2 - child.depth - 20*(pathFailCounts[key] or 0)
            if age then score = score - 180 + age*8 end
            if recentStep(child.first) then score = score - 35 end
            if stuckStreak > 0 then
              score = score - child.depth*4
            elseif config.momentum and lastMoveVector then
              if dx*lastMoveVector.x > 0 then score = score + 12 end
              if dy*lastMoveVector.y > 0 then score = score + 12 end
            end
            if score > bestScore then best, bestScore = child, score end
          end
        end
      end
    end
  end
  if not best then return end
  local dirs, cursor = {}, best
  while cursor.parent do
    dirs[cursor.depth] = cursor.dir
    cursor = cursor.parent
  end

  if #dirs > 16 then
    local finish = p
    for i=1,16 do finish = stepPosition(finish,dirs[i]) end
    for i=#dirs,17,-1 do dirs[i]=nil end
    return finish, dirs
  end
  return best.pos, dirs
end

local function pruneMemory()
  local nowSec = os.time()
  for k, v in pairs(visitedTiles) do
    if nowSec - v > 300 then
      visitedTiles[k] = nil
    end
  end
end

local setupHeader = script_bot and script_bot.setupHeader and
  script_bot.setupHeader("AutoExplorerSettings", "Auto Explorer", 474, 548) or [[
AutoExplorerSettings < MainWindow
  text: Auto Explorer
  size: 430 462
  @onEscape: self:hide()

]]
local createSetup = (script_bot and script_bot.createSetupWindow) or UI.createWindow
g_ui.loadUIFromString([[
AvoidItemWidget < BotItem
  size: 32 32
  padding: 0
  focusable: false

]] .. setupHeader .. [[
  Panel
    id: statusBox
    background-color: #100e0d94
    border-width: 1
    border-color: #675947
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    height: 58
    padding: 6

    Button
      id: runBtn
      anchors.right: parent.right
      anchors.top: parent.top
      size: 76 22
      text: Start

    Label
      id: lblStatus
      color: #f5ce99
      anchors.left: parent.left
      anchors.right: runBtn.left
      anchors.top: parent.top
      margin-right: 8
      height: 15
      text: Idle

    Label
      id: lblTarget
      anchors.left: parent.left
      anchors.right: runBtn.left
      anchors.top: lblStatus.bottom
      margin-top: 1
      margin-right: 8
      height: 15
      text: Destination: None

    Label
      id: lblStats
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: lblTarget.bottom
      margin-top: 1
      height: 15
      text: Visited: 0 | Blocked: 0 | Houses: 0

  Label
    id: movement
    color: #f5ce99
    anchors.left: parent.left
    anchors.top: statusBox.bottom
    margin-top: 8
    width: 120
    height: 20
    text: Movement

  Button
    id: defaultsBtn
    anchors.right: parent.right
    anchors.top: statusBox.bottom
    margin-top: 6
    size: 112 20
    text: Reset defaults
    tooltip: Restore the four movement numbers only.

  Panel
    id: settingsBox
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: movement.bottom
    margin-top: 4
    height: 104

    Label
      id: labelspeed
      anchors.left: parent.left
      anchors.top: parent.top
      margin-top: 2
      width: 220
      height: 20
      text: Route delay (ms)
      tooltip: Minimum time between new routes.

    Button
      id: morespeed
      anchors.right: parent.right
      anchors.top: parent.top
      size: 24 22
      text: +

    BotTextEdit
      id: speed
      anchors.right: morespeed.left
      anchors.top: parent.top
      margin-right: 4
      size: 62 22
      text-align: center

    Button
      id: lessspeed
      anchors.right: speed.left
      anchors.top: parent.top
      margin-right: 4
      size: 24 22
      text: -

    Label
      id: labelrange
      anchors.left: parent.left
      anchors.top: speed.bottom
      margin-top: 6
      width: 220
      height: 20
      text: Scan radius (tiles)
      tooltip: How far to look for a destination.

    Button
      id: morerange
      anchors.right: parent.right
      anchors.top: speed.bottom
      margin-top: 4
      size: 24 22
      text: +

    BotTextEdit
      id: range
      anchors.right: morerange.left
      anchors.top: speed.bottom
      margin-top: 4
      margin-right: 4
      size: 62 22
      text-align: center

    Button
      id: lessrange
      anchors.right: range.left
      anchors.top: speed.bottom
      margin-top: 4
      margin-right: 4
      size: 24 22
      text: -

    Label
      id: labelignoreRadius
      anchors.left: parent.left
      anchors.top: range.bottom
      margin-top: 6
      width: 220
      height: 20
      text: Visited radius (tiles)
      tooltip: Mark nearby tiles as explored.

    Button
      id: moreignoreRadius
      anchors.right: parent.right
      anchors.top: range.bottom
      margin-top: 4
      size: 24 22
      text: +

    BotTextEdit
      id: ignoreRadius
      anchors.right: moreignoreRadius.left
      anchors.top: range.bottom
      margin-top: 4
      margin-right: 4
      size: 62 22
      text-align: center

    Button
      id: lessignoreRadius
      anchors.right: ignoreRadius.left
      anchors.top: range.bottom
      margin-top: 4
      margin-right: 4
      size: 24 22
      text: -

    Label
      id: labellureCount
      anchors.left: parent.left
      anchors.top: ignoreRadius.bottom
      margin-top: 6
      width: 220
      height: 20
      text: Monster limit
      tooltip: Pause while attacking at this count. 0 turns it off.

    Button
      id: morelureCount
      anchors.right: parent.right
      anchors.top: ignoreRadius.bottom
      margin-top: 4
      size: 24 22
      text: +

    BotTextEdit
      id: lureCount
      anchors.right: morelureCount.left
      anchors.top: ignoreRadius.bottom
      margin-top: 4
      margin-right: 4
      size: 62 22
      text-align: center

    Button
      id: lesslureCount
      anchors.right: lureCount.left
      anchors.top: ignoreRadius.bottom
      margin-top: 4
      margin-right: 4
      size: 24 22
      text: -

  HorizontalSeparator
    id: divider
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: settingsBox.bottom
    margin-top: 6

  Panel
    id: switchesBox
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: divider.bottom
    margin-top: 8
    height: 74

    BotSwitch
      id: momentum
      anchors.left: parent.left
      anchors.top: parent.top
      width: 194
      height: 22
      text: Keep direction
      tooltip: Favor routes that continue in the same direction.
      text-align: center

    BotSwitch
      id: frontierMode
      anchors.left: momentum.right
      anchors.right: parent.right
      anchors.top: parent.top
      margin-left: 6
      height: 22
      text: Prefer new areas
      tooltip: Favor destinations near unexplored tiles.
      text-align: center

    BotSwitch
      id: avoidPz
      anchors.left: parent.left
      anchors.top: momentum.bottom
      margin-top: 4
      width: 194
      height: 22
      text: Avoid protection zones
      tooltip: Avoid protected tiles and pause inside protection zones.
      text-align: center

    BotSwitch
      id: ignoreNonPathable
      anchors.left: avoidPz.right
      anchors.right: parent.right
      anchors.top: frontierMode.bottom
      margin-top: 4
      margin-left: 6
      height: 22
      text: Allow non-pathable tiles
      tooltip: Relax pathing flags. Solid and excluded tiles stay blocked.
      text-align: center

    BotSwitch
      id: showHeatmap
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: avoidPz.bottom
      margin-top: 4
      height: 22
      text: Show tile labels
      tooltip: Show visited times and blocked tiles on the map.
      text-align: center

  HorizontalSeparator
    id: dividerAvoid
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: switchesBox.bottom
    margin-top: 8

  Panel
    id: avoidBox
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: dividerAvoid.bottom
    margin-top: 6
    height: 60

    Label
      id: lblAvoidTitle
      color: #f5ce99
      anchors.left: parent.left
      anchors.top: parent.top
      width: 280
      height: 18
      text: Items to avoid

    Button
      id: clearAvoidBtn
      anchors.right: parent.right
      anchors.top: parent.top
      size: 76 18
      text: Clear list
      tooltip: Remove all custom item exclusions.

    BotItem
      id: avoidDropSlot
      anchors.left: parent.left
      anchors.top: lblAvoidTitle.bottom
      margin-top: 5
      size: 32 32
      tooltip: Drop an item here to avoid it. Click a listed item to remove it.
      virtual: true

    Button
      id: prevItems
      anchors.left: avoidDropSlot.right
      anchors.verticalCenter: avoidDropSlot.verticalCenter
      margin-left: 6
      size: 22 22
      text: <

    Button
      id: nextItems
      anchors.right: parent.right
      anchors.verticalCenter: avoidDropSlot.verticalCenter
      size: 22 22
      text: >

    Panel
      id: avoidList
      anchors.left: prevItems.right
      anchors.right: nextItems.left
      anchors.top: avoidDropSlot.top
      margin-left: 5
      margin-right: 5
      height: 32
      layout:
        type: horizontalBox
        spacing: 4

  HorizontalSeparator
    id: dividerBottom
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: feedback.top
    margin-bottom: 5

  Label
    id: feedback
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: close.top
    margin-bottom: 6
    height: 16
    text: Changes save automatically.

  Button
    id: unstuckBtn
    anchors.left: parent.left
    anchors.bottom: parent.bottom
    size: 74 26
    text: Replan
    tooltip: Stop this route and look for another exit.

  Button
    id: resetHeatmap
    anchors.left: unstuckBtn.right
    anchors.bottom: parent.bottom
    margin-left: 5
    size: 90 26
    text: Reset visits
    tooltip: Forget visits, temporary failures and effects. Keep houses.

  Button
    id: clearBlocked
    anchors.left: resetHeatmap.right
    anchors.bottom: parent.bottom
    margin-left: 5
    size: 92 26
    text: Clear blocks
    tooltip: Forget blocked tiles, learned houses and effects.

  Button
    id: close
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    size: 78 26
    color: #fff1dc
    text: Close
    tooltip: Close settings.
    @onClick: self:getParent():hide()
]])

local ui = setupUI([[
Panel
  height: 22

  Button
    id: setup
    anchors.top: parent.top
    anchors.right: parent.right
    size: 54 20
    text: Setup

  BotSwitch
    id: title
    anchors.top: parent.top
    anchors.left: parent.left
    anchors.right: setup.left
    margin-right: 4
    height: 20
    text-align: center
    text: Auto Explorer
]])

local rootWidget = g_ui.getRootWidget()
local settingsWindow = createSetup('AutoExplorerSettings')
settingsWindow:hide()
settingsWindow.close.onClick = function() hideAnimated(settingsWindow) end

local box = settingsWindow.avoidBox
local itemPage = 1
local function pageCount()
  return math.max(1, math.ceil(#config.avoidItems / 8))
end

local refreshAvoidItemsList, addAvoidItem, removeAvoidItem

refreshAvoidItemsList = function()
  avoidItemLookup = {}
  for _, id in ipairs(config.avoidItems) do
    avoidItemLookup[id] = true
  end

  local listPanel = settingsWindow.avoidBox.avoidList
  listPanel:destroyChildren()

  itemPage = math.min(itemPage, pageCount())
  box.lblAvoidTitle:setText("Items to avoid (" .. #config.avoidItems .. ")    Page " .. itemPage .. " / " .. pageCount())
  box.prevItems:setEnabled(itemPage > 1)
  box.nextItems:setEnabled(itemPage < pageCount())
  for i = (itemPage-1)*8 + 1, math.min(itemPage*8, #config.avoidItems) do
    local id = config.avoidItems[i]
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
  itemPage = pageCount()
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

box.prevItems.onClick = function()
  itemPage = math.max(1, itemPage-1)
  refreshAvoidItemsList()
end
box.nextItems.onClick = function()
  itemPage = math.min(pageCount(), itemPage+1)
  refreshAvoidItemsList()
end

local fields = settingsWindow.settingsBox
local fieldNames = {speed="Route delay", range="Scan radius", ignoreRadius="Visited radius", lureCount="Monster limit"}
local prompt, expires, syncing = nil, 0, false
local function feedback()
  if prompt then return end
  for key, bounds in pairs(limits) do
    if not validated(fields[key]:getText(), bounds) then
      settingsWindow.feedback:setText(fieldNames[key] .. " must be " .. bounds[1] .. " to " .. bounds[2] .. ". Using " .. config[key] .. ".")
      return
    end
  end
  settingsWindow.feedback:setText("Changes apply automatically.")
end
local function showValues()
  syncing = true
  for key in pairs(limits) do fields[key]:setText(tostring(config[key])) end
  syncing = false
  feedback()
end
for key, bounds in pairs(limits) do
  local field = fields[key]
  local step = key == "speed" and 50 or 1
  field:setTooltip(fieldNames[key] .. " (" .. bounds[1] .. " to " .. bounds[2] .. ")")
  field.onTextChange = function(_, text)
    if syncing then return end
    local value = validated(text, bounds)
    if value and value ~= config[key] then
      config[key] = value
      saveSettings()
    end
    feedback()
  end
  local function adjust(delta)
    config[key] = math.max(bounds[1], math.min(bounds[2], config[key]+delta))
    syncing = true
    field:setText(tostring(config[key]))
    syncing = false
    saveSettings()
    feedback()
  end
  fields["less"..key].onClick = function() adjust(-step) end
  fields["more"..key].onClick = function() adjust(step) end
end

settingsWindow.defaultsBtn.onClick = function()
  for key, bounds in pairs(limits) do config[key] = bounds[3] end
  showValues()
  saveSettings()
end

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
  trail, retryAfter = {}, {}
  visitedTiles = {}
  lastMarkedPos = nil
  awkEffectPositions = {}
  pathFailCounts = {}
  blockedScanTries = {}
  datNonPathableCache = {}
  clearAllTileTexts()
  currentStatus = "Memory Reset"
end

settingsWindow.clearBlocked.onClick = function()
  retryAfter = {}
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
  if currentTarget then
    rejectStep()
    stopCurrentWalk()
  end
  currentTarget = nil
  lastPosTime = getTimeMs()
  stuckStreak = 2
  nextDecision = 0
  currentStatus = "Manual Unstuck"
end

local function confirm(button, message)
  local action = button.onClick
  button.onClick = function()
    if prompt == button and getTimeMs() < expires then
      prompt = nil
      action()
      feedback()
    else
      prompt, expires = button, getTimeMs()+4000
      settingsWindow.feedback:setText(message .. " Click again to confirm.")
    end
  end
end
confirm(settingsWindow.defaultsBtn, "Restore movement defaults?")
confirm(settingsWindow.resetHeatmap, "Forget visits and effects?")
confirm(settingsWindow.clearBlocked, "Forget blocks, houses and effects?")
confirm(box.clearAvoidBtn, "Remove all custom items?")

local function refreshPower()
  settingsWindow.statusBox.runBtn:setText(config.enabled and "Pause" or "Start")
  settingsWindow.unstuckBtn:setEnabled(config.enabled)
end

ui.title:setOn(config.enabled)
ui.title.onClick = function(widget)
  config.enabled = not config.enabled
  widget:setOn(config.enabled)
  refreshPower()
  saveSettings()
  if not config.enabled then
    trail, retryAfter = {}, {}
    route, lastPos, nextDecision = nil, nil, 0
    currentTarget = nil
    currentStatus = "Disabled"
    clearAllTileTexts()
    stopCurrentWalk()
  else
    currentStatus = "Starting"
    lastPosTime = getTimeMs()
  end
end

settingsWindow.statusBox.runBtn.onClick = function()
  ui.title.onClick(ui.title)
end

local refreshStatus
ui.setup.onClick = function()
  prompt = nil
  itemPage = 1
  showValues()
  refreshPower()
  settingsWindow.switchesBox.momentum:setOn(config.momentum)
  settingsWindow.switchesBox.frontierMode:setOn(config.frontierMode)
  settingsWindow.switchesBox.avoidPz:setOn(config.avoidPz)
  settingsWindow.switchesBox.ignoreNonPathable:setOn(config.ignoreNonPathable)
  settingsWindow.switchesBox.showHeatmap:setOn(config.showHeatmap)

  refreshAvoidItemsList()

  showAnimated(settingsWindow)
  refreshStatus()
  settingsWindow:raise()
  settingsWindow:focus()
end

every(100, function()
  if not config.enabled then
    currentStatus = "Disabled"
    return
  end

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

  if currentFloor ~= p.z then
    if currentTarget then
      currentTarget = nil
      stopCurrentWalk()
    end
    nextDecision = 0
    currentFloor = p.z
    route, retryAfter, trail = nil, {}, {}
    lastMarkedPos, lastMoveVector, stuckStreak = nil, nil, 0
    clearAllTileTexts()
    currentTarget = nil
    pathFailCounts = {}
    blockedScanTries = {}
    lastPos = copyPosition(p)
    lastPosTime = getTimeMs()
  end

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

  if not lastMarkedPos or getDistanceBetween(p, lastMarkedPos) >= 1 then
    markVisitedArea(p)
    lastMarkedPos = copyPosition(p)
  end

  local nowMs = getTimeMs()

  local nextIndex = syncRoute(p)

  if not lastPos or getDistanceBetween(p, lastPos) >= 1 then
    if lastPos then

      local previous = lastPos
      if nextIndex then
        for i = routeIndex, nextIndex - 1 do
          table.insert(trail, 1, getTileKey(previous))
          if #trail > 8 then table.remove(trail) end
          if i < nextIndex - 1 then
            previous = stepPosition(previous, route[i])
            markVisitedArea(previous)
          end
        end
      elseif getDistanceBetween(p, previous) == 1 then
        table.insert(trail, 1, getTileKey(previous))
        if #trail > 8 then table.remove(trail) end
      else
        trail = {}
      end
      lastMoveVector = {x = p.x - previous.x, y = p.y - previous.y}
    end
    lastPos = copyPosition(p)
    lastPosTime = nowMs
    stuckStreak = 0
  end

  if currentTarget and getDistanceBetween(p, currentTarget) == 0 then
    pathFailCounts[getTileKey(currentTarget)] = nil
    currentTarget, route = nil, nil
    currentStatus = "Arrived"
  elseif currentTarget then

    if not routeClear(p, nextIndex) then
      currentTarget, route = nil, nil
      stopCurrentWalk()
      nextDecision = nowMs + 200
      currentStatus = nextIndex and "Route blocked - replanning" or "Position changed - replanning"
      return
    end
    routeIndex = nextIndex
  end

  if currentTarget then
    local elapsedStill = nowMs - lastPosTime
    if elapsedStill < 2000 then
      currentStatus = routeIndex == 1 and "Starting walk" or "Walking"
      return
    else

      rejectStep()
      stopCurrentWalk()
      currentStatus = "Stuck detected"
      local key = getTileKey(currentTarget)
      local fails = (pathFailCounts[key] or 0) + 1
      pathFailCounts[key] = fails
      if fails >= 2 then
        blockedScanTries[key] = 5
        pathFailCounts[key] = nil
      end
      currentTarget = nil
      stuckStreak = stuckStreak + 1
      lastPosTime = nowMs
      return
    end
  end

  if nowMs < nextDecision then return end

  for key, tries in pairs(blockedScanTries) do
    if tries > 1 then
      blockedScanTries[key] = tries - 1
    else
      blockedScanTries[key] = nil
    end
  end
  for key, untilMs in pairs(retryAfter) do
    if untilMs <= nowMs then retryAfter[key] = nil end
  end

  local dest, dirs = planRoute(p)
  if dest then
    startWalk(dest, dirs)
  else
    currentStatus = "Waiting for an exit"
    nextDecision = nowMs + 750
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

  local here = pos()
  if currentTarget and not routeClear(here, syncRoute(here)) then
    stopCurrentWalk()
    currentTarget = nil
    currentStatus = "Avoiding Awk effect"
  end
end)

end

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
    local failedKey = rejectStep()
    stopCurrentWalk()
    if isHouseMsg then

      if failedKey then
        uninvitedHouseTiles[failedKey] = true
        saveSettings()
      end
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

refreshStatus = function()
  if not settingsWindow or not settingsWindow:isVisible() then return end
  if prompt and getTimeMs() >= expires then
    prompt = nil
    feedback()
  end
  local p = pos()
  local targetStr = "None"
  if currentTarget and p then
    targetStr = currentTarget.x .. "," .. currentTarget.y .. "," .. currentTarget.z .. " (" .. getDistanceBetween(p, currentTarget) .. " tiles)"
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

  settingsWindow.statusBox.lblStatus:setText(config.enabled and currentStatus or "Paused")
  settingsWindow.statusBox.lblTarget:setText("Destination: " .. targetStr)
  settingsWindow.statusBox.lblStats:setText("Visited: " .. visitedCount .. " | Blocked: " .. blockedCount .. " | Houses: " .. houseCount)
end
every(500, refreshStatus)

every(30000, function()
  pruneMemory()
end)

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
