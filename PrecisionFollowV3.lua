local manager = script_bot or {}
if manager.PrecisionFollowV3_resume then
  manager.PrecisionFollowV3_resume()
  return
end
local panelName = "PrecisionFollowV3"
storage[panelName] = storage[panelName] or {}
if type(storage[panelName].enabled) ~= 'boolean' then
  storage[panelName].enabled = false
end

storage[panelName].leaders = storage[panelName].leaders or {}
storage[panelName].leaders.followName = storage[panelName].leaders.followName or "Follow name"
storage[panelName].leaders.followDistance = storage[panelName].leaders.followDistance or 2

storage[panelName].delays = storage[panelName].delays or {}
storage[panelName].delays.gameFollow = storage[panelName].delays.gameFollow or 1000
storage[panelName].delays.use = storage[panelName].delays.use or 500
storage[panelName].delays.walk = storage[panelName].delays.walk or 100
storage[panelName].delays.followStop = storage[panelName].delays.followStop or 3500

storage[panelName].other = storage[panelName].other or {}
storage[panelName].other.ropeId = storage[panelName].other.ropeId or 3003
storage[panelName].other.tab = storage[panelName].other.tab or "Main"

storage[panelName].spells = storage[panelName].spells or {}
storage[panelName].spells.magicRope = storage[panelName].spells.magicRope or "Exani Tera"
storage[panelName].spells.levitateUp = storage[panelName].spells.levitateUp or "Exani Hur Up"
storage[panelName].spells.levitateDown = storage[panelName].spells.levitateDown or "Exani Hur Down"

local cfg = storage[panelName]
local function trimmed(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
local function getFollowName() return trimmed(cfg.leaders.followName):lower() end
local function validTab()
  local name = trimmed(cfg.other.tab)
  return name ~= "" and name or "Main"
end
cfg.leaders.followDistance = math.max(1, math.min(5, math.floor(tonumber(cfg.leaders.followDistance) or 2)))
local FloorChangers = {
  RopeSpots = {
    Up = {386, 421},
    Down = {}
  },
  Use = {
    Up = {1628, 1629, 1631, 1632, 1638, 1640, 1642,
                   1664, 1644, 1646, 1646, 1648, 1650, 1651,
                   1653, 1654, 1656, 1658, 1660, 1662, 1664,
                   1666, 1668, 1669, 1671, 1672, 1674, 1676,
                   1678, 1680, 1682, 1683, 1685, 1687, 1689,
                   1691, 1692, 1694, 1696, 1698, 5097, 5098,
                   5100, 5102, 5104, 5106, 5107, 5109, 5111,
                   5113, 5115, 5116, 5118, 5120, 5122, 5124,
                   5125, 5127, 5129, 5131, 5133, 5134, 5136,
                   5137, 5139, 5140, 5142, 5143, 5277, 5278,
                   5280, 5281, 5283, 5285, 5287, 5289, 5291,
                   5293, 5514, 5516, 6191, 6192, 6194, 6195,
                   6197, 6199, 6201, 6203, 6205, 6207, 6248,
                   6249, 6251, 6252, 6254, 6256, 6258, 6260,
                   6262, 6264, 6891, 6892, 6894, 6896, 6898,
                   6900, 6901, 6903, 6905, 6907, 7033, 7034,
                   7036, 7038, 7040, 7042, 7043, 7075, 7047,
                   7049, 7711, 7712, 7714, 7715, 7717, 7719,
                   7721, 7723, 7725, 7727, 8249, 8250, 8252,
                   8253, 8255, 8257, 8259, 8261, 8263, 8265,
                   8351, 8352, 8354, 8355, 8357, 8359, 8361,
                   8363, 8365, 8367, 9351, 9352, 9354, 9355,
                   9359, 9361, 9363, 9365, 9367, 9551, 9552,
                   9554, 9556, 9558, 9560, 9561, 9563, 9565,
                   9567, 9858, 9859, 9863, 9865, 9867, 9868,
                   9872, 9874, 11232, 11233, 11237, 11239, 11241,
                   11242, 11246, 11248, 13135, 13136, 13142, 13143,
                   17560, 17561, 17563, 17565, 17567, 17569, 17570,
                   17572, 17574, 17576, 17700, 17701, 17703, 17705,
                   17707, 17709, 17710, 17712, 17714, 17716, 17993,
                   17994, 17996, 17998, 18000, 18002, 18003, 18005,
                   18007, 18009, 29443, 20444, 20446, 20448, 20450,
                   20452, 20453, 20455, 20457, 20459, 22502, 22504,
                   22506, 22508, 24541, 24543, 28364, 28365, 28366,
                   28367, 28519, 28658, 28659, 30033, 30034, 30037,
                   30038, 30041, 30043, 30045, 30047, 30049, 30051,
                   30772, 30773, 30774, 30775, 30833, 30834, 80835,
                   30836, 30849, 30850, 30851, 30852, 31494, 31495,
                   31568, 31570, 31663, 31665, 33271, 33273, 33335,
                   33336, 34221, 34223, 34635, 34636, 34638, 34639,
                   34641, 34642, 34644, 34645, 34936, 34937, 34938,
                   34939, 37981, 37982, 37983, 37984, 39351, 39352,
                   39660, 39661, 39934, 39935, 39936, 39937, 42624,
                   43625, 43626, 43627, 42744, 43932, 43933, 43934,
                   43935, 43936, 43937, 43938, 43939, 43952, 43953,
                   11139, 13279, 13294, 8615, 1968, 12023, 20474,
                   20475, 1948},
     Down = {435}
  }
}

local active, generation = true, 0
local trail, crossings = {}, {}
local leader, lastPos
local nextWalk, nextUse, standTime = 0, 0, now

local function running()
  return active and cfg.enabled and getFollowName() ~= "" and getFollowName() ~= "follow name"
end

local function isLeader(c)
  return c and c ~= player and c:getName():lower() == getFollowName()
end

local function remember(c, p)
  if not p then return end
  if lastPos and lastPos.z ~= p.z then
    crossings[lastPos.z] = {pos=lastPos, up=p.z < lastPos.z, dir=c:getDirection(), time=now}
    trail = {}
  end
  crossings[p.z] = nil
  lastPos = p
  leader = c
end

local function followCrossing(p, step)
  local dir = step.up and "Up" or "Down"
  if now < nextUse then return end
  for radius = 0, 1 do
    for x = -radius, radius do
      for y = -radius, radius do
        if radius == 0 or x ~= 0 or y ~= 0 then
          local tile = g_map.getTile({x=step.pos.x+x, y=step.pos.y+y, z=p.z})
          local ground = tile and tile:getGround()
          local thing = tile and tile:getTopUseThing()
          if ground and table.find(FloorChangers.RopeSpots[dir], ground:getId()) then
            nextUse = now + cfg.delays.use
            if findItem(cfg.other.ropeId) then
              useWith(cfg.other.ropeId, ground)
            elseif cfg.spells.magicRope ~= "" then
              say(cfg.spells.magicRope)
            end
            return
          end
          if thing and table.find(FloorChangers.Use[dir], thing:getId()) then
            nextUse = now + cfg.delays.use
            g_game.use(thing)
            return
          end
        end
      end
    end
  end
  local spell = step.up and cfg.spells.levitateUp or cfg.spells.levitateDown
  if not step.dir or spell == "" then return end
  nextUse = now + math.max(250, cfg.delays.use)
  local version = generation
  turn(step.dir)
  schedule(200, function()
    if running() and generation == version and posz() == p.z and crossings[p.z] == step then
      say(spell)
    end
  end)
end

local function doFollow()
  if not running() or now < nextWalk then return end
  local p = player:getPosition()
  if not p then return end
  if not leader then
    local c = getCreatureByName(trimmed(cfg.leaders.followName))
    if isLeader(c) then remember(c, c:getPosition()) end
  end
  local target = leader and leader:getPosition()
  if not target then leader = nil end
  local precision = cfg.leaders.followDistance
  if target and target.z == p.z then
    crossings[p.z] = nil
    if getDistanceBetween(p, target) <= precision then return end
    if #trail >= precision then
      target = trail[#trail - precision + 1]
      if target.z ~= p.z then return end
      local tile = g_map.getTile(target)
      precision = (tile and not tile:hasCreature()) and 0 or 1
      trail = {}
    elseif now - standTime < cfg.delays.gameFollow then
      return
    end
  else
    local step = crossings[p.z]
    if step and now - step.time > 10000 then crossings[p.z], step = nil, nil end
    target = step and step.pos or lastPos
    if not target or target.z ~= p.z then return end
    local dist = getDistanceBetween(p, target)
    if step and dist <= 1 then
      followCrossing(p, step)
      return
    end
    if dist == 0 then return end
    precision = 0
  end
  local options = {ignoreNonPathable=true, precision=precision, ignoreCreatures=true}
  if findPath(p, target, 70, options) then
    autoWalk(target, 70, options)
    nextWalk = now + cfg.delays.walk
  else
    nextWalk = now + cfg.delays.followStop
  end
end

local function restart()
  generation = generation + 1
  leader, lastPos, trail, crossings = nil, nil, {}, {}
  nextWalk, nextUse, standTime = 0, 0, now
  local version = generation
  local function tick()
    if version ~= generation or not running() then return end
    doFollow()
    schedule(50, tick)
  end
  tick()
end

g_ui.importStyleFromString([[
PFV3Settings < MainWindow
  !text: tr('Precision Follow Settings')
  color: orange
  size: 422 380
  @onEscape: self:hide()

  PFV3LeadersPanel
    id: leaders
    anchors.top: parent.top
    anchors.horizontalCenter: parent.horizontalCenter
    margin-top: 6

  UILabel
    anchors.top: parent.top
    anchors.left: parent.left
    font: verdana-11px-rounded
    margin-left: 5
    text: Leaders
    color: #884B36

  PFV3DelaysPanel
    id: delays
    anchors.top: leaders.bottom
    anchors.left: parent.left
    margin-top: 15

  UILabel
    anchors.top: leaders.bottom
    anchors.left: parent.left
    font: verdana-11px-rounded
    margin-top: 9
    margin-left: 5
    text: Delays
    color: #884B36

  PFV3OtherPanel
    id: other
    anchors.top: delays.bottom
    anchors.left: parent.left
    margin-top: 15

  UILabel
    anchors.top: delays.bottom
    anchors.left: parent.left
    font: verdana-11px-rounded
    margin-top: 9
    margin-left: 5
    text: Other
    color: #884B36

  PFV3SpellsPanel
    id: spells
    anchors.top: other.bottom
    anchors.left: parent.left
    margin-top: 15

  UILabel
    anchors.top: other.bottom
    anchors.left: parent.left
    font: verdana-11px-rounded
    margin-top: 9
    margin-left: 5
    text: Spells
    color: #884B36

  Button
    size: 45 21
    !text: tr('Close')
    font: cipsoftFont
    anchors.left: parent.left
    anchors.bottom: parent.bottom
    margin-top: 15
    margin-left: 347
    @onClick: self:getParent():hide()

PFV3ToolTipLabel < UIWidget
  font: verdana-11px-rounded
  color: orange
  height: 14
  text-align: center

PFV3LeadersPanel < Panel
  id: leaders
  image-source: /images/ui/panel_flat
  image-border: 6
  size: 392 64

  PFV3ToolTipLabel
    id: followNameLabel
    anchors.left: parent.left
    anchors.top: parent.top
    margin-top: 15
    margin-left: 10
    font: verdana-11px-rounded
    text: Follow Name
    tooltip: Player name that you will follow

  BotTextEdit
    id: followName
    anchors.left: followNameLabel.left
    anchors.top: parent.top
    margin-left: 98
    margin-top: 13
    height: 17
    width: 90
    font: verdana-11px-rounded

  PFV3ToolTipLabel
    id: followDistanceLabel
    anchors.left: followName.right
    anchors.top: followNameLabel.top
    margin-left: 15
    font: verdana-11px-rounded
    text: Distance
    tooltip: How many tiles away before follower starts walking (1-5)

  HorizontalScrollBar
    id: followDistance
    anchors.left: followDistanceLabel.left
    anchors.top: followDistanceLabel.bottom
    margin-top: 2
    width: 90
    minimum: 1
    maximum: 5
    step: 1

  UILabel
    id: followDistanceValue
    anchors.left: followDistance.right
    anchors.top: followDistance.top
    margin-left: 4
    width: 16
    height: 17
    font: verdana-11px-rounded
    color: orange
    text: 2


PFV3SpellsPanel < Panel
  id: spells
  image-source: /images/ui/panel_flat
  image-border: 6
  size: 392 74

  PFV3ToolTipLabel
    id: magicRopeLabel
    anchors.left: parent.left
    anchors.top: parent.top
    margin-top: 15
    margin-left: 10
    font: verdana-11px-rounded
    text: Magic Rope
    tooltip: Ex. exani tera

  BotTextEdit
    id: magicRope
    anchors.left: magicRopeLabel.left
    anchors.top: parent.top
    margin-left: 98
    margin-top: 13
    height: 17
    width: 90
    font: verdana-11px-rounded

  PFV3ToolTipLabel
    id: levitateUpLabel
    anchors.top: magicRopeLabel.top
    anchors.left: magicRope.left
    margin-left: 105
    font: verdana-11px-rounded
    text: Levitate Up
    tooltip: Ex. exani hur up

  BotTextEdit
    id: levitateUp
    anchors.left: levitateUpLabel.left
    anchors.top: magicRope.top
    margin-left: 80
    height: 17
    width: 90
    font: verdana-11px-rounded

  PFV3ToolTipLabel
    id: levitateDownLabel
    anchors.left: magicRopeLabel.left
    anchors.top: magicRopeLabel.top
    margin-top: 30
    font: verdana-11px-rounded
    text: Levitate Down
    tooltip: Ex. exani hur down

  BotTextEdit
    id: levitateDown
    anchors.left: levitateDownLabel.left
    anchors.top: magicRope.bottom
    margin-top: 14
    margin-left: 98
    height: 17
    width: 90
    font: verdana-11px-rounded

PFV3DelaysPanel < Panel
  id: delays
  image-source: /images/ui/panel_flat
  image-border: 6
  size: 392 74

  PFV3ToolTipLabel
    id: gameFollowLabel
    anchors.left: parent.left
    anchors.top: parent.top
    margin-top: 15
    margin-left: 10
    font: verdana-11px-rounded
    text: Game Follow
    tooltip: Delay to use follow from the game

  BotTextEdit
    id: gameFollow
    anchors.left: gameFollowLabel.left
    anchors.top: parent.top
    margin-left: 98
    margin-top: 13
    height: 17
    width: 90
    font: verdana-11px-rounded

  PFV3ToolTipLabel
    id: useLabel
    anchors.top: gameFollowLabel.top
    anchors.left: gameFollow.left
    font: verdana-11px-rounded
    margin-left: 105
    text: Use Things
    tooltip: Delay to use things

  BotTextEdit
    id: use
    anchors.top: gameFollow.top
    anchors.left: useLabel.left
    margin-left: 80
    height: 17
    width: 90
    font: verdana-11px-rounded

  PFV3ToolTipLabel
    id: walkDelayLabel
    anchors.left: gameFollowLabel.left
    anchors.top: gameFollowLabel.top
    margin-top: 30
    font: verdana-11px-rounded
    text: Walk
    tooltip: Additional delay to walking

  BotTextEdit
    id: walk
    anchors.left: walkDelayLabel.left
    anchors.top: gameFollow.bottom
    margin-left: 98
    margin-top: 14
    height: 17
    width: 90
    font: verdana-11px-rounded

  PFV3ToolTipLabel
    id: followStopDelayLabel
    anchors.top: walkDelayLabel.top
    anchors.left: walk.left
    font: verdana-11px-rounded
    margin-left: 105
    text: Follow Stop
    tooltip: When the path to the player that you follow is blocked, follow stops for a while

  BotTextEdit
    id: followStop
    anchors.top: walk.top
    anchors.left: followStopDelayLabel.left
    margin-left: 80
    height: 17
    width: 90
    font: verdana-11px-rounded

PFV3OtherPanel < Panel
  id: other
  image-source: /images/ui/panel_flat
  image-border: 6
  size: 392 44

  PFV3ToolTipLabel
    id: tabLabel
    anchors.left: parent.left
    anchors.top: parent.top
    margin-top: 15
    margin-left: 10
    font: verdana-11px-rounded
    text: Tab Name
    tooltip: Script will show in this tab

  BotTextEdit
    id: tab
    anchors.left: tabLabel.left
    anchors.top: parent.top
    margin-left: 98
    margin-top: 14
    height: 17
    width: 90
    font: verdana-11px-rounded

  PFV3ToolTipLabel
    id: ropeLabel
    anchors.left: tab.left
    anchors.top: tabLabel.top
    margin-left: 105
    font: verdana-11px-rounded
    text: Rope ID
    tooltip: Rope Item id

  BotTextEdit
    id: ropeId
    anchors.left: ropeLabel.left
    anchors.top: tab.top
    margin-left: 80
    height: 17
    width: 90
    font: verdana-11px-rounded
]])

local panel = setupUI([[
Panel
  height: 19

  BotSwitch
    id: title
    anchors.top: parent.top
    anchors.left: parent.left
    text-align: center
    width: 115
    !text: tr('Precision Follow V3')

  Button
    id: setup
    anchors.top: prev.top
    anchors.left: prev.right
    anchors.right: parent.right
    margin-left: 3
    height: 17
    text: Setup
]], getTab(validTab()) or getTab("Main"))
panel:setId(panelName)
panel.title:setOn(cfg.enabled)
panel.title.onClick = function(widget)
  cfg.enabled = not cfg.enabled
  widget:setOn(cfg.enabled)
  restart()
end

local settingsWindow
panel.setup.onClick = function()
  if settingsWindow then
    settingsWindow:show()
    settingsWindow:raise()
    settingsWindow:focus()
    return
  end
  settingsWindow = UI.createWindow('PFV3Settings')
  settingsWindow.leaders.followName:setText(cfg.leaders.followName)
  settingsWindow.leaders.followName.onTextChange = function(_, text)
    cfg.leaders.followName = text
    restart()
  end
  local distSlider = settingsWindow.leaders.followDistance
  local distLabel  = settingsWindow.leaders.followDistanceValue
  distSlider:setValue(storage[panelName].leaders.followDistance)
  distLabel:setText(tostring(storage[panelName].leaders.followDistance))
  distSlider.onValueChange = function(widget, value)
    storage[panelName].leaders.followDistance = value
    distLabel:setText(tostring(value))
  end

  local function numeric(widget, section, key, min, max)
    widget:setText(tostring(section[key]))
    widget.onTextChange = function(_, text)
      local n = tonumber(text)
      if n and n >= min and n <= max then section[key] = math.floor(n) end
    end
  end
  for key in pairs(cfg.delays) do
    if settingsWindow.delays[key] then numeric(settingsWindow.delays[key], cfg.delays, key, 0, 60000) end
  end
  numeric(settingsWindow.other.ropeId, cfg.other, "ropeId", 1, 65535)
  local function bindText(widget, section, key)
    widget:setText(section[key])
    widget.onTextChange = function(_, text) section[key] = text end
  end
  bindText(settingsWindow.other.tab, cfg.other, "tab")
  for _, key in ipairs({"magicRope", "levitateUp", "levitateDown"}) do
    bindText(settingsWindow.spells[key], cfg.spells, key)
  end
  settingsWindow:show()
  settingsWindow:raise()
  settingsWindow:focus()
end

onCreaturePositionChange(function(c, newPos, oldPos)
  if not running() then return end
  if c == player then
    standTime = now
    if oldPos and newPos and oldPos.z ~= newPos.z then
      crossings[oldPos.z] = nil
      trail = {}
    end
    return
  end
  if not isLeader(c) then return end
  if oldPos then lastPos = oldPos end
  if not newPos then leader = nil return end
  remember(c, newPos)
  if oldPos and oldPos.z == newPos.z and newPos.z == posz() then
    table.insert(trail, oldPos)
    if #trail > 5 then table.remove(trail, 1) end
  end
end)

onCreatureAppear(function(c)
  if running() and isLeader(c) then remember(c, c:getPosition()) end
end)

onCreatureDisappear(function(c)
  if running() and isLeader(c) then leader = nil end
end)

function manager.PrecisionFollowV3_stop()
  active = false
  restart()
  panel:hide()
  if settingsWindow then settingsWindow:hide() end
end

function manager.PrecisionFollowV3_resume()
  active = true
  panel:show()
  restart()
end

restart()
