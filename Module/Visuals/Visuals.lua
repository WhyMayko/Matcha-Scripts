local userinput = game:GetService("UserInputService")

local vis = {}
local groups = {}
local image_cache = {}

-- Exact BreezeUI Monospace character widths (eliminates TextBounds / Center=true)
local chars = {
    [" "] = 0.250,
    ["i"] = 0.223, ["j"] = 0.227, ["l"] = 0.223, ["I"] = 0.227,
    ["!"] = 0.227, [";"] = 0.227, [":"] = 0.223, ["'"] = 0.223, [","] = 0.227, ["."] = 0.223, ["|"] = 0.227,
    ["f"] = 0.303, ["r"] = 0.303, ["t"] = 0.303, ["("] = 0.303, [")"] = 0.303,
    ["["] = 0.306, ["]"] = 0.303, ["/"] = 0.303, ["\\"] = 0.303,
    ["1"] = 0.378, ["^"] = 0.378, ["*"] = 0.378, ["-"] = 0.375, ["_"] = 0.382,
    ["{"] = 0.378, ["}"] = 0.378, ['"'] = 0.382, ["`"] = 0.371,
    ["a"] = 0.458, ["c"] = 0.458, ["e"] = 0.458, ["k"] = 0.458, ["o"] = 0.458, ["s"] = 0.458,
    ["v"] = 0.458, ["x"] = 0.454, ["y"] = 0.458, ["z"] = 0.454, ["7"] = 0.458,
    ["E"] = 0.458, ["F"] = 0.458, ["J"] = 0.458, ["L"] = 0.458, ["?"] = 0.458, ["~"] = 0.458,
    ["b"] = 0.533, ["d"] = 0.533, ["g"] = 0.533, ["h"] = 0.533, ["n"] = 0.533,
    ["p"] = 0.533, ["q"] = 0.537, ["u"] = 0.533,
    ["0"] = 0.533, ["2"] = 0.530, ["3"] = 0.533, ["4"] = 0.533, ["5"] = 0.533,
    ["6"] = 0.533, ["8"] = 0.533, ["9"] = 0.533,
    ["B"] = 0.533, ["K"] = 0.533, ["P"] = 0.533, ["R"] = 0.533, ["S"] = 0.533,
    ["T"] = 0.533, ["V"] = 0.537, ["Y"] = 0.533, ["Z"] = 0.533,
    ["#"] = 0.533, ["$"] = 0.533, ["="] = 0.530, ["+"] = 0.530, ["<"] = 0.530, [">"] = 0.530,
    ["A"] = 0.609, ["C"] = 0.609, ["D"] = 0.609, ["G"] = 0.609, ["H"] = 0.609,
    ["N"] = 0.609, ["O"] = 0.613, ["Q"] = 0.613, ["U"] = 0.609, ["X"] = 0.609, ["&"] = 0.609,
    ["w"] = 0.688, ["%"] = 0.688,
    ["m"] = 0.764, ["M"] = 0.764, ["@"] = 0.764,
    ["W"] = 0.840,
}

local col_glass_bg = Color3.fromRGB(18, 20, 26)
local col_glass_bd = Color3.fromRGB(255, 255, 255)
local col_slot_bg  = Color3.fromRGB(30, 34, 44)
local col_pct_low  = Color3.fromRGB(239, 68, 68)
local col_pct_mid  = Color3.fromRGB(245, 158, 11)
local col_pct_high = Color3.fromRGB(34, 197, 94)

local box_edges = {
    { 1, 2 }, { 2, 4 }, { 4, 3 }, { 3, 1 },
    { 5, 6 }, { 6, 8 }, { 8, 7 }, { 7, 5 },
    { 1, 5 }, { 2, 6 }, { 3, 7 }, { 4, 8 },
}

local function lerp_col(a, b, t)
    return Color3.new(a.R + (b.R - a.R) * t, a.G + (b.G - a.G) * t, a.B + (b.B - a.B) * t)
end

function vis.measure(text, size)
    local s = size or 13
    local str = tostring(text or "")
    if str == "" then return 0, s end
    local w = 0
    for i = 1, #str do
        w = w + s * (chars[string.sub(str, i, i)] or 0.458)
    end
    return math.floor(w + 0.5), s
end

function vis.pct_color(pct)
    local t = math.clamp(pct or 0, 0, 1)
    if t < 0.5 then
        return lerp_col(col_pct_low, col_pct_mid, t * 2)
    end
    return lerp_col(col_pct_mid, col_pct_high, (t - 0.5) * 2)
end

function vis.image(url)
    if not url or url == "" then return nil end
    local cached = image_cache[url]
    if cached ~= nil then
        return cached ~= false and cached or nil
    end
    local ok, raw = pcall(game.HttpGet, game, url)
    if ok and type(raw) == "string" and #raw > 0 then
        image_cache[url] = raw
        return raw
    end
    image_cache[url] = false
    return nil
end

function vis.make_badge(font_size, with_icon)
    local bg = Drawing.new("Square")
    bg.Filled = true
    bg.Color = col_glass_bg
    bg.Transparency = 0.72
    bg.Corner = 6
    bg.Visible = false

    local bd = Drawing.new("Square")
    bd.Filled = false
    bd.Thickness = 1
    bd.Color = col_glass_bd
    bd.Transparency = 0.22
    bd.Corner = 6
    bd.Visible = false

    local tx = Drawing.new("Text")
    tx.Size = font_size or 13
    tx.Font = Drawing.Fonts.Monospace
    tx.Center = false
    tx.Outline = false
    tx.Visible = false

    local ic = nil
    if with_icon then
        ic = Drawing.new("Image")
        ic.Size = Vector2.new(13, 13)
        ic.Rounding = 3
        ic.Visible = false
    end

    return { bg = bg, bd = bd, tx = tx, ic = ic }
end

function vis.draw_badge(b, cx, cy, text, col, size, icon_bytes)
    local tw, th = vis.measure(text, size)
    local pad_x, pad_y = 7, 3
    local has_ic = b.ic and icon_bytes
    local ic_w = has_ic and 17 or 0
    local bw, bh = tw + pad_x * 2 + ic_w, th + pad_y * 2
    local bx = math.floor(cx - bw * 0.5)
    local by = math.floor(cy)

    b.bg.Position = Vector2.new(bx, by)
    b.bg.Size = Vector2.new(bw, bh)
    b.bg.Visible = true

    b.bd.Position = Vector2.new(bx, by)
    b.bd.Size = Vector2.new(bw, bh)
    b.bd.Visible = true

    if b.ic then
        if has_ic then
            b.ic.Data = icon_bytes
            b.ic.Position = Vector2.new(bx + pad_x, by + pad_y)
            b.ic.Visible = true
        else
            b.ic.Visible = false
        end
    end

    b.tx.Position = Vector2.new(bx + pad_x + ic_w, by + pad_y)
    b.tx.Text = text
    b.tx.Color = col
    b.tx.Visible = true
    return bh
end

function vis.hide_badge(b)
    b.bg.Visible = false
    b.bd.Visible = false
    b.tx.Visible = false
    if b.ic then b.ic.Visible = false end
end

function vis.remove_badge(b)
    b.bg:Remove()
    b.bd:Remove()
    b.tx:Remove()
    if b.ic then b.ic:Remove() end
end

function vis.make_box3d(col)
    local lines = table.create(12)
    for i = 1, 12 do
        local l = Drawing.new("Line")
        l.Thickness = 1.2
        l.Color = col or col_glass_bd
        l.Visible = false
        lines[i] = l
    end
    return { lines = lines, pts = table.create(8) }
end

function vis.bounds(model)
    local hrp = model:FindFirstChild("HumanoidRootPart")
    if hrp then
        return hrp.CFrame, Vector3.new(4, 5.5, 2.5)
    end
    local p = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
    if p then
        return p.CFrame, p.Size
    end
    return nil, nil
end

function vis.draw_box3d(box, cf, size, col)
    local hx, hy, hz = size.X * 0.5, size.Y * 0.5, size.Z * 0.5
    local pts = box.pts
    local min_x, min_y = 99999, 99999
    local max_x, max_y = -99999, -99999
    local any_on = false
    local idx = 0

    for sx = -1, 1, 2 do
        for sy = -1, 1, 2 do
            for sz = -1, 1, 2 do
                idx = idx + 1
                local wp = cf * Vector3.new(sx * hx, sy * hy, sz * hz)
                local sc, on = WorldToScreen(wp)
                pts[idx] = sc
                if on then
                    any_on = true
                    if sc.X < min_x then min_x = sc.X end
                    if sc.Y < min_y then min_y = sc.Y end
                    if sc.X > max_x then max_x = sc.X end
                    if sc.Y > max_y then max_y = sc.Y end
                end
            end
        end
    end

    local lines = box.lines
    if not any_on then
        for i = 1, 12 do lines[i].Visible = false end
        return nil
    end

    for i = 1, 12 do
        local e = box_edges[i]
        local p1, p2 = pts[e[1]], pts[e[2]]
        local l = lines[i]
        l.From = Vector2.new(p1.X, p1.Y)
        l.To = Vector2.new(p2.X, p2.Y)
        if col then l.Color = col end
        l.Visible = true
    end

    return min_x, min_y, max_x, max_y
end

function vis.hide_box3d(box)
    for i = 1, 12 do box.lines[i].Visible = false end
end

function vis.remove_box3d(box)
    for i = 1, 12 do box.lines[i]:Remove() end
end

function vis.make_section(max_rows, font_size)
    local bg = Drawing.new("Square")
    bg.Filled = true
    bg.Color = col_glass_bg
    bg.Transparency = 0.72
    bg.Corner = 8
    bg.Visible = false

    local bd = Drawing.new("Square")
    bd.Filled = false
    bd.Thickness = 1
    bd.Color = col_glass_bd
    bd.Transparency = 0.22
    bd.Corner = 8
    bd.Visible = false

    local rows = table.create(max_rows)
    for i = 1, max_rows do
        local ibg = Drawing.new("Square")
        ibg.Filled = true
        ibg.Color = col_slot_bg
        ibg.Transparency = 0.55
        ibg.Corner = 5
        ibg.Visible = false

        local img = Drawing.new("Image")
        img.Size = Vector2.new(16, 16)
        img.Rounding = 4
        img.Visible = false

        local tx = Drawing.new("Text")
        tx.Size = font_size or 12
        tx.Font = Drawing.Fonts.Monospace
        tx.Center = false
        tx.Outline = false
        tx.Visible = false

        rows[i] = { ibg = ibg, img = img, tx = tx }
    end

    return { bg = bg, bd = bd, rows = rows, max_rows = max_rows, size = font_size or 12 }
end

-- items: array of { text = string|nil, color = Color3|nil, icon = bytes|nil }
function vis.draw_section(sec, x, y, items)
    local count = math.min(#items, sec.max_rows)
    if count == 0 then
        vis.hide_section(sec)
        return
    end

    local pad = 7
    local row_h = 22
    local gap = 4
    local max_w = 0

    for i = 1, count do
        local it = items[i]
        local rw = 0
        if it.icon then rw = rw + 20 end
        if it.text and it.text ~= "" then
            local tw = vis.measure(it.text, sec.size)
            rw = rw + (it.icon and 6 or 0) + tw
        end
        if rw > max_w then max_w = rw end
    end

    local sw = math.max(36, max_w + pad * 2)
    local sh = pad * 2 + count * row_h + (count - 1) * gap
    local sx, sy = math.floor(x), math.floor(y)

    sec.bg.Position = Vector2.new(sx, sy)
    sec.bg.Size = Vector2.new(sw, sh)
    sec.bg.Visible = true

    sec.bd.Position = Vector2.new(sx, sy)
    sec.bd.Size = Vector2.new(sw, sh)
    sec.bd.Visible = true

    for i = 1, count do
        local it = items[i]
        local r = sec.rows[i]
        local ry = sy + pad + (i - 1) * (row_h + gap)
        local rx = sx + pad

        if it.icon then
            r.ibg.Position = Vector2.new(rx, ry + 1)
            r.ibg.Size = Vector2.new(20, 20)
            r.ibg.Visible = true

            r.img.Data = it.icon
            r.img.Position = Vector2.new(rx + 2, ry + 3)
            r.img.Visible = true
            rx = rx + 26
        else
            r.ibg.Visible = false
            r.img.Visible = false
        end

        if it.text and it.text ~= "" then
            r.tx.Position = Vector2.new(rx, ry + 4)
            r.tx.Text = it.text
            r.tx.Color = it.color or col_glass_bd
            r.tx.Visible = true
        else
            r.tx.Visible = false
        end
    end

    for i = count + 1, sec.max_rows do
        local r = sec.rows[i]
        r.ibg.Visible = false
        r.img.Visible = false
        r.tx.Visible = false
    end
end

function vis.hide_section(sec)
    sec.bg.Visible = false
    sec.bd.Visible = false
    for i = 1, sec.max_rows do
        local r = sec.rows[i]
        r.ibg.Visible = false
        r.img.Visible = false
        r.tx.Visible = false
    end
end

function vis.remove_section(sec)
    sec.bg:Remove()
    sec.bd:Remove()
    for i = 1, sec.max_rows do
        local r = sec.rows[i]
        r.ibg:Remove()
        r.img:Remove()
        r.tx:Remove()
    end
end

local fov_circle = Drawing.new("Circle")
fov_circle.Visible = false
fov_circle.Thickness = 1.5
fov_circle.NumSides = 32
fov_circle.Filled = false
local dirty_fov = false

function vis.fov(enabled, radius, color)
    if not enabled then
        if dirty_fov then
            fov_circle.Visible = false
            dirty_fov = false
        end
        return
    end
    dirty_fov = true
    fov_circle.Position = userinput:GetMouseLocation()
    fov_circle.Radius = radius
    fov_circle.Color = color
    fov_circle.Visible = true
end

function vis.group(opts)
    local cap = opts.cap or 32
    local size = opts.font_size or 13
    local pool = table.create(cap)
    for i = 1, cap do
        pool[i] = {
            top = vis.make_badge(size, false),
            bot = vis.make_badge(size, false),
        }
    end
    local g = {
        cap = cap,
        size = size,
        pool = pool,
        used = 0,
        dirty = false,
        count = 0,
        parts = table.create(cap),
        top_text = table.create(cap),
        top_col = table.create(cap),
        bot_text = table.create(cap),
        bot_col = table.create(cap),
        active = opts.active,
        max_dist = opts.max_dist,
    }
    groups[#groups + 1] = g
    return g
end

function vis.clear(g)
    g.count = 0
end

function vis.push(g, part, top_text, top_col, bot_text, bot_col)
    local n = g.count + 1
    if n > g.cap then return end
    g.count = n
    g.parts[n] = part
    g.top_text[n] = top_text
    g.top_col[n] = top_col
    g.bot_text[n] = bot_text
    g.bot_col[n] = bot_col
end

local function hide_group(g)
    local pool = g.pool
    for i = 1, g.used do
        local s = pool[i]
        vis.hide_badge(s.top)
        vis.hide_badge(s.bot)
    end
    g.used = 0
    g.dirty = false
end

function vis.render(cam_pos)
    for gi = 1, #groups do
        local g = groups[gi]
        if not g.active() then
            if g.dirty then hide_group(g) end
        else
            g.dirty = true
            local max_d = g.max_dist and g.max_dist() or 2000
            local idx = 0
            local pool = g.pool

            for i = 1, g.count do
                local part = g.parts[i]
                if part and part.Parent then
                    local pos = part.Position
                    local dist = (pos - cam_pos).Magnitude
                    if dist <= max_d then
                        local sc, on = WorldToScreen(pos)
                        if on then
                            idx = idx + 1
                            local s = pool[idx]
                            local tt = g.top_text[i]
                            if tt then
                                vis.draw_badge(s.top, sc.X, sc.Y - 22, tt, g.top_col[i], g.size)
                            else
                                vis.hide_badge(s.top)
                            end
                            local bt = g.bot_text[i]
                            if bt then
                                vis.draw_badge(s.bot, sc.X, sc.Y + 4, bt, g.bot_col[i], g.size)
                            else
                                vis.hide_badge(s.bot)
                            end
                        end
                    end
                end
            end

            for i = idx + 1, g.used do
                local s = pool[i]
                vis.hide_badge(s.top)
                vis.hide_badge(s.bot)
            end
            g.used = idx
        end
    end
end

function vis.unload()
    for gi = 1, #groups do
        local pool = groups[gi].pool
        for i = 1, #pool do
            vis.remove_badge(pool[i].top)
            vis.remove_badge(pool[i].bot)
        end
    end
    fov_circle:Remove()
end

return vis
