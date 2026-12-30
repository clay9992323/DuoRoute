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
assert(w.quest.value == "Vengeance of the Highborne")
assert(w.over.value:find("Selected"))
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
assert(w.task.value:find("Valley of Bones"))
assert(w.note.value:find("12 more ravagers") and w.rows[1].line.text == "Brother Anton")
click(w.fold)
assert(not w.body.shown)
assert(w.title.value:find("Down the Scarlet Path") and w.hint.value:find("18 / 30") and w.hint.value:find("Done"))
click(w.fold)
click(w.view)
assert(not w.members.h.shown and w.sync.label.value == "Solo")
click(w.view)
assert(w.members.h.shown)
jump(4)
click(w.checks)
assert(w.rows[1].line.id == 13 and not w.rows[2].shown) -- no full-route prerequisite
click(w.heading)
assert(w.page == 1 and w.pages > 1)
click(w.more)
assert(w.page == 2)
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
click(w.close)
assert(not w.shown)
SlashCmdList.DUOROUTE("")
assert(w.shown)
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
assert(w.sync.label.value == "Waiting" and w.members.h.space.value == "--")
message("G;h;9;0")
assert(w.currentStop == 54)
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
