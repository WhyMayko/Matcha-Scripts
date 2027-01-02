local http = game:GetService("HttpService")
local runservice = game:GetService("RunService")

local vis = {}
local tag_defaults = {
    cap = 48,
    size = 13,
    gap = 4,
    layout = "horizontal",
    anchor = "bottom",
    offset_x = 0,
    offset_y = 24,
    max_dist = function() return 500 end,
}
local groups = {}
local targets = {}
local circles = {}
local managers = {}
local image_cache = {}
local render_connection
local render_active = false
local hide_all
local unloaded = false
local cone_config, render_cone

local function stop_render()
    if #managers == 0 and #groups == 0 and #targets == 0 and #circles == 0 and not cone_config and render_connection then
        render_connection:Disconnect()
        render_connection = nil
        render_active = false
    end
end

local function format_distance(distance)
    return tostring(math.floor(distance)) .. "m"
end

local function start_render()
    if render_connection then return end
    render_connection = runservice.RenderStepped:Connect(function()
        local active = false
        for _, manager in ipairs(managers) do
            if manager.active then
                for _, group in ipairs(manager.groups) do if group.active() then active = true; break end end
                if not active then
                    for _, layer in ipairs(manager.layers) do if layer.active() then active = true; break end end
                end
            end
            if active then break end
        end
        if not active then
            for _, group in ipairs(groups) do if group.active() then active = true; break end end
        end
        if not active then
            for _, target in ipairs(targets) do if not target.active or target.active() then active = true; break end end
        end
        if not active then
            for _, circle in ipairs(circles) do if not circle.active or circle.active() then active = true; break end end
        end
        local cone_active = cone_config and cone_config.active()
        if cone_active then active = true end
        if not active then
            if render_active and hide_all then hide_all() end
            if render_cone then render_cone(nil, false) end
            render_active = false
            return
        end
        local camera = workspace.CurrentCamera
        if not camera then
            if hide_all then hide_all() end
            if render_cone then render_cone(nil, false) end
            render_active = false
            return
        end
        render_active = true
        local cam_pos = camera.CFrame.Position
        vis.render(cam_pos)
        for _, manager in ipairs(managers) do
            if manager.active then
                for _, layer in ipairs(manager.layers) do layer:render(cam_pos) end
            end
        end
        if render_cone then render_cone(camera, cone_active) end
    end)
end

-- Exact BreezeUI Drawing.Fonts.System character widths (eliminates TextBounds / Center=true)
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

local font_system = (Drawing and Drawing.Fonts and Drawing.Fonts.System) or 1

local col_glass_bg = Color3.fromRGB(16, 18, 24)
local col_glass_bd = Color3.fromRGB(95, 105, 130)
local col_slot_bg  = Color3.fromRGB(28, 32, 42)
local col_text     = Color3.fromRGB(240, 244, 250)
local col_pct_low  = Color3.fromRGB(239, 68, 68)
local col_pct_mid  = Color3.fromRGB(245, 158, 11)
local col_pct_high = Color3.fromRGB(34, 197, 94)
local emoji_base = "https://raw.githubusercontent.com/twitter/twemoji/master/assets/72x72/"
local emoji_ids = { money_bag = "1f4b0", weightlifter = "1f3cb", scales = "2696", heart = "2764", map_pin = "1f4cd" }

local box_edges = {
    { 1, 2 }, { 2, 4 }, { 4, 3 }, { 3, 1 },
    { 5, 6 }, { 6, 8 }, { 8, 7 }, { 7, 5 },
    { 1, 5 }, { 2, 6 }, { 3, 7 }, { 4, 8 },
}

local function to_col(c)
    if type(c) == "table" then
        return Color3.fromRGB(c[1], c[2], c[3])
    end
    return c
end

local function norm_align(a)
    if a == "mid" or a == nil then return "center" end
    return a
end

local function lerp_col(a, b, t)
    return Color3.new(a.R + (b.R - a.R) * t, a.G + (b.G - a.G) * t, a.B + (b.B - a.B) * t)
end

function vis.color(r, g, b)
    if type(r) == "table" then
        return Color3.fromRGB(r[1], r[2], r[3])
    end
    return Color3.fromRGB(r, g, b)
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

function vis.image(src)
    if not src or src == "" then return nil end
    local key = tostring(src)
    local cached = image_cache[key]
    if cached ~= nil then
        return cached ~= false and cached or nil
    end

    local url = key
    if string.sub(key, 1, 4) ~= "http" then
        local id = string.match(key, "%d+")
        if not id then
            image_cache[key] = false
            return nil
        end
        local api = "https://thumbnails.roblox.com/v1/assets?assetIds=" .. id .. "&size=150x150&format=Png&isCircular=false"
        local ok_j, jraw = pcall(game.HttpGet, game, api)
        if not ok_j or type(jraw) ~= "string" then
            image_cache[key] = false
            return nil
        end
        local ok_d, data = pcall(http.JSONDecode, http, jraw)
        url = ok_d and data and data.data and data.data[1] and data.data[1].imageUrl
        if not url then
            image_cache[key] = false
            return nil
        end
    end

    local ok, raw = pcall(game.HttpGet, game, url)
    if ok and type(raw) == "string" and #raw > 0 then
        image_cache[key] = raw
        return raw
    end
    image_cache[key] = false
    return nil
end

function vis.emoji(name)
    local id = emoji_ids[name]
    assert(id, "unknown emoji name: " .. tostring(name) .. "!")
    local image = vis.image(emoji_base .. id .. ".png")
    assert(image, "failed to load emoji: " .. name .. "!")
    return image
end

local function icon_data(icon, default)
    if icon == nil then return vis.emoji(default) end
    assert(type(icon) == "string", "icon must be an emoji name or image URL!")
    if string.sub(icon, 1, 4) ~= "http" then return vis.emoji(icon) end
    local image = vis.image(icon)
    assert(image, "failed to load icon: " .. icon .. "!")
    return image
end

function vis.make_badge(font_size, with_icon)
    local bg = Drawing.new("Square")
    bg.Filled = true
    bg.Color = col_glass_bg
    bg.Transparency = 0.78
    bg.Corner = 6
    bg.ZIndex = 1
    bg.Visible = false

    local bd = Drawing.new("Square")
    bd.Filled = false
    bd.Thickness = 1
    bd.Color = col_glass_bd
    bd.Transparency = 0.25
    bd.Corner = 6
    bd.ZIndex = 2
    bd.Visible = false

    local ic = nil
    if with_icon then
        ic = Drawing.new("Image")
        ic.Size = Vector2.new(13, 13)
        ic.Rounding = 3
        ic.ZIndex = 3
        ic.Visible = false
    end

    local tx = Drawing.new("Text")
    tx.Size = font_size or 13
    tx.Font = font_system
    tx.Center = false
    tx.Outline = false
    tx.ZIndex = 3
    tx.Visible = false

    return { bg = bg, bd = bd, ic = ic, tx = tx, last_data = nil, lx = nil, ly = nil, lw = nil, lh = nil, lt = nil }
end

function vis.measure_badge(text, size, has_icon)
    local tw, th = vis.measure(text, size)
    local pad_x, pad_y = 8, 4
    local ic_w = has_icon and 18 or 0
    return tw + pad_x * 2 + ic_w, th + pad_y * 2
end

function vis.draw_badge(b, bx, by, text, col, size, icon_bytes)
    local tw, th = vis.measure(text, size)
    local pad_x, pad_y = 8, 4
    local has_ic = b.ic and icon_bytes
    local ic_w = has_ic and 18 or 0
    local bw, bh = tw + pad_x * 2 + ic_w, th + pad_y * 2
    local x, y = math.floor(bx), math.floor(by)

    if b.lx ~= x or b.ly ~= y or b.lw ~= bw or b.lh ~= bh then
        local pos = Vector2.new(x, y)
        local sz = Vector2.new(bw, bh)
        b.bg.Position = pos
        b.bg.Size = sz
        b.bd.Position = pos
        b.bd.Size = sz
        b.tx.Position = Vector2.new(x + pad_x + ic_w, y + pad_y)
        if b.ic and has_ic then
            b.ic.Position = Vector2.new(x + pad_x, y + pad_y)
        end
        b.lx, b.ly, b.lw, b.lh = x, y, bw, bh
    end

    b.bg.Visible = true
    b.bd.Visible = true

    if b.ic then
        if has_ic then
            if b.last_data ~= icon_bytes then
                b.ic.Data = icon_bytes
                b.last_data = icon_bytes
            end
            b.ic.Visible = true
        else
            b.ic.Visible = false
        end
    end

    if b.lt ~= text then
        b.tx.Text = text
        b.lt = text
    end
    b.tx.Color = to_col(col) or col_text
    b.tx.Visible = true
    return bw, bh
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

local function rank_target(indices, scores, distances, count, limit, index, score, dist, by_price)
    local at
    if count < limit then count, at = count + 1, count + 1
    elseif (by_price and score > scores[count]) or (score == scores[count] and dist < distances[count]) then at = count end
    while at and at > 1 and ((by_price and score > scores[at - 1]) or (score == scores[at - 1] and dist < distances[at - 1])) do
        indices[at], scores[at], distances[at] = indices[at - 1], scores[at - 1], distances[at - 1]
        at = at - 1
    end
    if at then indices[at], scores[at], distances[at] = index, score, dist end
    return count
end

function vis.manager()
    local manager = { badges = {}, sections = {}, groups = {}, layers = {}, active = true, closed = false }
    local function make_pool(count, size, with_icon)
        local badges = table.create(count)
        for i = 1, count do
            local badge = vis.make_badge(size, with_icon)
            manager.badges[#manager.badges + 1] = badge
            badges[i] = badge
        end
        return badges
    end
    function manager:group(opts)
        assert(not self.closed, "visual manager is unloaded!")
        assert(type(opts) == "table" and type(opts.active) == "function", "visual group needs an active callback!")
        local config = {}
        for key, value in pairs(opts) do config[key] = value end
        local active = config.active
        config.active = function() return manager.active and active() end
        local group = vis.group(config)
        self.groups[#self.groups + 1] = group
        for i = 1, #group.pool do
            local slot = group.pool[i]
            self.badges[#self.badges + 1] = slot.top
            if slot.mid then self.badges[#self.badges + 1] = slot.mid end
            self.badges[#self.badges + 1] = slot.bot
        end
        return group
    end
    function manager:tags(opts)
        assert(not self.closed, "visual manager is unloaded!")
        assert(type(opts) == "table" and type(opts.tags) == "table" and #opts.tags > 0, "tag layer needs tag definitions!")
        local cap, size = opts.cap or tag_defaults.cap, opts.size or tag_defaults.size
        local gap = opts.gap or tag_defaults.gap
        local layout, anchor = opts.layout or tag_defaults.layout, opts.anchor or tag_defaults.anchor
        local offset_x, offset_y = opts.offset_x or tag_defaults.offset_x, opts.offset_y or tag_defaults.offset_y
        local block_offset_y = opts.block_offset_y or 6
        local max_dist = opts.max_dist or tag_defaults.max_dist
        assert(type(cap) == "number" and cap % 1 == 0 and cap > 0 and type(size) == "number" and size > 0, "tag layer needs a positive cap and size!")
        assert(type(gap) == "number" and type(offset_x) == "number" and type(offset_y) == "number", "tag layer needs numeric spacing and offsets!")
        assert(type(opts.active) == "function" and type(max_dist) == "function", "tag layer needs active and max_dist callbacks!")
        assert(type(opts.entries) == "function", "tag layer needs an entries callback!")
        local layer = {
            cap = cap,
            size = size,
            gap = gap,
            layout = layout,
            anchor = anchor,
            offset_x = offset_x,
            offset_y = offset_y,
            block_offset_y = block_offset_y,
            tag_part = opts.tag_part,
            block_part = opts.block_part,
            active = opts.active,
            max_dist = max_dist,
            entries = opts.entries,
            defs = opts.tags,
            pools = table.create(#opts.tags),
            sections = table.create(#opts.tags),
            block_items = table.create(#opts.tags),
            icons = table.create(#opts.tags),
            shown = 0,
            texts = table.create(cap),
            colors = table.create(cap),
            widths = table.create(cap),
            heights = table.create(cap),
            indices = table.create(cap),
            scores = table.create(cap),
            distances = table.create(cap),
            screens = table.create(cap),
            max_count = opts.max_count,
            sort_by = opts.sort_by,
        }
        assert(layer.layout == "horizontal" or layer.layout == "vertical", "tag layout must be horizontal or vertical!")
        assert(layer.anchor == "top" or layer.anchor == "bottom" or layer.anchor == "left" or layer.anchor == "right", "tag anchor must be top, bottom, left or right!")
        for slot = 1, layer.cap do
            layer.texts[slot], layer.colors[slot] = table.create(#layer.defs), table.create(#layer.defs)
            layer.widths[slot], layer.heights[slot] = table.create(#layer.defs), table.create(#layer.defs)
        end
        for i = 1, #layer.defs do
            local def = layer.defs[i]
            assert(def.name == true or def.distance == true or type(def.text) == "function", "each tag needs a name, distance or text value!")
            assert(def.icon == nil or type(def.icon) == "string", "tag icons must be emoji names or image URLs!")
            layer.icons[i] = def.distance and icon_data(nil, "map_pin") or (def.icon and icon_data(def.icon) or nil)
            if def.block then
                layer.sections[i], layer.block_items[i] = table.create(layer.cap), table.create(layer.cap)
                for slot = 1, layer.cap do
                    local section = vis.make_section(1, def.size or layer.size, def.align or "center")
                    layer.sections[i][slot] = section
                    layer.block_items[i][slot] = { { text = "", color = col_text } }
                    manager.sections[#manager.sections + 1] = section
                end
            else
                layer.pools[i] = make_pool(layer.cap, layer.size, layer.icons[i] ~= nil)
                for slot = 1, layer.cap do manager.badges[#manager.badges + 1] = layer.pools[i][slot] end
            end
        end
        function layer:hide()
            for slot = 1, self.shown do
                for tag = 1, #self.defs do
                    if self.defs[tag].block then vis.hide_section(self.sections[tag][slot])
                    else vis.hide_badge(self.pools[tag][slot]) end
                end
            end
            self.shown = 0
        end
        function layer:render(cam_pos)
            if manager.closed or not manager.active or not self.active() then self:hide(); return end
            local entries = self.entries()
            local shown, max_dist = 0, self.max_dist()
            local limit, count = self.max_count and self.max_count() or self.cap, 0
            local by_price = self.sort_by and self.sort_by() == "Price"
            if limit > self.cap then limit = self.cap end
            for i = 1, limit > 0 and #entries or 0 do
                local entry = entries[i]
                local part = entry and entry.part
                if part and part.Parent then
                    local pos = part.Position
                    local dist = (pos - cam_pos).Magnitude
                    if dist <= max_dist then
                        local screen, on = WorldToScreen(pos)
                        if on and limit > 0 then
                            self.screens[i] = screen
                            count = rank_target(self.indices, self.scores, self.distances, count, limit, i, by_price and entry.value or 0, dist, by_price)
                        end
                    end
                end
            end
            for rank = 1, count do
                local index = self.indices[rank]
                local entry = entries[index]
                local part, screen = entry and entry.part, self.screens[index]
                if part and part.Parent then
                    local slot = shown + 1
                    local texts, colors = self.texts[slot], self.colors[slot]
                    local widths, heights = self.widths[slot], self.heights[slot]
                    local total_w, total_h, badge_count, block_count = 0, 0, 0, 0
                    for tag = 1, #self.defs do
                        local def = self.defs[tag]
                        local enabled = not def.show or def.show()
                        local text = enabled and (def.distance and format_distance(self.distances[rank]) or (def.name and entry.name or def.text(entry))) or nil
                        texts[tag] = text
                        if text then
                            local color = def.color or col_text
                            if type(color) == "function" then color = color(entry) end
                            colors[tag] = color
                            if def.block then
                                block_count = block_count + 1
                            else
                                local w, h = vis.measure_badge(text, self.size, self.icons[tag] ~= nil)
                                widths[tag], heights[tag] = w, h
                                badge_count = badge_count + 1
                                if self.layout == "horizontal" then
                                    total_w = total_w + w + (badge_count > 1 and self.gap or 0)
                                    total_h = math.max(total_h, h)
                                else
                                    total_w = math.max(total_w, w)
                                    total_h = total_h + h + (badge_count > 1 and self.gap or 0)
                                end
                            end
                        end
                    end
                    if badge_count + block_count > 0 then
                        local tag_screen, tag_on, block_screen, block_on = screen, true, screen, true
                        if self.tag_part then
                            local tag_part = self.tag_part(entry)
                            tag_on = tag_part and tag_part.Parent ~= nil
                            if tag_on then tag_screen, tag_on = WorldToScreen(tag_part.Position) end
                        end
                        if self.block_part then
                            local block_part = self.block_part(entry)
                            block_on = block_part and block_part.Parent ~= nil
                            if block_on then block_screen, block_on = WorldToScreen(block_part.Position) end
                        end
                        local sx, sy = tag_screen.X - total_w * 0.5 + self.offset_x, tag_screen.Y + self.offset_y
                        if self.anchor == "top" then sy = tag_screen.Y - total_h - self.offset_y end
                        if self.anchor == "left" then sx, sy = tag_screen.X - total_w - self.offset_x, tag_screen.Y - total_h * 0.5 + self.offset_y end
                        if self.anchor == "right" then sx, sy = tag_screen.X + self.offset_x, tag_screen.Y - total_h * 0.5 + self.offset_y end
                        local x, y, block_index = sx, sy, 0
                        for tag = 1, #self.defs do
                            local def = self.defs[tag]
                            local text = texts[tag]
                            if text then
                                if def.block then
                                    block_index = block_index + 1
                                    local section, items = self.sections[tag][slot], self.block_items[tag][slot]
                                    items[1].text, items[1].color = text, colors[tag]
                                    local width = vis.measure(text, section.size) + 16
                                    if block_on then vis.draw_section(section, block_screen.X - width * 0.5, block_screen.Y + self.block_offset_y + (block_index - 1) * 30, items) else vis.hide_section(section) end
                                else
                                    local bx, by = x, y
                                    if self.layout == "horizontal" then
                                        by = sy + (total_h - heights[tag]) * 0.5
                                    else
                                        bx = sx + (total_w - widths[tag]) * 0.5
                                    end
                                    if tag_on then
                                        vis.draw_badge(self.pools[tag][slot], bx, by, text, colors[tag], self.size, self.icons[tag])
                                    else
                                        vis.hide_badge(self.pools[tag][slot])
                                    end
                                    if self.layout == "horizontal" then x = x + widths[tag] + self.gap else y = y + heights[tag] + self.gap end
                                end
                            elseif def.block then
                                vis.hide_section(self.sections[tag][slot])
                            else
                                vis.hide_badge(self.pools[tag][slot])
                            end
                        end
                        shown = slot
                    else
                        for tag = 1, #self.defs do
                            if self.defs[tag].block then vis.hide_section(self.sections[tag][slot])
                            else vis.hide_badge(self.pools[tag][slot]) end
                        end
                    end
                end
            end
            for slot = shown + 1, self.shown do
                for tag = 1, #self.defs do
                    if self.defs[tag].block then vis.hide_section(self.sections[tag][slot])
                    else vis.hide_badge(self.pools[tag][slot]) end
                end
            end
            self.shown = shown
        end
        self.layers[#self.layers + 1] = layer
        if not layer.active() then layer:hide() end
        return layer
    end
    function manager:hide()
        self.active = false
        for i = 1, #self.badges do vis.hide_badge(self.badges[i]) end
        for i = 1, #self.sections do vis.hide_section(self.sections[i]) end
    end
    function manager:pool(count, size, with_icon)
        assert(not self.closed, "visual manager is unloaded!")
        return make_pool(count, size, with_icon)
    end
    function manager:show()
        assert(not self.closed, "visual manager is unloaded!")
        self.active = true
        start_render()
    end
    function manager:unload()
        if self.closed then return end
        self.active = false
        for i = 1, #self.badges do vis.remove_badge(self.badges[i]) end
        for i = 1, #self.sections do vis.remove_section(self.sections[i]) end
        for i = 1, #self.groups do
            local group = self.groups[i]
            for j = #groups, 1, -1 do
                if groups[j] == group then table.remove(groups, j); break end
            end
            group.pool, group.parts, group.hums = {}, {}, nil
            group.w_parts, group.w_hums = {}, nil
            group.top_text, group.top_col, group.bot_text, group.bot_col = {}, {}, {}, {}
            group.w_top_text, group.w_top_col, group.w_bot_text, group.w_bot_col = {}, {}, {}, {}
            group.values, group.w_values = {}, {}
            group.indices, group.scores, group.distances, group.screens = {}, {}, {}, {}
            group.count, group.w_count, group.used = 0, 0, 0
            group.dirty = false
        end
        for i = #managers, 1, -1 do
            if managers[i] == self then table.remove(managers, i); break end
        end
        self.badges, self.sections, self.groups, self.layers, self.closed = {}, {}, {}, {}, true
        stop_render()
    end
    managers[#managers + 1] = manager
    return manager
end

function vis.bounds(model, cached_root, cached_size)
    local hrp = (cached_root and cached_root.Parent == model) and cached_root or model:FindFirstChild("HumanoidRootPart")
    if hrp then
        return hrp.CFrame, Vector3.new(3.2, 5.2, 1.8), hrp, nil
    end

    if cached_root and cached_root.Parent == model and cached_size then
        return cached_root.CFrame, cached_size, cached_root, cached_size
    end

    if model:IsA("BasePart") then
        return model.CFrame, model.Size, model, model.Size
    end

    local p = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
    if not p then return nil, nil, nil, nil end

    -- Compute multi-part object bounds once and cache
    local min_v = Vector3.new(99999, 99999, 99999)
    local max_v = Vector3.new(-99999, -99999, -99999)
    local count = 0
    for _, c in ipairs(model:GetChildren()) do
        if c:IsA("BasePart") then
            count = count + 1
            local lp = c.Position - p.Position
            local hs = c.Size * 0.5
            min_v = min_v:Min(lp - hs)
            max_v = max_v:Max(lp + hs)
        end
    end
    local sz = count > 1 and (max_v - min_v) or p.Size
    return p.CFrame, sz, p, sz
end

function vis.make_box3d(col)
    local c = to_col(col) or col_glass_bd
    local lines = table.create(12)
    for i = 1, 12 do
        local l = Drawing.new("Line")
        l.Thickness = 1.2
        l.Color = c
        l.ZIndex = 1
        l.Visible = false
        lines[i] = l
    end
    return { lines = lines, pts = table.create(8) }
end

function vis.draw_box3d(box, cf, size, col)
    local hx, hy, hz = size.X * 0.5, size.Y * 0.5, size.Z * 0.5
    local pos = cf.Position
    local right = cf.RightVector
    local up = cf.UpVector
    local look = cf.LookVector
    local pts = box.pts
    local lines = box.lines
    local min_x, min_y = 99999, 99999
    local max_x, max_y = -99999, -99999
    local idx = 0

    for sx = -1, 1, 2 do
        for sy = -1, 1, 2 do
            for sz = -1, 1, 2 do
                idx = idx + 1
                local wp = pos + right * (sx * hx) + up * (sy * hy) + look * (sz * hz)
                local sc, on = WorldToScreen(wp)
                if not on or (sc.X == 0 and sc.Y == 0) then
                    for i = 1, 12 do lines[i].Visible = false end
                    return nil
                end
                pts[idx] = sc
                if sc.X < min_x then min_x = sc.X end
                if sc.Y < min_y then min_y = sc.Y end
                if sc.X > max_x then max_x = sc.X end
                if sc.Y > max_y then max_y = sc.Y end
            end
        end
    end

    local c = col and to_col(col) or nil
    for i = 1, 12 do
        local e = box_edges[i]
        local p1, p2 = pts[e[1]], pts[e[2]]
        local l = lines[i]
        l.From = Vector2.new(p1.X, p1.Y)
        l.To = Vector2.new(p2.X, p2.Y)
        if c then l.Color = c end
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

function vis.make_section(max_rows, font_size, align)
    local bg = Drawing.new("Square")
    bg.Filled = true
    bg.Color = col_glass_bg
    bg.Transparency = 0.78
    bg.Corner = 8
    bg.ZIndex = 1
    bg.Visible = false

    local bd = Drawing.new("Square")
    bd.Filled = false
    bd.Thickness = 1
    bd.Color = col_glass_bd
    bd.Transparency = 0.25
    bd.Corner = 8
    bd.ZIndex = 2
    bd.Visible = false

    local rows = table.create(max_rows)
    for i = 1, max_rows do
        local ibg = Drawing.new("Square")
        ibg.Filled = true
        ibg.Color = col_slot_bg
        ibg.Transparency = 0.65
        ibg.Corner = 5
        ibg.ZIndex = 2
        ibg.Visible = false

        local img = Drawing.new("Image")
        img.Size = Vector2.new(16, 16)
        img.Rounding = 4
        img.ZIndex = 3
        img.Visible = false

        local tx = Drawing.new("Text")
        tx.Size = font_size or 12
        tx.Font = font_system
        tx.Center = false
        tx.Outline = false
        tx.ZIndex = 3
        tx.Visible = false

        rows[i] = { ibg = ibg, img = img, tx = tx, last_data = nil, rw = 0 }
    end

    return { bg = bg, bd = bd, rows = rows, max_rows = max_rows, size = font_size or 12, align = norm_align(align) }
end

function vis.draw_section(sec, x, y, items)
    local count = math.min(#items, sec.max_rows)
    if count == 0 then
        vis.hide_section(sec)
        return 0, 0
    end

    local pad = 8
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
        sec.rows[i].rw = rw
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

    local align = sec.align
    local inner_w = sw - pad * 2

    for i = 1, count do
        local it = items[i]
        local r = sec.rows[i]
        local ry = sy + pad + (i - 1) * (row_h + gap)
        local rx
        if align == "left" then
            rx = sx + pad
        elseif align == "right" then
            rx = sx + sw - pad - r.rw
        else
            rx = sx + pad + math.floor((inner_w - r.rw) * 0.5)
        end

        if it.icon then
            r.ibg.Position = Vector2.new(rx, ry + 1)
            r.ibg.Size = Vector2.new(20, 20)
            r.ibg.Visible = true

            if r.last_data ~= it.icon then
                r.img.Data = it.icon
                r.last_data = it.icon
            end
            r.img.Position = Vector2.new(rx + 2, ry + 3)
            r.img.Visible = true
            rx = rx + 26
        else
            r.ibg.Visible = false
            r.img.Visible = false
        end

        if it.text and it.text ~= "" then
            r.tx.Position = Vector2.new(rx, ry + math.floor((row_h - sec.size) * 0.5))
            r.tx.Text = it.text
            r.tx.Color = to_col(it.color) or col_text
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

    return sw, sh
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
        local row = sec.rows[i]
        row.ibg:Remove()
        row.img:Remove()
        row.tx:Remove()
    end
end

-- Tag Pack: groups badges into a single customizable container
-- opts: { max_tags=4, anchor="top"|"bottom"|"left"|"right", layout="vertical"|"horizontal", align="center"|"left"|"right", valign="center"|"top"|"bottom", gap=4, font_size=13 }
function vis.make_pack(opts)
    local cap = (opts and opts.max_tags) or 4
    local size = (opts and opts.font_size) or 13
    local badges = table.create(cap)
    for i = 1, cap do
        badges[i] = vis.make_badge(size, true)
    end
    return {
        badges = badges,
        cap = cap,
        size = size,
        anchor = (opts and opts.anchor) or "top",
        layout = (opts and opts.layout) or "vertical",
        align = norm_align(opts and opts.align),
        valign = norm_align(opts and opts.valign),
        gap = (opts and opts.gap) or 4,
        ws = table.create(cap),
        hs = table.create(cap),
    }
end

function vis.draw_pack(pack, min_x, min_y, max_x, max_y, entries)
    local count = math.min(#entries, pack.cap)
    if count == 0 then
        vis.hide_pack(pack)
        return
    end

    local gap = pack.gap
    local ws, hs = pack.ws, pack.hs
    local total_w, total_h = 0, 0

    for i = 1, count do
        local e = entries[i]
        local w, h = vis.measure_badge(e.text, pack.size, e.icon ~= nil)
        ws[i], hs[i] = w, h
        if pack.layout == "horizontal" then
            total_w = total_w + w + (i > 1 and gap or 0)
            if h > total_h then total_h = h end
        else
            total_h = total_h + h + (i > 1 and gap or 0)
            if w > total_w then total_w = w end
        end
    end

    local cx = (min_x + max_x) * 0.5
    local cy = (min_y + max_y) * 0.5
    local anc = pack.anchor
    local align = pack.align
    local valign = pack.valign
    local sx, sy

    if anc == "top" or anc == "bottom" then
        if align == "left" then
            sx = min_x
        elseif align == "right" then
            sx = max_x - total_w
        else
            sx = cx - total_w * 0.5
        end
        sy = anc == "top" and (min_y - total_h - 6) or (max_y + 6)
    else
        sx = anc == "left" and (min_x - total_w - 8) or (max_x + 8)
        if valign == "top" then
            sy = min_y
        elseif valign == "bottom" then
            sy = max_y - total_h
        else
            sy = cy - total_h * 0.5
        end
    end

    local cur_x, cur_y = sx, sy
    for i = 1, count do
        local e = entries[i]
        local bx = cur_x
        if pack.layout == "vertical" then
            if align == "center" then
                bx = sx + (total_w - ws[i]) * 0.5
            elseif align == "right" then
                bx = sx + total_w - ws[i]
            end
        end
        vis.draw_badge(pack.badges[i], bx, cur_y, e.text, e.color, pack.size, e.icon)
        if pack.layout == "horizontal" then
            cur_x = cur_x + ws[i] + gap
        else
            cur_y = cur_y + hs[i] + gap
        end
    end

    for i = count + 1, pack.cap do
        vis.hide_badge(pack.badges[i])
    end
end

function vis.hide_pack(pack)
    for i = 1, pack.cap do
        vis.hide_badge(pack.badges[i])
    end
end

function vis.remove_pack(pack)
    for i = 1, pack.cap do
        vis.remove_badge(pack.badges[i])
    end
end

local fov_circle = Drawing.new("Circle")
fov_circle.Visible = false
fov_circle.Thickness = 1.5
fov_circle.NumSides = 32
fov_circle.Filled = false
local dirty_fov = false
local fov_x, fov_y, fov_r = 0, 0, 0
local aim_dot = Drawing.new("Circle")
aim_dot.Radius = 3
aim_dot.Thickness = 1
aim_dot.Filled = true
aim_dot.Visible = false
local dot_x, dot_y, dot_color, dot_visible = 0, 0, nil, false

-- Matcha has no mouse-position API, so the FOV circle is anchored to the viewport centre.
function vis.fov(enabled, radius, color)
    if not enabled then
        if dirty_fov then
            fov_circle.Visible = false
            dirty_fov = false
        end
        return
    end
    local camera = workspace.CurrentCamera
    if not camera then fov_circle.Visible = false; dirty_fov = false; return end
    local vp = camera.ViewportSize
    local cx, cy = vp.X * 0.5, vp.Y * 0.5
    if cx ~= fov_x or cy ~= fov_y or radius ~= fov_r then
        fov_x, fov_y, fov_r = cx, cy, radius
        fov_circle.Position = Vector2.new(cx, cy)
        fov_circle.Radius = radius
    end
    dirty_fov = true
    fov_circle.Color = to_col(color)
    fov_circle.Visible = true
end

local function hide_cone()
    if not cone_config or not cone_config.dirty then return end
    for i = 1, #cone_config.lines do cone_config.lines[i].Visible = false end
    cone_config.dirty = false
end

local function clip_cone_edge(origin, endpoint, center)
    local point, on_screen = WorldToScreen(endpoint)
    if on_screen then return point end
    local low, high, clipped = 0, 1, center
    for _ = 1, 6 do
        local mid = (low + high) * 0.5
        local screen, visible = WorldToScreen(origin + (endpoint - origin) * mid)
        if visible then low, clipped = mid, screen else high = mid end
    end
    return clipped
end

render_cone = function(camera, active)
    local cone = cone_config
    if not active or not camera then hide_cone(); return end
    local model = type(cone.model) == "function" and cone.model() or cone.model
    if not model or not model.Parent then hide_cone(); return end
    local _, _, root = vis.bounds(model, cone.root, nil)
    cone.root = root
    if not root then hide_cone(); return end

    local look = camera.CFrame.LookVector
    local flat = Vector3.new(look.X, 0, look.Z)
    local magnitude = flat.Magnitude
    if magnitude == 0 then hide_cone(); return end
    flat = flat / magnitude
    local right = Vector3.new(-flat.Z, 0, flat.X)
    local origin, radius = root.Position + Vector3.new(0, cone.y_off, 0), cone.radius()
    local angle = math.rad(cone.angle())
    local half = angle * 0.5
    local points, segments = cone.points, cone.segments
    local center, center_on = WorldToScreen(origin)
    local col = to_col(cone.color())
    if col ~= cone.last_color then
        for i = 1, #cone.lines do cone.lines[i].Color = col end
        cone.last_color = col
    end
    for i = 0, segments do
        local theta = -half + angle * (i / segments)
        local direction = flat * math.cos(theta) + right * math.sin(theta)
        local point, on_screen = WorldToScreen(origin + direction * radius)
        points[i + 1] = on_screen and point or nil
    end
    local lines = cone.lines
    local first = points[1] or (center_on and clip_cone_edge(origin, origin + (flat * math.cos(-half) + right * math.sin(-half)) * radius, center))
    if center_on and first then
        lines[1].From, lines[1].To, lines[1].Visible = center, first, true
    else
        lines[1].Visible = false
    end
    for i = 1, segments do
        local a, b, line = points[i], points[i + 1], lines[i + 1]
        if a and b then line.From, line.To, line.Visible = a, b, true else line.Visible = false end
    end
    local last = points[segments + 1] or (center_on and clip_cone_edge(origin, origin + (flat * math.cos(half) + right * math.sin(half)) * radius, center))
    local edge = lines[segments + 2]
    if center_on and last then edge.From, edge.To, edge.Visible = last, center, true else edge.Visible = false end
    cone.dirty = true
end

function vis.cone(opts)
    assert(type(opts) == "table" and type(opts.model) == "function" and type(opts.active) == "function"
        and type(opts.radius) == "function" and type(opts.angle) == "function" and type(opts.color) == "function",
        "cone needs model, active, radius, angle and color callbacks!")
    assert(not cone_config, "visual cone is already configured!")
    local segments = 8
    local lines = table.create(segments + 2)
    local initial_color = to_col(opts.color()) or col_glass_bd
    for i = 1, segments + 2 do
        local line = Drawing.new("Line")
        line.Thickness = opts.thickness or 1.5
        line.Color = initial_color
        line.ZIndex = 1
        line.Visible = false
        lines[i] = line
    end
    cone_config = {
        model = opts.model, active = opts.active, radius = opts.radius, angle = opts.angle,
        color = opts.color, y_off = opts.y_offset or -2.5, segments = segments,
        lines = lines, points = table.create(segments + 1), dirty = false, root = nil,
    }
    start_render()
    return cone_config
end

function vis.dot(position, color)
    if not position then
        if dot_visible then aim_dot.Visible = false; dot_visible = false end
        return
    end
    if position.X ~= dot_x or position.Y ~= dot_y then
        dot_x, dot_y = position.X, position.Y
        aim_dot.Position = position
    end
    if color ~= dot_color then dot_color = color; aim_dot.Color = to_col(color) end
    if not dot_visible then aim_dot.Visible = true; dot_visible = true end
end

function vis.make_box2d(col, corner)
    local b = Drawing.new("Square")
    b.Filled = false
    b.Thickness = 1.2
    b.Color = to_col(col) or col_glass_bd
    b.Corner = corner or 4
    b.ZIndex = 1
    b.Visible = false
    return b
end

function vis.draw_box2d(box2d, min_x, min_y, max_x, max_y, col)
    local w, h = math.max(4, math.floor(max_x - min_x)), math.max(4, math.floor(max_y - min_y))
    box2d.Position = Vector2.new(math.floor(min_x), math.floor(min_y))
    box2d.Size = Vector2.new(w, h)
    if col then box2d.Color = to_col(col) end
    box2d.Visible = true
end

function vis.make_tracer(col)
    local l = Drawing.new("Line")
    l.Thickness = 1.2
    l.Color = to_col(col) or col_glass_bd
    l.ZIndex = 1
    l.Visible = false
    return l
end

-- World-space character circle (pre-computed unit ring, zero per-frame allocs)
local ring_n = 24
local ring_cos = table.create(ring_n)
local ring_sin = table.create(ring_n)
for i = 1, ring_n do
    local a = (i - 1) * (math.pi * 2 / ring_n)
    ring_cos[i] = math.cos(a)
    ring_sin[i] = math.sin(a)
end

function vis.circle(opts)
    local initial_color = opts.color
    if type(initial_color) == "function" then initial_color = initial_color() end
    local col = to_col(initial_color) or col_glass_bd
    local lines = table.create(ring_n)
    for i = 1, ring_n do
        local l = Drawing.new("Line")
        l.Thickness = opts.thickness or 1.5
        l.Color = col
        l.ZIndex = 1
        l.Visible = false
        lines[i] = l
    end
    local c = {
        lines = lines,
        pts = table.create(ring_n),
        model = opts.model,
        active = opts.active,
        radius = opts.radius or 10,
        color = opts.color,
        y_off = opts.y_offset or -2.5,
        dirty = false,
        root = nil,
    }
    circles[#circles + 1] = c
    return c
end

function vis.target(opts)
    local sec_cfg = opts.section
    local box_mode
    if opts.box ~= nil then
        box_mode = opts.box
    else
        box_mode = opts.box3d == false and false or "3d"
    end
    local scale_mode = opts.scale or (opts.lock and "static" or "auto")
    local tracer_origin = opts.tracer_origin or "bottom"
    assert(tracer_origin == "bottom" or tracer_origin == "center", "tracer_origin must be 'bottom' or 'center'!")
    local t = {
        model = opts.model,
        active = opts.active,
        max_dist = opts.max_dist,
        box_mode = box_mode,
        scale_mode = scale_mode,
        static_size = opts.static_size or Vector2.new(64, 108),
        world_scale = opts.world_scale == true,
        ref_dist = opts.ref_dist or 18,
        box3d = (box_mode == "3d" or box_mode == "bounding") and vis.make_box3d(opts.box_color) or nil,
        box2d = (box_mode == "2d" or box_mode == "bounding") and vis.make_box2d(opts.box_color, opts.box_corner) or nil,
        box_color = to_col(opts.box_color),
        tracer = opts.tracer and vis.make_tracer(opts.tracer_color or opts.box_color) or nil,
        tracer_origin = tracer_origin,
        tracer_color = to_col(opts.tracer_color or opts.box_color),
        pack = opts.pack and vis.make_pack(opts.pack) or nil,
        base_pack_size = opts.pack and (opts.pack.font_size or 13) or 13,
        tags = opts.tags,
        sec = sec_cfg and vis.make_section(sec_cfg.max_rows or 4, sec_cfg.font_size, sec_cfg.align) or nil,
        base_sec_size = sec_cfg and (sec_cfg.font_size or 12) or 12,
        sec_anchor = sec_cfg and (sec_cfg.anchor or "right") or "right",
        sec_gap = sec_cfg and (sec_cfg.gap or 8) or 8,
        items = opts.items,
        dirty = false,
        root = nil,
        size = nil,
    }
    targets[#targets + 1] = t
    return t
end

local function hide_target(t)
    if t.box3d then vis.hide_box3d(t.box3d) end
    if t.box2d then t.box2d.Visible = false end
    if t.tracer then t.tracer.Visible = false end
    if t.pack then vis.hide_pack(t.pack) end
    if t.sec then vis.hide_section(t.sec) end
    t.dirty = false
end

function vis.group(opts)
    assert(type(opts) == "table" and type(opts.active) == "function", "visual group needs an active callback!")
    local cap = opts.cap or 32
    local size = opts.font_size or 13
    assert(type(cap) == "number" and cap % 1 == 0 and cap > 0, "visual group capacity must be a positive integer!")
    local has_hp = opts.show_health ~= nil
    local has_dist = opts.show_dist ~= nil
    local use_hp_ic = has_hp and opts.icon_health ~= false
    local use_dist_ic = has_dist and opts.icon_dist ~= false
    local hp_ic = use_hp_ic and icon_data(opts.icon_health, "heart") or nil
    local dist_ic = use_dist_ic and icon_data(opts.icon_dist, "map_pin") or nil

    local pool = table.create(cap)
    for i = 1, cap do
        pool[i] = {
            top = vis.make_badge(size, false),
            mid = has_hp and vis.make_badge(size, use_hp_ic) or nil,
            bot = vis.make_badge(size, use_dist_ic),
        }
    end
    local layout = opts.layout or "horizontal"
    local gap = opts.gap or 4
    assert(layout == "horizontal" or layout == "vertical", "visual group layout must be horizontal or vertical!")
    local g = {
        cap = cap,
        size = size,
        layout = layout,
        gap = gap,
        pool = pool,
        used = 0,
        dirty = false,
        count = 0,
        parts = table.create(cap),
        hums = has_hp and table.create(cap) or nil,
        top_text = table.create(cap),
        top_col = table.create(cap),
        bot_text = table.create(cap),
        bot_col = table.create(cap),
        w_count = 0,
        w_parts = table.create(cap),
        w_hums = has_hp and table.create(cap) or nil,
        w_top_text = table.create(cap),
        w_top_col = table.create(cap),
        w_bot_text = table.create(cap),
        w_bot_col = table.create(cap),
        values = table.create(cap),
        w_values = table.create(cap),
        indices = table.create(cap),
        scores = table.create(cap),
        distances = table.create(cap),
        screens = table.create(cap),
        active = opts.active,
        max_dist = opts.max_dist,
        max_count = opts.max_count,
        sort_by = opts.sort_by,
        show_dist = opts.show_dist,
        show_health = opts.show_health,
        hp_ic = hp_ic,
        dist_ic = dist_ic,
        y_off = opts.y_off or 0,
    }
    groups[#groups + 1] = g
    return g
end

function vis.clear(g)
    g.w_count = 0
end

function vis.push(g, part, top_text, top_col, bot_text, bot_col, hum, value)
    local n = g.w_count + 1
    assert(n <= g.cap, "visual group capacity exceeded!")
    g.w_count = n
    g.w_parts[n] = part
    if g.w_hums then g.w_hums[n] = hum end
    g.w_top_text[n] = top_text
    g.w_top_col[n] = to_col(top_col)
    g.w_bot_text[n] = bot_text
    g.w_bot_col[n] = to_col(bot_col)
    g.w_values[n] = value
end

function vis.commit(g)
    local old_count = g.count
    g.parts, g.w_parts = g.w_parts, g.parts
    if g.hums then g.hums, g.w_hums = g.w_hums, g.hums end
    g.top_text, g.w_top_text = g.w_top_text, g.top_text
    g.top_col, g.w_top_col = g.w_top_col, g.top_col
    g.bot_text, g.w_bot_text = g.w_bot_text, g.bot_text
    g.bot_col, g.w_bot_col = g.w_bot_col, g.bot_col
    g.values, g.w_values = g.w_values, g.values
    g.count = g.w_count
    for i = 1, old_count do
        g.w_parts[i], g.w_top_text[i], g.w_top_col[i] = nil, nil, nil
        g.w_bot_text[i], g.w_bot_col[i], g.w_values[i] = nil, nil, nil
        if g.w_hums then g.w_hums[i] = nil end
    end
    g.w_count = 0
end

local function hide_group(g)
    local pool = g.pool
    for i = 1, g.used do
        local s = pool[i]
        vis.hide_badge(s.top)
        if s.mid then vis.hide_badge(s.mid) end
        vis.hide_badge(s.bot)
    end
    g.used = 0
    g.dirty = false
end

hide_all = function()
    for _, manager in ipairs(managers) do
        for i = 1, #manager.badges do vis.hide_badge(manager.badges[i]) end
        for i = 1, #manager.sections do vis.hide_section(manager.sections[i]) end
        for i = 1, #manager.layers do manager.layers[i]:hide() end
    end
    for _, group in ipairs(groups) do hide_group(group) end
    for _, target in ipairs(targets) do hide_target(target) end
    for _, circle in ipairs(circles) do
        for i = 1, ring_n do circle.lines[i].Visible = false end
        circle.dirty = false
    end
    hide_cone()
end

function vis.render(cam_pos)
    for ci = 1, #circles do
        local c = circles[ci]
        local on = not c.active or c.active()
        local m = on and (type(c.model) == "function" and c.model() or c.model) or nil
        local root
        if m and m.Parent then
            local _, _, resolved_root = vis.bounds(m, c.root, nil)
            root = resolved_root
        end
        c.root = root
        if not on or not root then
            if c.dirty then
                for i = 1, ring_n do c.lines[i].Visible = false end
                c.dirty = false
            end
        else
            c.dirty = true
            local rp = root.Position
            local r = type(c.radius) == "function" and c.radius() or c.radius
            local col = to_col(type(c.color) == "function" and c.color() or c.color)
            local pts = c.pts
            for i = 1, ring_n do
                local sc, vis_on = WorldToScreen(Vector3.new(rp.X + ring_cos[i] * r, rp.Y + c.y_off, rp.Z + ring_sin[i] * r))
                pts[i] = vis_on and sc or nil
            end
            for i = 1, ring_n do
                local p1, p2 = pts[i], pts[(i % ring_n) + 1]
                local l = c.lines[i]
                if p1 and p2 then
                    l.From = Vector2.new(p1.X, p1.Y)
                    l.To = Vector2.new(p2.X, p2.Y)
                    if col then l.Color = col end
                    l.Visible = true
                else
                    l.Visible = false
                end
            end
        end
    end

    for ti = 1, #targets do
        local t = targets[ti]
        local on = not t.active or t.active()
        local m = on and (type(t.model) == "function" and t.model() or t.model) or nil
        if not on or not m or not m.Parent then
            if t.dirty then hide_target(t) end
        else
            local cf, sz, root, csz = vis.bounds(m, t.root, t.size)
            t.root, t.size = root, csz
            if not cf or (t.max_dist and (cf.Position - cam_pos).Magnitude > t.max_dist()) then
                if t.dirty then hide_target(t) end
            else
                local min_x, min_y, max_x, max_y
                if t.scale_mode == "static" then
                    local sc, vis_on = WorldToScreen(cf.Position)
                    if vis_on and (sc.X ~= 0 or sc.Y ~= 0) then
                        local hw, hh = t.static_size.X * 0.5, t.static_size.Y * 0.5
                        min_x, min_y, max_x, max_y = sc.X - hw, sc.Y - hh, sc.X + hw, sc.Y + hh
                    end
                    if t.box3d then vis.hide_box3d(t.box3d) end
                elseif t.box3d then
                    min_x, min_y, max_x, max_y = vis.draw_box3d(t.box3d, cf, sz, t.box_mode == "3d" and t.box_color or nil)
                    if t.box_mode == "bounding" then vis.hide_box3d(t.box3d) end
                else
                    local sc, vis_on = WorldToScreen(cf.Position)
                    if vis_on then min_x, min_y, max_x, max_y = sc.X, sc.Y, sc.X, sc.Y end
                end

                if not min_x then
                    if t.dirty then hide_target(t) end
                else
                    t.dirty = true
                    if t.box2d then
                        vis.draw_box2d(t.box2d, min_x, min_y, max_x, max_y, t.box_color)
                    end
                    if t.tracer then
                        local vp = workspace.CurrentCamera.ViewportSize
                        local ox, oy
                        if t.tracer_origin == "center" then
                            ox, oy = vp.X * 0.5, vp.Y * 0.5
                        else
                            ox, oy = vp.X * 0.5, vp.Y
                        end
                        t.tracer.From = Vector2.new(ox, oy)
                        t.tracer.To = Vector2.new((min_x + max_x) * 0.5, max_y)
                        t.tracer.Visible = true
                    end
                    if t.world_scale then
                        local dist = math.max((cf.Position - cam_pos).Magnitude, 4)
                        local k = math.clamp(t.ref_dist / dist, 0.55, 1.35)
                        if t.pack then t.pack.size = math.floor(t.base_pack_size * k + 0.5) end
                        if t.sec then t.sec.size = math.floor(t.base_sec_size * k + 0.5) end
                    end
                    if t.pack and t.tags then
                        vis.draw_pack(t.pack, min_x, min_y, max_x, max_y, t.tags(m))
                    end
                    if t.sec and t.items then
                        local sx = t.sec_anchor == "left" and (min_x - t.sec_gap)
                            or t.sec_anchor == "bottom" and min_x or (max_x + t.sec_gap)
                        local sy = t.sec_anchor == "bottom" and (max_y + t.sec_gap) or min_y
                        vis.draw_section(t.sec, sx, sy, t.items(m))
                    end
                end
            end
        end
    end

    for gi = 1, #groups do
        local g = groups[gi]
        if not g.active() then
            if g.dirty then hide_group(g) end
        else
            g.dirty = true
            local max_d = g.max_dist and g.max_dist() or 2000
            local limit = g.max_count and g.max_count() or g.cap
            local sort_by = g.sort_by and g.sort_by() or "Distance"
            local by_price, count = sort_by == "Price", 0
            if limit > g.cap then limit = g.cap end
            for i = 1, limit > 0 and g.count or 0 do
                local part = g.parts[i]
                if part and part.Parent then
                    local pos = part.Position
                    if g.y_off ~= 0 then pos = Vector3.new(pos.X, pos.Y + g.y_off, pos.Z) end
                    local dist = (pos - cam_pos).Magnitude
                    if dist <= max_d then
                        local screen, on = WorldToScreen(pos)
                        if on then
                            g.screens[i] = screen
                            count = rank_target(g.indices, g.scores, g.distances, count, limit, i, by_price and g.values[i] or 0, dist, by_price)
                        end
                    end
                end
            end
            local idx = 0
            local pool = g.pool

            for rank = 1, count do
                local i = g.indices[rank]
                local part = g.parts[i]
                if part and part.Parent then
                    local pos = part.Position
                    local dist = (pos - cam_pos).Magnitude
                    if dist <= max_d then
                        local sc = g.screens[i]
                        if sc then
                            idx = idx + 1
                            local s = pool[idx]
                            local tt = g.top_text[i]
                            local hum = g.hums and g.hums[i]
                            local hp_txt, hp_col
                            if s.mid and hum and hum.Parent and hum.Health > 0 and hum.MaxHealth > 0 and g.show_health and g.show_health() then
                                local pct = math.clamp(hum.Health / hum.MaxHealth, 0, 1)
                                hp_txt, hp_col = math.floor(pct * 100) .. "%", vis.pct_color(pct)
                            end
                            local bt = g.bot_text[i]
                            local is_dist = false
                            if not bt and g.show_dist and g.show_dist() then
                                bt = format_distance(dist)
                                is_dist = true
                            end
                            local ic = is_dist and g.dist_ic or nil
                            if g.layout == "horizontal" then
                                local tw, th, hw, hh, bw, bh = 0, 0, 0, 0, 0, 0
                                local total_w, total_h, n_on = 0, 0, 0
                                if tt then
                                    tw, th = vis.measure_badge(tt, g.size, false)
                                    total_w, total_h, n_on = tw, th, 1
                                end
                                if hp_txt then
                                    hw, hh = vis.measure_badge(hp_txt, g.size, g.hp_ic ~= nil)
                                    total_w = total_w + hw + (n_on > 0 and g.gap or 0)
                                    if hh > total_h then total_h = hh end
                                    n_on = n_on + 1
                                end
                                if bt then
                                    bw, bh = vis.measure_badge(bt, g.size, ic ~= nil)
                                    total_w = total_w + bw + (n_on > 0 and g.gap or 0)
                                    if bh > total_h then total_h = bh end
                                end
                                local cur_x = sc.X - total_w * 0.5
                                local row_y = sc.Y - total_h - 4
                                if tt then
                                    vis.draw_badge(s.top, cur_x, row_y + (total_h - th) * 0.5, tt, g.top_col[i], g.size)
                                    cur_x = cur_x + tw + g.gap
                                else
                                    vis.hide_badge(s.top)
                                end
                                if hp_txt then
                                    vis.draw_badge(s.mid, cur_x, row_y + (total_h - hh) * 0.5, hp_txt, hp_col, g.size, g.hp_ic)
                                    cur_x = cur_x + hw + g.gap
                                elseif s.mid then
                                    vis.hide_badge(s.mid)
                                end
                                if bt then
                                    vis.draw_badge(s.bot, cur_x, row_y + (total_h - bh) * 0.5, bt, g.bot_col[i] or col_text, g.size, ic)
                                else
                                    vis.hide_badge(s.bot)
                                end
                            else
                                local cur_y = sc.Y - 24
                                if tt then
                                    local tw, th = vis.measure_badge(tt, g.size, false)
                                    vis.draw_badge(s.top, sc.X - tw * 0.5, cur_y, tt, g.top_col[i], g.size)
                                    cur_y = cur_y + th + g.gap
                                else
                                    vis.hide_badge(s.top)
                                end
                                if hp_txt then
                                    local hw, hh = vis.measure_badge(hp_txt, g.size, g.hp_ic ~= nil)
                                    vis.draw_badge(s.mid, sc.X - hw * 0.5, cur_y, hp_txt, hp_col, g.size, g.hp_ic)
                                    cur_y = cur_y + hh + g.gap
                                elseif s.mid then
                                    vis.hide_badge(s.mid)
                                end
                                if bt then
                                    local bw = vis.measure_badge(bt, g.size, ic ~= nil)
                                    vis.draw_badge(s.bot, sc.X - bw * 0.5, cur_y, bt, g.bot_col[i] or col_text, g.size, ic)
                                else
                                    vis.hide_badge(s.bot)
                                end
                            end
                        end
                    end
                end
            end

            for i = idx + 1, g.used do
                local s = pool[i]
                vis.hide_badge(s.top)
                if s.mid then vis.hide_badge(s.mid) end
                vis.hide_badge(s.bot)
            end
            g.used = idx
        end
    end
end

function vis.unload()
    if unloaded then return end
    unloaded = true
    for i = #managers, 1, -1 do managers[i]:unload() end
    for ci = 1, #circles do
        local lines = circles[ci].lines
        for i = 1, ring_n do lines[i]:Remove() end
    end
    for ti = 1, #targets do
        local t = targets[ti]
        if t.box3d then vis.remove_box3d(t.box3d) end
        if t.box2d then t.box2d:Remove() end
        if t.tracer then t.tracer:Remove() end
        if t.pack then vis.remove_pack(t.pack) end
        if t.sec then vis.remove_section(t.sec) end
    end
    for gi = 1, #groups do
        local pool = groups[gi].pool
        for i = 1, #pool do
            vis.remove_badge(pool[i].top)
            if pool[i].mid then vis.remove_badge(pool[i].mid) end
            vis.remove_badge(pool[i].bot)
        end
    end
    if cone_config then for i = 1, #cone_config.lines do cone_config.lines[i]:Remove() end end
    fov_circle:Remove()
    aim_dot:Remove()
    cone_config = nil
    circles, targets, groups, image_cache = {}, {}, {}, {}
    stop_render()
end

_G.Visuals = vis
return vis
