-- prints Meter/Layout.lua as JSON for preview.py. Run: lua layout_json.lua path/to/Valhalla/Meter/Layout.lua
local t = dofile(arg[1])
local function enc(v)
	if type(v) == "table" then
		local keys = {}
		for k in pairs(v) do keys[#keys + 1] = k end
		table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
		local out = {}
		for _, k in ipairs(keys) do out[#out + 1] = string.format("%q", tostring(k)) .. ":" .. enc(v[k]) end
		return "{" .. table.concat(out, ",") .. "}"
	elseif type(v) == "string" then return string.format("%q", v)
	else return tostring(v) end
end
print(enc(t))
