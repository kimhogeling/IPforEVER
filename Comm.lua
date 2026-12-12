-- Comm.lua
-- Sends and receives the guild's professions, free times, dungeons, wishes,
-- promises, appointments and answers to them. The
-- rules (what the messages look like, which data wins) are in Sharing.lua;
-- this file talks to the game.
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

-- Puts a player's record of one kind ("P", "T", "N", "W" or "B", see Sharing.lua) in
-- line, to be sent "delay" seconds from now. Nothing happens for data without
-- a time: that isn't shared.
local function QueueRecord(kind, name, delay)
    local player = ns.db.players[name]
    if not player then
        return
    end
    local text, time = Sharing.Encode(kind, name, player, GetServerTime())
    if text then
        Sharing.Queue(outbox, { kind = kind, owner = name, time = time, text = text }, GetTime() + delay)
    end
end

-- Shares a record of yours, or of another of your characters (see ns.IsYours),
-- after a short wait (OWN_DELAY), so a run of changes goes out as one message.
function ns.ShareYours(kind, name, delay)
    if name and ns.InOurGuild() then
        QueueRecord(kind, name, delay or OWN_DELAY)
    end
end

-- Call after your free times ("T"), dungeons ("N"), wishes ("W") or promises
-- ("B") were changed in the window, or another of your characters'. They're
-- shared. (The window changes nobody else's. If it did, Sharing.Entered would
-- clear the time, so it would never be sent.)
function ns.Entered(name, kind)
    local yours = ns.IsYours(name)
    Sharing.Entered(ns.db.players[name], kind, yours, GetServerTime())
    if yours then
        ns.ShareYours(kind, name)
    end
end

-- Once per login, as soon as we know who you are in the guild: share
-- yours, and ask the others what they know.
function ns.StartSharing()
    local me = ns.OwnPlayerKey()
    if started or not ns.InOurGuild() or not me then
        return
    end
    started = true
    -- Free times and dungeons you entered for yourself before they were shared.
    Sharing.ClaimOldEntries(ns.db.players[me], GetServerTime())
    -- What an older version let you enter by hand for others. Their own
    -- records arrive in a moment, as answers to the request below.
    Sharing.DropHandEntries(ns.db.players, ns.YourCharacters())
    -- Your promises to wishes that closed while you were away (WishesTab.lua),
    -- and your appointments and answers that are over (AppointmentsChat.lua).
    ns.WishesChanged()
    ns.AppointmentsChanged()
    -- Your free times in time blocks that are gone (TimesTab.lua).
    ns.TidyTimes()
    for _, kind in ipairs(Sharing.KIND_ORDER) do
        ns.ShareYours(kind, me, 5)
    end
    Sharing.Queue(outbox, { text = Sharing.EncodeRequest(requestID) }, GetTime() + 6)
end

---------------------------------------------------------------------------
-- Sending: one message every SEND_EVERY seconds, if one is due
---------------------------------------------------------------------------

local function SendNext()
    if GetTime() < restUntil or not ns.InOurGuild() then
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
            for _, record in ipairs(Sharing.AllShared(ns.db.players)) do
                QueueRecord(record.kind, record.name, AnswerDelay())
            end
        end
    else
        -- A player's professions, free times, dungeons, wishes or promises.
        local result = Sharing.Apply(ns.db.players, message, ns.OwnPlayerKey(), GetServerTime())
        if result == "future" then
            return   -- made up or broken: not passed on, and no reason to drop what we were going to send
        end
        Sharing.Heard(outbox, message.kind, message.owner, message.time)
        if result == "stored" then
            if message.kind == "W" then
                ns.WishesChanged()   -- maybe they got what you promised, or wish for something you have
            elseif message.kind == "A" then
                ns.AppointmentsChanged()   -- maybe a new one to tell you about, or one you answered is cancelled
            end
            ns.RefreshWindow()
        elseif result == "older" then
            QueueRecord(message.kind, message.owner, AnswerDelay())   -- they have old data: send our newer one
        elseif result == "corrected" then
            QueueRecord(message.kind, message.owner, AnswerDelay())   -- wrong data about you: send yours, now newer
        end
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("CHAT_MSG_ADDON")
events:SetScript("OnEvent", function(self, event, prefix, text, channel)
    -- "and ns.db": messages can arrive before PLAYER_LOGIN, before our data is ready.
    -- InOurGuild: in another guild, its members' messages are none of our business.
    if ns.db and ns.Plain(prefix) == PREFIX and ns.Plain(channel) == "GUILD" and ns.InOurGuild() then
        OnMessage(ns.Plain(text))
    end
end)
