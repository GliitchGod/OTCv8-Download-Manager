-- Ground reward bags. Only the exact bag opened here may be discarded.
local manager = script_bot or {}
if manager.RewardBags_resume then manager.RewardBags_resume() return end
local settings = downloadOptions or {}
local BAG, MARK = 19202, "EMPTY BAGS"
local active, enabled = true, false
local drop, job, openingBack, idleUntil
local ui = setupUI([[
Panel
  height: 41

  BotSwitch
    id: power
    anchors.top: parent.top
    anchors.left: parent.left
    anchors.right: parent.right
    height: 21
    text: Reward Bags
    text-align: center
    tooltip: Empty nearby bags into your backpack. Mark a tile for empty bags.

  Label
    id: status
    anchors.top: power.bottom
    anchors.left: parent.left
    anchors.right: parent.right
    margin-top: 2
    height: 16
    font: cipsoftFont
    text-align: center
    color: #efc790
]])

local function status(text)
  if ui.status:getText() ~= text then ui.status:setText(text) end
end
local function same(a,b)
  return a and b and a.x == b.x and a.y == b.y and a.z == b.z
end
local function distance(a,b)
  return math.max(math.abs(a.x-b.x),math.abs(a.y-b.y))
end
local function unmark()
  local tile = drop and g_map.getTile(drop)
  if tile and tile:getText() == MARK then tile:setText("") end
  drop = nil
end
local function isOpen(c)
  return c and getContainer(c:getId()) == c
end
local function finish(message)
  if job and isOpen(job.source) then g_game.close(job.source) end
  job = nil
  idleUntil = now + 600
  status(message)
end
local function stop(message)
  enabled = false
  ui.power:setOn(false)
  openingBack = nil
  finish(message)
end
ui.power.onClick = function()
  if enabled then stop("Off") return end
  enabled = true
  ui.power:setOn(true)
  status(drop and "Looking for bags" or "Mark tile with "..(settings.key or "F10"))
end
ui.power:setOn(false)
status("Off")

onKeyDown(function(keys)
  if not active or not enabled or keys:lower() ~= (settings.key or "F10"):lower() then return end
  local tile = getTileUnderCursor()
  if not tile then return end
  local p = tile:getPosition()
  if same(p,drop) then
    unmark()
    finish("Mark a new tile")
    return
  end
  if p.z ~= posz() or not tile:getGround() or not tile:isWalkable() then
    status("Mark a clear floor tile")
    return
  end
  if job and same(p,job.pos) then status("Choose a different tile") return end
  unmark()
  drop = {x=p.x,y=p.y,z=p.z}
  tile:setText(MARK,"#ffda94")
  status("Drop tile marked")
end)

local function backpack()
  local back = getBack()
  if not back or back:getId() == BAG then status("Equip a backpack") return end
  local match
  for _,c in pairs(getContainers()) do
    local item = c:getContainerItem()
    if item and item:getId() == back:getId() and not c:hasParent() then
      if match then status("Close duplicate backpacks") return end
      match = c
    end
  end
  if match then openingBack = nil return match end
  if not openingBack then
    openingBack = now
    status("Opening backpack")
    g_game.open(back)
  elseif now-openingBack > 4000 then
    stop("Open backpack and restart")
  end
end

local function groundBag(p)
  local tile = g_map.getTile(p)
  local item = tile and tile:getTopUseThing()
  if item and item:getId() == BAG then return item end
end
local function search(here)
  for dx=-1,1 do
    for dy=-1,1 do
      local p = {x=here.x+dx,y=here.y+dy,z=here.z}
      local item = not same(p,drop) and groundBag(p)
      if item then
        local before = {}
        for _,c in pairs(getContainers()) do before[c:getId()] = true end
        job = {bag=item,pos=p,before=before,opened=now}
        status("Opening reward bag")
        job.expected = g_game.open(item)
        return
      end
    end
  end
  status("Waiting for nearby bags")
end

-- Ignore pre-existing bag windows. The server may assign a new container ID.
onContainerOpen(function(c)
  if not job or job.source or job.before[c:getId()] then return end
  local item = c:getContainerItem()
  if not item or item:getId() ~= BAG then return end
  if type(job.expected) == "number" and job.expected >= 0 and c:getId() ~= job.expected then return end
  job.source = c
end)

-- Page one can refill immediately with another identical stack.
local function sourceSize(c)
  return c:hasPages() and c:getSize() or c:getItemsCount()
end
local function amount(container,id)
  local n = 0
  for _,item in ipairs(container:getItems()) do
    if item:getId() == id then n = n + math.max(1,item:getCount()) end
  end
  return n
end

macro(250,function()
  if not active or not enabled or now < (idleUntil or 0) then return end
  if not drop then status("Mark tile with "..(settings.key or "F10")) return end
  local here = pos()
  if job and job.thrown then
    if groundBag(job.pos) ~= job.bag then finish("Empty bag moved")
    elseif now-job.thrown > 3500 then stop("Drop failed - check tile") end
    return
  end
  if job and (here.z ~= job.pos.z or distance(here,job.pos)>1 or groundBag(job.pos) ~= job.bag) then
    finish("Bag moved - checking again")
    return
  end
  local tile = here.z == drop.z and g_map.getTile(drop)
  if not tile or distance(here,drop)>5 or not tile:getGround() or not tile:canShoot(5) then
    status("Move closer to drop tile")
    return
  end
  if tile:getText() == "" then tile:setText(MARK,"#ffda94") end
  local dest = backpack()
  if not dest then return end
  if not job then search(here) return end
  local src = job.source
  if not src then
    if now-job.opened > 4000 then stop("Bag did not open") end
    return
  end
  if not isOpen(src) then finish("Bag closed") return end
  local pending = job.pending
  if pending then
    -- Wait for both server updates, including merges into existing stacks.
    if dest ~= pending.dest or sourceSize(src) ~= pending.left or
        amount(dest,pending.id) < pending.received then
      if now-pending.time > 4000 then stop("Transfer failed - check cap") end
      return
    end
    job.pending = nil
  end
  if src:hasPages() and src:getFirstIndex() ~= 0 then
    status("Return bag to page one")
    return
  end
  local item = src:getItem(0)
  if item then
    job.emptySince = nil
    local slot = dest:getItemsCount()
    if slot >= dest:getCapacity() then status("Main backpack full") return end
    local id,n = item:getId(),math.max(1,item:getCount())
    job.pending = {time=now,dest=dest,id=id,left=sourceSize(src)-1,received=amount(dest,id)+n}
    status("Looting reward bag")
    g_game.move(item,dest:getSlotPosition(slot),n)
    return
  end
  if src:getItemsCount() ~= 0 or (src:hasPages() and src:getSize() ~= 0) then
    status("Waiting for bag contents")
    return
  end
  if not job.emptySince then job.emptySince = now return end
  if now-job.emptySince < 400 then return end
  if tile:hasCreature() or not tile:isWalkable() then status("Drop tile blocked") return end
  job.thrown = now
  status("Moving empty bag")
  g_game.move(job.bag,drop,1)
end)

function manager.RewardBags_stop()
  active = false
  stop("Off")
  unmark()
  ui:hide()
end
function manager.RewardBags_resume()
  active = true
  ui:show()
end
