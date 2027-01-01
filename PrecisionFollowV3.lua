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

storage[panelName].spells = storage[panelName].spells or {}
storage[panelName].spells.magicRope = storage[panelName].spells.magicRope or "Exani Tera"
storage[panelName].spells.levitateUp = storage[panelName].spells.levitateUp or "Exani Hur Up"
storage[panelName].spells.levitateDown = storage[panelName].spells.levitateDown or "Exani Hur Down"

local cfg = storage[panelName]
cfg.leaders.voiceName = cfg.leaders.voiceName or ""
local function trimmed(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
local function getFollowName() return trimmed(cfg.leaders.followName):lower() end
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

local options = {
  {"walk","Route interval (ms)",100,50,3000},
  {"gameFollow","Far refresh (ms)",1000,100,5000},
  {"use","Item / spell delay (ms)",500,500,10000},
  {"followStop","Blocked retry (ms)",3500,250,15000},
  {"memory","Trail lifetime (sec)",90,15,600}
}
for _,f in ipairs(options) do
  cfg.delays[f[1]]=math.max(f[4],math.min(f[5],math.floor(tonumber(cfg.delays[f[1]]) or f[3])))
end
cfg.other.ropeId=tonumber(cfg.other.ropeId) or 3003
local function copy(p) return {x=p.x,y=p.y,z=p.z} end
local function same(a,b) return a and b and a.x==b.x and a.y==b.y and a.z==b.z end
local function dist(a,b)
  if not a or not b or a.z~=b.z then return math.huge end
  return math.max(math.abs(a.x-b.x),math.abs(a.y-b.y))
end
local function contains(ids,id)
  for _,v in ipairs(ids) do if v==id then return true end end
  return false
end
local active, generation = true, 0
local segments, last, seenAt, facing = {},nil,0,nil
local missing, heardUp, heardRope, departed
local turnSample,priorTile,lastStepAt
local function validTile(q)
  return q and type(q.x)=="number" and type(q.y)=="number" and type(q.z)=="number"
     and q.x>0 and q.x<65535 and q.y>0 and q.y<65535 and q.z>=0 and q.z<=15
end

local function landingDirection(a,b)
  local dx,dy=b.x-a.x,b.y-a.y
  if math.abs(dx)+math.abs(dy)~=1 then return nil end
  if dx==1 then return 1 elseif dx==-1 then return 3 end
  return dy==1 and 2 or 0
end
local state, visible = "Paused",false
local order, nextWalk, nextUse, failures, lastFailure = nil,0,0,0,nil
local function validName()
  local n=getFollowName()
  return n~="" and n~="follow name" and n~=player:getName():lower()
end
local function running() return active and cfg.enabled and validName() end
local function isLeader(c)
  return c and c~=player and c:isPlayer() and c:getName():lower()==getFollowName()
end
local function cancelWalk()
  if not order then return end
  order=nil
  if player.stopAutoWalk then pcall(function() player:stopAutoWalk() end) end
  if g_game.stop then pcall(g_game.stop) end
end
local lastIssue,issueAt,failedTile,avoidUntil=nil,0,nil,0
local function report(reason)
  if lastIssue and lastIssue:sub(1,8)=="Message:" and now-issueAt<3000 and reason:sub(1,8)~="Message:" then return end
  lastIssue,issueAt=reason,now
end
local function forget()
  lastIssue,failedTile=nil,nil
  generation=generation+1
  cancelWalk()
  missing,heardUp,heardRope,departed=nil,nil,nil,nil
  turnSample,priorTile=nil,nil
  segments,last,visible,facing={},nil,false,nil
  failures,lastFailure,nextWalk,nextUse=0,nil,0,0
end

if cfg.other.useUpIds==nil then
  local merged,seen={},{}
  for _,list in ipairs({"1948,2772,2773",cfg.other.ladderIds or "",cfg.other.useIds or ""}) do
    for id in tostring(list):gmatch("%d+") do
      if not seen[id] then merged[#merged+1]=id seen[id]=true end
    end
  end
  cfg.other.useUpIds=table.concat(merged,",")
end
local idFields={"portalIds","spotIds","useUpIds"}
local custom={}
local function rebuildIds()
  custom={}
  for _,key in ipairs(idFields) do
    custom[key]={}
    for id in tostring(cfg.other[key] or ""):gmatch("%d+") do custom[key][tonumber(id)]=true end
  end
  for _,id in ipairs(FloorChangers.Use.Up) do custom.useUpIds[id]=true end
end
cfg.other.portalIds=cfg.other.portalIds or "1387"
rebuildIds()
local doors={5007,8265,1629,1632,5129,6252,6249,7715,7712,7714,7719,6256,
  1669,1672,5125,5115,5124,17701,17710,1642,6260,5107,4912,6251,5291,1683,
  1696,1692,5006,2179,5116,11705,30772,30774,6248,5735,5732,5120,23873,
  5736,6264,5122,30049,30042,7727}
local function useUpId(id)
  return custom.useUpIds[id] or contains(doors,id)
end

-- Find the actual clicked item, not just the top thing on a tile.
local function itemAt(at,id)
  local tile=g_map.getTile(at)
  if not tile then return end
  local function matches(obj)
    return obj and (not obj.isItem or obj:isItem()) and obj:getId()==id
  end
  local top=tile:getTopUseThing()
  if matches(top) then return top end
  if tile.getItems then
    for _,obj in ipairs(tile:getItems()) do if matches(obj) then return obj end end
  end
  local ground=tile:getGround()
  if matches(ground) then return ground end
end

local function exactObject(at)
  local tile=g_map.getTile(at)
  if not tile then return end
  local ground=tile:getGround()
  local top=tile:getTopUseThing()
  local portal,spot,usable,door,down
  local function inspect(obj)
    if not obj or (obj.isItem and not obj:isItem()) then return end
    local id=obj:getId()
    if custom.portalIds[id] then portal=obj
    elseif custom.spotIds[id] or contains(FloorChangers.RopeSpots.Up,id) then spot=obj
    elseif contains(doors,id) then door=obj
    elseif useUpId(id) then usable=obj
    elseif contains(FloorChangers.Use.Down,id) then down=obj end
  end
  inspect(ground)
  if tile.getItems then for _,obj in ipairs(tile:getItems()) do inspect(obj) end end
  inspect(top)
  if portal then return "portal",portal end
  if spot then return "rope",spot end
  if door then
    if tile.isWalkable and tile:isWalkable(true) then return "open",door end
    return "door",door
  end
  -- All Use.Up IDs participate in door navigation. A non-walkable
  -- known object on the leader's trail is a blocking interaction;
  -- walkable ladders/switches remain normal use objects.
  if usable then
    if tile.isWalkable and not tile:isWalkable(true) then return "door",usable end
    return "use",usable
  end
  if down then return "down",down end
end

local function isPortal(at)
  return exactObject(at)=="portal"
end

local function record(c,q,observedJump)
  if not validTile(q) then return end
  if last and now-seenAt>cfg.delays.memory*1000 then forget() end
  departed=nil
  local returning=missing and same(last,missing.at) and now-missing.time<=1500
  local keepEntry=order and order.exactEntry and same(order.goal,last) and
      (q.z~=last.z or dist(last,q)>1)
  if (missing or (not visible and last)) and not keepEntry then

    cancelWalk()
    failures,lastFailure,nextWalk=0,nil,0
  end
  missing=nil
  if segments[1] and not same(segments[1].landing,q) then segments[1].landing=nil end
  local dir=c:getDirection()
  visible,seenAt=true,now
  if same(last,q) then facing=dir return end
  local seg=segments[#segments]
  if seg and last and q.z==last.z and dist(last,q)>1 and not seg.portal then
    local known=seg.onPortal or isPortal(last)
    if known or ((observedJump or returning) and not exactObject(last)) then
      seg.portal={at=copy(last),to=q.z,time=now,tries=0,portal=true,inferred=not known}
    end
  end
  if not seg or seg.z~=q.z then
    if seg and last then
      local heading=landingDirection(last,q)
      local heard=heardUp and same(heardUp.at,last) and now-heardUp.time<2000
      seg.exit={at=copy(last),portal=seg.onPortal or isPortal(last),to=q.z,dir=heading or (heard and heardUp.dir) or facing or dir,
                time=now,tries=0,heard=heard,preferUp=q.z==last.z-1 and (heard or heading~=nil)}
      heardUp=nil
    end
    seg={z=q.z,points={}}
    segments[#segments+1]=seg
    if #segments>12 then table.remove(segments,1) end
  end
  seg.onPortal=isPortal(q)
  priorTile=last and copy(last) or nil
  lastStepAt=now
  last,facing=copy(q),dir
  local points=seg.points
  points[#points+1]=last
  if #points>96 then table.remove(points,1) end
  if lastFailure and not order then nextWalk=0 end
end

local function lookupLeader()
  local c=getCreatureByName(trimmed(cfg.leaders.followName))
  local q=isLeader(c) and c:getPosition()
  if not validTile(q) or same(departed,q) then return nil end

  if missing and (same(q,missing.at) or same(q,missing.previous) or same(q,missing.source)) then return nil end
  return c,q
end
local function lost(c)
  visible=false
  if last then departed=copy(last) end
  if not last or missing or (segments[1] and same(last,segments[1].landing)) then return end

  local first=segments[1]
  local here=player:getPosition()
  if first and first.exit and here and last.z~=here.z then return end
  local portal=segments[#segments] and segments[#segments].onPortal
  local heard=not portal and heardUp and dist(heardUp.at,last)<=1 and now-heardUp.time<2000
  local origin=heard and heardUp.at or last
  local turn=turnSample and now-turnSample.time<1500 and dist(turnSample.at,origin)<=1
  local dir=(heard and heardUp.dir) or (turn and turnSample.dir) or facing or (c and c:getDirection())
  if not dir or dir>3 then dir=facing end

  local distance=dist(here,origin)
  local outward=priorTile and lastStepAt and now-lastStepAt<=500
      and dist(priorTile,origin)==1 and dist(here,priorTile)<distance
  local nearby=distance<=5 and not (distance>=5 and outward)
  missing={at=copy(origin),source=copy(last),previous=priorTile,portal=portal,
           assumeUp=nearby and not portal,lossDistance=distance,
           dir=dir,time=now,tries=0,confirmed=heard or false}
  nextWalk=0
end

local function arrive(z)
  if missing and missing.at.z~=z and segments[1] and not segments[1].exit then

    if z==missing.at.z-1 and (missing.upAttempts or 0)>0 and not visible then
      segments,last,heardUp={},nil,nil
      state="Looking upstairs"
    end
    missing=nil
  end

  if segments[2] and segments[2].z==z then
    table.remove(segments,1)
    if not segments[1].exit then
      segments[1].landing=copy(last)
      missing=nil
    end
  elseif segments[1] and segments[1].z~=z then
    for i=2,#segments do
      if segments[i].z==z then
        for j=1,i-1 do table.remove(segments,1) end
        break
      end
    end
  end
  generation=generation+1
  order,nextWalk,nextUse,failures,lastFailure=nil,0,0,0,nil
end
local function blocked(goal,reason)
  if order and order.click then
    failedTile,avoidUntil=order.click,now+3000
  end
  report(reason or "No route found")
  cancelWalk()
  failures=math.min(failures+1,6)
  lastFailure=copy(goal)
  nextWalk=now+math.min(cfg.delays.followStop,150*2^(failures-1))
  state=reason or "No route found"
end

local function clickDestination(p,goal,gap)
  if not player.autoWalk or goal.z~=p.z then return end
  local best,cost
  for x=-gap,gap do
    for y=-gap,gap do
      if gap==0 or x~=0 or y~=0 then
        local dest={x=goal.x+x,y=goal.y+y,z=p.z}
        local tile=g_map.getTile(dest)
        if not (now<avoidUntil and same(dest,failedTile)) and tile and tile.isWalkable and tile:isWalkable(false)
           and not (tile.hasCreature and tile:hasCreature()) then
          local dx,dy=dest.x-p.x,dest.y-p.y
          local rank=dx*dx+dy*dy
          if not cost or rank<cost then best,cost=dest,rank end
        end
      end
    end
  end
  return best
end

local function mapWalk(dest)
  local ok,accepted=pcall(function()
    return player:autoWalk(dest)
  end)
  return ok and accepted~=false
end

local offsets={[0]={0,-1},{1,0},{0,1},{-1,0},{1,-1},{1,1},{-1,1},{-1,-1}}
local function endpoint(p,path,q,gap)
  local dest=copy(p)
  for _,dir in ipairs(path) do
    local delta=offsets[dir]
    if not delta then return end
    dest.x,dest.y=dest.x+delta[1],dest.y+delta[2]
  end
  if dist(dest,q)>gap or (gap>0 and same(dest,q)) then return end
  return dest
end

local function routeTo(p,goal,gap,points)
  if order and order.exactEntry then cancelWalk() nextWalk=0 end
  if dist(p,goal)<=gap then cancelWalk() state="In position" return end
  local far=dist(p,goal)>6

  local function canCoast()

    if order.click and not order.via and now-order.issued<cfg.delays.gameFollow
       and dist(order.click,goal)<dist(p,goal) and dist(p,order.click)>1 then
      local dx,dy=order.click.x-p.x,order.click.y-p.y
      local gx,gy=goal.x-p.x,goal.y-p.y
      if dx*gx+dy*gy>0 and math.abs(dx*gy-dy*gx)<=math.max(math.abs(dx),math.abs(dy)) then return true end
    end
    if not far or dist(p,order.goal)<=order.gap+3 or dist(goal,order.goal)>=3 then return false end
    local x,y=order.goal.x-p.x,order.goal.y-p.y
    local dx,dy=goal.x-order.goal.x,goal.y-order.goal.y
    return dx*y==dy*x and dx*x+dy*y>0 and now-order.issued<cfg.delays.gameFollow
  end
  if order and (order.at.z~=p.z or (not order.via and gap~=order.gap)) then
    cancelWalk()
    nextWalk=0
  end
  if order then
    if not same(p,order.at) then
      order.at,order.progress=copy(p),now
      failures,lastFailure=0,nil
    end
    if same(p,order.click) or (not order.click and dist(p,order.goal)<=order.gap) then
      order=nil
    elseif now-order.progress>=math.max(900,cfg.delays.walk+500) then
      blocked(order.goal,order.click and "Map walk stalled" or "Path walk stalled")
      return
    elseif same(goal,order.goal) or (order.via and same(goal,order.target)) or now<nextWalk or
           canCoast() then
      state=order.click and "Map walk" or (order.via and "Following trail" or (far and "Catching up" or "Following"))
      return
    end
  end
  if now<nextWalk then return end

  local function attempt(q,precision,via)
    if dist(p,q)<=precision then return false end
    local opts={precision=precision,ignoreCreatures=false,ignoreNonPathable=true}

    if precision>0 then opts.marginMin,opts.marginMax=1,precision end
    if order and order.click and same(p,order.start) and now-order.issued<350 then return true end
    local path=findPath(p,q,70,opts)
    local hasPath=type(path)=="table" and #path>0
    local dest
    if player.autoWalk then
      if hasPath then dest=endpoint(p,path,q,precision) end
      if not dest then dest=clickDestination(p,q,precision) end
      if dest and now<avoidUntil and same(dest,failedTile) then
        dest=precision>0 and clickDestination(p,q,precision) or nil
      end
    end
    if dest and order and same(dest,order.click) then return true end
    local clicked=false
    if dest and (failures%2==0 or not hasPath) then
      clicked=mapWalk(dest)
      if not clicked then report("Map walk rejected") end
    end
    if not clicked then
      if not hasPath then return false end
      if order and order.click and player.stopAutoWalk then
        pcall(function() player:stopAutoWalk() end)
      end
      if autoWalk(path)==false then report("Path walk rejected") return false end
    end

    local progress=order and order.progress or now
    order={at=copy(p),goal=copy(q),target=copy(goal),gap=precision,issued=now,progress=progress,via=via}
    if clicked then order.click,order.start=dest,copy(p) end
    nextWalk=now+cfg.delays.walk
    state=clicked and "Map walk" or via and "Following trail" or (far and "Catching up" or "Following")
    return true
  end
  local function viaTrail()
    local closest,near=1,math.huge
    for i,q in ipairs(points) do
      local d=dist(p,q)
      if d<=near then closest,near=i,d end
    end
    local attempts=0
    for i=math.min(#points,closest+8),closest,-1 do
      local q=points[i]
      if dist(p,q)>0 and not same(q,goal) and not same(q,lastFailure) then
        if attempt(q,0,true) then return true end
        attempts=attempts+1
        if attempts>=4 then break end
      end
    end
  end
  if attempt(goal,gap,false) then return end

  if gap==0 and dist(p,goal)>1 and attempt(goal,1,true) then return end
  if dist(p,goal)>1 and viaTrail() then return end
  if order and now-order.progress<600 then return end
  blocked(goal,issueAt==now and lastIssue or "No route found")
end

local function fastLevitate(at,dir,spell,valid)
  local version=generation
  local function cast(recheck)
    if not running() or generation~=version or not same(player:getPosition(),at)
       or now-seenAt>cfg.delays.memory*1000 or not valid() then return end

    if recheck and player.getDirection and player:getDirection()~=dir then
      turn(dir)
      schedule(50,function() cast(false) end)
      return
    end
    say(spell)
  end
  if player.getDirection and player:getDirection()==dir then
    cast()
  else
    turn(dir)
    schedule(50,function() cast(true) end)
  end
end

local function walkToEntry(p,step,fromEvent)
  local at=step.at
  if not p or p.z~=at.z then return end
  if same(p,at) then
    order=nil
    state="Waiting for transition"
    return
  end
  if order and order.exactEntry and same(order.goal,at) then
    if not same(order.at,p) then
      order.at,order.progress=copy(p),now
      failures,lastFailure=0,nil
    end
    if order.approach and (dist(p,at)==1 or (order.first and now-order.issued>=150)) then
      order,nextWalk=nil,0
    elseif now-order.progress<math.max(900,cfg.delays.walk+500) then
      return
    else
      blocked(at,"Entry walk stalled")
      return
    end
  end
  if order then

    if player.stopAutoWalk and order.click then pcall(function() player:stopAutoWalk() end) end
    order,nextWalk=nil,0
  end
  if not fromEvent and now<nextWalk then return end
  local accepted,approach=false,false
  if fromEvent then
    local tile=g_map.getTile(at)
    local precision=(tile and tile.hasCreature and not tile:hasCreature()) and 0 or 1
    accepted=autoWalk(copy(at),40,{ignoreNonPathable=1,precision=precision})~=false
    approach=precision==1
  end
  if not accepted then
    approach=false
    accepted=autoWalk(copy(at),70,{ignoreNonPathable=true,precision=0})~=false
  end

  if not accepted and dist(p,at)==1 and type(walk)=="function" then
    for dir=0,7 do
      local delta=offsets[dir]
      if p.x+delta[1]==at.x and p.y+delta[2]==at.y then
        accepted=walk(dir)~=false
        break
      end
    end
  end
  if not accepted then
    if dist(p,at)>1 then

      local near={precision=1,marginMin=1,marginMax=1,ignoreNonPathable=true,ignoreCreatures=true}
      if findPath(p,at,70,near) then
        accepted=autoWalk(copy(at),70,near)~=false
        approach=accepted
      end
    end
    if not accepted then blocked(at,"No path to entry") return end
  end
  order={exactEntry=true,at=copy(p),goal=copy(at),target=copy(at),gap=0,issued=now,progress=now,
         approach=approach,first=fromEvent}
  nextWalk=now+cfg.delays.walk
  state=step.portal and "Entering portal" or "Going to last sighting"
end

local function enterTile(p,step,seg)
  local at=step.at
  if same(p,at) then
    cancelWalk()
    state="Waiting for transition"
    return
  end
  if dist(p,at)==1 and type(walk)=="function" then
    if now<(step.enterAfter or 0) then return end
    local tile=g_map.getTile(at)
    if tile and tile.hasCreature and tile:hasCreature() then state="Entry occupied" return end
    cancelWalk()
    for dir=0,7 do
      local delta=offsets[dir]
      if p.x+delta[1]==at.x and p.y+delta[2]==at.y then
        step.enterAfter=now+math.max(350,cfg.delays.walk)
        state="Entering tile"
        walk(dir)
        return
      end
    end
  end
  routeTo(p,at,dist(p,at)>1 and 1 or 0,seg.points)
end

local removed,observed,lastUse=nil,nil,nil
local function rememberUse(at)
  lastUse={at=copy(at),time=now}
end
if onRemoveThing and onAddThing then
  onRemoveThing(function(tile,obj)
    if not running() or not last or not tile or not obj or not obj:isItem() then return end
    local at=tile:getPosition()
    if not at or dist(at,last)>1 or not useUpId(obj:getId()) then return end
    if lastUse and same(lastUse.at,at) and now-lastUse.time<1500 then return end
    local seg=segments[#segments]
    if not seg or (not visible and now-seenAt>500) then return end
    removed={at=copy(at),id=obj:getId(),origin=copy(last),seg=seg,time=now}
  end)
  onAddThing(function(tile,obj)
    if not running() or not removed or not tile or not obj or not obj:isItem() then return end
    if now-removed.time>400 or not same(tile:getPosition(),removed.at) then return end
    if obj:getId()==removed.id then removed=nil return end
    local change=removed
    removed=nil
    if change.seg~=segments[#segments] and change.seg~=segments[1] then return end
    change.after=obj:getId()
    change.tries=0
    observed=change
  end)
end

local function recentChange(seg)
  return observed and observed.seg==seg and now-observed.time<math.min(10000,cfg.delays.memory*1000)
end

-- Local use journal. A short history prevents a second leader action from
-- overwriting the first before a slower follower reaches it. When available,
-- the OS temp directory is shared even by separate OTC resource profiles.
local useBus={serial=0,readAfter=0,seen={},history={},ttl=30,
              session=tostring(os.time())..":"..tostring({}):gsub("[^%w]","")}
local function actionFile(name)
  return "pf_use_v3_"..name:lower():gsub(".",function(c) return string.format("%02x",c:byte()) end)..".json"
end
local function commonFile(name)
  if not io or not io.open or not os.getenv then return end
  local ok,dir=pcall(function() return os.getenv("TEMP") or os.getenv("TMPDIR") or os.getenv("TMP") end)
  if ok and type(dir)=="string" and dir~="" then return dir.."/"..actionFile(name) end
end
local function writeUseJournal(name,bytes)
  local commonOk,localOk=false,false
  local path=commonFile(name)
  if path then
    commonOk=pcall(function()
      local f=assert(io.open(path,"wb"))
      local ok=f:write(bytes)
      local closed=f:close()
      assert(ok and closed)
    end)
  end
  localOk=pcall(function()
    -- fileExists is not a directory test on all OTCv8 builds.
    pcall(g_resources.makeDir,"/scripts_storage/")
    assert(g_resources.writeFileContents("/scripts_storage/"..actionFile(name),bytes)~=false)
  end)
  return commonOk,localOk
end
local function readUseJournal(name)
  local result={}
  local function add(bytes)
    if type(bytes)~="string" or #bytes>65536 then return end
    local ok,data=pcall(json.decode,bytes)
    if ok and type(data)=="table" and type(data.events)=="table" then
      for _,event in ipairs(data.events) do result[#result+1]=event end
    end
  end
  local path=commonFile(name)
  if path then pcall(function()
    local f=io.open(path,"rb")
    if not f then return end
    local bytes=f:read(65537)
    f:close()
    add(bytes)
  end) end
  pcall(function()
    local file="/scripts_storage/"..actionFile(name)
    if g_resources.fileExists(file) then add(g_resources.readFileContents(file)) end
  end)
  return result
end
if onUse then
  onUse(function(at,id)
    if not active or not cfg.other.shareUse or not validTile(at) then return end
    -- Some forks pass an item instead of its numeric client ID.
    if type(id)~="number" and type(id)~="string" then
      local ok,value=pcall(function() return id:getId() end)
      id=ok and value or nil
    end
    id=tonumber(id)
    if not id or id<1 or id%1~=0 or dist(player:getPosition(),at)>7 then return end
    -- Do not echo a use produced by our own follower.
    if lastUse and same(lastUse.at,at) and now-lastUse.time<cfg.delays.use then return end
    local name=player:getName():lower()
    if useBus.name~=name then useBus.history={} useBus.name=name end
    useBus.serial=useBus.serial+1
    local stamp=os.time()
    local events=useBus.history
    while #events>=32 or (#events>0 and stamp-events[1].stamp>useBus.ttl) do table.remove(events,1) end
    events[#events+1]={name=name,at=copy(at),origin=copy(player:getPosition()),id=id,stamp=stamp,
      seq=useBus.serial,token=useBus.session..":"..useBus.serial}
    local ok,bytes=pcall(json.encode,{events=events})
    if not ok then report("Cannot encode shared use") return end
    local common,localFile=writeUseJournal(name,bytes)
    if common or localFile then
      useBus.status="Shared "..id..(common and " (common)" or " (profile)")
    else
      useBus.status="Sharing failed"
      report("Cannot share local use")
    end
  end)
else
  useBus.status="onUse unavailable"
end
local function readUse(seg)
  if not cfg.other.copyUse or now<useBus.readAfter then return end
  useBus.readAfter=now+150
  local name=getFollowName()
  local stamp=os.time()
  for key,expires in pairs(useBus.seen) do if expires<stamp then useBus.seen[key]=nil end end
  seg.useQueue=seg.useQueue or {}
  local received=readUseJournal(name)
  -- Each source returns chronological snapshots; sort merged snapshots too.
  table.sort(received,function(a,b)
    local aStamp=type(a)=="table" and tonumber(a.stamp) or 0
    local bStamp=type(b)=="table" and tonumber(b.stamp) or 0
    aStamp,bStamp=aStamp or 0,bStamp or 0
    if aStamp~=bStamp then return aStamp<bStamp end
    local aSeq=type(a)=="table" and tonumber(a.seq) or 0
    local bSeq=type(b)=="table" and tonumber(b.seq) or 0
    return (aSeq or 0)<(bSeq or 0)
  end)
  for _,data in ipairs(received) do
    if type(data)=="table" and data.name==name and type(data.stamp)=="number"
       and math.abs(stamp-data.stamp)<=useBus.ttl and type(data.token)=="string"
       and type(data.id)=="number" and data.id>0 and data.id%1==0
       and type(data.at)=="table" and validTile(data.at) and data.at.z==seg.z then
      local key=name..":"..data.token
      if not useBus.seen[key] then
        local near=false
        -- Include the complete retained trail; the leader may already be upstairs.
        for i=#seg.points,1,-1 do
          if dist(seg.points[i],data.at)<=2 or (type(data.origin)=="table" and validTile(data.origin)
             and dist(data.origin,data.at)<=7 and dist(seg.points[i],data.origin)<=1) then near=true break end
        end
        if near then
          useBus.seen[key]=stamp+useBus.ttl
          if #seg.useQueue>=32 then table.remove(seg.useQueue,1) end
          seg.useQueue[#seg.useQueue+1]={at=copy(data.at),id=data.id,time=now,
             expires=now+math.max(0,useBus.ttl-(stamp-data.stamp))*1000}
          useBus.status="Received "..data.id
        end
      end
    end
  end
end
local function copyUse(p,seg)
  if not cfg.other.copyUse then return false end
  readUse(seg)
  local queue=seg.useQueue or {}
  while #queue>0 do
    local event=queue[1]
    local at=event.at
    if now>event.expires then
      table.remove(queue,1)
    elseif dist(p,at)>18 then return false
    else
      local tile=g_map.getTile(at)
      if not tile then return false end
      local kind=exactObject(at)
      local item=itemAt(at,event.id)
      -- Never click an already open door, or invert a transformed switch.
      if kind=="portal" or kind=="rope" or kind=="open" or not item then
        -- A switch that changes state can reset after the leader crosses.
        -- Keep the event briefly without blocking normal navigation.
        if not item and kind~="open" and (seg.exit or missing) then
          event.waitUntil=event.waitUntil or (now+2000)
          if now<event.waitUntil then return false end
        end
        table.remove(queue,1)
      elseif dist(p,at)>1 then
        routeTo(p,at,1,seg.points)
        return true
      elseif now<nextUse then return true
      else
        cancelWalk()
        table.remove(queue,1)
        event.done=now
        seg.shared=event
        if recentChange(seg) and same(observed.at,at) then observed.tries=1 end
        nextUse=now+cfg.delays.use
        rememberUse(at)
        state="Copied use "..event.id
        useBus.status=state
        g_game.use(item)
        return true
      end
    end
  end
  if seg.shared and now-seg.shared.done<cfg.delays.use then return true end
  return false
end

local function preferClimb(step)
  return step.assumeUp or step.preferUp or step.heard or step.confirmed
end
local function allowUseGuess(step,seg,at,kind,item)
  if step==missing and not preferClimb(step) and (kind=="door" or kind=="open" or kind=="use") then return false end
  if not preferClimb(step) then return true end
  if kind=="open" then return false end
  if kind=="door" or kind=="use" then
    -- A known object exactly at a confirmed floor-change tile is useful
    -- evidence; an explicit Hur Up utterance still wins over item guesses.
    if not step.heard and not step.confirmed and same(at,step.at) and (step.to or step.assumeUp) then return true end
    if kind=="door" then return recentChange(seg) and same(observed.at,at) end
  end
  if kind~="use" then return true end
  local id=item:getId()
  if id==1948 then return true end
  for n in tostring(cfg.other.ladderIds or ""):gmatch("%d+") do
    if tonumber(n)==id then return true end
  end
  return recentChange(seg) and same(observed.at,at) and observed.id==id
end

local function nearbyUse(p,step,seg)
  local best,obj,kind,score
  for dir=0,7 do
    local offset=offsets[dir]
    local q={x=step.at.x+offset[1],y=step.at.y+offset[2],z=step.at.z}
    local k,item=exactObject(q)
    if (k=="use" or k=="door") and allowUseGuess(step,seg,q,k,item) then
      local cost=dist(p,q)+(dir==step.dir and -10 or 0)
      if recentChange(seg) and same(observed.at,q) then cost=cost-30 end
      if not score or cost<score then best,obj,kind,score=q,item,k,cost end
    end
  end
  return best,obj,kind
end

local function interact(p,step,seg)
  local at=step.at
  if at.z~=p.z then return false end
  if step.portal or step==seg.portal or isPortal(at) then
    step.portal=true
    walkToEntry(p,step)
    return true
  end
  if step.heard or step.confirmed then return false end
  local kind,obj=exactObject(at)
  if not allowUseGuess(step,seg,at,kind,obj) then kind,obj=nil,nil end

  if kind=="use" and obj:getId()==1948 and step~=observed and not step.to then kind,obj=nil,nil end
  if heardRope and same(heardRope.at,at) and math.abs(step.time-heardRope.time)<=2000 then
    step.magic=true
  end
  if step.magic and not kind then
    local tile=g_map.getTile(at)
    kind,obj="rope",tile and tile:getGround()
  end
  if step.opening and step.usedAt then
    local door=exactObject(step.usedAt)
    if door~="door" then
      step.entry=step.entry or {at=copy(step.usedAt)}
      enterTile(p,step.entry,seg)
      return true
    end
  end
  if kind=="open" then
    enterTile(p,step,seg)
    return true
  end
  if not kind and step~=seg.door and step~=observed and not step.opening
      and (not step.to or step.to==at.z-1) and dist(p,at)<=3 then
    local selected,item,action=nearbyUse(p,step,seg)
    if selected then at,kind,obj=selected,action,item end
  end
  if kind=="down" and step.to and step.to<at.z then return false end
  if kind=="use" and seg.shared and same(at,seg.shared.at) and seg.shared.done
      and obj:getId()~=seg.shared.id and now-seg.shared.done<5000 then
    state="Switch already changed"
    return true
  end
  if kind=="use" and recentChange(seg) and same(at,observed.at) and obj:getId()==observed.after then

    state="Waiting for switch reset"
    return true
  end
  if kind=="use" and step.usedAt and same(step.usedAt,at) and step.usedId~=obj:getId() then
    state="Switch already changed"
    return true
  end
  if not kind then return false end
  if kind=="rope" and step.to and step.to>p.z then return false end
  local rope=kind=="rope" and obj and findItem(cfg.other.ropeId)
  local gap=(kind=="rope" and not rope) and 0 or 1
  if dist(p,at)>gap then
    routeTo(p,at,gap,seg.points)
    return true
  end
  cancelWalk()
  if now<nextUse then return true end
  if (step.tries or 0)>=4 then state="Interaction failed - retry" return true end
  if obj and obj.getPosition and not same(obj:getPosition(),at) then
    state="Waiting for tile update"
    return true
  end
  nextUse=now+cfg.delays.use
  step.tries=(step.tries or 0)+1
  if rope then
    state="Using rope"
    useWith(cfg.other.ropeId,obj)
  elseif kind=="rope" then
    if not same(player:getPosition(),at) then return true end
    if cfg.spells.magicRope=="" then state="Rope missing" return true end
    state="Magic rope"
    say(cfg.spells.magicRope)
  else
    step.opening=kind=="door"
    step.usedAt,step.usedId=copy(at),obj:getId()
    rememberUse(at)
    state=step.opening and "Opening door" or ("Using item "..step.usedId)
    g_game.use(obj)
  end
  return true
end

local function tryMissingUp(p)
  local step=missing
  if not step or step.at.z~=p.z then return false end
  if interact(p,step,segments[1]) then return true end
  if not same(p,step.at) then
    walkToEntry(p,step)
    if preferClimb(step) then state="Going to Hur Up tile" end
    return true
  end
  cancelWalk()
  if not preferClimb(step) then state="Leader out of range" return true end
  if (step.upAttempts or 0) >= (step.confirmed and 4 or 2) or cfg.spells.levitateUp=="" or p.z==0 then
    state="Waiting at last sighting"
    return true
  end
  if now<nextUse then return true end
  local dir=step.dir
  if not dir or dir>3 then dir=player.getDirection and player:getDirection() end
  if not dir or dir>3 then state="No facing direction" return true end
  step.upAttempts=(step.upAttempts or 0)+1
  nextUse=now+cfg.delays.use
  state="Last sighting - Hur Up"
  fastLevitate(step.at,dir,cfg.spells.levitateUp,function()
    if missing~=step or visible then return false end
    local _,q=lookupLeader()
    return not q
  end)
  return true
end

local function crossing(p,seg)
  local step=seg.exit
  local at=step.at
  if now-step.time>cfg.delays.memory*1000 then
    cancelWalk() state="Crossing expired - resync" return
  end
  if interact(p,step,seg) then return end
  local up=step.to<p.z
  if not same(p,at) then
    routeTo(p,at,0,seg.points)
    if order then state="Approaching crossing" end
    return
  end
  cancelWalk()
  if now<nextUse then return end
  if step.tries>=4 then

    if step.recovered then state="Crossing failed - retry" return end
    step.recovered=true
    step.tries=0
    nextUse=now+math.min(cfg.delays.followStop,1000)
    state="Rechecking crossing"
    return
  end
  nextUse=now+math.max(500,cfg.delays.use)
  step.tries=(step.tries or 0)+1
  do
    local spell=up and cfg.spells.levitateUp or cfg.spells.levitateDown
    if not step.dir or spell=="" or math.abs(step.to-p.z)~=1 then state="Waiting at crossing" return end
    state=up and "Levitate up" or "Levitate down"
    fastLevitate(at,step.dir,spell,function()
      return segments[1]==seg and seg.exit==step and now-step.time<=cfg.delays.memory*1000
    end)
  end
end

-- Only use known blocking items on the actual leader trail, not arbitrary
-- nearby doors. The first upcoming blocker takes priority over path walking.
local function trailDoor(p,seg)
  local step=seg.door
  if step then
    local kind=exactObject(step.at)
    if same(p,step.at) or kind~="door" or dist(p,step.at)>8 then
      seg.door=nil
      nextWalk=0
    elseif (step.tries or 0)>=4 then
      if now<(step.retryAt or 0) then return false end
      if not step.retryAt then step.retryAt=now+cfg.delays.followStop return false end
      step.tries,step.retryAt=0,nil
      return interact(p,step,seg)
    else
      return interact(p,step,seg)
    end
  end
  if now<(seg.doorScanAt or 0) then return false end
  seg.doorScanAt=now+150
  local closest,near=1,math.huge
  for i,q in ipairs(seg.points) do
    local d=dist(p,q)
    if d<=near then closest,near=i,d end
  end
  -- If two points are equally close, the blocked one may be just before
  -- the nearest walkable point. Include it if it is directly in our way.
  for i=math.max(1,closest-1),math.min(#seg.points,closest+18) do
    local at=seg.points[i]
    local d=dist(p,at)
    if d>0 and d<=6 and (i>=closest or (d==1 and dist(at,last)<dist(p,last)))
       and exactObject(at)=="door" then
      seg.door={at=copy(at),tries=0,time=now}
      if interact(p,seg.door,seg) then return true end
    end
  end
  return false
end

local floor
local function follow()
  if not running() then return end
  local p=player:getPosition()
  if not p then return end
  if floor and floor~=p.z then arrive(p.z) end
  floor=p.z
  local c,q=lookupLeader()
  if q then record(c,q) else lost(nil) end
  if not last then state=departed and "Looking upstairs" or "Looking for leader" return end
  if now-seenAt>cfg.delays.memory*1000 then forget() state="Trail expired" return end
  local seg=segments[1]
  if visible and last.z==p.z and #segments>1 then
    segments={segments[#segments]}
    seg=segments[1]
    generation=generation+1
    cancelWalk()
  end
  if seg.z~=p.z then cancelWalk() state="No crossing seen" return end
  if seg.portal then
    local entry=seg.portal
    if entry.inferred and same(p,entry.at) then entry.reached=entry.reached or now end
    if (entry.reached and now-entry.reached>650) or now-entry.time>cfg.delays.memory*1000 then
      seg.portal=nil
      order,nextWalk=nil,0
    elseif interact(p,seg.portal,seg) then return
    else seg.portal=nil end
  end
  -- A real spell/portal takes priority; an inferred floor change must not
  -- discard the leader's actual ladder/switch activation.
  if not seg.onPortal and not (seg.exit and (seg.exit.heard or seg.exit.portal))
     and not (missing and (missing.heard or missing.confirmed or missing.portal)) and copyUse(p,seg) then return end
  if (seg.exit or not visible or dist(p,last)>cfg.leaders.followDistance) and trailDoor(p,seg) then return end
  if seg.exit then crossing(p,seg) return end
  if visible and seg.onPortal and not same(p,last) then
    if not seg.entry or not same(seg.entry.at,last) then seg.entry={at=copy(last)} end
    seg.entry.portal=true
    walkToEntry(p,seg.entry)
    return
  end
  if not visible and tryMissingUp(p) then return end

  if visible and recentChange(seg) and observed.tries==0 and dist(p,observed.at)<=1 then
    local k,item=exactObject(observed.at)
    if (k=="door" or k=="use") and item:getId()==observed.id and now>=nextUse then
      if interact(p,observed,seg) then return end
    end
  end
  local gap=visible and cfg.leaders.followDistance or 0

  if dist(p,last)<=gap then
    cancelWalk()
    failures,lastFailure,nextWalk=0,nil,0
    state=visible and "In position" or "Waiting at last sighting"
    return
  end
  routeTo(p,last,gap,seg.points)
  if not visible and order then state="Going to last sighting" end
end

local panel=setupUI([[
Panel
  height: 40

  Button
    id: setup
    anchors.right: parent.right
    anchors.top: parent.top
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
    text: Precision Follow

  Label
    id: statusLine
    anchors.top: title.bottom
    anchors.left: parent.left
    anchors.right: parent.right
    margin-top: 2
    height: 16
]])
panel:setId(panelName)

local setupHeader = script_bot and script_bot.setupHeader and
  script_bot.setupHeader("PrecisionFollowFour", "Precision Follow V3", 464, 496) or [[
PrecisionFollowFour < MainWindow
  text: Precision Follow
  size: 420 400

]]
local createSetup = (script_bot and script_bot.createSetupWindow) or UI.createWindow
local style=setupHeader .. [[
  Label
    id: statusLine
    anchors.top: parent.top
    anchors.left: parent.left
    anchors.right: parent.right
    height: 16

  Label
    id: detail
    anchors.top: statusLine.bottom
    anchors.left: parent.left
    anchors.right: parent.right
    margin-top: 2
    height: 16

  Label
    id: diagnostic
    anchors.top: detail.bottom
    anchors.left: parent.left
    anchors.right: parent.right
    margin-top: 2
    height: 16

  HorizontalSeparator
    id: topRule
    anchors.top: diagnostic.bottom
    anchors.left: parent.left
    anchors.right: parent.right
    margin-top: 6

  Panel
    id: navBar
    anchors.top: topRule.bottom
    anchors.left: parent.left
    anchors.right: parent.right
    margin-top: 8
    height: 22

    BotSwitch
      id: nav1
      anchors.left: parent.left
      anchors.top: parent.top
      width: 124
      height: 22
      text-align: center
      text: Follow

    BotSwitch
      id: nav2
      anchors.left: nav1.right
      anchors.top: parent.top
      margin-left: 6
      width: 124
      height: 22
      text-align: center
      text: Timing

    BotSwitch
      id: nav3
      anchors.left: nav2.right
      anchors.right: parent.right
      anchors.top: parent.top
      margin-left: 6
      height: 22
      text-align: center
      text: Crossings

  Panel
    id: basic
    anchors.top: navBar.bottom
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: footer.top
    margin-top: 10
    margin-bottom: 8

    Label
      id: nameTitle
      color: #f5ce99
      anchors.top: parent.top
      anchors.left: parent.left
      margin-top: 2
      width: 112
      height: 20
      text: Leader name

    BotTextEdit
      id: leaderName
      anchors.top: parent.top
      anchors.left: nameTitle.right
      anchors.right: parent.right
      height: 22

    Label
      id: distanceTitle
      color: #f5ce99
      anchors.top: leaderName.bottom
      anchors.left: parent.left
      margin-top: 12
      width: 112
      height: 22
      text: Follow distance

    Panel
      id: gapRow
      anchors.top: leaderName.bottom
      anchors.left: distanceTitle.right
      anchors.right: parent.right
      margin-top: 10
      height: 22

      BotSwitch
        id: gap1
        anchors.left: parent.left
        anchors.top: parent.top
        width: 48
        height: 22
        text-align: center
        text: 1
        tooltip: 1 tile

      BotSwitch
        id: gap2
        anchors.left: gap1.right
        anchors.top: parent.top
        margin-left: 5
        width: 48
        height: 22
        text-align: center
        text: 2
        tooltip: 2 tiles

      BotSwitch
        id: gap3
        anchors.left: gap2.right
        anchors.top: parent.top
        margin-left: 5
        width: 48
        height: 22
        text-align: center
        text: 3
        tooltip: 3 tiles

      BotSwitch
        id: gap4
        anchors.left: gap3.right
        anchors.top: parent.top
        margin-left: 5
        width: 48
        height: 22
        text-align: center
        text: 4
        tooltip: 4 tiles

      BotSwitch
        id: gap5
        anchors.left: gap4.right
        anchors.right: parent.right
        anchors.top: parent.top
        margin-left: 5
        height: 22
        text-align: center
        text: 5
        tooltip: 5 tiles

    Label
      id: distanceHelp
      anchors.top: gapRow.bottom
      anchors.left: distanceTitle.right
      anchors.right: parent.right
      margin-top: 4
      height: 16

    HorizontalSeparator
      id: rule
      anchors.top: distanceHelp.bottom
      anchors.left: parent.left
      anchors.right: parent.right
      margin-top: 14

    Label
      id: sharingTitle
      color: #f5ce99
      anchors.top: rule.bottom
      anchors.left: parent.left
      anchors.right: parent.right
      margin-top: 10
      height: 16
      text: Local item sharing (optional)

    BotSwitch
      id: shareUse
      anchors.top: sharingTitle.bottom
      anchors.left: parent.left
      margin-top: 6
      width: 186
      height: 22
      text-align: center
      text: Share uses as leader
      tooltip: Shares nearby map item uses with local clients.

    BotSwitch
      id: copyUse
      anchors.top: sharingTitle.bottom
      anchors.left: shareUse.right
      anchors.right: parent.right
      margin-top: 6
      margin-left: 8
      height: 22
      text-align: center
      text: Copy uses as follower
      tooltip: Reads the leader's recent map interactions; known doors also work without sharing.

    Label
      id: voiceTitle
      color: #f5ce99
      anchors.top: shareUse.bottom
      anchors.left: parent.left
      margin-top: 12
      width: 112
      height: 22
      text: Voice Leader

    BotTextEdit
      id: voiceName
      anchors.top: voiceTitle.top
      anchors.left: voiceTitle.right
      anchors.right: parent.right
      height: 22
      tooltip: Authorized chat sender. Leave empty to disable commands.

    Label
      id: voiceHelp
      anchors.top: voiceName.bottom
      anchors.left: parent.left
      anchors.right: parent.right
      margin-top: 4
      height: 16
      text: Chat commands: follow / stop

  Panel
    id: timing
    anchors.top: navBar.bottom
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: footer.top
    margin-top: 10
    margin-bottom: 8

    Button
      id: defaults
      anchors.bottom: parent.bottom
      anchors.left: parent.left
      size: 132 22
      text: Reset defaults
      tooltip: Restore the five original timing values.

  Panel
    id: crossings
    anchors.top: navBar.bottom
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: footer.top
    margin-top: 10
    margin-bottom: 8

    HorizontalSeparator
      id: idRule
      anchors.top: parent.top
      anchors.left: parent.left
      anchors.right: parent.right
      margin-top: 112

    Label
      id: idHelp
      anchors.bottom: parent.bottom
      anchors.left: parent.left
      anchors.right: parent.right
      height: 16
      text: Separate IDs with commas. Use Up covers ladders and doors.

  Panel
    id: footer
    anchors.bottom: parent.bottom
    anchors.left: parent.left
    anchors.right: parent.right
    height: 34

    HorizontalSeparator
      id: bottomRule
      anchors.top: parent.top
      anchors.left: parent.left
      anchors.right: parent.right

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
]]

local pages={"basic","timing","crossings"}
local timingLabels={"Route interval","Distant leader","Item & spell delay","Blocked route","Trail memory"}
local hints={"Minimum delay between new routes.","Wait before adjusting a straight route.","Wait between crossing attempts.","Max wait before retrying.","How long to remember a lost leader."}
local increments={50,100,100,250,5}
local extra={
  {"ropeId","Rope item ID","Inventory item used on rope spots."},
  {"magicRope","Magic rope","Cast on a rope spot if no rope is available."},
  {"levitateUp","Levitate up","Spell for climbing one floor."},
  {"levitateDown","Levitate down","Spell for descending one floor."},
  {"portalIds","Portal IDs","Walk directly onto these tiles."},
  {"spotIds","Extra rope spots","Add custom rope spots to the built-in list."},
  {"useUpIds","Use Up IDs","Include custom ladders, doors and switches."}
}

do
  local timingRows = ""
  for i,f in ipairs(options) do
    local y = (i-1)*36
    local range = f[4].." to "..f[5]..(i==5 and " seconds" or " ms")
    timingRows = timingRows..string.format([[
    Label
      id: caption%d
      color: #f5ce99
      anchors.top: parent.top
      anchors.left: parent.left
      margin-top: %d
      width: 210
      height: 18
      text: %s
      tooltip: %s

    Label
      id: units%d
      anchors.top: parent.top
      anchors.right: parent.right
      margin-top: %d
      width: 26
      height: 22
      text-align: center
      text: %s

    Button
      id: more%d
      anchors.top: parent.top
      anchors.right: units%d.left
      margin-top: %d
      margin-right: 4
      size: 24 22
      text: +
      tooltip: Increase by %d

    BotTextEdit
      id: %s
      anchors.top: parent.top
      anchors.right: more%d.left
      margin-top: %d
      margin-right: 4
      size: 62 22
      text-align: center
      tooltip: %s

    Button
      id: less%d
      anchors.top: parent.top
      anchors.right: %s.left
      margin-top: %d
      margin-right: 4
      size: 24 22
      text: -
      tooltip: Decrease by %d
]], i, y+2, timingLabels[i], hints[i].." ("..range..")",
    i, y, i==5 and "sec" or "ms",
    i, i, y, increments[i],
    f[1], i, y, range,
    i, f[1], y, increments[i])
  end
  style = style:gsub("(id: timing\n[^\n]*\n[^\n]*\n[^\n]*\n[^\n]*\n[^\n]*\n[^\n]*\n)", "%1"..timingRows, 1)

  local crossingRows = ""
  for i,f in ipairs(extra) do
    local y = (i-1)*27 + (i>4 and 12 or 0)
    crossingRows = crossingRows..string.format([[
    Label
      id: caption%d
      color: #f5ce99
      anchors.top: parent.top
      anchors.left: parent.left
      margin-top: %d
      width: 112
      height: 22
      text: %s
      tooltip: %s

    BotTextEdit
      id: %s
      anchors.top: parent.top
      anchors.left: caption%d.right
      anchors.right: parent.right
      margin-top: %d
      height: 22
      tooltip: %s
]], i, y+2, f[2], f[3], f[1], i, y, f[3])
  end
  style = style:gsub("(id: crossings\n[^\n]*\n[^\n]*\n[^\n]*\n[^\n]*\n[^\n]*\n[^\n]*\n)", "%1"..crossingRows, 1)
end

g_ui.loadUIFromString(style)
local win=createSetup("PrecisionFollowFour")
win:hide()

local navBar=win.navBar
local basic,timing,advanced=win.basic,win.timing,win.crossings
local footer=win.footer

local gap,sharing=2,{}
local function selectPage(index)
  for i,key in ipairs(pages) do
    navBar["nav"..i]:setOn(i==index)
    if i==index then win[key]:show() else win[key]:hide() end
  end
  footer.note:setText("Changes save automatically when you close.")
end
for i=1,3 do navBar["nav"..i].onClick=function() selectPage(i) end end
local function setGap(n)
  gap=n
  for i=1,5 do basic.gapRow["gap"..i]:setOn(n==i) end
  basic.distanceHelp:setText("Stay within "..n..(n==1 and " tile" or " tiles").." while visible.")
end
for i=1,5 do basic.gapRow["gap"..i].onClick=function() setGap(i) end end
for _,key in ipairs({"shareUse","copyUse"}) do
  basic[key].onClick=function()
    sharing[key]=not sharing[key]
    basic[key]:setOn(sharing[key])
    cfg.other[key]=sharing[key]
    if key=="copyUse" and not sharing[key] then
      for _,seg in ipairs(segments) do seg.useQueue=nil seg.shared=nil end
    end
  end
end
for i,f in ipairs(options) do
  local function adjust(sign)
    local field=timing[f[1]]
    local value=tonumber(field:getText()) or cfg.delays[f[1]]
    local n=math.max(f[4],math.min(f[5],math.floor(value)+sign*increments[i]))
    field:setText(tostring(n))
    footer.note:setText(timingLabels[i]..": "..f[4].."-"..f[5]..(i==5 and " sec" or " ms"))
  end
  timing["less"..i].onClick=function() adjust(-1) end
  timing["more"..i].onClick=function() adjust(1) end
end
timing.defaults.onClick=function()
  for _,f in ipairs(options) do timing[f[1]]:setText(tostring(f[3])) end
  footer.note:setText("Default timings restored.")
end

local function status()
  local hasName=validName()
  local on=running()
  local n=hasName and trimmed(cfg.leaders.followName) or "Enter a leader name"
  panel.title:setOn(on)
  panel.statusLine:setText(on and state or (cfg.other.shareUse and (useBus.status or "Sharing uses - ready") or (hasName and "Paused" or n)))
  if not win:isVisible() then return end
  if missing then
    local at=missing.at
    win.diagnostic:setText(string.format("Tile %d, %d, %d | Facing %s | Hur Up %d",
      at.x,at.y,at.z,({[0]="N","E","S","W"})[missing.dir] or "?",missing.upAttempts or 0))
  else
    win.diagnostic:setText(lastIssue and ("Last issue ("..math.floor((now-issueAt)/1000).."s ago): "..lastIssue) or useBus.status or "No movement issues")
  end
  local short=#n>21 and n:sub(1,19)..".." or n
  win.statusLine:setText(short.." - "..(on and state or "Paused"))
  win.statusLine:setTooltip(n.." - "..(on and state or "Paused"))
  local p=player:getPosition()
  local d=dist(p,last)
  local points=0
  for _,s in ipairs(segments) do points=points+#s.points end
  win.detail:setText(last and ((visible and "Seen" or "Last seen").." on floor "..last.z..
    (d<math.huge and " | "..d.." tiles" or "").." | Trail "..points.." | Crossings "..(#segments-1)) or (on and "Looking for the leader..." or "Toggle the switch to start."))
end

local function saveSettings()
  local name=trimmed(basic.leaderName:getText())
  local nameOk=name~="" and name:lower()~="follow name" and name:lower()~=player:getName():lower()
  if nameOk then
    if name:lower()~=getFollowName() then forget() else generation=generation+1 cancelWalk() nextWalk=0 end
    cfg.leaders.followName=name
  end
  cfg.leaders.followDistance=gap
  cfg.other.shareUse=sharing.shareUse
  cfg.other.copyUse=sharing.copyUse
  cfg.leaders.voiceName=trimmed(basic.voiceName:getText())

  for _,f in ipairs(options) do
    local n=tonumber(timing[f[1]]:getText())
    if n and n%1==0 and n>=f[4] and n<=f[5] then
      cfg.delays[f[1]]=n
    end
  end

  local ropeId=tonumber(advanced.ropeId:getText())
  if ropeId and ropeId%1==0 and ropeId>=1 and ropeId<=65535 then
    cfg.other.ropeId=ropeId
  end

  for _,key in ipairs(idFields) do
    local text=advanced[key]:getText()
    if not text:find("[^%d,%s]") then
      local ok=true
      for id in text:gmatch("%d+") do
        if tonumber(id)<1 or tonumber(id)>2147483647 then ok=false break end
      end
      if ok then cfg.other[key]=text end
    end
  end
  rebuildIds()

  for _,key in ipairs({"magicRope","levitateUp","levitateDown"}) do
    cfg.spells[key]=trimmed(advanced[key]:getText())
  end
  if not validName() then cfg.enabled=false end
end

local function closeAndSave()
  saveSettings()
  hideAnimated(win)
  status()
end

win.onEscape=closeAndSave
footer.closeBtn.onClick=closeAndSave

local function open()
  if not isAnimatedOpen(win) then
    basic.voiceName:setText(cfg.leaders.voiceName)
    basic.leaderName:setText(validName() and trimmed(cfg.leaders.followName) or "")
    setGap(cfg.leaders.followDistance)
    for _,f in ipairs(options) do timing[f[1]]:setText(tostring(cfg.delays[f[1]])) end
    for _,f in ipairs(extra) do advanced[f[1]]:setText(tostring(cfg.other[f[1]] or cfg.spells[f[1]] or "")) end
    for _,key in ipairs({"shareUse","copyUse"}) do
      sharing[key]=cfg.other[key]==true
      basic[key]:setOn(sharing[key])
    end
    showAnimated(win)
    selectPage(1)
  end
  win:raise()
  win:focus()
  status()
end
panel.setup.onClick=open
local function setFollowing(enabled)
  if enabled and not validName() then return false end
  if cfg.enabled ~= enabled then
    cfg.enabled=enabled
    forget()
    state=enabled and "Looking for leader" or "Paused"
  end
  status()
  return true
end
local function toggle()
  if not validName() then open() footer.note:setText("Enter a leader name first.") return end
  setFollowing(not cfg.enabled)
end
panel.title.onClick=toggle

if onTalk then
  onTalk(function(name,level,mode,text,channel,at)
    if not active or type(name)~="string" or type(text)~="string" then return end
    local words=trimmed(trimmed(text:lower()):gsub("[!%.]+$","")):gsub("%s+"," ")
    local voice=trimmed(cfg.leaders.voiceName):lower()
    if voice~="" and trimmed(name):lower()==voice then
      if words=="follow" then setFollowing(true) return end
      if words=="stop" then setFollowing(false) return end
    end
    if not running() or name:lower()~=getFollowName() then return end
    if words~="" and words==trimmed(cfg.spells.magicRope:lower()):gsub("%s+"," ") then
      local exit=segments[1] and segments[1].exit
      local origin=at and at.x and at.x~=65535 and at.z and at or
                   (exit and now-exit.time<2000 and exit.at or last)
      if origin then heardRope={at=copy(origin),time=now} end
      return
    end
    local function normalized(s)
      return trimmed(s:lower():gsub("[\"']",""):gsub("[!%.]+$","")):gsub("%s+"," ")
    end
    if words=="" or normalized(words)~=normalized(cfg.spells.levitateUp) then return end
    local seg=segments[1]
    local exit=seg and seg.exit
    if exit and exit.to==exit.at.z-1 and now-exit.time<2000 then
      exit.preferUp,exit.heard=true,true
      return
    end

    if not last and validTile(at) and dist(player:getPosition(),at)<=12 then
      local speaker=getCreatureByName(trimmed(cfg.leaders.followName))
      if isLeader(speaker) then
        record(speaker,at)
      else
        last,seenAt,visible,facing=copy(at),now,false,nil
        segments={{z=at.z,points={copy(at)},onPortal=isPortal(at)}}
      end
      seg=segments[1]
    end
    local origin=missing and missing.at or last
    if not origin or not seg or origin.z~=seg.z then return end
    local speaker=lookupLeader()
    local dir=(turnSample and now-turnSample.time<1500 and dist(turnSample.at,origin)<=1 and turnSample.dir) or (speaker and speaker:getDirection()) or facing
    if validTile(at) then
      if at.z==origin.z-1 then
        dir=landingDirection(origin,at) or dir
      elseif at.z==origin.z and dist(at,origin)<=1 then
        origin=at
      end
    end
    if same(seg.landing,origin) then seg.landing=nil end
    heardUp={at=copy(origin),dir=dir,time=now}
    if not visible and not missing then lost(nil) end
    if missing and missing.at.z==origin.z and not missing.portal then
      if not same(missing.at,origin) then
        generation=generation+1
        cancelWalk()
        missing.at=copy(origin)
        missing.upAttempts,nextWalk=0,0
      end
      missing.confirmed,missing.dir=true,dir or missing.dir
    end
  end)
end

if onTextMessage then
  onTextMessage(function(mode,text)
    if not running() or not order or type(text)~="string" then return end
    local msg=text:lower()
    for _,phrase in ipairs({"there is no way","cannot walk","not possible","you are exhausted","too fast","cannot move"}) do
      if msg:find(phrase,1,true) then
        report("Message: "..text:sub(1,34))
        break
      end
    end
  end)
end

local function followDeparture(at)
  local p=player:getPosition()
  local seg=segments[1]
  if not at or at.x==65535 or not p or at.z~=p.z or not seg or seg.z~=at.z then return end
  local step=seg.portal or seg.exit or missing
  if not step or not same(at,step.at) or step.confirmed or step.heard then return end
  if not step.portal and isPortal(at) then step.portal=true end
  if not step.portal then
    local kind,obj=exactObject(at)
    if (kind and allowUseGuess(step,seg,at,kind,obj)) or (heardRope and same(heardRope.at,at) and now-heardRope.time<2000) then return end
    if (not step.to or step.to==at.z-1) and nearbyUse(p,step,seg) then return end
    if step.to and math.abs(step.to-at.z)==1 and step.preferUp then return end
  end
  walkToEntry(p,step,true)
end

if onTurn then
  onTurn(function(c,dir)
    if not running() or not isLeader(c) or not dir or dir<0 or dir>3 then return end
    local at=c:getPosition()
    if not validTile(at) then at=last end
    if not at then return end
    turnSample={at=copy(at),dir=dir,time=now}
    if not missing and not same(last,at) then record(c,at) end
    if same(at,last) then facing=dir end
  end)
end
onCreaturePositionChange(function(c,q,old)
  if not running() then return end
  if c==player then
    if q and old and q.x~=65535 and old.x~=65535 then
      if q.z~=old.z and floor~=q.z then arrive(q.z) floor=q.z
      elseif q.z==old.z and dist(old,q)>1 then
        local seg=segments[1]
        local step=seg and seg.portal or missing
        if step and dist(old,step.at)<=1 and dist(q,step.at)>1 then
          if seg then seg.portal=nil end
          if not visible and missing then forget() else order,nextWalk=nil,0 end
        end
      end
    end
  elseif isLeader(c) then
    if not validTile(q) then q=nil end
    if not validTile(old) then old=nil end

    if old and last and old.z~=last.z and (not q or q.x==65535) then return end
    if old and not same(old,last) and (not last or not q or q.x==65535 or old.z~=q.z or dist(old,q)>1) then record(c,old) end
    local jump=old and old.x~=65535 and q and q.x~=65535 and old.z==q.z and dist(old,q)>1
    if q and q.x~=65535 then record(c,q,jump) else lost(c) end
    if old and (not q or q.x==65535 or old.z~=q.z or jump) then followDeparture(old) end
  end
end)
onCreatureAppear(function(c)
  if running() and isLeader(c) then record(c,c:getPosition()) end
end)
onCreatureDisappear(function(c)
  if running() and isLeader(c) then
    local q=c:getPosition()
    local exit=segments[1] and segments[1].exit
    if q and exit and q.z==exit.at.z and last and last.z~=q.z then return end
    if missing and validTile(q) and q.z==missing.at.z then departed=copy(missing.at) return end
    if validTile(q) and (not last or (not missing and not same(q,last))) then record(c,q) end
    lost(c)
    followDeparture(last)
  end
end)
function manager.PrecisionFollowV3_stop()
  active=false
  forget()
  panel:hide()
  win:hide()
end
function manager.PrecisionFollowV3_resume()
  active=true
  panel:show()
  status()
end
if not validName() then cfg.enabled=false end
if cfg.enabled then state="Looking for leader" end
status()
macro(50,function() if active then follow() end end)
macro(300,function() if active then status() end end)
