local repo = "https://raw.githubusercontent.com/WhyMayko/Matcha-Scripts/main/Module/Visuals/"
if _G.Visuals then _G.Visuals.unload() end
local source = game:HttpGet(repo .. "Visuals.lua")
_G.Visuals = nil
loadstring(source)()
assert(_G.Visuals, "visual module failed to initialize!")
