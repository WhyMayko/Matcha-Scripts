"""Run the Memory.lua helpers against an isolated memory fixture.

Requires the optional ``lupa`` package: python -m unittest discover -s tests
"""

from pathlib import Path
import unittest

from lupa import LuaRuntime


ROOT = Path(__file__).resolve().parents[1]

FIXTURE = r"""
local offsets = {
    Instance = { Parent = 0 },
    GuiObject = { Visible = 0, ScreenGui_Enabled = 0, Rotation = 0, Text = 0, BackgroundColor3 = 0 },
    BasePart = { Color3 = 0, Transparency = 0, Primitive = 16 },
    Primitive = { Position = 100, Rotation = 200 },
    Animator = { ActiveAnimations = 16 },
    AnimationTrack = { Animation = 8, TimePosition = 16, Speed = 20, IsPlaying = 24 },
    Misc = { AnimationId = 0 },
}
local http = {}
function http:JSONDecode(raw)
    if raw == "offsets" then return { ["Roblox Version"] = "fixture", Offsets = offsets } end
    return { ["Roblox Version"] = "fixture", Types = {} }
end
game = {}
function game:GetService(name) assert(name == "HttpService"); return http end
function game:HttpGet(url) return url:find("offsets.json", 1, true) and "offsets" or "types" end
function getrbxversion() return "fixture" end

local vector = {}
vector.__index = function(self, key)
    if key == "Magnitude" then return math.sqrt(self.X^2 + self.Y^2 + self.Z^2) end
    if key == "Unit" then
        local length = self.Magnitude
        return Vector3.new(self.X / length, self.Y / length, self.Z / length)
    end
    return vector[key]
end
vector.__sub = function(a, b) return Vector3.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
function vector:Cross(b)
    return Vector3.new(self.Y*b.Z - self.Z*b.Y, self.Z*b.X - self.X*b.Z, self.X*b.Y - self.Y*b.X)
end
Vector3 = { new = function(x, y, z) return setmetatable({ X=x, Y=y, Z=z }, vector) end }

cells, writes = {}, {}
function memory_read(_, address) return cells[address] end
function memory_write(_, address, value)
    assert(address >= 2200 and address <= 2232 and address % 4 == 0, "write outside rotation")
    cells[address] = value
    writes[#writes + 1] = address
end
function reset_fixture()
    cells, writes = {}, {}
    cells[1016] = 2000
    cells[2100], cells[2104], cells[2108] = 3, 4, 5
    for i = 0, 8 do cells[2200 + i * 4] = (i == 0 or i == 4 or i == 8) and 1 or 0 end
    cells[9000] = 42
end
function assert_forward(x, y, z)
    local length = math.sqrt(x*x + y*y + z*z)
    assert(math.abs(-cells[2208] - x / length) < 1e-9)
    assert(math.abs(-cells[2220] - y / length) < 1e-9)
    assert(math.abs(-cells[2232] - z / length) < 1e-9)
    local r = { cells[2200], cells[2212], cells[2224] }
    local u = { cells[2204], cells[2216], cells[2228] }
    local f = { cells[2208], cells[2220], cells[2232] }
    local function dot(a, b) return a[1]*b[1] + a[2]*b[2] + a[3]*b[3] end
    assert(math.abs(dot(r, u)) < 1e-9 and math.abs(dot(r, f)) < 1e-9 and math.abs(dot(u, f)) < 1e-9)
    assert(math.abs(dot(r, r) - 1) < 1e-9 and math.abs(dot(u, u) - 1) < 1e-9)
end
"""

CHECKS = r"""
local memory = _G.Memory
local part = { Address = 1000 }
for _, direction in ipairs({ {1,0,0}, {-1,0,0}, {0,0,1}, {0,0,-1}, {1,0.5,1} }) do
    reset_fixture()
    local x, y, z = direction[1], direction[2], direction[3]
    assert(memory.lookat(part, Vector3.new(3+x, 4+y, 5+z), 0) == true)
    assert_forward(x, y, z)
    assert(#writes == 9 and cells[9000] == 42)
end
reset_fixture()
assert(memory.lookat(part, Vector3.new(3,4,4), 12) == false and #writes == 0)
local inside = math.rad(5)
assert(memory.lookat(part, Vector3.new(3+math.sin(inside),4,5-math.cos(inside)), 12) == false)
local outside = math.rad(7)
assert(memory.lookat(part, Vector3.new(3+math.sin(outside),4,5-math.cos(outside)), 12) == true)
reset_fixture()
local broad_inside = math.rad(89)
assert(memory.lookat(part, Vector3.new(3+math.sin(broad_inside),4,5-math.cos(broad_inside)), 180) == false)
local broad_outside = math.rad(91)
assert(memory.lookat(part, Vector3.new(3+math.sin(broad_outside),4,5-math.cos(broad_outside)), 180) == true)
reset_fixture()
local cone_inside = math.rad(44)
assert(memory.lookat(part, Vector3.new(3+math.sin(cone_inside),4,5-math.cos(cone_inside)), 90) == false)
local cone_outside = math.rad(46)
assert(memory.lookat(part, Vector3.new(3+math.sin(cone_outside),4,5-math.cos(cone_outside)), 90) == true)
reset_fixture()
assert(memory.lookat(part, Vector3.new(3,9,5), 12) == false and #writes == 0)
cells[1016] = 0
assert(memory.lookat(part, Vector3.new(4,4,5), 12) == false and #writes == 0)
assert(not pcall(memory.lookat, part, Vector3.new(4,4,5), 181))
assert(not pcall(memory.lookat, part, Vector3.new(4,4,5), -1))
"""

ANIMATION_CHECKS = r"""
local memory = _G.Memory
local animator = { Address = 4000 }
cells = {
    [4016] = 5000, [5000] = 5100,
    [5100] = 5200, [5116] = 6000,
    [5200] = 5000, [5216] = 6100,
    [6008] = 7000, [6016] = 0.35, [6020] = 1.25, [6024] = 1,
    [6108] = 7200, [6116] = 0.8, [6120] = 0.5, [6124] = 0,
    [7000] = 7100, [7100] = "rbxassetid://101",
    [7200] = 7300, [7300] = "rbxassetid://202",
}
local tracks = memory.animation(animator)
assert(#tracks == 2 and tracks[1].id == "rbxassetid://101" and tracks[2].id == "rbxassetid://202")
assert(tracks[1].position == 0.35 and tracks[1].speed == 1.25 and tracks[1].playing and tracks[1].address == 6000)
assert(tracks[2].position == 0.8 and tracks[2].speed == 0.5 and not tracks[2].playing and tracks[2].address == 6100)
local filtered = memory.animation(animator, { ["rbxassetid://202"] = true })
assert(#filtered == 1 and filtered[1].id == "rbxassetid://202")
local positions = memory.animations(animator, { ["rbxassetid://101"] = true })
assert(positions["rbxassetid://101"] == 0.35 and positions["rbxassetid://202"] == nil)
cells[5216] = 0
assert(#memory.animation(animator) == 1)
cells[5216], cells[6108] = 6100, 0
assert(#memory.animation(animator) == 1)
cells[6108], cells[5200] = 7200, 5200
local ok, message = pcall(memory.animation, animator)
assert(not ok and message:find("sentinel", 1, true), "cyclic list was not rejected")
cells[4016] = 0
assert(#memory.animation(animator) == 0)
cells[4016], cells[5000] = 5000, 5000
assert(#memory.animation(animator) == 0)
"""


class MemoryTest(unittest.TestCase):
    def test_rotation_and_deadzone(self):
        lua = LuaRuntime(unpack_returned_tuples=True)
        lua.execute(FIXTURE)
        lua.execute((ROOT / "Module/Memory/Memory.lua").read_text(encoding="utf-8"))
        lua.execute(CHECKS)

    def test_animation_tracks_and_whitelist(self):
        lua = LuaRuntime(unpack_returned_tuples=True)
        lua.execute(FIXTURE)
        lua.execute((ROOT / "Module/Memory/Memory.lua").read_text(encoding="utf-8"))
        lua.execute(ANIMATION_CHECKS)


if __name__ == "__main__":
    unittest.main()
