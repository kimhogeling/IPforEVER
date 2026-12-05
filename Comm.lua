-- Comm.lua
-- Sends and receives the guild's professions. The rules (what the messages
-- look like, which data wins) are in Sharing.lua; this file talks to the game.
--
-- The messages go over the guild's hidden addon channel: nobody sees them in
-- chat, and only guild members who run IPforEVER receive them. They only
-- reach players who are online right now; the server doesn't keep them.

local _, ns = ...
local Sharing = ns.Sharing
local PREFIX = Sharing.PREFIX

local SEND_EVERY = 2             -- seconds between two messages: the server allows only about ten in ten seconds
local REST_WHEN_TOO_FAST = 15    -- seconds to wait when the game says we're sending too fast
local OWN_DELAY = 30             -- your own changes wait a little, so a run of skill-ups goes out as one message

local outbox = Sharing.NewOutbox()
local started = false
local restUntil = 0

-- Our request comes back to us too (we're in the guild). This random id tells us it's ours.
local requestID = tostring(math.random(100000, 999999))

-- Tell the game we want to receive messages under our name.
if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
end

-- Answers wait a random 2 to 8 seconds. If another guild member answers
-- first with the same data, ours is dropped (Sharing.Heard), so a guild full
-- of addons doesn't all say the same thing.
local function AnswerDelay()
    return math.random(2, 8)
end

-- Puts a player's professions in line, to be sent "delay" seconds from now.
-- Nothing happens for professions entered by hand: those aren't shared.
local function QueueRecord(name, delay)
    local player = ns.db.players[name]
    local text = player and Sharing.EncodeProfessions(name, player, GetServerTime())
    if text then
        Sharing.Queue(outbox, { owner = name, time = player.professionsTime, text = text }, GetTime() + delay)
    end
end

-- Shares your own professions (after a short wait, see OWN_DELAY).
function ns.ShareOwnProfessions(delay)
    local me = ns.OwnPlayerKey()
    if me and IsInGuild() then
        QueueRecord(me, delay or OWN_DELAY)
    end
end

-- Once per login, as soon as we know who you are in the guild: share
-- yours, and ask the others what they know.
function ns.StartSharing()
    if started or not IsInGuild() or not ns.OwnPlayerKey() then
        return
    end
    started = true
    ns.ShareOwnProfessions(5)
    Sharing.Queue(outbox, { text = Sharing.EncodeRequest(requestID) }, GetTime() + 6)
end

---------------------------------------------------------------------------
-- Sending: one message every SEND_EVERY seconds, if one is due
---------------------------------------------------------------------------

local function SendNext()
    if GetTime() < restUntil or not IsInGuild() then
        return
    end
    local message = Sharing.Next(outbox, GetTime())
    if not message then
        return
    end
    -- pcall: if sending fails for any reason, it doesn't stop the addon.
    local ok, result = pcall(C_ChatInfo.SendAddonMessage, PREFIX, message.text, "GUILD")
    local tooFast = Enum and Enum.SendAddonMessageResult and Enum.SendAddonMessageResult.AddonMessageThrottle
    if ok and tooFast and result == tooFast then
        Sharing.PutBack(outbox, message)   -- try again after a rest
        restUntil = GetTime() + REST_WHEN_TOO_FAST
    end
end

C_Timer.NewTicker(SEND_EVERY, SendNext)

---------------------------------------------------------------------------
-- Receiving
---------------------------------------------------------------------------

local function OnMessage(text)
    local message = Sharing.Decode(text)
    if not message then
        return   -- broken, or from a newer version of the addon that we don't understand
    end
    if message.kind == "R" then
        -- Someone came online and asks what we know: send all of it.
        if message.id ~= requestID then
            for _, name in ipairs(Sharing.AllShared(ns.db.players)) do
                QueueRecord(name, AnswerDelay())
            end
        end
    elseif message.kind == "P" then
        local result = Sharing.Apply(ns.db.players, message, ns.OwnPlayerKey(), GetServerTime())
        if result == "future" then
            return   -- made up or broken: not passed on, and no reason to drop what we were going to send
        end
        Sharing.Heard(outbox, message.owner, message.time)
        if result == "stored" then
            ns.RefreshWindow()
        elseif result == "older" then
            QueueRecord(message.owner, AnswerDelay())   -- they have old data: send our newer one
        elseif result == "corrected" then
            QueueRecord(message.owner, AnswerDelay())   -- wrong data about you: send yours, now newer
        end
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("CHAT_MSG_ADDON")
events:SetScript("OnEvent", function(self, event, prefix, text, channel)
    -- "and ns.db": messages can arrive before PLAYER_LOGIN, before our data is ready.
    if ns.db and ns.Plain(prefix) == PREFIX and ns.Plain(channel) == "GUILD" then
        OnMessage(ns.Plain(text))
    end
end)
