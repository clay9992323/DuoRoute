-- Optional guide details. Keep the S3 quest-state message readable by 2.5.
local _, D = ...
local Details = {}
D.Details = Details

local function Number(n)
  return not (issecretvalue and issecretvalue(n)) and type(n) == "number"
    and n >= 0 and n <= 9999 and n == math.floor(n)
end

local function Space()
  local _, used = C_QuestLog.GetNumQuestLogEntries()
  local cap = C_QuestLog.GetMaxNumQuestsCanAccept()
  if Number(used) and Number(cap) and cap > 0 then return used, cap end
end

-- Multiple objectives use a single count of completed units. Keep the
-- ordinary quest status when the client has no numeric objectives yet.
local function Objective(id)
  local have, need = 0, 0
  for _, o in ipairs(C_QuestLog.GetQuestObjectives(id) or {}) do
    if not Number(o.numRequired) or o.numRequired == 0 then return end
    local n = o.finished and o.numRequired or o.numFulfilled
    if not Number(n) then return end
    need = need + o.numRequired
    have = have + math.min(n, o.numRequired)
  end
  if need > 0 and need <= 9999 then return { have, need } end
end

function Details.Read(active)
  local ok, used, cap = pcall(Space)
  local info = { goals = {}, mallet = "?" }
  if ok then info.used, info.cap = used, cap end
  for i, id in pairs(active) do
    local got, goal = pcall(Objective, id)
    if got then info.goals[i] = goal end
  end
  local count = C_Item and C_Item.GetItemCount or GetItemCount
  if count then
    local a, bags = pcall(count, 9240, false)
    local b, owned = pcall(count, 9240, true)
    if a and b and Number(bags) and Number(owned) then
      info.mallet = bags > 0 and "B" or owned > 0 and "K" or "N"
    end
  end
  return info
end

-- A single, bounded ASCII packet. No names, off-route quest IDs, item list
-- or quest text. Missing details always fall back to the ordinary S3 states.
function Details.Pack(role, info)
  local msg = table.concat({"U3", role, info.used or "-", info.cap or "-", info.mallet, ""}, ";")
  for i = 1, #D.ITEMS do
    local g = info.goals[i]
    if g then
      local chunk = i .. ":" .. g[1] .. ":" .. g[2] .. ","
      if #msg + #chunk > 240 then break end
      msg = msg .. chunk
    end
  end
  return msg
end

function Details.Parse(msg, role)
  if #msg > 240 then return end
  local w, used, cap, mallet, rest = msg:match("^U3;([ph]);([%d%-]+);([%d%-]+);([BKN?]);([%d:,]*)$")
  if not w or w ~= role then return end
  local info = { goals = {}, mallet = mallet }
  if used ~= "-" or cap ~= "-" then
    used, cap = tonumber(used), tonumber(cap)
    if not Number(used) or not Number(cap) or cap < 1 then return end
    info.used, info.cap = used, cap
  end
  while rest ~= "" do
    local i, have, need, pos = rest:match("^(%d+):(%d+):(%d+),()")
    if not pos then return end
    i, have, need = tonumber(i), tonumber(have), tonumber(need)
    if not D.ITEMS[i] or info.goals[i] or not Number(need) or need < 1 or have > need then return end
    info.goals[i] = { have, need }
    rest = rest:sub(pos)
  end
  return info
end
