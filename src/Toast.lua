-- Toaster: one toast's frame. Built once and pooled by Core. The game's own look: a tooltip backdrop (its NineSlice,
-- TooltipBackdropTemplate), the description in Fira Sans, the standard panel buttons. A card's type (or its own colour:
-- an item's quality, a class) tints its icon frame, progress bar, title and border; a default card with no colour keeps the
-- gold title and the plain tooltip frame. The rules every card is built to: Style.lua and TOAST-STYLE.md.
--
-- Nothing is ever cut off: the title and description wrap (long words too) to as many lines as they need, and the card
-- grows to fit them, the action buttons and the progress bar. The height is measured from the text itself.
--
local _, ns = ...

local WIDTH = ns.WIDTH or 340
local PAD = 10              -- inside edge to content, top and bottom
local ICON = 34
local ICON_LEFT = 12
local TEXT_LEFT_ICON = ICON_LEFT + ICON + 10
local TEXT_LEFT_PLAIN = 14
local TITLE_LINES = 1       -- in the stack; hovering fans it out and shows every line
local DESCRIPTION_LINES = 5
local TEXT_RIGHT = 22       -- always room for the close "x", so hovering never makes text collide with it
local BUTTON_HEIGHT = 20
local BUTTON_GAP = 6
local OUTLINE = 2           -- the shadow and the outline draw a little outside the measured string
local MIN_HEIGHT = PAD + ICON + PAD
local FILL_INSET = 4        -- the ground stops inside the tooltip frame's edge
local TRACK_INSET = 12      -- the progress bar's distance from the sides, and (plus 4) from the bottom
-- The card's frame is TooltipBackdropTemplate (SharedTooltipTemplates.xml:111), layout TooltipDefaultLayout
-- (NineSliceLayouts.lua:257). Its center is this atlas (NineSliceLayouts.lua:267). The progress bar is the game's
-- cooldown bar (CooldownViewer.xml:258 and :263).
local CENTER = "Tooltip-NineSlice-Center"
local BAR_GROUND = "UI-HUD-CoolDownManager-Bar-BG"
local BAR_FILL = "UI-HUD-CoolDownManager-Bar"

local COLORS = ns.Style.COLORS -- (Style.lua)
local BORDER_LIFT = 0.3     -- the border's tint is mixed this far toward white: the tooltip edge is dark

-- Shown when a toast has no icon of its own (or its icon cannot be found), so every toast has one. `icon = false`
-- opts out. Each is a list: the first one this client has wins.
local TYPE_ICONS = {
    default = { "Interface\\Icons\\INV_Misc_Note_01" },
    success = { "common-icon-checkmark", "Interface\\Icons\\Achievement_Quests_Completed_06" },
    error   = { "common-icon-redx", "Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew" },
    warning = { "Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew" },
    info    = { "Interface\\Icons\\INV_Misc_Note_02", "Interface\\Icons\\INV_Misc_Note_01" },
    loading = { "GM-icon-countdown", "Interface\\Icons\\Spell_Nature_TimeStop" },
}
ns.TYPE_ICONS = TYPE_ICONS

-- The fonts: Swatch's look, at three sizes (Style.lua).
local TITLE_FONT = ns.Style.FONTS.title
local BODY_FONT = ns.Style.FONTS.body
local BADGE_FONT = ns.Style.FONTS.small

-- A text in one of the fonts above (its face, size, colour and shadow).
local function text(parent, fontObject)
    local fs = parent:CreateFontString(nil, "OVERLAY") -- (the template argument takes a name, not a font object)
    fs:SetFontObject(fontObject)
    fs:SetJustifyH("LEFT")
    fs:SetJustifyV("TOP")
    fs:SetWordWrap(true)
    if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(true) end -- a long item or player name breaks instead of spilling out
    if fs.SetSpacing then fs:SetSpacing(2) end
    return fs
end

-- Is this a square game icon (crop its baked-in border) rather than a UI texture or an atlas?
local function isGameIcon(icon)
    return type(icon) == "number" or (type(icon) == "string" and icon:lower():find("interface\\icons\\", 1, true) ~= nil)
end

-- One icon (texture path, file ID or atlas name) onto a texture. True if the client had it, and whether it is a square
-- game icon (which gets a coloured frame; atlases and UI textures have their own shape and transparency).
local function tryIcon(texture, icon, coords)
    if type(icon) == "number" or (type(icon) == "string" and icon:find("[\\/]")) then
        local ok, set = pcall(texture.SetTexture, texture, icon)
        if not ok or set == false then return false end
        local square = isGameIcon(icon) and not coords
        if coords then texture:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
        elseif square then texture:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        else texture:SetTexCoord(0, 1, 0, 1) end
        return true, square
    elseif type(icon) == "string" and icon ~= "" then
        -- SetAtlas returns nothing on this client, so ask whether the atlas exists first (else the fallbacks never run)
        local info = C_Texture and C_Texture.GetAtlasInfo
        if info and not info(icon) then return false end
        local ok = pcall(texture.SetAtlas, texture, icon) -- an atlas sets its own coordinates
        return ok, false
    end
    return false
end

-- The toast's icon (or the first of a list of them the client has), else its type's. False only when the toast asked
-- for none. Second result: whether it is a square game icon.
local function setIcon(texture, icon, coords, toastType)
    if icon == false then texture:Hide(); return false end
    texture:Show()
    local candidates = type(icon) == "table" and icon or { icon }
    for _, each in ipairs(candidates) do
        local ok, square = tryIcon(texture, each, coords)
        if ok then return true, square end
    end
    for _, fallback in ipairs(TYPE_ICONS[toastType] or TYPE_ICONS.default) do
        local ok, square = tryIcon(texture, fallback)
        if ok then return true, square end
    end
    texture:Hide()
    return false
end

-- The colour a card's title and border take: its own `color`, else its type's; none for a default card without one (the
-- game's gold title and plain frame).
local function tintOf(t)
    return t.color or (t.type ~= "default" and COLORS[t.type]) or nil
end

-- The game's own panel button.
local function button(parent, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetHeight(BUTTON_HEIGHT)
    b.label = b:GetFontString()
    b:SetScript("OnClick", onClick)
    b:Hide()
    return b
end

local function build(container)
    local f = CreateFrame("Button", nil, container)
    f:SetSize(WIDTH, MIN_HEIGHT)
    f:RegisterForClicks("LeftButtonUp")

    -- The tooltip frame's ground. The frame's own center is cleared below: one ground, this one.
    local base = f:CreateTexture(nil, "BACKGROUND")
    base:SetPoint("TOPLEFT", f, "TOPLEFT", FILL_INSET, -FILL_INSET)
    base:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -FILL_INSET, FILL_INSET)
    base:SetAtlas(CENTER)
    -- (tinted as the game tints a tooltip's center: the atlas is pale, TOOLTIP_DEFAULT_BACKGROUND_COLOR makes it the
    -- tooltip's dark blue-black; SharedTooltipTemplates.lua:237-240)
    local ground = TOOLTIP_DEFAULT_BACKGROUND_COLOR
    if ground and ground.GetRGB then base:SetVertexColor(ground:GetRGB()) end

    -- Everything that is hidden while the card is tucked behind another one.
    local content = CreateFrame("Frame", nil, f)
    content:SetAllPoints()
    f.content = content

    f.iconFrame = content:CreateTexture(nil, "ARTWORK", nil, 1)
    f.iconFrame:SetSize(ICON + 2, ICON + 2)
    f.iconFrame:SetPoint("TOPLEFT", f, "TOPLEFT", ICON_LEFT - 1, -PAD + 1)
    f.icon = content:CreateTexture(nil, "ARTWORK", nil, 2)
    f.icon:SetSize(ICON, ICON)
    f.icon:SetPoint("TOPLEFT", f, "TOPLEFT", ICON_LEFT, -PAD)
    f.badge = text(content, BADGE_FONT)
    f.badge:SetWordWrap(false)
    f.badge:SetJustifyH("RIGHT")
    f.badge:SetPoint("BOTTOMRIGHT", f.icon, "BOTTOMRIGHT", 1, 1)

    f.title = text(content, TITLE_FONT)
    f.description = text(content, BODY_FONT)
    f.close = text(content, BODY_FONT)
    f.close:SetWordWrap(false)
    f.close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -9, -7)
    f.close:SetText("x")
    f.close:Hide()

    -- Optional buttons, in a row under the text: the action and the cancel.
    f.action = button(content, function() if f.toast then ns.actionClicked(f.toast, "action") end end)
    f.cancel = button(content, function() if f.toast then ns.actionClicked(f.toast, "cancel") end end)

    -- Optional progress along the bottom edge (XP to level, reputation, objectives, time left to answer).
    f.track = content:CreateTexture(nil, "ARTWORK")
    f.track:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", TRACK_INSET, TRACK_INSET - 4)
    f.track:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -TRACK_INSET, TRACK_INSET - 4)
    f.track:SetHeight(4)
    f.track:SetAtlas(BAR_GROUND)
    f.fill = content:CreateTexture(nil, "ARTWORK", nil, 1)
    f.fill:SetPoint("TOPLEFT", f.track, "TOPLEFT")
    f.fill:SetPoint("BOTTOMLEFT", f.track, "BOTTOMLEFT")
    f.fill:SetAtlas(BAR_FILL)

    -- The tooltip's NineSlice over everything (SharedTooltipTemplates.xml:111). Its own center is cleared so the
    -- ground above is the only one. SetBackdropBorderColor is the template mixin's.
    local border = CreateFrame("Frame", nil, f, "TooltipBackdropTemplate")
    border:SetAllPoints()
    if border.SetBackdropColor then border:SetBackdropColor(0, 0, 0, 0) end
    f.border = border


    f:SetScript("OnClick", function(self) if self.toast then ns.clicked(self.toast) end end)

    -- Cleared first: a reused card's string can keep the wrap of its old width and text, and measure a line short.
    -- maxLines 0 = every line; otherwise the game ends the last one with "..." (the full text shows on hover)
    local function measure(fs, value, width, maxLines)
        if fs.SetMaxLines then fs:SetMaxLines(maxLines) end
        fs:SetText("")
        fs:SetWidth(width)
        fs:SetText(value)
        return math.ceil(fs:GetStringHeight() or 0) + OUTLINE
    end

    local function layoutButton(b, spec, x, top, maxRight)
        if not (type(spec) == "table" and type(spec.label) == "string" and spec.label ~= "") then b:Hide(); return x end
        b:SetText(spec.label)
        local w = math.max(math.ceil(b.label:GetStringWidth() or 0) + 24, 64)
        if x + w > maxRight then w = math.max(maxRight - x, 40) end
        b:SetWidth(w)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", f, "TOPLEFT", x, top)
        b:Show()
        return x + w + BUTTON_GAP
    end

    -- Methods used by Core -----------------------------------------------------

    -- Everything shown, from the toast's data. Returns the height the content needs.
    function f:SetContent(t)
        self.toast = t
        local c = t.color or COLORS[t.type] or COLORS.default
        local tint = tintOf(t)
        if tint then
            local lift = function(v) return v + (1 - v) * BORDER_LIFT end
            border:SetBackdropBorderColor(lift(tint[1]), lift(tint[2]), lift(tint[3]), 1)
            self.title:SetTextColor(tint[1], tint[2], tint[3])
        else
            border:SetBackdropBorderColor(1, 1, 1, 1)
            self.title:SetTextColor(1, 0.82, 0) -- (the game's gold)
        end

        local hasIcon, square = setIcon(self.icon, t.icon, t.iconCoords, t.type)
        self.iconFrame:SetShown(hasIcon and square)
        local ic = t.iconColor or c
        self.iconFrame:SetColorTexture(ic[1], ic[2], ic[3], 0.9)
        self.badge:SetText(hasIcon and t.badge or "")

        self.left = hasIcon and TEXT_LEFT_ICON or TEXT_LEFT_PLAIN
        self.message = t.message or ""
        self.phase = nil
        self:Measure()

        local hasBar = type(t.progress) == "number" or t.countdown
        self.track:SetShown(hasBar)
        self.fill:SetShown(hasBar)
        local bc = t.progressColor or c
        self.fill:SetVertexColor(bc[1], bc[2], bc[3], 1)
        self:SetProgress(type(t.progress) == "number" and t.progress or 1)
        return self:Layout()
    end

    -- The text at this width and line limit: TITLE_LINES and DESCRIPTION_LINES in the stack, all of it when expanded.
    function f:Measure()
        local t, width = self.toast, WIDTH - self.left - TEXT_RIGHT
        local full = self.expanded
        -- a loading toast is measured with its longest ending, so the dots never push a word onto a line with no room
        self.titleHeight = measure(self.title, t.type == "loading" and (self.message .. "...") or self.message, width,
            full and 0 or TITLE_LINES)
        self.title:SetText(self.phase and (self.message .. string.rep(".", self.phase)) or self.message)
        if t.description then
            self.descriptionHeight = measure(self.description, t.description, width, full and 0 or DESCRIPTION_LINES)
            self.description:Show()
        else
            self.description:SetText("")
            self.description:Hide()
            self.descriptionHeight = 0
        end
    end

    -- The description changed (a countdown's text): measured and placed again. Returns the card's height.
    function f:SetDescription()
        self:Measure()
        return self:Layout()
    end

    -- Expanded (the stack fanned out on hover): every line. Collapsed: the line limits. Returns the card's height.
    function f:SetExpanded(on)
        on = on and true or false
        if self.expanded == on or not self.toast then return self.fullHeight end
        self.expanded = on
        self:Measure()
        return self:Layout()
    end

    -- Places everything from the measured text heights. Returns the card's height.
    function f:Layout()
        local t, left = self.toast, self.left
        local y = PAD
        self.title:ClearAllPoints()
        self.title:SetPoint("TOPLEFT", self, "TOPLEFT", left, -y)
        y = y + self.titleHeight

        self.description:ClearAllPoints()
        if t.description then
            y = y + 3
            self.description:SetPoint("TOPLEFT", self, "TOPLEFT", left, -y)
            y = y + self.descriptionHeight
        end

        local hasButtons = (type(t.action) == "table" and t.action.label) or (type(t.cancel) == "table" and t.cancel.label)
        if hasButtons then
            y = y + 8
            local x = layoutButton(self.action, t.action, left, -y, WIDTH - TEXT_RIGHT)
            layoutButton(self.cancel, t.cancel, x, -y, WIDTH - TEXT_RIGHT)
            y = y + BUTTON_HEIGHT
        else
            self.action:Hide()
            self.cancel:Hide()
        end
        if self.track:IsShown() then y = y + 6 end

        local height = math.max(MIN_HEIGHT, math.ceil(y + PAD))
        self.fullHeight = height
        if not self.tucked then self:SetHeight(height) end
        return height
    end

    -- The game can wrap a string onto more lines than it reported right after SetText (a reused card, a font
    -- not yet laid out). Checked every frame while the card shows its content: when the text drawn is taller
    -- than what the card was laid out for, the card grows. Only ever grows, so it settles and never flickers.
    function f:Refit()
        if not self.toast or self.tucked then return nil end
        local grew = false
        local th = math.ceil(self.title:GetStringHeight() or 0) + OUTLINE
        if th > self.titleHeight then self.titleHeight = th; grew = true end
        if self.description:IsShown() then
            local dh = math.ceil(self.description:GetStringHeight() or 0) + OUTLINE
            if dh > self.descriptionHeight then self.descriptionHeight = dh; grew = true end
        end
        if grew then return self:Layout() end
        return nil
    end

    function f:SetProgress(value)
        value = math.min(math.max(tonumber(value) or 0, 0), 1)
        if self.progressValue == value then return end
        self.progressValue = value
        local w = WIDTH - 2 * TRACK_INSET
        self.fill:SetWidth(math.max(w * value, 0.01))
    end

    -- Whether the card and its buttons take clicks. Off while tucked, invisible or leaving: alpha does not stop the mouse.
    function f:SetInteractive(on)
        on = on and true or false
        if self.interactive == on then return end
        self.interactive = on
        self:EnableMouse(on)
        self.action:EnableMouse(on)
        self.cancel:EnableMouse(on)
    end

    -- Collapsed behind the front card: its height, and none of its own content, so nothing pokes out above or below.
    function f:SetTucked(height)
        self.tucked = height and true or nil
        if height then
            self:SetHeight(height)
            content:SetAlpha(0)
        else
            self:SetHeight(self.fullHeight or MIN_HEIGHT)
            content:SetAlpha(1)
        end
    end

    -- Loading toasts animate their ending: Message. / Message.. / Message...
    function f:SetPhase(phase)
        if self.phase == phase then return end
        self.phase = phase
        self.title:SetText(self.message .. string.rep(".", phase))
    end

    function f:SetHover(over)
        local show = over and self.toast and self.toast.dismissible or false
        if self.close:IsShown() ~= show then self.close:SetShown(show) end
    end

    function f:SetLevel(level)
        self:SetFrameLevel(level)
        content:SetFrameLevel(level + 1)
        self.action:SetFrameLevel(level + 2)
        self.cancel:SetFrameLevel(level + 2)
        self.border:SetFrameLevel(level + 3)
    end

    return f
end

local pool = {}

function ns.acquireFrame(container)
    local f = table.remove(pool) or build(container)
    f:SetParent(container)
    f:SetTucked(nil)
    f:Show()
    return f
end

function ns.releaseFrame(f)
    f:Hide()
    f:ClearAllPoints()
    f.toast = nil
    f.progressValue = nil
    pool[#pool + 1] = f
end
