-- lua tests/guide.lua from the repository root (Lua 5.1).
-- Load the actual addon and drive its events and buttons using small WoW doubles.
local D, q, timers, sent = {}, {}, {}, {}
local used, inGroup, bag, bank = 38, true, 0, 0
local noop = function() end
local frame = {}
local function make(kind, parent)
  return setmetatable({ kind = kind, parent = parent, shown = true, scripts = {}, children = {} },
    { __index = frame })
end
local events
function CreateFrame(kind, name, parent)
  local f = make(kind, parent)
  if name then _G[name] = f end
  if parent then table.insert(parent.children, f) end
  return f
end
function frame:RegisterEvent(e) if e == "ADDON_LOADED" then events = self end end
function frame:SetScript(name, fn) self.scripts[name] = fn end
function frame:CreateTexture() return CreateFrame("Texture", nil, self) end
function frame:CreateFontString() return CreateFrame("Font", nil, self) end
function frame:SetShown(on) self.shown = on end
function frame:Hide() self.shown = false end
function frame:Show() self.shown = true end
function frame:SetText(text) self.value = text end
function frame:SetSize(w,h) self.width, self.height = w,h end
function frame:SetHeight(h) self.height = h end
function frame:SetWidth(w) self.width = w end
function frame:GetHeight() return self.height end
function frame:GetStringHeight() return self.size or 13 end
function frame:SetFont(font, size) self.font, self.size = font, size end
function frame:SetPoint(a,b,c) self.point, self.x, self.y = a,b,c end
function frame:SetTextColor(...) self.color = {...} end
function frame:SetScale(s) self.scale = s end
for _, method in ipairs({"SetShadowColor","SetShadowOffset","SetTexture","SetAlpha","SetVertexColor",
  "SetJustifyH","SetTexCoord","ClearAllPoints","SetMovable","SetClampedToScreen","EnableMouse",
  "RegisterForDrag","SetAllPoints","SetRotation","SetColorTexture","EnableMouseWheel"}) do
  frame[method] = noop
end

UIParent, SlashCmdList = CreateFrame("Frame"), {}
UIParent:SetSize(1366,768)
function UnitClass() return "Paladin", "PALADIN" end
function UnitLevel() return 45 end
function IsInGroup() return inGroup end
function time() return 1000 end
function date() return "12:00" end
function GetTime() return 9 end
C_Timer = { After = function(dt, fn) timers[#timers+1] = {dt,fn} end }
C_ChatInfo = { SendAddonMessage = function(_, msg) sent[#sent+1] = msg end }
C_Item = { GetItemCount = function(_, bankToo) return bag + (bankToo and bank or 0) end }
C_QuestLog = {
  GetNumQuestLogEntries = function() return used+6, used end,
  GetMaxNumQuestsCanAccept = function() return 40 end,
  IsOnQuest = function(id) return q[id] == 1 or q[id] == 2 end,
  IsComplete = function(id) return q[id] == 2 end,
  IsQuestFlaggedCompleted = function(id) return q[id] == 3 end,
  GetQuestObjectives = function(id)
    if id == 261 then return {{ numRequired = 30, numFulfilled = 18 }} end
  end,
}
local function fire(name, ...) events.scripts.OnEvent(events, name, ...) end
local function run(dt)
  local pending = timers
  timers = {}
  for _, job in ipairs(pending) do
    if job[1] <= dt then job[2]() else timers[#timers+1] = job end
  end
end
local function click(b) b.scripts.OnClick(b) run(.3) end
local function message(msg, sender)
  fire("CHAT_MSG_ADDON","DUOROUTE",msg,"PARTY",sender or "Partner")
  run(.3)
end
local function hunter(values)
  local chars = {}
  for i=1,#D.ITEMS do chars[i] = values[i] or 0 end
  message("S3;h;57;0;" .. table.concat(chars))
end
local function jump(n) SlashCmdList.DUOROUTE(tostring(n)) run(.3) end

for line in io.lines("DuoRoute/DuoRoute.toc") do
  local file = line:match("^(%w+%.lua)")
  if file then assert(loadfile("DuoRoute/" .. file))("DuoRoute", D) end
end
DuoRouteDB = { stop = 11, mode = "level", partner = { codes = string.rep("1",#D.ITEMS), lv=57 } }
fire("ADDON_LOADED","DuoRoute")
fire("PLAYER_LOGIN")
fire("PLAYER_ENTERING_WORLD")
run(4)
run(.3)
local w = DuoRouteWindow
GameTooltip = { SetOwner=noop, SetText=function(_, title) assert(type(title) == "string") end,
  AddLine=noop, Show=noop, Hide=noop }
local function simple()
  assert(w.details.shown and w.card.shown and not w.expanded)
  for _, f in ipairs({w.sync,w.heading,w.over,w.body,w.steps,w.checks,w.hint,w.pager,
    w.fill,w.back,w.forward,w.resume,w.mode,w.view}) do assert(not f.shown) end
  for _, r in ipairs(w.rows) do assert(not r.shown) end
end
simple()
w.card.scripts.OnEnter(w.card)
w.card.scripts.OnLeave(w.card)
assert(w.place.value == "Dalaran city" and w.quest.value == "Pick up Ancient Gurubashi Secrets")
assert(w.brief.h.text.value:find("Not synced") and w.brief.p.text.value:find("Need it"))
local before = #sent
click(w.details)
assert(w.expanded and w.body.shown and not w.brief.p.shown and w.heading.shown)
assert(#sent == before and w.currentStop == 11)
assert(w.sync.label.value == "Waiting" and w.members.h.space.value == "--")
assert(w.members.p.space.value == "38 / 40")
assert(w.note.value:find("2 more slots"))
fire("CHAT_MSG_ADDON","DUOROUTE","G;h;9;0","WHISPER","Stranger")
run(.3)
assert(w.currentStop == 11)
hunter({[23]=1})
assert(w.sync.label.value == "Synced" and w.members.h.space.value == "--")
message("U3;h;34;40;N;")
assert(w.members.h.space.value == "34 / 40")
assert(w.members.h.status.value == "In log" and w.members.p.status.value == "Pick up")
message("G;h;9;0", "SomeoneElse")
message("U3;h;0;40;N;", "SomeoneElse")
assert(w.currentStop == 11 and w.members.h.space.value == "34 / 40")
run(2)
local details = false
for _, msg in ipairs(sent) do
  assert(#msg <= 240)
  if msg:find("^U3;p;38;40;N;") then details = true end
end
assert(details)
click(w.checks)
assert(w.tab == "checks" and w.rows[4].line.id == 37)
assert(w.rows[4].line.detail == "Zul'Farrak")
click(w.rows[2])
assert(w.quest.value == "Pick up Vengeance of the Highborne")
assert(w.over.value:find("Selected"))
w.card.scripts.OnEnter(w.card)
w.card.scripts.OnLeave(w.card)
click(w.details)
simple()
assert(w.quest.value == "Pick up Vengeance of the Highborne")
click(w.details)
assert(w.tab == "checks" and w.over.value:find("Selected"))
click(w.card)
assert(not w.over.value:find("Selected"))
click(w.checks)
assert(w.tab == "none" and not w.rows[1].shown)
click(w.steps)
q = { [6141]=3, [261]=1 }
used = 39
hunter({[112]=3,[152]=3,[113]=3})
message("U3;h;32;40;N;")
jump(3)
assert(w.members.p.status.value == "18 / 30" and w.members.h.status.value == "Done")
assert(w.place.value == "Valley of Bones" and w.quest.value == "Kill 30 Undead Ravagers")
assert(w.note.value:find("12 more ravagers") and w.rows[1].line.text == "Brother Anton")
click(w.details)
simple()
assert(w.task.value:find("Down the Scarlet Path") and w.brief.p.text.value:find("18 / 30") and w.brief.h.text.value:find("Done"))
click(w.details)
click(w.view)
assert(not w.members.h.shown and w.sync.label.value == "Solo")
click(w.details)
simple()
assert(w.brief.p.shown and not w.brief.h.shown)
click(w.details)
click(w.view)
assert(w.members.h.shown)
jump(4)
click(w.checks)
assert(w.rows[1].line.id == 13 and not w.rows[2].shown) -- no full-route prerequisite
click(w.heading)
assert(w.page == 1 and w.pages > 1)
click(w.more)
assert(w.page == 2)
click(w.details)
simple()
click(w.details)
assert(w.tab == "dungeons" and w.page == 2 and w.pager.shown)
click(w.prev)
click(w.rows[1])
assert(w.currentStop == 9 and w.tab == "steps")
jump(54)
bank = 1
fire("BAG_UPDATE_DELAYED")
run(.3)
assert(w.note.value:find("bank"))
click(w.checks)
click(w.rows[1])
assert(w.members.p.status.value == "In bank")
bank, bag = 0, 1
fire("BAG_UPDATE_DELAYED")
run(.3)
assert(w.members.p.status.value == "In bags")
-- Each player can resize the window and the arrow. Bad sizes are ignored.
SlashCmdList.DUOROUTE("size 80")
assert(DuoRouteDB.size == 80 and w.scale == .8 and DuoRouteArrow.scale == .8)
SlashCmdList.DUOROUTE("size 5")
SlashCmdList.DUOROUTE("size")
assert(w.scale == .8)
SlashCmdList.DUOROUTE("size 100")
assert(not DuoRouteDB.size and w.scale == 1 and DuoRouteArrow.scale == 1)
click(w.close)
assert(not w.shown)
SlashCmdList.DUOROUTE("")
assert(w.shown)
simple()
-- The partner's name can arrive as Name-Realm. Group changes must not drop them.
function Ambiguate(name) return (name:gsub("%-.*", "")) end
function UnitInParty(name) return name == "Partner" end
fire("GROUP_ROSTER_UPDATE")
run(.3)
assert(w.sync.label.value == "Synced")
inGroup = false
fire("GROUP_ROSTER_UPDATE")
run(.3)
assert(w.sync.label.value == "Waiting")
inGroup = true
local none = {}
for i=1,#D.ITEMS do none[i] = 0 end
message("S3;h;57;0;" .. table.concat(none), "Partner-Realm")
assert(w.sync.label.value == "Synced")
fire("GROUP_ROSTER_UPDATE")
run(.3)
assert(w.sync.label.value == "Synced")
inGroup = false
fire("GROUP_ROSTER_UPDATE")
run(.3)
assert(w.sync.label.value == "Waiting")
click(w.details)
assert(w.members.h.space.value == "--")
click(w.details)
message("G;h;9;0")
assert(w.currentStop == 54)
-- Southshore should name the local NPC, not send the player to the dungeon.
inGroup = true
q = {[6141]=3, [261]=3, [1052]=3, [1050]=1}
jump(4)
simple()
assert(w.place.value == "Southshore" and w.coords.value == "51.5, 58.4")
assert(w.quest.value == "Pick up In the Name of the Light")
assert(w.task.value == "Talk to Raleigh the Devout")
-- Directions show until you have been near the stop, then stay away until the next one.
assert(w.way.shown and w.way.value:find("^Fly to Southshore"))
local spot = {0, 0}
function UnitPosition() return spot[1], spot[2], 0, 0 end
function GetPlayerFacing() return 0 end
function CreateVector2D(x, y) return {x = x, y = y} end
C_Map = { GetWorldPosFromMapPos = function(_, v) return 0, {x = -v.y * 3000, y = -v.x * 3000} end }
local function look() DuoRouteArrow.scripts.OnUpdate(DuoRouteArrow, 1) run(.3) end
look()
assert(w.way.shown)
spot = {-0.584 * 3000 + 100, -0.515 * 3000}
look()
assert(not w.way.shown)
spot = {0, 0}
look()
assert(not w.way.shown)
jump(14)
assert(w.way.shown and w.way.value:find("Darkshire"))
jump(4)
assert(w.way.shown)
UnitPosition, C_Map = nil, nil
message("S2;h;57;0;" .. table.concat(none))
assert(w.brief.h.text.value:find("Not synced"))
click(w.details)
assert(w.members.h.space.value == "--" and w.note.value:find("same Duo Route version"))
assert(w.title.value == "For Scarlet Monastery")
assert(w.rows[1].line.text == "Flight master" and not w.rows[2].shown)
click(w.mode)
jump(4)
click(w.checks)
click(w.rows[2])
click(w.details)
simple()
assert(w.quest.value == "Pick up An Alarming Request" and w.place.value == "Southshore")
assert(w.task.value == "Talk to Emissary Jacques")
click(w.details)
click(w.mode)
assert(w.mode.label.value == "Leveling" and w.quest.value == "Pick up In the Name of the Light")
click(w.details)
local group = {}
for i=1,#D.ITEMS do group[i] = 0 end
group[113] = 3
message("S3;h;57;0;" .. table.concat(group), "Partner-Realm")
assert(w.brief.h.text.value:find("Partner") and not w.brief.h.text.value:find("Realm"))
assert(w.brief.h.text.value:find("Needs it"))
q[1053] = 1
fire("QUEST_LOG_UPDATE")
run(.3)
assert(w.quest.value == "Partner needs to pick up In the Name of the Light")
assert(w.brief.p.text.value:find("In log"))
q[1053], group[13] = nil, 1
message("S3;h;57;0;" .. table.concat(group), "Partner-Realm")
message("U3;h;32;40;N;", "Partner-Realm")
assert(w.brief.h.text.value:find("In log") and w.brief.p.text.value:find("Need it"))
simple()
local savedLog, savedItems = C_QuestLog, C_Item
C_QuestLog, C_Item = nil, nil
local fallback = D.Details.Read({[152]=261})
assert(not fallback.cap and not fallback.goals[152] and fallback.mallet == "?")
C_QuestLog, C_Item = savedLog, savedItems

local many = { used=40,cap=40,goals={},mallet="K" }
for i=1,#D.ITEMS do many.goals[i] = {1,10} end
local packed = D.Details.Pack("p", many)
assert(#packed <= 240 and D.Details.Parse(packed,"p").goals[1][2] == 10)
for _, msg in ipairs({"U3;p;8;0;B;", "U3;p;1;40;X;", "U3;p;1;40;N;1:9:2,",
  "U3;h;5;40;B;", "U3;p;1;40;B;1:2:3", "U3;p;1;40;N;999:1:2,", packed .. packed}) do
  assert(not D.Details.Parse(msg,"p"))
end
print("Guide checks passed")
