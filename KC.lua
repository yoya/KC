_addon.name = 'KC'
_addon.author = 'yoya'
_addon.version = '0.1.0'
_addon.commands = {'kc'}

-- エリアに入ってからの、倒した敵の数を表示する (Kill Count)。
-- AC (AccountCluster) の ac/stat.lua から独立させたアドオン。
--   //kc          今の集計を表示する
--   //kc reset    集計を消す (エリアが変わった時も消える)
-- 自分と同じパーティ / アライアンスが倒した敵を数える。倒し終えて
-- PRINT_DELAY_SEC たつと、自動で表示する。

require 'chat'  -- string:color
local packets = require 'packets'

-- 最後に倒してから、これだけたったら表示する (まとめて倒した時に 1 回だけ出す)
local PRINT_DELAY_SEC = 3

local defeated = {}   -- 敵の名前 => 倒した数
local falling = {}    -- 敵の名前 => 数 (message 20: イリュージョンで落ちた)
local ws_count = 0    -- 自分が使ったウェポンスキルの数
local print_at = nil  -- 表示する時刻 (os.clock)。無ければ nil

-- チャットへの出力。色はメッセージ種類の番号で、デフォルトだと
-- 3: オレンジ、5: 水色、6: エメラルド
local function say(color, text)
    if color ~= nil then
	text = text:color(color)
    end
    windower.add_to_chat(17, windower.to_shift_jis(text))
end

local function reset()
    defeated = {}
    falling = {}
    ws_count = 0
    print_at = nil
end

local function count_up(t, name)
    t[name] = (t[name] or 0) + 1
end

-- 自分のパーティ / アライアンスのメンバーか (エリア内にいる人だけ)
local function is_member_index(index)
    local party = windower.ffxi.get_party()
    if party == nil then
	return false
    end
    for _, x in ipairs({"p", "a1", "a2"}) do
	for i = 0, 5 do
	    local member = party[x..i]
	    if member ~= nil and member.mob ~= nil and member.mob.index == index then
		return true
	    end
	end
    end
    return false
end

local function show()
    local datetime = os.date("%X", os.time())
    if next(defeated) == nil then
	say(nil, "=== Defeated Enemy Zero === "..datetime)
    else
	say(5, "=== Defeated Enemy Table === "..datetime)
	local total = 0
	local names = {}
	for name in pairs(defeated) do
	    names[#names + 1] = name
	end
	table.sort(names)
	for _, name in ipairs(names) do
	    say(6, name..": "..defeated[name])
	    total = total + defeated[name]
	end
	say(5, "=> Total: "..total)
	for name, count in pairs(falling) do
	    say(3, "### Falling "..name..": "..count)
	end
    end
    if ws_count > 0 then
	say(nil, "### WS Count = "..ws_count)
    end
end

windower.register_event('zone change', reset)
windower.register_event('logout', reset)

windower.register_event('prerender', function()
    if print_at ~= nil and os.clock() >= print_at then
	print_at = nil
	show()
    end
end)

windower.register_event('incoming chunk', function(id, data)
    if id == 0x029 then
	-- Action Message。6: 敵を倒した、20: 敵が落ちた
	local packet = packets.parse('incoming', data)
	local mesg = packet.Message
	if mesg ~= 6 and mesg ~= 20 then
	    return
	end
	if not is_member_index(packet["Actor Index"]) then
	    return  -- 恐らく他パーティが倒している
	end
	local mob = windower.ffxi.get_mob_by_index(packet["Target Index"])
	if mob == nil then
	    return
	end
	count_up(mesg == 6 and defeated or falling, mob.name)
	print_at = os.clock() + PRINT_DELAY_SEC
    elseif id == 0x028 then
	-- Action。category 7: ウェポンスキルの開始
	local packet = packets.parse('incoming', data)
	local player = windower.ffxi.get_player()
	if packet.Category == 7 and player ~= nil and packet.Actor == player.id then
	    ws_count = ws_count + 1
	end
    end
end)

windower.register_event('addon command', function(arg1)
    if arg1 == 'reset' then
	reset()
    end
    show()
end)
