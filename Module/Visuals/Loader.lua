local repo = "https://raw.githubusercontent.com/WhyMayko/Matcha-Scripts/main/Module/Visuals/"
local source = game:HttpGet(repo .. "Visuals.lua")
_G.Visuals = nil
loadstring(source)()
