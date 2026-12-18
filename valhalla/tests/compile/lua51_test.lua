-- 1.2.115: every Lua file of the addon must compile under Lua 5.1, the version WoW uses. 1.2.111 shipped a
-- Changelog.lua that did not compile (plain quotes inside a quoted text), and no test noticed.
local here = (arg[0] or ""):match("^(.*[/\\])") or "./"
local root = arg[1] or (here .. "../../Valhalla/")
local pass, fail = 0, 0
local function ok(cond, name, detail)
	if cond then pass = pass + 1 print("PASS  " .. name)
	else fail = fail + 1 print("FAIL  " .. name .. (detail and ("  -- " .. tostring(detail)) or "")) end
end
ok(_VERSION == "Lua 5.1", "running on Lua 5.1", _VERSION)
local files = {}
local p = io.popen('find "' .. root .. '" -name "*.lua" | sort')
for line in p:lines() do files[#files + 1] = line end
p:close()
ok(#files > 50, "found the addon's Lua files", #files)
local bad = 0
for _, f in ipairs(files) do
	local chunk, err = loadfile(f)
	if not chunk then bad = bad + 1 ok(false, "compiles: " .. f:sub(#root + 1), err) end
end
ok(bad == 0, ("all %d Lua files compile under Lua 5.1"):format(#files), bad .. " failed")
local toc = io.open(root .. "Valhalla.toc") local t = toc and toc:read("*a") if toc then toc:close() end
ok(t and t:find("Data\\Forever\\Changelog.lua", 1, true) ~= nil, "toc loads the changelog")
print(("\n%d passed, %d failed"):format(pass, fail))
if fail > 0 then os.exit(1) end
