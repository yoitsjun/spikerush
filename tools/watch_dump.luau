-- Prints WatchService's last DAYS days as JSON, for tools/watch_report.py. Read only. Run it in
-- Studio's Edit datamodel with the live place open (Studio Access to API Services is on there).
local DAYS = 7
local store = game:GetService("DataStoreService"):GetDataStore("VRWatch_v1")
local out = {}
local today = math.floor((os.time() - 10 * 3600) / 86400)
for d = today - DAYS + 1, today do
	for shard = 1, 8 do
		local key = os.date("!%Y-%m-%d", d * 86400) .. "/" .. shard
		local ok, v = pcall(store.GetAsync, store, key)
		if ok and type(v) == "table" then
			out[key] = v
		elseif not ok then
			warn(key, v)
		end
	end
end
return game:GetService("HttpService"):JSONEncode(out)
