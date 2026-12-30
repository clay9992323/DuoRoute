-- Duo Route: an in-game guide for the Duo dungeon route.
-- It reads which quests you have finished, are carrying or need, shows the next stop
-- that one of you still needs, and points an arrow at the right person.
-- In a party, the two of you share progress through hidden addon messages.
-- Messages hold class, level and quest progress. The guide never accepts or hands in quests.

local ADDON, D = ...
local ITEMS, STOPS = D.ITEMS, D.STOPS
local PREFIX, VERSION = "DUOROUTE", "3" -- separate progress slot for the ravagers
local MALLET = 9240 -- Mallet of Zul'Farrak
local ARRIVE = 12 -- yards
local NAME = { h = "Hunter", p = "Paladin" }

-- Quest states: 0 not started, 1 carrying, 2 ready to hand in, 3 finished
local db, me, other
local state = {}      -- state.h / state.p = { lv = 58, m = false, [item index] = 0..3 }
local turnedIn = {}   -- the game can take a moment to flag a quest as finished
local ready = false
local win, arrow
local visited, picked = {}, nil

local function Ask(fn, ...)
  if type(fn) ~= "function" then return false end
  local ok, value = pcall(fn, ...)
  return ok and (value == true or value == 1)
end

local function IsDone(id)
  return turnedIn[id] or Ask(C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted or IsQuestFlaggedCompleted, id)
end

local function IsCarried(id)
  return Ask(C_QuestLog and C_QuestLog.IsOnQuest, id)
end

local function IsReady(id)
  return C_QuestLog and (Ask(C_QuestLog.IsComplete, id) or Ask(C_QuestLog.ReadyForTurnIn, id))
end

---------------------------------------------------------------------------
-- Progress
---------------------------------------------------------------------------

local function ReadMine()
  local s = { lv = UnitLevel("player") or 1, m = false }
  local count = C_Item and C_Item.GetItemCount or GetItemCount
  if count then
    local ok, n = pcall(count, MALLET, true)
    s.m = ok and type(n) == "number" and n > 0
  end
  for i, it in ipairs(ITEMS) do
    local code = 0
    for _, id in ipairs(it[2]) do
      if IsDone(id) then code = 3 break end
      if IsCarried(id) then code = math.max(code, IsReady(id) and 2 or 1) end
    end
    if code == 0 then
      for _, id in ipairs(it[3]) do
        if IsCarried(id) or IsDone(id) then code = 1 break end
      end
    end
    s[i] = code
  end
  return s
end

local function Pack(s)
  local t = {}
  for i = 1, #ITEMS do t[i] = s[i] or 0 end
  return table.concat(t)
end

local function Unpack(lv, codes, mallet)
  if type(codes) ~= "string" or #codes ~= #ITEMS or not codes:match("^[0-3]+$") then return nil end
  local s = { lv = tonumber(lv) or 1, m = mallet and true or false }
  for i = 1, #ITEMS do s[i] = tonumber(codes:sub(i, i)) end
  return s
end

local function Players()
  if db.view == "me" or not state[other] then return { me } end -- no partner data until you sync
  return { "h", "p" }
end

local FULL = {}
for i = 1, #STOPS do FULL[i] = i end

local function Leveling() return db.mode == "level" end

-- The stops to walk, in order.
local function Route() return Leveling() and D.LEVELING.order or FULL end

local function Spot(n)
  for k, stop in ipairs(Route()) do if stop == n then return k end end
end

local function Travel(n)
  return Leveling() and D.LEVELING.travel[n] or STOPS[n][4]
end

-- At the Dalaran stop before The Drowned City, offer the other dungeon
-- pickups while passing through, without making either player take them.
local function Later(act)
  return Leveling() and act.later
end

-- A setup quest only counts while something it unlocks is needed and not picked up yet.
local function Needs(w, i)
  local it, s = ITEMS[i], state[w]
  if s[i] == 3 or (it[5] == 1 and w ~= "p") then return false end
  if Leveling() and it[6] == 0 and not D.LEVELING.keep[i] then return false end
  if it[6] == 1 and #it[4] > 0 then
    for _, u in ipairs(it[4]) do
      if s[u] == 0 and Needs(w, u) then return true end
    end
    return false
  end
  return true
end

-- Keep the pickup location for missing dungeon quests. A separate work action
-- can guide an unfinished quest without sending the player to its turn-in.
local pickup, hasWork = {}, {}
for n, stop in ipairs(STOPS) do
  for _, act in ipairs(stop[6]) do
    if act[1] == "w" then hasWork[act[2]] = true end
    if act[1] == "i" then
      pickup[act[2]] = n
      -- Pickups that open only after another quest is handed in at this stop.
      act.after = {}
      for _, first in ipairs(stop[6]) do
        if first[1] == "o" then
          for _, u in ipairs(ITEMS[first[2]][4]) do
            if u == act[2] then act.after[#act.after + 1] = first[2] end
          end
        end
      end
    end
  end
end

local function Waiting(w, act)
  for _, i in ipairs(act.after or {}) do
    if state[w][i] < 3 and Needs(w, i) then return true end
  end
  return false
end

-- Does player w have something to do for this action?
-- "now" is only true when it can be done at this point, so the guide should wait for it.
local function Action(w, act)
  local kind, i = act[1], act[2]
  if not Needs(w, i) then return false, false end
  local code, it = state[w][i], ITEMS[i]
  -- Some setup steps have only a hand-in and no separate work action.
  -- Keep those navigable. The ravager step is shared by both routes.
  local guided = Leveling() or it[2][1] == 261 or it[2][1] == 1052
  if kind == "o" then
    if guided and (code == 0 or (code == 1 and hasWork[i])) then return false, false end
    return true, code > 0
  elseif kind == "i" then
    return code == 0, code == 0 and not Later(act) and state[w].lv >= it[7] and it[10] == 0 and not Waiting(w, act)
  elseif kind == "w" then
    if guided and code == 0 then return false, false end
    return code < 2, code == 1
  elseif kind == "n" then -- worth doing here, but the quest can't be finished here
    return code == 1, false
  else -- the Mallet of Zul'Farrak. One is enough for both players.
    local have = state[me].m or (state[other] and state[other].m)
    return not have, not have
  end
end

local function StopStatus(n)
  local any, now = false, false
  for _, act in ipairs(STOPS[n][6]) do
    for _, w in ipairs(Players()) do
      local a, b = Action(w, act)
      any, now = any or (a and not Later(act)), now or b
    end
  end
  return any, now
end

local function NextStop(from)
  -- A saved Southshore stop may predate the restored Scarlet prerequisites.
  if Leveling() and from == 4 then
    for n = 2, 3 do
      local _, now = StopStatus(n)
      if now then return n end
    end
  end
  local route = Route()
  local at = Spot(from) or 0
  for k = 1, #route do
    local n = route[(at - 1 + k) % #route + 1]
    local _, now = StopStatus(n)
    if now then return n end
  end
end

---------------------------------------------------------------------------
-- Party sync
---------------------------------------------------------------------------

local lastSent, sendWaiting

local function Send(msg)
  if not (IsInGroup and IsInGroup() and C_ChatInfo and C_ChatInfo.SendAddonMessage) then return false end
  if C_ChatInfo.InChatMessagingLockdown and Ask(C_ChatInfo.InChatMessagingLockdown) then return false end
  local channel = "PARTY"
  if LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then
    channel = "INSTANCE_CHAT"
  elseif IsInRaid and IsInRaid() then
    channel = "RAID"
  end
  return (pcall(C_ChatInfo.SendAddonMessage, PREFIX, msg, channel))
end

local function SendProgress(force)
  if not me or sendWaiting then return end
  sendWaiting = true
  C_Timer.After(2, function()
    sendWaiting = false
    local s = state[me]
    local msg = table.concat({ "S" .. VERSION, me, s.lv, s.m and 1 or 0, Pack(s) }, ";")
    if (force or msg ~= lastSent) and Send(msg) then lastSent = msg end
    if force and db.view ~= "me" and db.modeAt then Send("M;" .. me .. ";" .. (Leveling() and 1 or 0) .. ";" .. db.modeAt) end
  end)
end

local Refresh, GoTo, Path, DrawMinimap
local upNext -- the stop after this one

local function SetMode(level, at, quiet)
  db.mode, db.modeAt = level and "level" or nil, db.view ~= "me" and at or nil
  local first = NextStop(0)
  if not quiet and db.view ~= "me" then Send("M;" .. me .. ";" .. (level and 1 or 0) .. ";" .. at) end
  GoTo(first or Route()[1], first == nil, quiet)
end

local function Receive(msg, sender)
  if issecretvalue and (issecretvalue(msg) or issecretvalue(sender)) then return end
  if type(msg) ~= "string" or not me then return end
  if msg == "?" then SendProgress(true) return end
  local v, w, lv, m, codes = msg:match("^S(%d+);([hp]);(%d+);([01]);([0-3]+)$")
  if v then
    if w ~= other then return end -- our own message, or another hunter
    local s = v == VERSION and Unpack(lv, codes, m == "1")
    if not s then
      db.mismatch = true
      state[other], db.partner = nil, nil
    else
      db.mismatch = nil
      state[other] = s
      db.partner = { lv = s.lv, m = s.m, codes = codes, at = time() }
    end
    Refresh()
    return
  end
  if db.mismatch then return end
  -- If the two of you differ, the latest switch wins.
  local who, level, at = msg:match("^M;([hp]);([01]);(%d+)$")
  if who then
    at = tonumber(at)
    if who == other and db.view ~= "me" and at > (db.modeAt or 0) then
      local change = (level == "1") ~= Leveling()
      if change then SetMode(level == "1", at, true) else db.modeAt = at end
    end
    return
  end
  local from, n, hold = msg:match("^G;([hp]);(%d+);([01])$")
  n = tonumber(n)
  if from == other and n and STOPS[n] and db.view ~= "me" then GoTo(n, hold == "1", true) end
end

---------------------------------------------------------------------------
-- Moving through the route
---------------------------------------------------------------------------

function GoTo(n, hold, quiet)
  db.stop, db.hold = n, hold or nil
  visited, picked = {}, nil
  if not quiet and db.view ~= "me" then Send("G;" .. me .. ";" .. n .. ";" .. (hold and 1 or 0)) end
  Refresh()
end

-- Next and Back walk through stops that still have something on them.
local function Step(dir)
  local route = Route()
  local at = Spot(db.stop) or 0
  for _ = 1, #route do
    at = (at - 1 + dir) % #route + 1
    local n = route[at]
    local any, now = StopStatus(n)
    if any or now then return GoTo(n, not now) end
  end
end

-- Move on once the current stop has been finished for two seconds. The quest log
-- can look empty for a moment on loading screens, so one reading isn't enough.
local moveWaiting
local function CheckMove()
  if db.hold or moveWaiting or not ready then return end
  local _, now = StopStatus(db.stop)
  if now then return end
  moveWaiting = true
  C_Timer.After(2, function()
    moveWaiting = false
    if not ready or db.hold then return end
    state[me] = ReadMine()
    local _, still = StopStatus(db.stop)
    if still then return Refresh() end
    local n = NextStop(db.stop)
    if n and n ~= db.stop then GoTo(n, false, true) end
  end)
end

---------------------------------------------------------------------------
-- Arrow
---------------------------------------------------------------------------

local function Known(...)
  for i = 1, select("#", ...) do
    local v = select(i, ...)
    if issecretvalue and issecretvalue(v) then return false end
    if type(v) ~= "number" then return false end
  end
  return true
end

-- Positions usually come as a vector, but this client can also return a plain table.
local function XY(pos)
  if (issecretvalue and issecretvalue(pos)) or type(pos) ~= "table" then return end
  if pos.GetXY then return pos:GetXY() end
  return pos.x, pos.y
end

local function ToWorld(map, x, y)
  if not (C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return end
  local ok, continent, pos = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
  if not (ok and continent and pos) then return end
  local north, west = XY(pos)
  if Known(north, west, continent) then return north, west, continent end
end

-- The game can block UnitPosition, so the map position is the second choice.
local function PlayerWorld()
  if UnitPosition then
    local ok, north, west, _, map = pcall(UnitPosition, "player")
    if ok and Known(north, west, map) then return north, west, map end
  end
  if C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition then
    local ok, map = pcall(C_Map.GetBestMapForUnit, "player")
    if not (ok and Known(map)) then return end
    local ok2, pos = pcall(C_Map.GetPlayerMapPosition, map, "player")
    if not (ok2 and pos) then return end
    local x, y = XY(pos)
    if Known(x, y) then return ToWorld(map, x, y) end
  end
end

local function WayWorld(way)
  if not way.north then way.north, way.west, way.map = ToWorld(way[1], way[2] / 100, way[3] / 100) end
  return way.north, way.west, way.map
end

-- 1 someone here is ready for you, 2 a place to reach, 3 carrying the quest but not finished
local function WayRank(k, way, acts)
  if #way[5] == 0 then return not visited[k] and 2 or nil end
  local best
  for _, a in ipairs(way[5]) do
    for _, w in ipairs(Players()) do
      local _, now = Action(w, acts[a])
      if now then
        local r = acts[a][1] == "o" and state[w][acts[a][2]] == 1 and 3 or 1
        best = math.min(best or r, r)
      end
    end
  end
  return best
end

local path, pathFor, pathAt = {}, "", 0

local function Yards(n1, w1, n2, w2) return math.sqrt((n1 - n2) ^ 2 + (w1 - w2) ^ 2) end

-- The shortest order through list, from north, west to the place that comes after (if any). A stop has seven places at most.
local function Shortest(list, north, west, after)
  local best, bestLen, used, now = nil, math.huge, {}, {}
  local function Try(n, w, len)
    if len >= bestLen then return end
    if #now == #list then
      if after then
        local an, aw = WayWorld(STOPS[db.stop][7][after])
        len = len + Yards(n, w, an, aw)
        if len >= bestLen then return end
      end
      best, bestLen = { unpack(now) }, len
      return
    end
    for _, k in ipairs(list) do
      if not used[k] then
        local wn, ww = WayWorld(STOPS[db.stop][7][k])
        used[k] = true
        now[#now + 1] = k
        Try(wn, ww, len + Yards(n, w, wn, ww))
        now[#now] = nil
        used[k] = nil
      end
    end
  end
  Try(north, west, 0)
  return best or {}
end

local function Length(list, north, west)
  local len = 0
  for _, k in ipairs(list) do
    local n, w = WayWorld(STOPS[db.stop][7][k])
    len, north, west = len + Yards(north, west, n, w), n, w
  end
  return len
end

-- Everyone you can see now at this stop, in the shortest order. Straight lines, so it can't know about walls.
local function Plan(list, north, west)
  local order = D.ORDER[db.stop] or {}
  local first, free, last, out = {}, {}, {}, {}
  for _, k in ipairs(list) do
    if k == picked then out[1] = k
    else
      local t = order[k] == 1 and first or order[k] == 2 and last or free
      t[#t + 1] = k
    end
  end
  for _, part in ipairs({ first, free, last }) do
    if out[#out] then north, west = WayWorld(STOPS[db.stop][7][out[#out]]) end
    if part == free then part = Shortest(free, north, west, last[1]) end
    for _, k in ipairs(part) do out[#out + 1] = k end
  end
  -- Already past the way in? Then don't send you back to it.
  while #out > 1 and out[1] ~= picked and order[out[1]] == 1 do
    local an, aw = WayWorld(STOPS[db.stop][7][out[1]])
    local bn, bw = WayWorld(STOPS[db.stop][7][out[2]])
    local pn, pw = PlayerWorld()
    if not pn or Yards(pn, pw, bn, bw) >= Yards(an, aw, bn, bw) then break end
    visited[out[1]] = true
    table.remove(out, 1)
  end
  return out
end

function Path()
  local stop, north, west, here = STOPS[db.stop], PlayerWorld()
  local ready1, later = {}, {}
  for k, way in ipairs(stop[7]) do
    local r = k == picked and 1 or WayRank(k, way, stop[6])
    local wn, _, map = WayWorld(way)
    if r and wn and map == here then
      local t = r < 3 and ready1 or later
      t[#t + 1] = k
    end
  end
  local list = #ready1 > 0 and ready1 or later
  local key = db.stop .. ":" .. (picked or 0) .. ":" .. table.concat(list, ",")
  local now = GetTime()
  if #list == 0 then
    path, pathFor = {}, key
  elseif key ~= pathFor then
    path, pathFor, pathAt = Plan(list, north, west), key, now
  elseif now - pathAt > 5 then
    -- Look again as you move, but only switch when it saves some distance.
    pathAt = now
    local new = Plan(list, north, west)
    if #new ~= #path or Length(new, north, west) < Length(path, north, west) - 15 then path = new end
  end
  return path
end

-- The next waypoint on your route, or else the best one anywhere.
local function PickWay(here)
  local stop = STOPS[db.stop]
  if picked and stop[7][picked] then return stop[7][picked], picked end
  local route = here and Path() or {}
  if route[1] then return stop[7][route[1]], route[1] end
  local best, bestKey, bestRank
  for k, way in ipairs(stop[7]) do
    local r = WayRank(k, way, stop[6])
    if r and (not bestRank or r < bestRank) then best, bestKey, bestRank = way, k, r end
  end
  return best, bestKey
end

local function ArrowSays(name, note, reason)
  arrow.name:SetText(name)
  arrow.note:SetText(note)
  arrow.tex:SetShown(reason == nil)
  arrow.dot:SetShown(reason ~= nil)
  db.arrowInfo = reason or "pointing"
end

local function UpdateArrow()
  if not (arrow and db and me and ready) then return end
  arrow.body:SetShown(not db.hide)
  if db.hide then return DrawMinimap() end
  local stop = STOPS[db.stop]
  if IsInInstance and IsInInstance() then DrawMinimap() return ArrowSays(stop[2], "Inside a dungeon", "dungeon") end
  local north, west, here = PlayerWorld()
  local mapOk, mapErr = pcall(DrawMinimap, north, west, here)
  if not mapOk then db.mapInfo = "minimap: " .. tostring(mapErr) end
  local way, key = PickWay(here)
  if not way then return ArrowSays(stop[2], "Nobody left to see here", "no waypoint") end
  if not north then return ArrowSays(way[4], "Can't read your position here", "no position") end
  local wayNorth, wayWest, map = WayWorld(way)
  if not wayNorth then return ArrowSays(way[4], "Not on the map", "no map") end
  if map ~= here then return ArrowSays(way[4], "On another continent. " .. Travel(db.stop), "other continent") end
  local dn, dw = wayNorth - north, wayWest - west
  local dist = math.sqrt(dn * dn + dw * dw)
  local yards = math.floor(dist + 0.5) .. " yd"
  if dist < ARRIVE then
    if #way[5] == 0 and not picked then visited[key] = true end
    return ArrowSays(way[4], "You're here", "arrived")
  end
  local ok, facing = pcall(GetPlayerFacing)
  if not (ok and Known(facing)) then return ArrowSays(way[4], yards, "no facing") end
  local turn = math.atan2(dw, dn) - facing
  arrow.tex:SetRotation(turn)
  -- Green when you're heading straight for it, gold when you're not.
  local on = (math.cos(turn) + 1) / 2
  on = on * on
  arrow.tex:SetVertexColor(1 - 0.33 * on, 0.72 + 0.14 * on, 0.35 + 0.1 * on)
  ArrowSays(way[4], yards)
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------

local WIDTH, PAD = 292, 16
local ART = "Interface\\AddOns\\" .. ADDON .. "\\Art\\"
local FONT, THIN = "Fonts\\FRIZQT__.TTF", "Fonts\\ARIALN.TTF"
local INK, MUTE, GOLD = { 0.95, 0.97, 0.94 }, { 0.58, 0.67, 0.63 }, { 0.93, 0.80, 0.42 }
local RGB = { h = { 0.67, 0.83, 0.45 }, p = { 0.96, 0.55, 0.73 } }

local function Text(parent, font, size, color, flags)
  local t = parent:CreateFontString(nil, "OVERLAY")
  t:SetFont(font, size, flags or "")
  t:SetTextColor(color[1], color[2], color[3])
  t:SetJustifyH("LEFT")
  t:SetShadowColor(0, 0, 0, 0.6)
  t:SetShadowOffset(1, -1)
  return t
end

local function Art(parent, name, layer, color, alpha)
  local t = parent:CreateTexture(nil, layer or "ARTWORK")
  t:SetTexture(ART .. name)
  if color then t:SetVertexColor(color[1], color[2], color[3], alpha or 1) end
  return t
end

-- Nine pieces, so the rounded corners keep their shape at any size.
local function Rounded(f, name, corner, out, layer, color, alpha)
  local cut = { 0, 0.375, 0.625, 1 }
  for row = 1, 3 do
    for col = 1, 3 do
      local t = Art(f, name, layer, color, alpha)
      t:SetTexCoord(cut[col], cut[col + 1], cut[row], cut[row + 1])
      local left = col == 1 and { "LEFT", -out } or col == 2 and { "LEFT", corner - out } or { "RIGHT", out - corner }
      local right = col == 1 and { "LEFT", corner - out } or col == 2 and { "RIGHT", out - corner } or { "RIGHT", out }
      local top = row == 1 and { "TOP", out } or row == 2 and { "TOP", out - corner } or { "BOTTOM", corner - out }
      local bottom = row == 1 and { "TOP", out - corner } or row == 2 and { "BOTTOM", corner - out } or { "BOTTOM", -out }
      t:SetPoint("TOPLEFT", f, top[1] .. left[1], left[2], top[2])
      t:SetPoint("BOTTOMRIGHT", f, bottom[1] .. right[1], right[2], bottom[2])
    end
  end
end

local function Panel(f)
  Rounded(f, "Shadow", 24, 12, "BACKGROUND", { 0, 0, 0 }, 0.55)
  Rounded(f, "Panel", 14, 0, "BORDER", { 0.05, 0.085, 0.078 }, 0.94)
end

local function Tip(f, title, body)
  f:SetScript("OnEnter", function(self)
    if self.icon then self.icon:SetAlpha(1) end
    if self.glow then self.glow:Show() end
    local head = type(title) == "function" and title(self) or title
    if not head then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText(head, 1, 1, 1)
    local more = type(body) == "function" and body(self) or body
    if type(more) == "string" then GameTooltip:AddLine(more, 0.7, 0.78, 0.74, true) end
    GameTooltip:Show()
  end)
  f:SetScript("OnLeave", function(self)
    if self.icon then self.icon:SetAlpha(0.6) end
    if self.glow then self.glow:Hide() end
    GameTooltip:Hide()
  end)
end

local function Dropped(f, key)
  f:StopMovingOrSizing()
  local point, _, rel, x, y = f:GetPoint()
  db[key] = { point, rel, x, y }
end

local function Place(f, key)
  local p = db[key]
  f:ClearAllPoints()
  if p then f:SetPoint(p[1], UIParent, p[2], p[3], p[4])
  elseif key == "winPos" then f:SetPoint("TOPRIGHT", UIParent, "RIGHT", -70, 220)
  else f:SetPoint("TOP", UIParent, "TOP", 0, -120) end
end

-- Dragging any part of the window moves it.
local function Drag(part, f, key)
  part:EnableMouse(true)
  part:RegisterForDrag("LeftButton")
  part:SetScript("OnDragStart", function() f:StartMoving() end)
  part:SetScript("OnDragStop", function() Dropped(f, key) end)
end

local function Movable(f, key)
  f:SetMovable(true)
  f:SetClampedToScreen(true)
  Drag(f, f, key)
  Place(f, key)
end

local function Icon(name, size, title, body, click)
  local b = CreateFrame("Button", nil, win)
  b:SetSize(22, 22)
  b.icon = Art(b, name, "ARTWORK", INK)
  b.icon:SetSize(size, size)
  b.icon:SetPoint("CENTER")
  b.icon:SetAlpha(0.6)
  b:SetScript("OnClick", click)
  Tip(b, title, body)
  return b
end

local function Row(n)
  local r = win.rows[n]
  if r then return r end
  r = CreateFrame("Button", nil, win)
  r.glow = r:CreateTexture(nil, "BACKGROUND")
  r.glow:SetPoint("TOPLEFT", -6, 3)
  r.glow:SetPoint("BOTTOMRIGHT", 6, -3)
  r.glow:SetColorTexture(1, 1, 1, 0.05)
  r.glow:Hide()
  r.mark = r:CreateTexture(nil, "ARTWORK")
  r.mark:SetPoint("TOPLEFT", -PAD, 1)
  r.mark:SetPoint("BOTTOMLEFT", -PAD, -1)
  r.mark:SetWidth(2)
  r.mark:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
  r.dots = {}
  for i, w in ipairs({ "h", "p" }) do
    r.dots[w] = Art(r, "Dot", "ARTWORK", RGB[w])
    r.dots[w]:SetSize(7, 7)
    r.dots[w]:SetPoint("TOPLEFT", (i - 1) * 10, -4)
  end
  r.text = Text(r, FONT, 12, INK)
  r.sub = Text(r, THIN, 12, MUTE)
  Drag(r, win, "winPos")
  r:SetScript("OnClick", function(self)
    if self.way then
      picked = picked ~= self.way and self.way or nil
      Refresh()
    end
  end)
  Tip(r, function(self) return self.tip end, function(self) return self.way and "Click to point the arrow here." end)
  win.rows[n] = r
  return r
end

local TITLES = { o = "Hand in", i = "Pick up", w = "Do here", n = "Also here", m = "Get" }

-- Each line is a table: head (section title), or text with sub, who, way and tip.
local function Lines()
  local stop, out = STOPS[db.stop], {}
  local here = {} -- quests picked up at this stop show their hand-in once you have them
  for _, act in ipairs(stop[6]) do if act[1] == "i" then here[act[2]] = true end end
  local _, key = PickWay((select(3, PlayerWorld())))
  for _, kind in ipairs({ "o", "i", "w", "n", "m" }) do
    local first = true
    for a, act in ipairs(stop[6]) do
      if act[1] == kind then
        local it, who, sub = ITEMS[act[2]], {}, nil
        for _, w in ipairs(Players()) do
          if Action(w, act) and not (kind == "o" and here[act[2]] and state[w][act[2]] == 0) and not (kind == "i" and Waiting(w, act)) then
            who[#who + 1], who[w] = NAME[w], true
            if kind == "i" and state[w].lv < it[7] then sub = NAME[w] .. " needs level " .. it[7] end
            if kind == "o" and state[w][act[2]] == 1 then sub = sub or "Not finished yet" end
          end
        end
        if #who > 0 then
          if first then out[#out + 1] = { head = TITLES[kind] } first = false end
          local line = { text = it[1], who = who, tip = table.concat(who, " and ") }
          if kind == "m" then
            line.text, line.sub = "Mallet of Zul'Farrak", "For Gahz'rilla. One covers both of you"
          elseif kind == "w" or kind == "n" then
            line.sub = it[8]
          else
            if Later(act) then sub = "Optional for " .. it[9] end
            if it[10] == 1 and kind == "i" then sub = "Random drop. The guide won't wait for it" end
            line.sub = act[3] ~= "" and act[3] .. (sub and ". " .. sub or "") or sub
          end
          for k, way in ipairs(stop[7]) do
            for _, linked in ipairs(way[5]) do if linked == a then line.way = k end end
          end
          line.on = line.way ~= nil and line.way == key
          out[#out + 1] = line
        end
      end
    end
  end
  -- In a mixed party a quest can be active for one and missing for the other.
  -- Point out the pickup separately and never aim the dungeon arrow at it.
  if Leveling() and stop[3] == 1 then
    local first = true
    for _, act in ipairs(stop[6]) do
      local i = act[2]
      local n = pickup[i]
      if act[1] == "w" and n and n < db.stop and Spot(n) and ITEMS[i][10] == 0 then
        local who = {}
        for _, w in ipairs(Players()) do
          if state[w][i] == 0 and Needs(w, i) then
            who[#who + 1], who[w] = NAME[w], true
          end
        end
        if #who > 0 then
          if first then out[#out + 1] = { head = "Missing pickup" } first = false end
          out[#out + 1] = { text = ITEMS[i][1], who = who, tip = table.concat(who, " and "),
            sub = "Stop " .. n .. " - " .. STOPS[n][2] }
        end
      end
    end
  end
  local first = true
  for k, way in ipairs(stop[7]) do
    if #way[5] == 0 then
      if first then out[#out + 1] = { head = "Places" } first = false end
      out[#out + 1] = { text = way[4], way = k, on = k == key, tip = way[4] }
    end
  end
  return out
end

local function SyncNote()
  if db.mismatch then return "Different version", "Your partner needs the same version of Duo Route." end
  if db.partner then return NAME[other] .. " synced", "Last update " .. date("%b %d, %H:%M", db.partner.at) .. "." end
  return NAME[other] .. " not synced", "Join a party together. Until then the guide shows only your own quests."
end

local function Draw()
  if not win then return end
  upNext = NextStop(db.stop)
  win:SetShown(not db.hide)
  if db.hide then return end
  local stop = STOPS[db.stop]
  local finished = not NextStop(db.stop) and not db.hold
  local route, left = Route(), 0
  for _, i in ipairs(route) do if StopStatus(i) then left = left + 1 end end
  win.over:SetText("Stop " .. db.stop)
  win.mode.label:SetText(Leveling() and "Leveling" or "Full route")
  local m = Leveling() and GOLD or MUTE
  win.mode.label:SetTextColor(m[1], m[2], m[3])
  win.title:SetText(finished and "All done" or stop[2])
  win.travel:SetText(finished and (Leveling() and "That's all the good XP. Switch to the full route for the rest." or "Neither of you needs anything else on this route.") or Travel(db.stop) .. (stop[3] == 1 and ". Dungeon run" or ""))
  win.view.label:SetText(db.view == "me" and "Just me" or "Both of us")
  win.count:SetText(left .. " stops left")
  win.fill:SetWidth(math.max(1, (WIDTH - PAD * 2) * (1 - left / #route)))
  local live = db.partner and not db.mismatch
  local c = live and RGB[other] or MUTE
  win.sync.dot:SetVertexColor(c[1], c[2], c[3], 1)

  local y = 36 + math.ceil(win.title:GetStringHeight() or 20) + 5 + math.ceil(win.travel:GetStringHeight() or 12) + 4
  local lines = (db.fold or finished) and {} or Lines()
  for n, l in ipairs(lines) do
    local r = Row(n)
    r.way, r.tip = l.way, l.tip
    local indent = l.who and 25 or 0
    r.text:ClearAllPoints()
    r.text:SetPoint("TOPLEFT", indent, 0)
    r.text:SetWidth(WIDTH - PAD * 2 - indent)
    r.sub:ClearAllPoints()
    r.sub:SetPoint("TOPLEFT", r.text, "BOTTOMLEFT", 0, -2)
    r.sub:SetWidth(WIDTH - PAD * 2 - indent)
    local color = l.head and GOLD or INK
    r.text:SetFont(l.head and THIN or FONT, 12, "")
    r.text:SetTextColor(color[1], color[2], color[3])
    r.text:SetText(l.head or l.text)
    r.sub:SetText(l.sub or "")
    r.sub:SetShown(l.sub ~= nil)
    r.mark:SetShown(l.on == true)
    for w, dot in pairs(r.dots) do dot:SetShown(l.who ~= nil and l.who[w] == true) end
    local h = math.ceil(r.text:GetStringHeight() or 12)
    if l.sub then h = h + 2 + math.ceil(r.sub:GetStringHeight() or 12) end
    y = y + (l.head and 10 or 0)
    r:SetSize(WIDTH - PAD * 2, h)
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", win, "TOPLEFT", PAD, -y)
    r:Show()
    y = y + h + (l.head and 5 or 8)
  end
  for n = #lines + 1, #win.rows do win.rows[n]:Hide() end
  local note = not db.fold and not finished and stop[5] or ""
  win.tip:SetText(note)
  win.tip:SetShown(note ~= "")
  if note ~= "" then
    win.tip:ClearAllPoints()
    win.tip:SetPoint("TOPLEFT", PAD, -(y + 6))
    y = y + 6 + math.ceil(win.tip:GetStringHeight() or 12) + 4
  end
  win:SetHeight(y + 46)
end

local drawWaiting
function Refresh()
  if not me or drawWaiting then return end
  drawWaiting = true
  C_Timer.After(0.3, function()
    drawWaiting = false
    if not ready then return end
    state[me] = ReadMine()
    SendProgress()
    Draw()
    CheckMove()
  end)
end

---------------------------------------------------------------------------
-- Pins and route lines on the minimap and world map
---------------------------------------------------------------------------

local TEAL, DARK = { 0.55, 0.80, 0.78 }, { 0.05, 0.085, 0.078 }
local VERBS = { o = "Hand in", i = "Pick up", w = "Do", n = "Do", m = "Get" }

local function PinTip(self)
  local stop = STOPS[self.stop]
  local way = stop and stop[7][self.way]
  if not way then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:SetText(way[4], 1, 1, 1)
  if self.stop ~= db.stop then GameTooltip:AddLine("Next: stop " .. self.stop .. ", " .. stop[2], GOLD[1], GOLD[2], GOLD[3], true) end
  for _, a in ipairs(way[5]) do
    local act, who = stop[6][a], {}
    for _, w in ipairs(Players()) do
      local _, now = Action(w, act)
      if now then who[#who + 1] = NAME[w] end
    end
    if #who > 0 then
      GameTooltip:AddLine(VERBS[act[1]] .. ": " .. ITEMS[act[2]][1] .. " (" .. table.concat(who, " and ") .. ")", 0.7, 0.78, 0.74, true)
    end
  end
  GameTooltip:Show()
end

-- One set of pins and lines, reused on every redraw.
local function Overlay(parent, anchor)
  local o = CreateFrame("Frame", nil, parent)
  o:SetAllPoints()
  o.pins, o.lines, o.anchor = {}, {}, anchor
  return o
end

local function Begin(o) o.usedPins, o.usedLines = 0, 0 end

local function Finish(o)
  for i = o.usedPins + 1, #o.pins do o.pins[i]:Hide() end
  for i = o.usedLines + 1, #o.lines do o.lines[i]:Hide() end
end

local function AddPin(o, x, y, size, k, color, label, stop, way)
  o.usedPins = o.usedPins + 1
  local p = o.pins[o.usedPins]
  if not p then
    p = CreateFrame("Frame", nil, o)
    p.ring = Art(p, "Dot", "BORDER", DARK, 0.95)
    p.ring:SetAllPoints()
    p.fill = Art(p, "Dot", "ARTWORK")
    p.fill:SetPoint("CENTER")
    p.num = Text(p, FONT, 10, DARK)
    p.num:SetPoint("CENTER", 0, 0)
    p.num:SetJustifyH("CENTER")
    p.num:SetShadowOffset(0, 0)
    p:EnableMouse(true)
    -- Hovering works, clicks go through to the map.
    if p.SetMouseClickEnabled then pcall(p.SetMouseClickEnabled, p, false) end
    p:SetScript("OnEnter", PinTip)
    p:SetScript("OnLeave", function() GameTooltip:Hide() end)
    o.pins[o.usedPins] = p
  end
  p.stop, p.way = stop, way
  p:SetScale(1 / k)
  p:SetSize(size, size)
  p.fill:SetSize(size - 4, size - 4)
  p.fill:SetVertexColor(color[1], color[2], color[3], 1)
  p.num:SetFont(FONT, math.max(8, math.floor(size * 0.6)), "")
  p.num:SetText(label or "")
  p:ClearAllPoints()
  p:SetPoint("CENTER", o, o.anchor, x * k, y * k)
  p:Show()
end

local function AddLine(o, x1, y1, x2, y2, k, color, alpha)
  for pass = 1, 2 do -- a dark edge first, so the line shows on any ground
    o.usedLines = o.usedLines + 1
    local l = o.lines[o.usedLines]
    if not l then
      l = o:CreateLine(nil, "BACKGROUND", nil, pass)
      o.lines[o.usedLines] = l
    end
    local c = pass == 1 and DARK or color
    l:SetColorTexture(c[1], c[2], c[3], pass == 1 and alpha * 0.6 or alpha)
    l:SetThickness((pass == 1 and 4 or 2) / k)
    l:SetStartPoint(o.anchor, o, x1, y1)
    l:SetEndPoint(o.anchor, o, x2, y2)
    l:Show()
  end
end

-- The part of a line inside a box (or a circle, when r is given) around 0,0.
local function Clip(x1, y1, x2, y2, hw, hh, r)
  local dx, dy, a, b = x2 - x1, y2 - y1, 0, 1
  if r then
    local A, B, C = dx * dx + dy * dy, x1 * dx + y1 * dy, x1 * x1 + y1 * y1 - r * r
    local D = B * B - A * C
    if A < 1e-9 or D <= 0 then return end
    D = math.sqrt(D)
    a, b = math.max(0, (-B - D) / A), math.min(1, (-B + D) / A)
  else
    for _, e in ipairs({ { -dx, x1 + hw }, { dx, hw - x1 }, { -dy, y1 + hh }, { dy, hh - y1 } }) do
      if math.abs(e[1]) < 1e-9 then
        if e[2] < 0 then return end
      elseif e[1] < 0 then a = math.max(a, e[2] / e[1])
      else b = math.min(b, e[2] / e[1]) end
    end
  end
  if a >= b then return end
  return x1 + a * dx, y1 + a * dy, x1 + b * dx, y1 + b * dy
end

-- What both maps draw: each point is { north, west, way, stop, color, label }.
local function Points(here)
  local out, path = {}, Path()
  local stop = STOPS[db.stop]
  local far = #path == 0 -- you're on another continent: show everyone, in no order
  if far then
    path = {}
    for k, way in ipairs(stop[7]) do
      if WayRank(k, way, stop[6]) then path[#path + 1] = k end
    end
  end
  for n, k in ipairs(path) do
    local north, west, map = WayWorld(stop[7][k])
    if north and map == here then
      local place = #stop[7][k][5] == 0
      out[#out + 1] = { north, west, k, db.stop, n == 1 and not far and GOLD or place and TEAL or INK, not far and #path > 1 and tostring(n) or nil }
    end
  end
  if upNext and upNext ~= db.stop then
    for k, way in ipairs(STOPS[upNext][7]) do
      local north, west, map = WayWorld(way)
      if north and map == here then
        -- Only a ride gets a line. Flights, boats and hearthstones don't follow one.
        out[#out + 1] = { north, west, k, upNext, MUTE, nil, next = true, ride = Travel(upNext):find("^Ride") ~= nil }
        break
      end
    end
  end
  return out
end

local mini
local OUTDOOR = { [0] = 233.3, 200, 166.7, 133.3, 100, 66.7 }

function DrawMinimap(north, west, here)
  if not mini then return end
  local on = not db.hide and not db.noMap and north ~= nil and not (IsInInstance and IsInInstance())
  mini:SetShown(on)
  if not on then return end
  local got, radius = pcall(function() return C_Minimap.GetViewRadius() end)
  if not (got and Known(radius) and radius > 0) then radius = OUTDOOR[Minimap:GetZoom() or 0] or 200 end
  local half = Minimap:GetWidth() / 2
  local scale = half / radius
  local turn = 0
  if GetCVar and GetCVar("rotateMinimap") == "1" then
    local ok, facing = pcall(GetPlayerFacing)
    if ok and Known(facing) then turn = facing end
  end
  local cos, sin = math.cos(turn), math.sin(turn)
  local function Screen(n, w)
    local up, left = (n - north) * scale, (w - west) * scale
    return -(left * cos - up * sin), up * cos + left * sin
  end
  -- Some minimap addons cut off the top and bottom.
  local hw, hh, round = half - 5, Minimap:GetHeight() / 2 - 5, half - 5
  if GetMinimapShape and GetMinimapShape() == "SQUARE" then
    round = nil
    local _, _, top, bottom = Minimap:GetHitRectInsets()
    if Known(top, bottom) then hh = hh - math.max(top, bottom, 0) end
  end
  Begin(mini)
  local px, py = 0, 0
  for n, p in ipairs(Points(here)) do
    local x, y = Screen(p[1], p[2])
    if not p.next or p.ride then
      local x1, y1, x2, y2 = Clip(px, py, x, y, hw, hh, round)
      if x1 then
        local far = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
        if px == 0 and py == 0 and far > 12 then x1, y1 = x1 + (x2 - x1) * 9 / far, y1 + (y2 - y1) * 9 / far end -- keep your own arrow clear
        if far > 4 then AddLine(mini, x1, y1, x2, y2, 1, p.next and MUTE or n == 1 and GOLD or INK, p.next and 0.45 or n == 1 and 0.9 or 0.55) end
      end
      px, py = x, y
    end
    local out = round and math.sqrt(x * x + y * y) / round or math.max(math.abs(x) / hw, math.abs(y) / hh)
    if out <= 1 then
      AddPin(mini, x, y, p[6] and 15 or 12, 1, p[5], p[6], p[4], p[3])
    elseif n == 1 then -- the one you're heading for waits on the edge
      AddPin(mini, x / out, y / out, 10, 1, p[5], nil, p[4], p[3])
    end
  end
  Finish(mini)
end

local world
local corners = {}

-- A spot in the world on the open map, 0 to 1 across and down.
local function OnMap(map, continent, north, west)
  local api = OpenMapAPI
  if type(api) == "table" and api.IsStitched and api.CanvasFromWorldPos and api.IsStitched() then
    local x, y = api.CanvasFromWorldPos(continent, north, west)
    if Known(x, y) then return x, y, true end
    return
  end
  local c = corners[map]
  if not c then
    local n0, w0, c0 = ToWorld(map, 0, 0)
    local n1, w1, c1 = ToWorld(map, 1, 1)
    c = n0 and n1 and c0 == c1 and n0 ~= n1 and w0 ~= w1 and { c0, n0, w0, n1, w1 } or { false }
    corners[map] = c
  end
  if c[1] ~= continent then return end
  return (west - c[3]) / (c[5] - c[3]), (north - c[2]) / (c[4] - c[2])
end

local function DrawWorld()
  local map = WorldMapFrame:GetMapID()
  Begin(world)
  if map and me and ready and not db.hide and not db.noMap then
    local canvas = WorldMapFrame:GetCanvas()
    local w, h = canvas:GetWidth(), canvas:GetHeight()
    local k = world:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local level = canvas:GetFrameLevel() + 2010
    if type(OpenMapAPI) == "table" and OpenMapAPI.ArtTopLevel then level = math.max(level, (OpenMapAPI.ArtTopLevel() or 0) + 20) end
    if world.level ~= level then world.level = level world:SetFrameLevel(math.min(level, 9990)) end
    local north, west, here = PlayerWorld()
    local target = PickWay(here) or STOPS[db.stop][7][1]
    local continent = target and select(3, WayWorld(target)) or here
    local px, py
    if north and here == continent and not (IsInInstance and IsInInstance()) then px, py = OnMap(map, continent, north, west) end
    for n, p in ipairs(continent and w > 0 and k > 0 and Points(continent) or {}) do
      local x, y, whole = OnMap(map, continent, p[1], p[2])
      if x then
        if px and (not p.next or p.ride) then
          local x1, y1, x2, y2 = px, py, x, y
          if not whole then
            x1, y1, x2, y2 = Clip(px - 0.5, py - 0.5, x - 0.5, y - 0.5, 0.5, 0.5)
            if x1 then x1, y1, x2, y2 = x1 + 0.5, y1 + 0.5, x2 + 0.5, y2 + 0.5 end
          end
          if x1 then AddLine(world, x1 * w, -y1 * h, x2 * w, -y2 * h, k, p.next and MUTE or n == 1 and GOLD or INK, p.next and 0.6 or 0.9) end
        end
        if whole or (x >= 0 and x <= 1 and y >= 0 and y <= 1) then
          AddPin(world, x * w, -y * h, p[6] and 18 or 15, k, p[5], p[6], p[4], p[3])
        end
        px, py = x, y
      end
    end
  end
  Finish(world)
end

local function BuildMaps()
  if not mini and Minimap and Minimap.GetZoom then mini = Overlay(Minimap, "CENTER") end
  if not world and WorldMapFrame and WorldMapFrame.GetCanvas and WorldMapFrame:GetCanvas() then
    world = Overlay(WorldMapFrame:GetCanvas(), "TOPLEFT")
    local wait = 1
    world:SetScript("OnUpdate", function(_, dt)
      wait = wait + dt
      if wait < 0.05 then return end
      wait = 0
      local ok, err = pcall(DrawWorld)
      if not ok then db.mapInfo = "world map: " .. tostring(err) end
    end)
  end
end

local function Build()
  win = CreateFrame("Frame", "DuoRouteWindow", UIParent)
  win:SetSize(WIDTH, 160)
  win.rows = {}
  Panel(win)
  Movable(win, "winPos")

  win.over = Text(win, THIN, 12, MUTE)
  win.over:SetPoint("TOPLEFT", PAD, -14)
  win.title = Text(win, FONT, 18, INK)
  win.title:SetPoint("TOPLEFT", PAD, -34)
  win.title:SetWidth(WIDTH - PAD * 2)
  win.travel = Text(win, THIN, 13, MUTE)
  win.travel:SetPoint("TOPLEFT", win.title, "BOTTOMLEFT", 0, -5)
  win.travel:SetWidth(WIDTH - PAD * 2)
  win.tip = Text(win, THIN, 12, MUTE)
  win.tip:SetWidth(WIDTH - PAD * 2)

  Icon("Close", 12, "Hide", "Type /duoroute to bring it back.", function()
    db.hide = true
    Draw()
    print("Duo Route is hidden. Type /duoroute to bring it back.")
  end):SetPoint("TOPRIGHT", -9, -9)
  Icon("Fold", 12, "Fold", "Show only the stop and the arrow.", function()
    db.fold = not db.fold or nil
    Draw()
  end):SetPoint("TOPRIGHT", -31, -9)

  win.mode = CreateFrame("Button", nil, win)
  win.mode:SetSize(64, 22)
  win.mode:SetPoint("TOPRIGHT", -60, -9)
  win.mode.label = Text(win.mode, THIN, 12, MUTE)
  win.mode.label:SetPoint("RIGHT")
  win.mode:SetScript("OnClick", function() SetMode(not Leveling(), time()) end)
  Tip(win.mode, function() return Leveling() and "Leveling" or "Full route" end, function()
    return Leveling() and "Only the stops with good XP for the paladin. Click for the full route."
      or "Every stop with quests left. Click for Leveling, which keeps only the stops with good XP for the paladin."
  end)

  local track = win:CreateTexture(nil, "ARTWORK")
  track:SetPoint("BOTTOMLEFT", PAD, 38)
  track:SetSize(WIDTH - PAD * 2, 2)
  track:SetColorTexture(1, 1, 1, 0.08)
  win.fill = win:CreateTexture(nil, "OVERLAY")
  win.fill:SetPoint("BOTTOMLEFT", PAD, 38)
  win.fill:SetSize(1, 2)
  win.fill:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.9)

  local back = Icon("Next", 14, "Back", "Previous stop with quests on it.", function() Step(-1) end)
  back.icon:SetTexCoord(1, 0, 0, 1)
  back:SetPoint("BOTTOMLEFT", 9, 8)
  Icon("Next", 14, "Next", "Skip to the next stop with quests on it.", function() Step(1) end):SetPoint("BOTTOMLEFT", 33, 8)

  local count = CreateFrame("Button", nil, win)
  count:SetSize(84, 22)
  count:SetPoint("BOTTOMLEFT", 62, 8)
  win.count = Text(count, THIN, 12, MUTE)
  win.count:SetPoint("LEFT")
  count:SetScript("OnClick", function()
    local _, now = StopStatus(db.stop)
    GoTo(now and db.stop or NextStop(db.stop) or db.stop)
  end)
  Tip(count, "Go to up next", "Jump back to the stop you should do now.")

  win.sync = CreateFrame("Frame", nil, win)
  win.sync:SetSize(20, 22)
  win.sync:SetPoint("BOTTOMRIGHT", -9, 8)
  win.sync:EnableMouse(true)
  win.sync.dot = Art(win.sync, "Dot", "ARTWORK", MUTE)
  win.sync.dot:SetSize(8, 8)
  win.sync.dot:SetPoint("CENTER")
  Tip(win.sync, function() return (SyncNote()) end, function() return (select(2, SyncNote())) end)

  win.view = CreateFrame("Button", nil, win)
  win.view:SetSize(70, 22)
  win.view:SetPoint("BOTTOMRIGHT", -32, 8)
  win.view.label = Text(win.view, THIN, 12, INK)
  win.view.label:SetPoint("RIGHT")
  win.view:SetScript("OnClick", function()
    db.view = db.view ~= "me" and "me" or "both"
    Refresh()
  end)
  Tip(win.view, "Whose route", "Switch between the shared route and only yours.")

  arrow = CreateFrame("Frame", "DuoRouteArrow", UIParent)
  arrow:SetSize(60, 60)
  Movable(arrow, "arrowPos")
  arrow.body = CreateFrame("Frame", nil, arrow)
  arrow.body:SetAllPoints()
  arrow.tex = Art(arrow.body, "Arrow")
  arrow.tex:SetAllPoints()
  arrow.dot = Art(arrow.body, "Dot", "ARTWORK", GOLD)
  arrow.dot:SetSize(12, 12)
  arrow.dot:SetPoint("BOTTOM", 0, 8)
  arrow.name = Text(arrow.body, FONT, 13, INK, "OUTLINE")
  arrow.name:SetPoint("TOP", arrow, "BOTTOM", 0, 0)
  arrow.name:SetJustifyH("CENTER")
  arrow.note = Text(arrow.body, FONT, 12, GOLD, "OUTLINE")
  arrow.note:SetPoint("TOP", arrow.name, "BOTTOM", 0, -3)
  arrow.note:SetWidth(260)
  arrow.note:SetJustifyH("CENTER")
  local wait = 0
  arrow:SetScript("OnUpdate", function(_, dt)
    wait = wait + dt
    if wait < 0.03 then return end
    wait = 0
    local ok, err = pcall(UpdateArrow)
    if not ok then db.arrowInfo = "error: " .. tostring(err) end
  end)
  BuildMaps()
end

---------------------------------------------------------------------------
-- Code for the web page
---------------------------------------------------------------------------

-- DUO1;h or p;level;finished IDs;carried IDs;checksum
local function BuildCode()
  local level = UnitLevel("player") or 0
  local ids, seen, done, log, sum = {}, {}, {}, {}, level
  for _, it in ipairs(ITEMS) do
    for _, id in ipairs(it[2]) do
      if not seen[id] then seen[id] = true ids[#ids + 1] = id end
    end
  end
  table.sort(ids)
  for _, id in ipairs(ids) do
    if IsDone(id) then
      done[#done + 1] = id
      sum = sum + id
    elseif IsCarried(id) then
      log[#log + 1] = id
      sum = sum + id * 2
    end
  end
  return table.concat({ "DUO1", me or "?", level, table.concat(done, ","), table.concat(log, ","), sum % 9973 }, ";"), #done, #log
end

local codeFrame
local function ShowCode()
  local code, done, log = BuildCode()
  if not codeFrame then
    local f = CreateFrame("Frame", "DuoRouteFrame", UIParent)
    f:SetSize(460, 130)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    Panel(f)
    f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.text:SetPoint("TOPLEFT", 16, -16)
    f.text:SetPoint("RIGHT", -40, 0)
    f.text:SetJustifyH("LEFT")
    CreateFrame("Button", nil, f, "UIPanelCloseButton"):SetPoint("TOPRIGHT", -2, -2)
    local box = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    box:SetSize(420, 24)
    box:SetPoint("BOTTOM", 0, 22)
    box:SetScript("OnEscapePressed", function() f:Hide() end)
    box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    box:SetScript("OnTextChanged", function(self, user)
      if user then self:SetText(f.code) self:HighlightText() end
    end)
    f.box = box
    codeFrame = f
  end
  codeFrame.code = code
  codeFrame.text:SetText(done .. " route quests finished, " .. log .. " in your log.\nPress Ctrl+C, then paste into the page's Import tab.")
  codeFrame.box:SetText(code)
  codeFrame:Show()
  codeFrame.box:SetFocus()
  codeFrame.box:HighlightText()
end

SLASH_DUOROUTE1 = "/duoroute"
SlashCmdList.DUOROUTE = function(text)
  text = (text or ""):lower():match("^%s*(.-)%s*$")
  if text == "code" then return ShowCode() end
  if not me then print("Duo Route only guides a hunter or a paladin.") return end
  if text == "reset" then
    db.winPos, db.arrowPos, db.hide = nil, nil, nil
    Place(win, "winPos")
    Place(arrow, "arrowPos")
  elseif text == "leveling" then
    return SetMode(not Leveling(), time())
  elseif text == "map" then
    db.noMap = not db.noMap or nil
    print("Duo Route: map pins and route lines are " .. (db.noMap and "off." or "on."))
    return
  elseif text == "arrow" then
    print("Duo Route arrow: " .. (db.arrowInfo or "not started") .. "." .. (db.mapInfo and " Maps: " .. db.mapInfo or ""))
    return
  elseif text:match("^%d+$") and STOPS[tonumber(text)] then
    db.hide = nil
    local n = tonumber(text)
    local _, now = StopStatus(n)
    return GoTo(n, not now)
  elseif text == "" then
    db.hide = not db.hide or nil
  else
    print("Duo Route: /duoroute shows or hides the guide. Add a stop number to jump to it, code for the web page code, leveling to switch the route, map to turn the map pins and lines on or off, arrow to see what the arrow is doing, or reset to put the windows back.")
    return
  end
  Draw()
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGOUT")

local function Start()
  local _, class = UnitClass("player")
  me = class == "HUNTER" and "h" or class == "PALADIN" and "p" or nil
  if not me then return end
  other = me == "h" and "p" or "h"
  local p = db.partner
  state[other] = p and Unpack(p.lv, p.codes, p.m) or nil
  if not state[other] then db.partner = nil end
  state[me] = ReadMine()
  if not STOPS[db.stop or 0] then db.stop = 1 end
  if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX) end
  Build()
  for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED",
    "QUEST_LOG_UPDATE", "PLAYER_LEVEL_UP", "BAG_UPDATE_DELAYED", "GROUP_ROSTER_UPDATE", "CHAT_MSG_ADDON" }) do
    pcall(events.RegisterEvent, events, e)
  end
end

local world = 0
events:SetScript("OnEvent", function(_, event, a, b, _, d)
  if event == "ADDON_LOADED" then
    if a ~= ADDON then return end
    DuoRouteDB = type(DuoRouteDB) == "table" and DuoRouteDB or {}
    db = DuoRouteDB
    db.view = db.view or "both"
    events:RegisterEvent("PLAYER_LOGIN")
  elseif event == "PLAYER_LOGIN" then
    Start()
  elseif event == "PLAYER_LOGOUT" then
    if db and me then db.code, db.at = BuildCode(), time() end
  elseif event == "PLAYER_LEAVING_WORLD" then
    ready = false
  elseif event == "PLAYER_ENTERING_WORLD" then
    -- Give the quest log time to load before trusting it.
    world = world + 1
    local mine = world
    C_Timer.After(4, function()
      if mine ~= world then return end
      ready = true
      Refresh()
      SendProgress(true)
      Send("?")
    end)
  elseif event == "CHAT_MSG_ADDON" then
    if a == PREFIX then Receive(b, d) end
  elseif event == "GROUP_ROSTER_UPDATE" then
    lastSent = nil
    SendProgress(true)
  else
    if event == "QUEST_TURNED_IN" and a then turnedIn[a] = true end
    Refresh()
  end
end)
