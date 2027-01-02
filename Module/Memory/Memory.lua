local http = game:GetService("HttpService")

local function fetch_json(url)
    local ok, raw = pcall(game.HttpGet, game, url)
    if not ok or type(raw) ~= "string" then return nil end
    local dok, data = pcall(http.JSONDecode, http, raw)
    if not dok or type(data) ~= "table" then return nil end
    return data
end

local function try_animator(anim, offs, spd_off, tp_off)
    if not (anim and anim.Address and anim.Address ~= 0) then return false end
    local a = anim.Address
    for off = 0x100, 0x1000, 8 do
        local head = memory_read("uintptr_t", a + off)
        if head and head > 0x10000000000 and head < 0x7FFFFFFFFFFF then
            local first = memory_read("uintptr_t", head)
            if first and first > 0x10000000000 and first < 0x7FFFFFFFFFFF and first ~= head then
                local second = memory_read("uintptr_t", first)
                if second and second > 0x10000000000 and second < 0x7FFFFFFFFFFF then
                    local track = memory_read("uintptr_t", first + 16)
                    if track and track > 0x10000000000 and track < 0x7FFFFFFFFFFF then
                        local spd = memory_read("float", track + spd_off)
                        local tp = memory_read("float", track + tp_off)
                        if spd and spd > 0.01 and spd < 10 and tp and tp >= 0 and tp < 1000 then
                            for toff = 0x80, 0x180, 8 do
                                local p = memory_read("uintptr_t", track + toff)
                                if p and p > 0x10000000000 and p < 0x7FFFFFFFFFFF then
                                    for aoff = 0x80, 0x160, 8 do
                                        local sp = memory_read("uintptr_t", p + aoff)
                                        if sp and sp > 0x10000000000 and sp < 0x7FFFFFFFFFFF then
                                            local s = memory_read("string", sp)
                                            if type(s) == "string" and (s:find("rbxassetid://") or s:find("roblox.com/asset")) then
                                                offs.Animator.ActiveAnimations = off
                                                offs.AnimationTrack.Animation = toff
                                                offs.Misc = offs.Misc or {}
                                                offs.Misc.AnimationId = aoff
                                                return true
                                            end
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return false
end

local function resolve_anim_offsets(offs)
    local spd_off = offs.AnimationTrack and offs.AnimationTrack.Speed
    local tp_off = offs.AnimationTrack and offs.AnimationTrack.TimePosition
    if not (spd_off and tp_off) then return end
    local lp = game:GetService("Players").LocalPlayer
    local char = lp and lp.Character
    local hum = char and char:FindFirstChildWhichIsA("Humanoid")
    local anim = hum and hum:FindFirstChildWhichIsA("Animator")
    if try_animator(anim, offs, spd_off, tp_off) then return end
    for _, inst in ipairs(workspace:GetDescendants()) do
        if inst.ClassName == "Animator" and try_animator(inst, offs, spd_off, tp_off) then
            return
        end
    end
end

local function load_offsets()
    local v = getrbxversion()
    local offs, tmap

    -- Primary provider: rbxoffsets.com (verified per-version JSON)
    local rbx_data = fetch_json("https://www.rbxoffsets.com/api/v1/windows/offsets/" .. v .. "/verified/offsets.json")
    if rbx_data and rbx_data["Roblox Version"] == v and type(rbx_data.Offsets) == "table" then
        offs = rbx_data.Offsets
        tmap = { Instance = { Parent = "unsigned __int64" } }
        if offs.GuiObject and offs.LayerCollector and offs.LayerCollector.Enabled then
            offs.GuiObject.ScreenGui_Enabled = offs.LayerCollector.Enabled
        end
        if offs.GuiObject and offs.TextLabel and (offs.TextLabel.Text or offs.TextLabel.ContentText) then
            offs.GuiObject.Text = offs.TextLabel.Text or offs.TextLabel.ContentText
        end
        if offs.AnimationTrack and offs.AnimationTrack.Looped and not offs.AnimationTrack.IsPlaying then
            offs.AnimationTrack.IsPlaying = offs.AnimationTrack.Looped - 1
        end
        if offs.Animator and not offs.Animator.ActiveAnimations then
            resolve_anim_offsets(offs)
        end
    else
        -- Fallback provider: heliynn.github.io
        local root = "https://heliynn.github.io/" .. v .. "/"
        local data = fetch_json(root .. "offsets.json")
        local tdata = fetch_json(root .. "Types.json")
        assert(data and data["Roblox Version"] == v and data.Offsets, "offsets unavailable for current Roblox version!")
        assert(tdata and tdata["Roblox Version"] == v and tdata.Types, "offset types unavailable for current Roblox version!")
        offs, tmap = data.Offsets, tdata.Types
    end

    local required = {
        Instance = { "Parent" },
        GuiObject = { "Visible", "ScreenGui_Enabled", "Rotation", "Text" },
        BasePart = { "Transparency", "Primitive" },
        Primitive = { "Position", "Rotation" },
    }
    for category, fields in pairs(required) do
        local values = offs[category]
        assert(type(values) == "table", "required offset category is missing: " .. category .. "!")
        for i = 1, #fields do
            local field = fields[i]
            assert(type(values[field]) == "number" and values[field] >= 0, "required offset is invalid: " .. category .. "." .. field .. "!")
        end
    end
    return offs, tmap, v
end

local offs, types, ver = load_offsets()
local mem = { offsets = offs, types = types, version = ver }
local lookat_angle, lookat_cosine

function mem.base()
    return getbase()
end

function mem.ptr(addr, off)
    return memory_read("uintptr_t", addr + off)
end

function mem.float(addr, off)
    return memory_read("float", addr + off)
end

function mem.double(addr, off)
    return memory_read("double", addr + off)
end

function mem.int(addr, off)
    return memory_read("int", addr + off)
end

function mem.uint(addr, off)
    local value = mem.int(addr, off)
    return value < 0 and value + 4294967296 or value
end

function mem.short(addr, off)
    local value = memory_read("byte", addr + off) + memory_read("byte", addr + off + 1) * 256
    return value > 32767 and value - 65536 or value
end

function mem.ushort(addr, off)
    return memory_read("byte", addr + off) + memory_read("byte", addr + off + 1) * 256
end

function mem.w_ptr(addr, off, val)
    memory_write("uintptr_t", addr + off, val)
end

function mem.byte(addr, off)
    return memory_read("byte", addr + off)
end

function mem.bool(addr, off)
    return memory_read("byte", addr + off) == 1
end

function mem.str(addr, off)
    local p = memory_read("uintptr_t", addr + off)
    if not p or p == 0 then return nil end
    return memory_read("string", p)
end

function mem.vec2(addr, off)
    local b = addr + off
    return Vector2.new(memory_read("float", b), memory_read("float", b + 4))
end

function mem.vec3(addr, off)
    local b = addr + off
    return Vector3.new(
        memory_read("float", b),
        memory_read("float", b + 4),
        memory_read("float", b + 8)
    )
end

function mem.color3(addr, off)
    local b = addr + off
    return Color3.new(
        memory_read("float", b),
        memory_read("float", b + 4),
        memory_read("float", b + 8)
    )
end

function mem.color_u8(addr, off)
    local b = addr + off
    return Color3.fromRGB(
        memory_read("byte", b),
        memory_read("byte", b + 1),
        memory_read("byte", b + 2)
    )
end

function mem.mat3(addr, off)
    local b = addr + off
    return {
        memory_read("float", b + 0),  memory_read("float", b + 4),  memory_read("float", b + 8),
        memory_read("float", b + 12), memory_read("float", b + 16), memory_read("float", b + 20),
        memory_read("float", b + 24), memory_read("float", b + 28), memory_read("float", b + 32),
    }
end

function mem.cframe(addr, off)
    local b = addr + off
    local r = mem.mat3(b, 0)
    local p = mem.vec3(b, 36)
    return CFrame.new(p.X, p.Y, p.Z, r[1], r[4], r[7], r[2], r[5], r[8], r[3], r[6], r[9])
end

function mem.udim2(addr, off)
    local b = addr + off
    return UDim2.new(
        memory_read("float", b),
        memory_read("int", b + 4),
        memory_read("float", b + 8),
        memory_read("int", b + 12)
    )
end

function mem.w_float(addr, off, val)
    memory_write("float", addr + off, val)
end

function mem.w_double(addr, off, val)
    memory_write("double", addr + off, val)
end

function mem.w_int(addr, off, val)
    memory_write("int", addr + off, val)
end

function mem.w_uint(addr, off, val)
    memory_write("int", addr + off, val > 2147483647 and val - 4294967296 or val)
end

function mem.w_short(addr, off, val)
    val = val % 65536
    memory_write("byte", addr + off, val % 256)
    memory_write("byte", addr + off + 1, math.floor(val / 256))
end

function mem.w_byte(addr, off, val)
    memory_write("byte", addr + off, val)
end

function mem.w_bool(addr, off, val)
    memory_write("byte", addr + off, val and 1 or 0)
end

function mem.w_vec2(addr, off, v)
    local b = addr + off
    memory_write("float", b, v.X)
    memory_write("float", b + 4, v.Y)
end

function mem.w_vec3(addr, off, v)
    local b = addr + off
    memory_write("float", b, v.X)
    memory_write("float", b + 4, v.Y)
    memory_write("float", b + 8, v.Z)
end

function mem.w_color3(addr, off, c)
    local b = addr + off
    memory_write("float", b, c.R)
    memory_write("float", b + 4, c.G)
    memory_write("float", b + 8, c.B)
end

function mem.w_color_u8(addr, off, c)
    local b = addr + off
    memory_write("byte", b, math.floor(c.R * 255 + 0.5))
    memory_write("byte", b + 1, math.floor(c.G * 255 + 0.5))
    memory_write("byte", b + 2, math.floor(c.B * 255 + 0.5))
end

function mem.w_mat3(addr, off, m)
    local b = addr + off
    for i = 1, 9 do
        memory_write("float", b + (i - 1) * 4, m[i])
    end
end

function mem.w_udim2(addr, off, u)
    local b = addr + off
    memory_write("float", b, u.X.Scale)
    memory_write("int", b + 4, u.X.Offset)
    memory_write("float", b + 8, u.Y.Scale)
    memory_write("int", b + 12, u.Y.Offset)
end

local readers = {
    ["unsigned __int64"] = mem.ptr,
    ["pointer"] = mem.ptr,
    ["uintptr_t"] = mem.ptr,
    ["float"] = mem.float,
    ["double"] = mem.double,
    ["int"] = mem.int,
    ["unsigned int"] = mem.uint,
    ["short"] = mem.short,
    ["unsigned short"] = mem.ushort,
    ["uint16_t"] = mem.ushort,
    ["BYTE"] = mem.byte,
    ["byte"] = mem.byte,
    ["unsigned char"] = mem.byte,
    ["bool"] = mem.bool,
    ["string"] = mem.str,
    ["Vector2"] = mem.vec2,
    ["Vector3"] = mem.vec3,
    ["Color3"] = mem.color3,
    ["ColorUint_8"] = mem.color_u8,
    ["Matrix3x3"] = mem.mat3,
    ["CFrame"] = mem.cframe,
    ["UDim2"] = mem.udim2,
}

local writers = {
    ["unsigned __int64"] = mem.w_ptr,
    ["pointer"] = mem.w_ptr,
    ["uintptr_t"] = mem.w_ptr,
    ["float"] = mem.w_float,
    ["double"] = mem.w_double,
    ["int"] = mem.w_int,
    ["unsigned int"] = mem.w_uint,
    ["short"] = mem.w_short,
    ["unsigned short"] = mem.w_short,
    ["uint16_t"] = mem.w_short,
    ["BYTE"] = mem.w_byte,
    ["byte"] = mem.w_byte,
    ["unsigned char"] = mem.w_byte,
    ["bool"] = mem.w_bool,
    ["Vector2"] = mem.w_vec2,
    ["Vector3"] = mem.w_vec3,
    ["Color3"] = mem.w_color3,
    ["ColorUint_8"] = mem.w_color_u8,
    ["Matrix3x3"] = mem.w_mat3,
    ["UDim2"] = mem.w_udim2,
}

local function resolve(inst, cat, field)
    local c = offs[cat]
    assert(c, "missing offset category: " .. tostring(cat) .. "!")
    local off = c[field]
    assert(off, "missing offset field: " .. tostring(cat) .. "." .. tostring(field) .. "!")
    local tc = types[cat]
    local tname = tc and tc[field]
    assert(tname, "missing type for: " .. tostring(cat) .. "." .. tostring(field) .. "!")
    local addr = type(inst) == "number" and inst or inst.Address
    assert(addr and addr ~= 0, "invalid instance address!")
    return addr, off, tname
end

function mem.read(inst, cat, field)
    local addr, off, tname = resolve(inst, cat, field)
    local fn = readers[tname]
    assert(fn, "unsupported memory read type: " .. tostring(tname) .. "!")
    return fn(addr, off)
end

function mem.write(inst, cat, field, val)
    local addr, off, tname = resolve(inst, cat, field)
    local fn = writers[tname]
    assert(fn, "unsupported memory write type: " .. tostring(tname) .. "!")
    fn(addr, off, val)
end

function mem.gui_visible(gui)
    return memory_read("byte", gui.Address + offs.GuiObject.Visible) == 1
end

function mem.gui_enabled(sg)
    return memory_read("byte", sg.Address + offs.GuiObject.ScreenGui_Enabled) == 1
end

function mem.gui_rotation(gui)
    return memory_read("float", gui.Address + offs.GuiObject.Rotation)
end

function mem.gui_text(gui)
    return mem.str(gui.Address, offs.GuiObject.Text)
end

function mem.gui_color(gui)
    return mem.color3(gui.Address, offs.GuiObject.BackgroundColor3)
end

function mem.part_color(part, col)
    if col then
        mem.w_color3(part.Address, offs.BasePart.Color3, col)
        return
    end
    return mem.color3(part.Address, offs.BasePart.Color3)
end

function mem.part_trans(part, val)
    if val then
        memory_write("float", part.Address + offs.BasePart.Transparency, val)
        return
    end
    return memory_read("float", part.Address + offs.BasePart.Transparency)
end

function mem.lookat(part, target_pos, deadzone_angle)
    if deadzone_angle == nil then deadzone_angle = 0 end
    assert(type(deadzone_angle) == "number" and deadzone_angle >= 0 and deadzone_angle <= 180, "lookat deadzone angle must be between 0 and 180!")
    local prim = memory_read("uintptr_t", part.Address + offs.BasePart.Primitive)
    if not prim or prim == 0 then return false end

    local pos = mem.vec3(prim, offs.Primitive.Position)
    local dx, dz = target_pos.X - pos.X, target_pos.Z - pos.Z
    local horizontal = math.sqrt(dx * dx + dz * dz)
    if horizontal == 0 then return false end
    local rot = prim + offs.Primitive.Rotation
    if deadzone_angle > 0 then
        if deadzone_angle ~= lookat_angle then
            lookat_angle = deadzone_angle
            lookat_cosine = deadzone_angle == 180 and 0 or math.cos(math.rad(deadzone_angle * 0.5))
        end
        local look_x, look_z = -memory_read("float", rot + 8), -memory_read("float", rot + 32)
        local look_length = math.sqrt(look_x * look_x + look_z * look_z)
        if look_length > 0 then
            local dot, boundary = look_x * dx + look_z * dz, look_length * horizontal * lookat_cosine
            local tolerance = deadzone_angle < 180 and look_length * horizontal * 0.000001 or 0
            if dot + tolerance >= boundary then return false end
        end
    end
    local fwd = (target_pos - pos).Unit
    if fwd.Magnitude == 0 then return false end

    local right = fwd:Cross(Vector3.new(0, 1, 0))
    right = (right.Magnitude == 0 and Vector3.new(1, 0, 0) or right.Unit)
    local up = right:Cross(fwd).Unit

    memory_write("float", rot + 0, right.X)
    memory_write("float", rot + 4, up.X)
    memory_write("float", rot + 8, -fwd.X)
    memory_write("float", rot + 12, right.Y)
    memory_write("float", rot + 16, up.Y)
    memory_write("float", rot + 20, -fwd.Y)
    memory_write("float", rot + 24, right.Z)
    memory_write("float", rot + 28, up.Z)
    memory_write("float", rot + 32, -fwd.Z)
    return true
end

function mem.animation(animator, whitelist)
    assert(offs.Animator and type(offs.Animator.ActiveAnimations) == "number", "required offset is invalid: Animator.ActiveAnimations!")
    assert(offs.AnimationTrack and type(offs.AnimationTrack.Animation) == "number", "required offset is invalid: AnimationTrack.Animation!")
    assert(offs.AnimationTrack.TimePosition and offs.AnimationTrack.Speed and offs.AnimationTrack.IsPlaying, "required offset is invalid: AnimationTrack fields!")
    assert(offs.Misc and type(offs.Misc.AnimationId) == "number", "required offset is invalid: Misc.AnimationId!")
    local res = {}
    if not animator or not animator.Address or animator.Address == 0 then return res end
    local head = memory_read("uintptr_t", animator.Address + offs.Animator.ActiveAnimations)
    if not head or head == 0 then return res end

    local cur = memory_read("uintptr_t", head)
    local guard = 0
    while cur and cur ~= 0 and cur ~= head and guard < 64 do
        guard = guard + 1
        local track = memory_read("uintptr_t", cur + 16)
        if track and track ~= 0 then
            local playing = memory_read("byte", track + offs.AnimationTrack.IsPlaying) == 1
            local speed = memory_read("float", track + offs.AnimationTrack.Speed)
            local anim_ptr = memory_read("uintptr_t", track + offs.AnimationTrack.Animation)
            if anim_ptr and anim_ptr ~= 0 then
                local id = mem.str(anim_ptr, offs.Misc.AnimationId)
                if id and (not whitelist or whitelist[id]) then
                    res[#res + 1] = {
                        id = id,
                        position = memory_read("float", track + offs.AnimationTrack.TimePosition),
                        speed = speed,
                        playing = playing,
                        address = track,
                    }
                end
            end
        end
        cur = memory_read("uintptr_t", cur)
    end
    -- Concurrent C++ list mutation during respawn/rematch can tear a read; drop the frame safely.
    if cur ~= head then return {} end
    return res
end

function mem.animations(animator, whitelist)
    local res = {}
    for _, track in ipairs(mem.animation(animator, whitelist)) do
        res[track.id] = track.position
    end
    return res
end

local luau = {
    table_tag = 6,
    table_lsizenode = 4,
    table_node = 0x20,
    node_stride = 32,
    node_val_tag = 12,
    node_key = 16,
    node_key_tag = 28,
    string_data = 0x18,
}

local function valid_ptr(p)
    return p and p > 0x10000000000 and p < 0x7fffffffffff and p % 8 == 0
end

function mem.valid_ptr(p) return valid_ptr(p) end
function mem.luau_str(p) return valid_ptr(p) and memory_read("string", p + luau.string_data) end
function mem.luau_nodes(t) return valid_ptr(t) and memory_read("uintptr_t", t + luau.table_node) end
function mem.luau_ptr(a) return memory_read("uintptr_t", a) end
function mem.luau_num(a) return memory_read("double", a) end
function mem.luau_bool(a) return memory_read("byte", a) == 1 end
function mem.luau_tag(a) return memory_read("int", a + luau.node_val_tag) % 16 end
function mem.udata_ptr(u)
    return valid_ptr(u) and memory_read("uintptr_t", u + 16) or 0
end
function mem.luau_inst(a)
    return mem.udata_ptr(memory_read("uintptr_t", a))
end
function mem.each_node(t, fn)
    if not valid_ptr(t) or memory_read("byte", t) ~= luau.table_tag then return end
    local size, nodes = memory_read("byte", t + luau.table_lsizenode), memory_read("uintptr_t", t + luau.table_node)
    if size > 8 or not valid_ptr(nodes) then return end
    for a = nodes, nodes + (2 ^ size - 1) * luau.node_stride, luau.node_stride do
        if memory_read("int", a + luau.node_val_tag) % 16 ~= 0 and fn(a, memory_read("int", a + luau.node_key_tag) % 16) then
            return a
        end
    end
end

_G.Memory = mem
return mem
