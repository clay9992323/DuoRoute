-- Duo Route guide. The route planner owns navigation. The window only
-- selects a focus, formats the current state and forwards explicit clicks.
local _, D = ...
local ITEMS, STOPS = D.ITEMS, D.STOPS
local WIDTH, PAD, PAGE = 368, 16, 4
local BODY = WIDTH - PAD * 2
local FONT, SMALL = "Fonts\\FRIZQT__.TTF", "Fonts\\ARIALN.TTF"
local PANEL, RAISED, DARK = { .115,.119,.13 }, { .16,.165,.18 }, { .085,.089,.10 }
local EDGE, INK, SOFT = { .29,.30,.33 }, { .95,.95,.96 }, { .72,.73,.77 }
local GOLD, MINT, WARN = { .95,.79,.51 }, { .54,.84,.72 }, { 1,.59,.47 }
local CLASS = { p = { 1,.61,.76 }, h = { .69,.85,.50 } }
local NAME = { p = "Paladin", h = "Hunter" }
local function Color(t, c) t:SetTextColor(c[1], c[2], c[3]) end
local function Point(t, x, y)
  t:ClearAllPoints()
  t:SetPoint("TOPLEFT", x, -y)
end
local function Height(t, base)
  return math.max(base, math.ceil(t:GetStringHeight() or 0))
end

local function Dungeon(i)
  local item = ITEMS[i]
  if not item then return end
  if item[9] ~= "" then return item[9] end
  if item[4][1] then return Dungeon(item[4][1]) end
end

local function Key(line)
  return (line.kind or "") .. "/" .. (line.id or line.way or 0)
end

local function Focus(v, selected)
  local first, on, place
  for _, l in ipairs(v.lines) do
    if l.text then
      if selected == Key(l) then return l, true end
      if l.on then on = on or l end
      if l.id and l.kind ~= "missing" then first = first or l end
      place = place or l
    end
  end
  -- A dungeon entrance shouldn't cover the actual work list once inside.
  if on and (on.id or STOPS[v.n][3] ~= 1) then return on end
  return first or on or place
end

local function Status(v, w, l)
  local s = v.state[w]
  if not s then return "Not synced", v.sync == "Mismatch" and WARN or SOFT end
  if not l then return "Clear", MINT end
  if not l.id then return "Travel", SOFT end
  local info = s.info
  if l.kind == "m" then
    local m = info and info.mallet
    if m == "B" then return "In bags", MINT end
    if m == "K" then return "In bank", WARN end
    if s.m then return "Owned", MINT end
    if m == "N" then return "Missing", GOLD end
    return "--", SOFT
  end
  local i = l.id
  if ITEMS[i][5] == 1 and w ~= "p" then return "Not required", SOFT end
  if s[i] == 3 then return "Done", MINT end
  if s[i] == 2 then return "Ready to turn in", MINT end
  if s[i] == 1 then
    local g = info and info.goals[i]
    if g then return g[1] .. " / " .. g[2], INK end
    return "In log", MINT
  end
  if s.lv < ITEMS[i][7] then return "Needs level " .. ITEMS[i][7], SOFT end
  if l.kind == "i" then
    if not l.who or not l.who[w] then return "Not available", SOFT end
    if ITEMS[i][10] == 1 then return "Random drop", GOLD end
    return "Pick up", GOLD
  end
  return "Missing", GOLD
end

local function Member(v, w)
  if w == v.me then return "You" end
  return v.partner or NAME[w]
end

local function PartySummary(v, line)
  local labels = {}
  for _, w in ipairs(v.both and {"p","h"} or {v.me}) do
    local name = w == "p" and "|cffff9dc2Paladin|r" or "|cffb1d980Hunter|r"
    labels[#labels+1] = name .. "  " .. Status(v,w,line)
  end
  return table.concat(labels,"     ")
end

-- Places read as an instruction, not only a name.
local VISIT = {
  ["Boat to Auberdine"] = "Take the boat to Auberdine", ["Loop boat"] = "Take the loop boat",
  ["Flight master"] = "Go to the flight master", ["Feathermoon flight master"] = "Go to the Feathermoon flight master",
  ["Deadmines"] = "Go to the Deadmines", ["Excavation Site"] = "Go to the Excavation Site",
  ["Drowned City, underwater"] = "Go to the Drowned City, underwater",
  ["Ruins of Lordaeron"] = "Go to the Ruins of Lordaeron", ["Uphill road"] = "Take the uphill road", ["Hall of Thanes passage"] = "Go to the Hall of Thanes passage",
  ["Skullsplitter ruins"] = "Go to the Skullsplitter ruins", ["Strange Pylons"] = "Go to the Strange Pylons",
  ["Lonebrow's Journal"] = "Find Lonebrow's Journal", ["Crumpled Map"] = "Find the Crumpled Map",
  ["Melanie Sable"] = "See Melanie Sable", ["Talvash del Kissel"] = "See Talvash del Kissel",
  ["Mordent Evenshade"] = "See Mordent Evenshade", ["Mithera"] = "See Mithera",
}

-- Lead with the stop and the task. A dungeon unlocked by a pickup is
-- context for the checklist, not a destination for the current arrow.
local function CurrentAction(v, l)
  local stop = STOPS[v.n]
  if v.finished then
    if v.left > 0 then return "Route paused", "No tasks ready", "Open Details to check the remaining stops." end
    return "Route complete", "All done", ""
  end
  if not l then return stop[2], "No tasks here", "Open Details to choose another stop." end
  local way = l.way and stop[7][l.way]
  local place, task, note = stop[2], l.text, l.sub or ""
  local other = v.me == "p" and "h" or "p"
  local partnerOnly = l.who and l.who[other] and not l.who[v.me]
  if l.kind == "place" then
    task, note = VISIT[l.text] or "Go to " .. l.text, ""
  elseif l.kind == "missing" then
    place, task, note = note:gsub("^Stop %d+ %- ", ""), "Pick up " .. l.text, "Missing for " .. stop[2]
  elseif l.kind == "i" or l.kind == "o" then
    local verb = l.kind == "i" and "Pick up" or "Turn in"
    if not l.who then
      task, note = "Check " .. l.text, ""
    elseif l.kind == "i" and ITEMS[l.id][10] == 1 then
      task, note = "Look for " .. l.text, "Random drop"
    elseif l.kind == "o" and note:find("Not finished yet",1,true) then
      task, note = "Finish " .. l.text, ITEMS[l.id][8]
    else
      task = verb .. " " .. l.text
      if l.npc and l.npc ~= "" then note = "Talk to " .. note end
    end
  elseif l.kind == "w" or l.kind == "n" then
    if way and way[4] ~= "" then place = way[4] end
    if note ~= "" then task, note = note, l.text end
    -- The return trip becomes its own step once the objective is complete.
    local at = task:find(" in the " .. place .. ", then return to ", 1, true)
    if at then task = task:sub(1, at-1) end
  elseif l.kind == "m" then
    task = l.verb .. " " .. l.text
  end
  if partnerOnly then
    local name = Member(v, other)
    if l.kind == "i" or l.kind == "o" or l.kind == "missing" then
      task = name .. " needs to " .. task:gsub("^%u", string.lower)
    else
      task = "Help " .. name .. " with " .. l.text
      note = l.sub or ""
    end
  end
  return place, task, note, way
end

local function PickupCount(v, w)
  local total = 0
  for _, l in ipairs(v.lines) do
    if l.kind == "i" and l.who[w] and ITEMS[l.id][10] == 0 and v.state[w].lv >= ITEMS[l.id][7] then
      total = total + 1
    end
  end
  return total
end

local function Note(v, focus)
  local low, forecast = {}, nil
  for _, w in ipairs(v.both and {"p", "h"} or {v.me}) do
    local info = v.state[w] and v.state[w].info
    if info and info.cap then
      local need, free = PickupCount(v, w), math.max(0, info.cap - info.used)
      if need > free then
        local deficit = need - free
        low[#low+1] = NAME[w] .. " needs " .. deficit .. " more slot" .. (deficit == 1 and "" or "s")
      elseif need > 0 and w == v.me then
        local remain = free - need
        forecast = remain == 0 and (need == 1 and "This pickup uses your last quest slot." or "These pickups will fill your quest log.") or
          ("You'll have " .. remain .. " free slot" .. (remain == 1 and "" or "s") .. " after these pickups.")
      end
    end
  end
  if #low > 0 then return table.concat(low, ". ") .. ". Check turn-ins first.", WARN end
  if v.n == 54 or (focus and focus.kind == "m") then
    local bank, bag
    for _, w in ipairs(v.both and {"p", "h"} or {v.me}) do
      local s = v.state[w]
      local m = s and s.info and s.info.mallet
      if m == "K" then bank = NAME[w] end
      if m == "B" then bag = true end
    end
    if not bag and bank then return bank .. " has the mallet in the bank. Bring it for Gahz'rilla.", WARN end
  end
  if forecast then return forecast, SOFT end
  if focus and focus.kind == "w" then
    local remaining = {}
    for _, w in ipairs(v.both and {"p","h"} or {v.me}) do
      local s = v.state[w]
      local g = s and s.info and s.info.goals[focus.id]
      if g and g[2] > g[1] then
        local unit = ITEMS[focus.id][2][1] == 261 and " ravager" .. (g[2]-g[1] == 1 and "" or "s") or ""
        remaining[#remaining+1] = NAME[w] .. " needs " .. (g[2]-g[1]) .. " more" .. unit
      end
    end
    if #remaining > 0 then return table.concat(remaining, ". ") .. ".", SOFT end
  end
  return v.far and "" or v.travel, SOFT -- the gold box already shows it
end

-- A checklist includes finished tasks, even after they vanish from Next steps.
-- For preparation stops, show the pickups here with their dungeon destinations.
local function Checks(v)
  local stop, rows, seen = STOPS[v.n], {}, {}
  local dungeon = stop[3] == 1
  for _, act in ipairs(stop[6]) do
    local kind, i = act[1], act[2]
    if v.tracking(i) and not seen[i] and (dungeon and kind == "w" or not dungeon and kind == "i") then
      local it = ITEMS[i]
      rows[#rows+1] = { id = i, kind = kind, text = it[1],
        sub = dungeon and it[8] or Dungeon(i), verb = dungeon and "Check" or "Pick up" }
      seen[i] = true
    end
  end
  if seen[32] then
    table.insert(rows, 1, {id = 32, kind = "m", text = "Mallet of Zul'Farrak",
      sub = "One in either player's bags covers the group.", verb = "Check"})
  end
  return rows, dungeon
end

local function List(v, tab, checks, focus)
  local rows = {}
  if tab == "dungeons" then
    for _, n in ipairs(v.route) do
      if STOPS[n][3] == 1 then
        rows[#rows+1] = { text = STOPS[n][2], jump = n, verb = "Stop " .. n }
      end
    end
  elseif tab == "checks" then
    for _, l in ipairs(checks) do
      l.tip = PartySummary(v,l)
      l.detail = l.kind == "i" and l.sub or l.tip
      rows[#rows+1] = l
    end
  else
    for _, l in ipairs(v.lines) do
      -- An arrival waypoint such as the boat to Southshore isn't a follow-up.
      local arrival = l.kind == "place" and D.ORDER[v.n] and D.ORDER[v.n][l.way] == 1
      if l.text and l ~= focus and not arrival then rows[#rows+1] = l end
    end
    -- When the work and hand-in share a stop, show who to return to.
    -- This is a preview only. It does not make that turn-in actionable.
    if focus and focus.kind == "w" and #rows == 0 then
      local stop = STOPS[v.n]
      for a, act in ipairs(stop[6]) do
        if act[1] == "o" and act[2] == focus.id and act[3] ~= "" then
          local sub = stop[2]
          for _, way in ipairs(stop[7]) do
            for _, link in ipairs(way[5]) do
              if link == a then sub = string.format("%s  /  %.1f, %.1f", sub,way[2],way[3]) end
            end
          end
          rows[#rows+1] = {text = act[3], verb = "Return to", kind = "after", sub = sub}
        end
      end
    end
  end
  return rows
end

function D.NewGuide(api)
  local f = CreateFrame("Frame", "DuoRouteWindow", UIParent)
  f:SetSize(WIDTH, 180)
  f.tab, f.page, f.rows, f.expanded = "steps", 1, {}, false
  api.rounded(f, "Shadow", 24, 10, "BACKGROUND", {0,0,0}, .52)
  api.rounded(f, "Panel", 14, 0, "BORDER", EDGE, 1)
  api.rounded(f, "Panel", 13, -1, "ARTWORK", PANEL, 1)

  local function Label(parent, x, y, width, size, c, font, align)
    local t = api.text(parent, font or SMALL, size, c)
    t:SetWidth(width)
    t:SetJustifyH(align or "LEFT")
    Point(t, x, y)
    return t
  end
  local function Box(parent, x, y, width, height, c)
    local t = parent:CreateTexture(nil, "ARTWORK", nil, 2)
    t:SetColorTexture(c[1], c[2], c[3], 1)
    t:SetSize(width, height)
    Point(t, x, y)
    return t
  end
  local function Glyph(parent, index, x, y, size, color)
    local t = api.art(parent, "Guide", "OVERLAY", color)
    t:SetTexCoord(index / 4, (index + 1) / 4, 0, 1)
    t:SetSize(size, size)
    Point(t, x, y)
    return t
  end
  local function Button(parent, w, h, click, title, hint)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w,h)
    b:SetScript("OnClick", click)
    api.drag(b, f, "winPos")
    b.glow = b:CreateTexture(nil, "HIGHLIGHT")
    b.glow:SetAllPoints()
    b.glow:SetColorTexture(1,1,1,.055)
    b.glow:Hide()
    api.tip(b, title, hint)
    return b
  end
  local function Icon(name, size, click, title, hint)
    local b = Button(f, 26, 26, click, title, hint)
    b.icon = api.art(b, name, "ARTWORK", INK, .78)
    b.icon:SetSize(size,size)
    b.icon:SetPoint("CENTER")
    return b
  end
  local function Caption(b, text, size, c)
    b.label = api.text(b, SMALL, size, c)
    b.label:SetPoint("CENTER")
    b.label:SetJustifyH("CENTER")
    b.label:SetText(text)
    return b
  end
  local function Tab(name)
    local b = Button(f, (BODY-8)/2, 31, function()
      f.tab, f.page = f.tab ~= name and name or "none", 1
      api.redraw()
    end, name == "steps" and "Next steps" or "Checklist", "Click again to collapse.")
    api.rounded(b, "Panel", 7, 0, "BACKGROUND", EDGE, 1)
    api.rounded(b, "Panel", 6, -1, "BORDER", RAISED, 1)
    b.active = b:CreateTexture(nil,"ARTWORK")
    b.active:SetColorTexture(GOLD[1],GOLD[2],GOLD[3],1)
    b.active:SetPoint("BOTTOMLEFT", 9, 1)
    b.active:SetPoint("BOTTOMRIGHT", -9, 1)
    b.active:SetHeight(2)
    return Caption(b, "", 14, INK)
  end

  Glyph(f, 0, PAD, 11, 21, GOLD)
  f.brand = Label(f, PAD+28, 13, 117, 15, INK, FONT)
  f.brand:SetText("Duo Route")
  f.sync = Button(f, 84, 26, api.sync,
    function() return (api.syncNote()) end,
    function() return (select(2, api.syncNote())) .. " Click to sync." end)
  Point(f.sync, WIDTH-216, 8)
  f.sync.label = Label(f.sync, 14, 6, 70, 13, MINT)
  f.sync.dot = api.art(f.sync, "Dot", "ARTWORK", MINT)
  f.sync.dot:SetSize(7,7)
  Point(f.sync.dot, 1, 10)
  f.details = Button(f, 85, 28, function()
    f.expanded = not f.expanded
    api.redraw()
  end, "Details", "Show or hide route controls, quest log space and party sync.")
  Point(f.details, WIDTH-126, 7)
  api.rounded(f.details, "Panel", 7, 0, "BACKGROUND", EDGE, 1)
  api.rounded(f.details, "Panel", 6, -1, "BORDER", RAISED, 1)
  f.details.label = Label(f.details, 5, 6, 58, 14, INK, nil, "CENTER")
  f.details.label:SetText("Details")
  f.details.chevron = api.art(f.details,"Next","ARTWORK",GOLD)
  f.details.chevron:SetSize(12,12)
  f.details.chevron:SetPoint("RIGHT",-8,0)
  f.close = Icon("Close", 12, api.close, "Hide", "Use /duoroute to show the guide again.")
  Point(f.close, WIDTH-34, 8)
  f.over = Label(f, PAD, 0, 97, 12, GOLD)
  f.heading = Button(f, BODY, 26, function()
    f.tab, f.page = f.tab ~= "dungeons" and "dungeons" or "steps", 1
    api.redraw()
  end, "Choose a dungeon", function()
    return (f.travel or "") .. " Click to choose a dungeon." .. (f.both and " This moves both guides." or "")
  end)
  f.title = Label(f.heading, 102, 5, BODY-122, 14, INK, nil, "RIGHT")
  f.chevron = api.art(f.heading,"Next","ARTWORK",GOLD)
  f.chevron:SetSize(13,13)
  f.chevron:SetPoint("RIGHT",-2,0)
  f.chevron:SetRotation(-math.pi/2)

  local body = CreateFrame("Frame", nil, f)
  f.body = body
  body:SetWidth(BODY)
  f.card = Button(f, BODY, 56, function()
    if not f.selected then return end
    f.selected = nil
    api.pick(nil)
  end, function() if f.selected then return "Selected step" end end, "Click to resume automatic directions.")
  Point(f.card, PAD, 45)
  api.rounded(f.card, "Panel", 9, 0, "BACKGROUND", { .57,.47,.32 }, 1)
  api.rounded(f.card, "Panel", 8, -1, "BORDER", RAISED, 1)
  f.place = Label(f.card, 13, 10, BODY-115, 14, GOLD)
  f.coords = Label(f.card, BODY-102, 10, 89, 14, GOLD, nil, "RIGHT")
  f.quest = Label(f.card, 13, 31, BODY-26, 16, INK, FONT)
  f.task = Label(f.card, 13, 53, BODY-26, 14, SOFT)
  f.way = Label(f.card, 13, 73, BODY-26, 14, MINT)
  f.brief = {}
  for _, w in ipairs({"p","h"}) do
    local row = CreateFrame("Frame", nil, f)
    row:SetWidth(BODY/2-4)
    Glyph(row,w == "p" and 1 or 2,0,0,17,CLASS[w])
    row.text = Label(row,22,1,BODY/2-26,14,INK)
    f.brief[w] = row
  end
  f.party = CreateFrame("Frame", nil, body)
  f.party:SetWidth(BODY)
  Label(f.party,0,0,94,11,SOFT):SetText("PARTY")
  Label(f.party,111,0,135,11,SOFT):SetText("STATUS")
  Label(f.party,BODY-79,0,79,11,SOFT,nil,"RIGHT"):SetText("QUEST LOG")
  f.members = {}
  for _, w in ipairs({"p", "h"}) do
    local r = CreateFrame("Frame", nil, f.party)
    r:SetSize(BODY, 21)
    Glyph(r,w == "p" and 1 or 2,0,1,16,CLASS[w])
    r.name = Label(r, 22, 1, 88, 13, CLASS[w], FONT)
    r.name:SetText(NAME[w])
    r.status = Label(r, 111, 1, BODY-193, 14, INK)
    r.space = Label(r, BODY-79, 1, 79, 14, INK,nil,"RIGHT")
    f.members[w] = r
  end
  f.rule = Box(body,0,0,BODY,1,EDGE)
  f.note = Label(body,0,0,BODY,13,SOFT)
  f.steps, f.checks = Tab("steps"), Tab("checks")

  -- Reuse a fixed number of rows, including at stops with many actions.
  local function Row()
    local r = Button(f, BODY, 32, function(self)
      local l = self.line
      if l.kind == "after" then return end
      if l.jump then
        f.tab, f.page = "steps", 1
        api.jump(l.jump)
      else
        local key = Key(l)
        f.selected = f.selected ~= key and key or nil
        api.pick(f.selected and l.way or nil)
      end
    end, function(self) return self.line.text end, function(self)
      local l = self.line
      if l.jump then return f.both and "Move both guides to this dungeon." or "Move your guide to this dungeon." end
      if l.kind == "after" then return "Finish the current objective before returning." end
      local tip = l.tip or ""
      if l.sub and l.sub ~= "" then tip = tip .. (tip ~= "" and ". " or "") .. l.sub end
      return tip .. (l.way and " Click to point the arrow here." or " Click to inspect.")
    end)
    r.rule = Box(r,0,0,BODY,1,EDGE)
    r.title = Label(r,0,7,BODY-30,13,INK,FONT)
    r.sub = Label(r,0,23,BODY,13,SOFT)
    r.dots = {}
    for k,w in ipairs({"p","h"}) do
      local dot = api.art(r,"Dot","ARTWORK",CLASS[w])
      dot:SetSize(7,7)
      Point(dot,BODY-20+(k-1)*11,10)
      r.dots[w] = dot
    end
    return r
  end
  for k = 1,PAGE do f.rows[k] = Row() end
  f.hint = Label(f,PAD,0,BODY,13,SOFT)
  f.pager = CreateFrame("Frame", nil, f)
  f.pager:SetSize(BODY,26)
  local function Page(dir)
    f.page = math.max(1, math.min(f.pages or 1, f.page + dir))
    api.redraw()
  end
  f.prev = Caption(Button(f.pager,86,26,function() Page(-1) end,"Previous page"),"<  Previous",13,GOLD)
  f.prev:SetPoint("LEFT")
  f.more = Caption(Button(f.pager,86,26,function() Page(1) end,"Next page"),"More  >",13,GOLD)
  f.more:SetPoint("RIGHT")
  f.pagesText = Label(f.pager,90,6,BODY-180,13,SOFT,nil,"CENTER")
  f:SetScript("OnMouseWheel",function(_,d) if f.pages > 1 then Page(d > 0 and -1 or 1) end end)

  local track = Box(f,0,0,BODY,2,EDGE)
  track:ClearAllPoints()
  track:SetPoint("BOTTOMLEFT", PAD, 38)
  f.fill = f:CreateTexture(nil,"OVERLAY")
  f.fill:SetColorTexture(GOLD[1],GOLD[2],GOLD[3],.88)
  f.fill:SetPoint("BOTTOMLEFT", PAD, 38)
  f.fill:SetHeight(2)
  f.back = Icon("Next", 13, function() api.step(-1) end, "Previous stop")
  f.back.icon:SetTexCoord(1,0,0,1)
  f.back:SetPoint("BOTTOMLEFT", 6, 6)
  f.forward = Icon("Next", 13, function() api.step(1) end, "Next stop")
  f.forward:SetPoint("BOTTOMLEFT", 33, 6)
  f.resume = Caption(Button(f, 99, 27, api.resume, "Resume the route", "Jump to the next actionable stop."),"",13,SOFT)
  f.resume:SetPoint("BOTTOMLEFT", 60, 5)
  f.mode = Caption(Button(f, 86, 27, api.mode, "Route mode", "Toggle Leveling and Full route."),"",14,GOLD)
  f.mode:SetPoint("BOTTOMRIGHT",  -108, 5)
  f.view = Caption(Button(f, 96, 27, api.view,"Party view","Switch between Both of us and Just me."),"",14,INK)
  f.view:SetPoint("BOTTOMRIGHT", -9, 5)

  local function RenderRows(v, rows, action, top)
    f.pages = math.max(1, math.ceil(#rows / PAGE))
    f.page = math.min(f.page, f.pages)
    for k, r in ipairs(f.rows) do
      local l = rows[(f.page-1)*PAGE+k]
      r.line = l
      r:SetShown(l ~= nil)
      if l then
        Point(r, PAD, top)
        local title = l.text
        if f.tab ~= "checks" then title = "|cffb7b9c1" .. l.verb .. "   |r" .. title end
        r.title:SetText(title)
        Color(r.title, (action and Key(action) == Key(l) or l.jump == v.n) and GOLD or INK)
        local h = Height(r.title,14) + 8
        local sub = l.detail or l.sub or ""
        r.sub:SetShown(sub ~= "")
        if sub ~= "" then
          Point(r.sub, 0, h+1)
          r.sub:SetText(sub)
          h = h + Height(r.sub,13) + 3
        end
        for w, dot in pairs(r.dots) do dot:SetShown(l.who and l.who[w] or false) end
        h = math.max(31,h+6)
        r:SetHeight(h)
        top = top+h
      end
    end
    f.pager:SetShown(f.pages > 1)
    if f.pages > 1 then
      Point(f.pager, PAD, top)
      f.pagesText:SetText(f.page .. " / " .. f.pages)
      f.prev:SetShown(f.page > 1)
      f.more:SetShown(f.page < f.pages)
      top = top+27
    end
    return top
  end

  local function RenderCard(v, focus)
    local place, task, note, way = CurrentAction(v, focus)
    f.place:SetText(place)
    f.place:SetWidth(way and BODY-115 or BODY-26)
    f.coords:SetText(way and string.format("%.1f, %.1f",way[2],way[3]) or "")
    local h = 16 + Height(f.place,15)
    Point(f.quest,13,h)
    f.quest:SetText(task)
    h = h + Height(f.quest,18)
    f.task:SetShown(note ~= "")
    if note ~= "" then
      Point(f.task,13,h+5)
      f.task:SetText(note)
      h = h + Height(f.task,15) + 5
    end
    -- How to get here, until you do.
    local go = v.far and not v.finished and focus and focus.kind ~= "missing" and v.travel or ""
    f.way:SetShown(go ~= "")
    if go ~= "" then
      Point(f.way,13,h+5)
      f.way:SetText(go)
      h = h + Height(f.way,15) + 5
    end
    f.card:SetHeight(h+12)
    return 45+h+12
  end

  local function RenderBrief(v, focus, y)
    local height = 0
    for _, w in ipairs({"p","h"}) do
      local row = f.brief[w]
      local show = not f.expanded and not v.finished and focus ~= nil and focus.id ~= nil and (v.both or w == v.me)
      row:SetShown(show)
      if show then
        local status, color = Status(v,w,focus)
        if status == "Pick up" then status = w == v.me and "Need it" or "Needs it" end
        local name = (w == "p" and "|cffff9dc2" or "|cffb1d980") .. Member(v,w) .. "|r"
        row.text:SetText(name .. "   " .. status)
        Color(row.text, color == GOLD and INK or color)
        Point(row, w == v.me and PAD or PAD+BODY/2+4, y+11)
        row:SetHeight(Height(row.text,17)+1)
        height = math.max(height,row:GetHeight())
      end
    end
    return y + (height > 0 and height+11 or 0)
  end

  local function Fit(height)
    f:SetHeight(height)
    local screen = UIParent:GetHeight()
    if screen and screen > 0 then f:SetScale(math.min(1,(screen-18)/height)) end
  end

  local controls = { f.sync, f.over, f.heading, track, f.fill, f.back, f.forward, f.resume, f.mode, f.view }
  function f:Render(v)
    local stop = STOPS[v.n]
    if self.currentStop ~= v.n or self.level ~= v.level then
      self.page, self.selected = 1, nil
      if self.tab ~= "none" then self.tab = "steps" end
    end
    self.currentStop, self.level, self.wayKey = v.n, v.level, v.key
    self.travel, self.both = v.travel, v.both
    self.details.chevron:SetRotation(self.expanded and math.pi/2 or -math.pi/2)
    Color(self.details.label, self.expanded and GOLD or INK)
    self.sync.label:SetText(v.sync)
    local c = v.sync == "Synced" and MINT or v.sync == "Mismatch" and WARN or SOFT
    self.sync.dot:SetVertexColor(c[1], c[2], c[3], 1)
    Color(self.sync.label,c)

    local checks, isRun = {}, false
    if self.expanded or self.selected then
      checks, isRun = Checks(v)
      if self.tab == "checks" and #checks == 0 then self.tab = "steps" end
    end
    local focus, manual = Focus(v, self.selected)
    if self.tab == "checks" then
      for _, check in ipairs(checks) do
        for _, l in ipairs(v.lines) do
          if Key(l) == Key(check) then check.way, check.who = l.way, l.who end
        end
        if check.kind == "i" and not check.who then check.verb = "Check" end
        if not manual and Key(check) == self.selected then focus, manual = check, true end
      end
    end
    if self.selected and not manual then
      self.selected = nil
      api.unpin()
    end
    -- Expanding the window never selects a step or broadcasts a route change.
    local y = RenderCard(v,focus)
    y = RenderBrief(v,focus,y)
    for _, control in ipairs(controls) do control:SetShown(self.expanded) end
    local showList = self.expanded and not v.finished
    self.body:SetShown(showList)
    self.steps:SetShown(showList)
    self.checks:SetShown(showList and #checks > 0)
    if not self.expanded then
      self:EnableMouseWheel(false)
      self.hint:Hide()
      self.pager:Hide()
      for _, row in ipairs(self.rows) do row:Hide() end
      return Fit(y+14)
    end

    self.mode.label:SetText(v.level and "Leveling" or "Full route")
    self.view.label:SetText(v.both and "Both of us" or "Just me")
    self.resume.label:SetText(v.left .. (v.left == 1 and " stop left" or " stops left"))
    self.fill:SetWidth(math.max(1, BODY * (1 - v.left / #v.route)))
    local dungeon = not isRun and focus and Dungeon(focus.id)
    self.over:SetText(string.format("Stop %02d",v.n) .. (manual and "  /  Selected" or ""))
    self.title:SetText(dungeon and "For " .. dungeon or "Choose a dungeon")
    Point(self.over,PAD,y+12)
    Point(self.heading,PAD,y+6)
    local header = math.max(Height(self.title,16),Height(self.over,15))+11
    self.heading:SetHeight(header)
    y = y+header+13
    local hint = ""
    if showList then
      Point(self.body, PAD, y)
      Point(self.party,0,0)
      local py = 19
      for _, w in ipairs({"p","h"}) do
        local r = self.members[w]
        local show = v.both or w == v.me
        r:SetShown(show)
        if show then
          Point(r,0,py)
          local status, color = Status(v,w,focus)
          r.status:SetText(status)
          Color(r.status,color)
          local info = v.state[w] and v.state[w].info
          r.space:SetText(info and info.cap and (info.used .. " / " .. info.cap) or "--")
          Color(r.space,info and info.cap and info.used >= info.cap and WARN or INK)
          py = py+23
        end
      end
      self.party:SetHeight(py)
      local h = py+3
      Point(self.rule,0,h)
      Point(self.note,0,h+8)
      local note,color = Note(v,focus)
      if v.sync == "Mismatch" then
        note = "Use the same Duo Route version on both characters. " .. note
        color = WARN
      end
      self.note:SetText(note)
      Color(self.note,color)
      h = h+Height(self.note,14)+18
      self.body:SetHeight(h)
      y = y+h
      self.steps:SetWidth(#checks == 0 and BODY or (BODY-8)/2)
      Point(self.steps,PAD,y)
      Point(self.checks,PAD+(BODY+8)/2,y)
      self.steps.label:SetText("Next steps")
      self.checks.label:SetText((isRun and "Dungeon checks" or "Pickups") .. " (" .. #checks .. ")")
      for name,b in pairs({steps=self.steps,checks=self.checks}) do
        b.active:SetShown(self.tab == name)
        Color(b.label, self.tab == name and GOLD or INK)
      end
      y = y+40
      if self.tab == "steps" then
        hint = stop[5]
      elseif self.tab == "dungeons" then
        hint = v.both and "Choose a dungeon to move both guides." or "Choose a dungeon to move your guide."
      end
    elseif v.finished then
      hint = v.left > 0 and "Check remaining stops with the arrows below."
        or v.level and "Leveling complete. Switch to Full route for the other stops." or "No stops remaining."
    end
    local rows = (showList or self.tab == "dungeons") and self.tab ~= "none" and List(v,self.tab,checks,focus) or {}
    if showList and self.tab == "steps" and #rows == 0 and hint == "" then
      hint = focus and "Last task at this stop." or "Click the stop count to resume the route."
    end
    y = RenderRows(v,rows,focus,y)
    self:EnableMouseWheel(self.pages > 1)
    self.hint:SetShown(hint ~= "")
    if hint ~= "" then
      Point(self.hint,PAD,y+4)
      self.hint:SetText(hint)
      y = y + Height(self.hint,14)+10
    end
    Fit(y+47)
  end
  return f
end
