"""Run the real Memory.lua look-at helper against an isolated memory fixture.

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
    Animator = { ActiveAnimations = 0 },
    AnimationTrack = { Animation = 0, TimePosition = 0, Speed = 0, IsPlaying = 0 },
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
assert(memory.lookat(part, Vector3.new(3,9,5), 12) == false and #writes == 0)
cells[1016] = 0
assert(memory.lookat(part, Vector3.new(4,4,5), 12) == false and #writes == 0)
assert(not pcall(memory.lookat, part, Vector3.new(4,4,5), 181))
"""


class MemoryLookAtTest(unittest.TestCase):
    def test_rotation_and_deadzone(self):
        lua = LuaRuntime(unpack_returned_tuples=True)
        lua.execute(FIXTURE)
        lua.execute((ROOT / "Module/Memory/Memory.lua").read_text(encoding="utf-8"))
        lua.execute(CHECKS)


if __name__ == "__main__":
    unittest.main()
