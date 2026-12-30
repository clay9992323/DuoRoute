-- Run from the repository root with Lua 5.1: lua tests/leveling.lua
-- The appended accessor runs only here. No saved variables or game client needed.
local D = {}
assert(loadfile("DuoRoute/Data.lua"))("DuoRoute", D)
assert(loadfile("DuoRoute/Details.lua"))("DuoRoute", D)
local f = assert(io.open("DuoRoute/DuoRoute.lua", "r"))
local source = f:read("*a")
f:close()

local sent, queue = {}, {}
function CreateFrame() return { RegisterEvent = function() end, SetScript = function() end } end
function UnitLevel() return 45 end
function time() return 1 end
function IsInGroup() return true end
SlashCmdList = {}
C_Timer = { After = function(_, fn) queue[#queue + 1] = fn end }
C_ChatInfo = { SendAddonMessage = function(_, msg) sent[#sent + 1] = msg end }
local quests = {}
C_QuestLog = {
  IsOnQuest = function(q) return quests[q] == 1 or quests[q] == 2 end,
  IsComplete = function(q) return quests[q] == 2 end,
  IsQuestFlaggedCompleted = function(q) return quests[q] == 3 end,
}

local test = assert(loadstring(source .. [[
  return {
    init = function(opts)
      me, other, db, state = "p", "h", opts, {}
      state.p = ReadMine()
      sendWaiting, drawWaiting, ready = false, false, false
    end,
    next = NextStop, status = StopStatus, lines = Lines, receive = Receive,
    version = VERSION, mode = SetMode, send = SendProgress, players = Players,
  }
]]))("DuoRoute", D)

local db
local function setup(q, stop)
  db = { view = "both", mode = "level", stop = stop or 4 }
  sent, queue, quests = {}, {}, q
  test.init(db)
end
local function hunter(codes, version)
  local data = {}
  for i = 1, #D.ITEMS do data[i] = codes[i] or 0 end
  test.receive("S" .. (version or test.version) .. ";h;57;0;" .. table.concat(data), "Hunter")
end
local function row(group, text)
  local heading
  for _, line in ipairs(test.lines()) do
    heading = line.head or heading
    if heading == group and line.text == text then return line end
  end
end
local light = "In the Name of the Light"
local letter = "Down the Scarlet Path (letter)"
local kills = "Down the Scarlet Path (ravagers)"
setup({ [1050] = 1 })
assert(test.next(0) == 2 and test.next(4) == 2)
setup({ [6141] = 3, [1050] = 1 }, 3)
assert(row("Pick up", kills) and not row("Pick up", letter))
setup({ [6141] = 3, [261] = 1, [1050] = 1 }, 3)
assert(test.next(4) == 3 and test.next(0) == 3)
assert(row("Do here", kills).way == 2 and not row("Hand in", kills))
assert(not row("Pick up", letter))
quests[261] = 2
test.init(db)
assert(row("Hand in", kills).way == 1 and not row("Do here", kills))
setup({ [261] = 3 }, 3)
assert(row("Pick up", letter))
setup({ [1052] = 2, [1050] = 1 })
assert(test.next(0) == 4 and row("Hand in", letter) and not row("Pick up", light))
setup({ [1052] = 3, [1050] = 1 })
assert(row("Pick up", light))
setup({ [6141] = 3, [261] = 1, [1050] = 1 })
hunter({ [113] = 3, [14] = 1 })
assert(row("Pick up", light).who.h and not row("Pick up", light).who.p)
assert(not row("Hand in", letter) and test.next(4) == 3)
db.stop = 3
assert(row("Do here", kills).who.p and not row("Do here", kills).who.h)
setup({ [1050] = 1, [1053] = 1 }, 9)
assert(test.next(0) == 9 and not select(2, test.status(10)))
hunter({ [14] = 1, [113] = 3 })
assert(row("Missing pickup", light).who.h and not row("Missing pickup", light).who.p)
assert(row("Do here", light).who.p and not row("Do here", light).who.h)
db.stop = 10
hunter({ [13] = 2 })
assert(row("Hand in", light).who.h and not row("Hand in", light).who.p)
assert(not row("Hand in", light).sub:find("Not finished"))
hunter({}, "2")
test.receive("G;h;54;0", "Hunter")
assert(db.mismatch and #test.players() == 1 and db.stop == 10)

-- Dalaran sets up four dungeons. The route never comes back here, so it waits
-- until both players have every pickup.
setup({}, 11)
assert(select(2, test.status(11)))
assert(not row("Pick up", "Vengeance of the Highborne").sub:find("Optional"))
hunter({ [23] = 1, [26] = 1, [17] = 1, [37] = 1 })
assert(select(2, test.status(11)))
local all = {}
for _, i in ipairs({ 23, 26, 17, 37 }) do all[D.ITEMS[i][2][1]] = 1 end
setup(all, 11)
hunter({ [23] = 1 })
assert(select(2, test.status(11)) and test.next(10) == 11)
hunter({ [23] = 1, [26] = 1, [17] = 1, [37] = 1 })
assert(not select(2, test.status(11)))
setup({}, 4)
db.view = "me"
test.mode(false, 10)
test.send(true)
for _, fn in ipairs(queue) do fn() end
assert(#sent == 1 and sent[1]:sub(1,1) == "S" and not db.modeAt)
print("Leveling checks passed")
