local function showAnimated(w)
  if script_bot and script_bot.showWindow then script_bot.showWindow(w) else w:show() end
end
local function hideAnimated(w)
  if script_bot and script_bot.hideWindow then script_bot.hideWindow(w) else w:hide() end
end
local function isAnimatedOpen(w)
  if script_bot and script_bot.isWindowOpen then return script_bot.isWindowOpen(w) end
  return w:isVisible()
end
local manager = script_bot or {}
if manager.AutoUse_resume then
  manager.AutoUse_resume()
  return
end
local running = true
local total = 5
local cfg = storage.pulseInventoryV1 or {enabled=false, slots={}}
storage.pulseInventoryV1 = cfg
local due, cursor, nextAction = {}, 1, 0
local bar = setupUI([[
Panel
  height: 23

  Button
    id: setup
    anchors.right: parent.right
    anchors.top: parent.top
    size: 54 21
    text: Setup

  BotSwitch
    id: power
    anchors.left: parent.left
    anchors.right: setup.left
    anchors.top: parent.top
    margin-right: 3
    height: 21
    text-align: center
    text: Auto Use
]])

local header = manager.setupHeader and manager.setupHeader("PulseInventoryWindow", "Auto Use", 448, 406) or [[
PulseInventoryWindow < MainWindow
  size: 404 320
  text: Auto Use

]]
g_ui.loadUIFromString([[
AutoUseRow < Panel
  height: 36

  BotItem
    id: slot
    anchors.left: parent.left
    anchors.top: parent.top
    size: 36 36
    virtual: true

  BotTextEdit
    id: secs
    anchors.verticalCenter: parent.verticalCenter
    anchors.left: slot.right
    margin-left: 8
    size: 64 22
    text-align: center

  Button
    id: mode
    anchors.verticalCenter: parent.verticalCenter
    anchors.left: secs.right
    margin-left: 6
    size: 104 22
    text: Use
    tooltip: Click to cycle through Use, Self and Use on item.

  BotItem
    id: targetSlot
    anchors.verticalCenter: parent.verticalCenter
    anchors.left: mode.right
    margin-left: 6
    size: 36 36
    virtual: true
    visible: false
    tooltip: Select the inventory item to use this item on.

  BotSwitch
    id: state
    anchors.verticalCenter: parent.verticalCenter
    anchors.left: mode.right
    margin-left: 50
    size: 56 22
    text-align: center
    text: On

  Button
    id: clear
    anchors.verticalCenter: parent.verticalCenter
    anchors.left: state.right
    anchors.right: parent.right
    margin-left: 6
    height: 22
    text: Clear

]] .. header .. [[
  Panel
    id: header
    anchors.top: parent.top
    anchors.left: parent.left
    anchors.right: parent.right
    height: 16

    Label
      id: colItem
      color: #f5ce99
      text-align: left
      anchors.top: parent.top
      anchors.left: parent.left
      width: 44
      height: 16
      text: Item

    Label
      id: colTime
      color: #f5ce99
      text-align: left
      anchors.top: parent.top
      anchors.left: colItem.right
      width: 70
      height: 16
      text: Seconds

    Label
      id: colMode
      color: #f5ce99
      text-align: left
      anchors.top: parent.top
      anchors.left: colTime.right
      width: 110
      height: 16
      text: Action

    Label
      id: colTarget
      color: #f5ce99
      text-align: left
      anchors.top: parent.top
      anchors.left: colMode.right
      width: 44
      height: 16
      text: Target

    Label
      id: colState
      color: #f5ce99
      text-align: left
      anchors.top: parent.top
      anchors.left: colTarget.right
      width: 56
      height: 16
      text: State

  AutoUseRow
    id: row1
    anchors.top: header.bottom
    anchors.left: parent.left
    anchors.right: parent.right
    margin-top: 4

  AutoUseRow
    id: row2
    anchors.top: row1.bottom
    anchors.left: parent.left
    anchors.right: parent.right
    margin-top: 4

  AutoUseRow
    id: row3
    anchors.top: row2.bottom
    anchors.left: parent.left
    anchors.right: parent.right
    margin-top: 4

  AutoUseRow
    id: row4
    anchors.top: row3.bottom
    anchors.left: parent.left
    anchors.right: parent.right
    margin-top: 4

  AutoUseRow
    id: row5
    anchors.top: row4.bottom
    anchors.left: parent.left
    anchors.right: parent.right
    margin-top: 4

  HorizontalSeparator
    id: rule
    anchors.bottom: closeBtn.top
    anchors.left: parent.left
    anchors.right: parent.right
    margin-bottom: 8

  Button
    id: closeBtn
    anchors.bottom: parent.bottom
    anchors.right: parent.right
    size: 78 26
    color: #fff1dc
    text: Close
    tooltip: Close and save settings.

  Label
    id: note
    anchors.verticalCenter: closeBtn.verticalCenter
    anchors.left: parent.left
    anchors.right: closeBtn.left
    margin-right: 8
    height: 16
]])

local createSetup = manager.createSetupWindow or UI.createWindow
local win = createSetup("PulseInventoryWindow")
win:hide()
local rows = {win.row1, win.row2, win.row3, win.row4, win.row5}
local draft = {}
local function updateBar()
  bar.power:setOn(cfg.enabled)
end
local function note(msg)
  win.note:setText(msg or "Changes save on close.")
end
local function paint(i)
  local s=draft[i]
  local row=rows[i]
  row.mode:setText(s.itemTarget and "Use on item" or s.selfTarget and "Self" or "Use")
  row.targetSlot:setVisible(s.itemTarget == true)
  row.state:setOn(s.active)
  row.state:setText(s.active and "On" or "Off")
end
local function render()
  for i=1,total do
    local s=draft[i]
    local row=rows[i]
    row.slot:setItemId(s.id)
    row.targetSlot:setItemId(s.targetId or 0)
    row.secs:setText(tostring(s.seconds))
    paint(i)
  end
  note()
end
local function blank() return {id=0,seconds=60,active=true,selfTarget=false,itemTarget=false,targetId=0} end
for i=1,total do
  local row=rows[i]
  row.mode.onClick=function()
    local s=draft[i]
    s.selfTarget, s.itemTarget = not s.selfTarget and not s.itemTarget, s.selfTarget == true
    note()
    paint(i)
  end
  row.state.onClick=function()
    local s=draft[i]
    s.active=not s.active
    paint(i)
  end
  row.clear.onClick=function()
    draft[i]=blank()
    row.slot:setItemId(0)
    row.targetSlot:setItemId(0)
    row.secs:setText("60")
    paint(i)
    note()
  end
end
local function collect()
  for i=1,total do
    local s=draft[i]
    local row=rows[i]
    s.id=row.slot:getItemId() or 0
    s.targetId=row.targetSlot:getItemId() or 0
    if s.id>0 and s.itemTarget and s.targetId<=0 then
      note("Row "..i.." needs a target item.")
      return false
    end
    local sec=tonumber(row.secs:getText())
    if not sec or sec<1 or sec>86400 or sec%1~=0 then
      if s.id>0 then
        note("Row "..i.." needs 1 to 86400s.")
        return false
      end
      sec=60
    end
    s.seconds=sec
  end
  return true
end
bar.setup.onClick=function()
  if not isAnimatedOpen(win) then
    draft={}
    for i=1,total do
      local s=cfg.slots[i] or blank()
      draft[i]={id=s.id,seconds=s.seconds,active=s.active,selfTarget=s.selfTarget,
        itemTarget=s.itemTarget == true,targetId=s.targetId or 0}
    end
    render()
    showAnimated(win)
  end
  win:raise()
  win:focus()
end
local function saveAndClose()
  if not collect() then return end
  local seen={}
  for i,s in ipairs(draft) do
    if s.id>0 then
      if seen[s.id] then
        note("Duplicate #"..s.id.." in rows "..seen[s.id].." & "..i..".")
        return
      end
      seen[s.id]=i
    end
  end
  for i,s in ipairs(draft) do
    local old=cfg.slots[i]
    if not old or old.id~=s.id or old.seconds~=s.seconds or
        old.selfTarget~=s.selfTarget or old.itemTarget~=s.itemTarget or
        old.targetId~=s.targetId then due[i]=nil end
  end
  for i=1,total do cfg.slots[i]=draft[i] end
  hideAnimated(win)
  updateBar()
end
win.onEscape=saveAndClose
win.closeBtn.onClick=saveAndClose
bar.power.onClick=function()
  cfg.enabled=not cfg.enabled
  updateBar()
end
updateBar()

function manager.AutoUse_stop()
  running=false
  win:hide()
  bar:hide()
end
function manager.AutoUse_resume()
  running=true
  bar:show()
  updateBar()
end

macro(200,function()
  if not running or not cfg.enabled or isAnimatedOpen(win) or now<nextAction then return end
  for offset=0,total-1 do
    local i=(cursor-1+offset)%total+1
    local s=cfg.slots[i]
    if s and s.active and s.id>0 and now>=(due[i] or 0) then
      local item=findItem(s.id)
      local target
      if item and s.itemTarget and (s.targetId or 0)>0 then
        target=findItem(s.targetId)
      end
      if item and (not s.itemTarget or target) then
        cursor=i%total+1
        nextAction=now+1000
        due[i]=now+s.seconds*1000
        if s.itemTarget then
          g_game.useWith(item,target)
        elseif s.selfTarget then
          g_game.useWith(item,player)
        else
          g_game.use(item)
        end
        return
      end
      due[i]=now+2000
    end
  end
end)
