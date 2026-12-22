--[[
    REXY CHAOS HUB v2.1
    Black / Neon Green | Mobile-friendly | Delta-compatible client UI

    IMPORTANT:
    * This is a CLIENT-SIDE visual/prank menu.
    * Effects such as Acid Rain, Black Screen, Jumpscare, Tornado and Fake Crash
      are visual overlays on YOUR screen only. They do not harm other players.
    * Server crash, player crash, mass teleport and fling-other-player features
      are intentionally not implemented.
    * Skybox inputs must be SIX Roblox Creator Store IMAGE asset IDs, one per face.
      A Creator Store MODEL ID is not the same as a Skybox face image ID.
]]

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then return end

local COLORS = {
    bg = Color3.fromRGB(5, 9, 7),
    panel = Color3.fromRGB(11, 17, 13),
    panel2 = Color3.fromRGB(17, 27, 20),
    panel3 = Color3.fromRGB(22, 37, 27),
    green = Color3.fromRGB(0, 255, 105),
    green2 = Color3.fromRGB(0, 180, 76),
    white = Color3.fromRGB(231, 245, 235),
    muted = Color3.fromRGB(131, 158, 139),
    red = Color3.fromRGB(255, 64, 74),
    amber = Color3.fromRGB(255, 189, 70),
}

local State = {
    Alive = true,
    ActivePage = "Dashboard",
    Effects = {
        Blackout = false,
        AcidRain = false,
        Shake = false,
        Tornado = false,
        Matrix = false,
        Fog = false,
    },
    ActiveSky = nil,
    SavedSky = nil,
    SavedSkyCaptured = false,
    SavedLighting = {},
    ShakeStep = "REXY_CHAOS_LOCAL_SHAKE",
    RainDrops = {},
    MatrixColumns = {},
    TornadoLines = {},
    Connections = {},
}

local function safeSet(object, property, value)
    if object then pcall(function() object[property] = value end) end
end

local function make(className, properties, parent)
    local object = Instance.new(className)
    for key, value in pairs(properties or {}) do
        pcall(function() object[key] = value end)
    end
    object.Parent = parent
    return object
end

local function connect(signal, callback)
    local item = signal:Connect(callback)
    table.insert(State.Connections, item)
    return item
end

local function addCorner(object, radius)
    return make("UICorner", {CornerRadius = UDim.new(0, radius or 8)}, object)
end

local function addStroke(object, color, thickness, transparency)
    return make("UIStroke", {
        Color = color or COLORS.green,
        Thickness = thickness or 1,
        Transparency = transparency or 0.25,
    }, object)
end

-- Pick a GUI parent robustly. Delta Android commonly exposes gethui();
-- ordinary LocalScripts can use PlayerGui. Try each parent instead of assuming.
local function getGuiParents()
    local parents = {}
    local ok, hidden = pcall(function()
        if type(gethui) == "function" then return gethui() end
        return nil
    end)
    if ok and hidden then table.insert(parents, hidden) end
    local playerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui") or LocalPlayer:WaitForChild("PlayerGui", 10)
    if playerGui then table.insert(parents, playerGui) end
    local coreOk, core = pcall(function() return game:GetService("CoreGui") end)
    if coreOk and core then table.insert(parents, core) end
    return parents
end

local guiParents = getGuiParents()
local guiParent = guiParents[1]
if not guiParent then
    warn("[REXY] Cannot find a supported GUI parent")
    return
end
for _, parent in ipairs(guiParents) do
    pcall(function()
        local old = parent:FindFirstChild("RexyChaosHub")
        if old then old:Destroy() end
        local oldFx = parent:FindFirstChild("RexyChaosEffects")
        if oldFx then oldFx:Destroy() end
    end)
end

local function attachScreenGui(screenGui)
    for _, parent in ipairs(guiParents) do
        local ok = pcall(function() screenGui.Parent = parent end)
        if ok and screenGui.Parent == parent then return true end
    end
    return false
end

-- The effects layer is below the hub so the menu can always be used to turn effects off.
local EffectsGui = make("ScreenGui", {
    Name = "RexyChaosEffects",
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    DisplayOrder = 9998,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})
if not attachScreenGui(EffectsGui) then
    warn("[REXY] Effects GUI could not be attached")
    return
end

local Gui = make("ScreenGui", {
    Name = "RexyChaosHub",
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    DisplayOrder = 9999,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})
if not attachScreenGui(Gui) then
    pcall(function() EffectsGui:Destroy() end)
    warn("[REXY] Main GUI could not be attached")
    return
end

-- Save original local lighting values before any changes.
for _, property in ipairs({"ClockTime", "Brightness", "FogStart", "FogEnd", "Ambient", "OutdoorAmbient", "GlobalShadows", "ExposureCompensation"}) do
    pcall(function() State.SavedLighting[property] = Lighting[property] end)
end

-- Capture original Sky as a clone for restore.
local function captureOriginalSky()
    if State.SavedSkyCaptured then return end
    State.SavedSkyCaptured = true
    local current = Lighting:FindFirstChildOfClass("Sky")
    if current then
        local ok, copy = pcall(function() return current:Clone() end)
        if ok then State.SavedSky = copy end
    end
end

local restoreSky -- forward declaration for reset button callback

local function setStatus(message, color)
    if State.StatusLabel and State.StatusLabel.Parent then
        State.StatusLabel.Text = "● " .. tostring(message)
        State.StatusLabel.TextColor3 = color or COLORS.green
    end
end

-- Main window
local viewport = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(390, 780)
local panelWidth = math.clamp(viewport.X - 26, 285, 460)
local panelHeight = math.clamp(viewport.Y - 105, 390, 590)

local Panel = make("Frame", {
    Name = "MainPanel",
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromOffset(panelWidth, panelHeight),
    BackgroundColor3 = COLORS.bg,
    BorderSizePixel = 0,
    Visible = false,
    ClipsDescendants = true,
}, Gui)
addCorner(Panel, 14)
addStroke(Panel, COLORS.green, 1.4, 0.12)
make("UIGradient", {
    Color = ColorSequence.new(COLORS.panel2, COLORS.bg),
    Rotation = 35,
}, Panel)

local Header = make("Frame", {
    Name = "Header",
    Size = UDim2.new(1, 0, 0, 52),
    BackgroundColor3 = COLORS.panel2,
    BorderSizePixel = 0,
    Active = true,
}, Panel)
addCorner(Header, 14)
make("Frame", {
    Position = UDim2.new(0, 0, 1, -12),
    Size = UDim2.new(1, 0, 0, 12),
    BackgroundColor3 = COLORS.panel2,
    BorderSizePixel = 0,
}, Header)

make("TextLabel", {
    Position = UDim2.fromOffset(13, 5),
    Size = UDim2.new(1, -110, 0, 24),
    BackgroundTransparency = 1,
    Text = "REXY // CHAOS HUB",
    TextColor3 = COLORS.green,
    Font = Enum.Font.Code,
    TextSize = 16,
    TextXAlignment = Enum.TextXAlignment.Left,
}, Header)
make("TextLabel", {
    Position = UDim2.fromOffset(14, 29),
    Size = UDim2.new(1, -115, 0, 13),
    BackgroundTransparency = 1,
    Text = "LOCAL VISUAL PRANKS  •  CLIENT SIDE",
    TextColor3 = COLORS.muted,
    Font = Enum.Font.Code,
    TextSize = 8,
    TextXAlignment = Enum.TextXAlignment.Left,
}, Header)

local function createButton(parent, text, size, position, isPrimary)
    local button = make("TextButton", {
        Size = size,
        Position = position,
        BackgroundColor3 = isPrimary and Color3.fromRGB(0, 78, 38) or COLORS.panel3,
        Text = text,
        TextColor3 = isPrimary and COLORS.green or COLORS.white,
        TextSize = 11,
        Font = Enum.Font.Code,
        AutoButtonColor = true,
        BorderSizePixel = 0,
    }, parent)
    addCorner(button, 8)
    addStroke(button, COLORS.green2, 1, 0.52)
    return button
end

local minimizeButton = createButton(Header, "−", UDim2.fromOffset(28, 28), UDim2.new(1, -73, 0, 11), false)
local closeButton = createButton(Header, "×", UDim2.fromOffset(28, 28), UDim2.new(1, -38, 0, 11), false)

local TabBar = make("Frame", {
    Position = UDim2.fromOffset(9, 60),
    Size = UDim2.new(1, -18, 0, 36),
    BackgroundTransparency = 1,
}, Panel)
make("UIListLayout", {
    FillDirection = Enum.FillDirection.Horizontal,
    Padding = UDim.new(0, 6),
    SortOrder = Enum.SortOrder.LayoutOrder,
}, TabBar)

local PageHolder = make("Frame", {
    Position = UDim2.fromOffset(10, 105),
    Size = UDim2.new(1, -20, 1, -145),
    BackgroundTransparency = 1,
}, Panel)

local StatusLabel = make("TextLabel", {
    Position = UDim2.new(0, 12, 1, -31),
    Size = UDim2.new(1, -24, 0, 22),
    BackgroundTransparency = 1,
    Text = "● READY",
    TextColor3 = COLORS.green,
    Font = Enum.Font.Code,
    TextSize = 10,
    TextXAlignment = Enum.TextXAlignment.Left,
}, Panel)
State.StatusLabel = StatusLabel

local Pages = {}
local TabButtons = {}

local function createPage(name)
    local page = make("ScrollingFrame", {
        Name = name,
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = COLORS.green2,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        Visible = false,
    }, PageHolder)
    make("UIListLayout", {
        Padding = UDim.new(0, 7),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, page)
    make("UIPadding", {
        PaddingBottom = UDim.new(0, 8),
        PaddingRight = UDim.new(0, 4),
    }, page)
    Pages[name] = page
    return page
end

local function switchPage(name)
    State.ActivePage = name
    for pageName, page in pairs(Pages) do page.Visible = pageName == name end
    for tabName, button in pairs(TabButtons) do
        local active = tabName == name
        button.BackgroundColor3 = active and Color3.fromRGB(0, 68, 34) or COLORS.panel2
        button.TextColor3 = active and COLORS.green or COLORS.muted
    end
end

local function createTab(name, label)
    local button = createButton(TabBar, label, UDim2.new(1/3, -5, 1, 0), UDim2.new(), false)
    button.Activated:Connect(function() switchPage(name) end)
    TabButtons[name] = button
end

createTab("Dashboard", "DASHBOARD")
createTab("Troll", "TROLL MENU")
createTab("Credits", "CREDITS")

local Dashboard = createPage("Dashboard")
local Troll = createPage("Troll")
local Credits = createPage("Credits")

local function section(parent, text)
    return make("TextLabel", {
        Size = UDim2.new(1, -4, 0, 23),
        BackgroundTransparency = 1,
        Text = "// " .. text,
        TextColor3 = COLORS.green,
        TextSize = 12,
        Font = Enum.Font.Code,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, parent)
end

local function infoRow(parent, titleText, detailText, tagText, tagColor)
    local row = make("Frame", {
        Size = UDim2.new(1, -4, 0, 50),
        BackgroundColor3 = COLORS.panel,
        BorderSizePixel = 0,
    }, parent)
    addCorner(row, 8)
    addStroke(row, COLORS.green2, 1, 0.75)
    make("TextLabel", {
        Position = UDim2.fromOffset(10, 5),
        Size = UDim2.new(1, -100, 0, 18),
        BackgroundTransparency = 1,
        Text = titleText,
        TextColor3 = COLORS.white,
        TextSize = 11,
        Font = Enum.Font.Code,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, row)
    make("TextLabel", {
        Position = UDim2.fromOffset(10, 24),
        Size = UDim2.new(1, -20, 0, 17),
        BackgroundTransparency = 1,
        Text = detailText,
        TextColor3 = COLORS.muted,
        TextSize = 9,
        Font = Enum.Font.Code,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, row)
    local tag = make("TextLabel", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -8, 0.5, 0),
        Size = UDim2.fromOffset(76, 20),
        BackgroundColor3 = Color3.fromRGB(17, 45, 27),
        Text = tagText or "LOCAL",
        TextColor3 = tagColor or COLORS.green,
        TextSize = 8,
        Font = Enum.Font.Code,
    }, row)
    addCorner(tag, 5)
end

section(Dashboard, "SYSTEM DASHBOARD")
infoRow(Dashboard, "REXY CHAOS HUB", "Visual prank menu / local effects", "ONLINE")
infoRow(Dashboard, "PLAYER", LocalPlayer.Name, "LOCAL")
section(Dashboard, "FEATURE LIST // CATALOG ONLY")
local catalog = {
    {"Skybox Creator ID", "Six Creator Store image IDs", "WORKING"},
    {"Acid Rain", "Visual rain overlay only", "LOCAL"},
    {"Black Screen", "Black overlay on your screen", "LOCAL"},
    {"Screen Shake", "Local camera shake effect", "LOCAL"},
    {"Tornado", "Local screen vortex animation", "LOCAL"},
    {"Matrix Rain", "Green code overlay", "LOCAL"},
    {"Warning Hacker Come In", "Local warning overlay", "LOCAL"},
    {"Jumpscare", "Local visual jumpscare", "LOCAL"},
    {"Fake System Crash", "Fake terminal overlay", "LOCAL"},
    {"Fake Teleport", "Local teleport animation only", "LOCAL"},
    {"Server Crash", "Not implemented", "DISABLED"},
    {"Player Crash / Fling", "Not implemented", "DISABLED"},
    {"Teleport Other Players", "Not implemented", "DISABLED"},
    {"Acid Rain Damage", "Not implemented", "DISABLED"},
}
for _, entry in ipairs(catalog) do
    infoRow(Dashboard, entry[1], entry[2], entry[3], entry[3] == "DISABLED" and COLORS.red or COLORS.green)
end

-- Troll page controls.
section(Troll, "SKYBOX // ROBLOX CREATOR STORE")
make("TextLabel", {
    Size = UDim2.new(1, -4, 0, 34),
    BackgroundTransparency = 1,
    Text = "Isi 6 IMAGE asset ID: Back, Down, Front, Left, Right, Up. Gunakan ID gambar Creator Store, bukan ID model Skybox.",
    TextWrapped = true,
    TextColor3 = COLORS.muted,
    TextSize = 9,
    Font = Enum.Font.Code,
    TextXAlignment = Enum.TextXAlignment.Left,
}, Troll)

local SkyInputs = {}
local faceNames = {
    {"Bk", "BACK"}, {"Dn", "DOWN"}, {"Ft", "FRONT"},
    {"Lf", "LEFT"}, {"Rt", "RIGHT"}, {"Up", "UP"},
}
local skyGrid = make("Frame", {
    Size = UDim2.new(1, -4, 0, 188),
    BackgroundTransparency = 1,
}, Troll)
make("UIGridLayout", {
    CellSize = UDim2.new(0.5, -4, 0, 58),
    CellPadding = UDim2.fromOffset(7, 7),
    SortOrder = Enum.SortOrder.LayoutOrder,
}, skyGrid)
for _, face in ipairs(faceNames) do
    local cell = make("Frame", {
        BackgroundColor3 = COLORS.panel,
        BorderSizePixel = 0,
    }, skyGrid)
    addCorner(cell, 7)
    make("TextLabel", {
        Position = UDim2.fromOffset(7, 3),
        Size = UDim2.new(1, -12, 0, 15),
        BackgroundTransparency = 1,
        Text = face[2] .. " ID",
        TextColor3 = COLORS.green,
        TextSize = 8,
        Font = Enum.Font.Code,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, cell)
    local input = make("TextBox", {
        Position = UDim2.fromOffset(6, 21),
        Size = UDim2.new(1, -12, 0, 29),
        BackgroundColor3 = COLORS.panel3,
        Text = "",
        PlaceholderText = "Creator image ID",
        PlaceholderColor3 = COLORS.muted,
        TextColor3 = COLORS.white,
        TextSize = 10,
        Font = Enum.Font.Code,
        ClearTextOnFocus = false,
    }, cell)
    addCorner(input, 5)
    SkyInputs[face[1]] = input
end

local function createActionButton(parent, text, callback, danger)
    local button = createButton(parent, text, UDim2.new(1, -4, 0, 36), UDim2.new(), false)
    if danger then button.TextColor3 = COLORS.red end
    button.Activated:Connect(callback)
    return button
end

local function numericAssetId(text)
    local value = tostring(text or ""):match("(%d+)")
    if not value or #value < 5 or #value > 20 then return nil end
    return value
end

createActionButton(Troll, "APPLY SIX CREATOR STORE SKYBOX IDS", function()
    local ids = {}
    for _, face in ipairs(faceNames) do
        local id = numericAssetId(SkyInputs[face[1]].Text)
        if not id then
            setStatus("Missing/invalid " .. face[2] .. " image ID", COLORS.red)
            return
        end
        ids[face[1]] = "rbxassetid://" .. id
    end

    captureOriginalSky()
    local current = Lighting:FindFirstChildOfClass("Sky")
    if current then current:Destroy() end
    local sky = Instance.new("Sky")
    sky.Name = "REXY_CustomCreatorSky"
    sky.SkyboxBk = ids.Bk
    sky.SkyboxDn = ids.Dn
    sky.SkyboxFt = ids.Ft
    sky.SkyboxLf = ids.Lf
    sky.SkyboxRt = ids.Rt
    sky.SkyboxUp = ids.Up
    sky.Parent = Lighting
    State.ActiveSky = sky
    setStatus("Creator Store skybox applied locally")
end)

createActionButton(Troll, "RESTORE ORIGINAL SKYBOX", function()
    local current = Lighting:FindFirstChildOfClass("Sky")
    if current and current == State.ActiveSky then current:Destroy() end
    if State.SavedSky then
        State.SavedSky.Parent = Lighting
        State.SavedSky = nil
    end
    State.ActiveSky = nil
    setStatus("Original local skybox restored")
end)

section(Troll, "LOCAL TROLL EFFECTS")

-- Reusable full-screen overlay layer; main hub stays above it.
local OverlayRoot = make("Frame", {
    Name = "OverlayRoot",
    Size = UDim2.fromScale(1, 1),
    BackgroundTransparency = 1,
    Active = false,
}, EffectsGui)

local function clearOverlay(name)
    local object = OverlayRoot:FindFirstChild(name)
    if object then object:Destroy() end
end

local function makeOverlay(name, color, transparency, zindex)
    clearOverlay(name)
    return make("Frame", {
        Name = name,
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = color,
        BackgroundTransparency = transparency or 0,
        BorderSizePixel = 0,
        ZIndex = zindex or 1,
        Active = false,
    }, OverlayRoot)
end

local function toggleBlackout()
    State.Effects.Blackout = not State.Effects.Blackout
    if State.Effects.Blackout then
        makeOverlay("Blackout", Color3.new(0, 0, 0), 0, 3)
        setStatus("Black screen ON - press again to stop")
    else
        clearOverlay("Blackout")
        setStatus("Black screen OFF")
    end
end
createActionButton(Troll, "TOGGLE BLACK SCREEN", toggleBlackout)

local rainFrame
local function toggleAcidRain()
    State.Effects.AcidRain = not State.Effects.AcidRain
    if not State.Effects.AcidRain then
        clearOverlay("AcidRain")
        rainFrame = nil
        setStatus("Acid Rain visual OFF")
        return
    end
    rainFrame = makeOverlay("AcidRain", Color3.fromRGB(24, 45, 6), 0.88, 1)
    local drops = {}
    for i = 1, 38 do
        local drop = make("Frame", {
            Size = UDim2.fromOffset(math.random(2, 4), math.random(12, 25)),
            Position = UDim2.new(math.random(), 0, math.random(), 0),
            Rotation = 12,
            BackgroundColor3 = Color3.fromRGB(134, 255, 68),
            BackgroundTransparency = 0.13,
            BorderSizePixel = 0,
            ZIndex = 2,
        }, rainFrame)
        addCorner(drop, 3)
        drops[#drops + 1] = drop
    end
    task.spawn(function()
        while State.Alive and State.Effects.AcidRain and rainFrame and rainFrame.Parent do
            for _, drop in ipairs(drops) do
                local y = drop.Position.Y.Scale + 0.035
                if y > 1.05 then
                    y = -0.08
                    drop.Position = UDim2.new(math.random(), 0, y, 0)
                else
                    drop.Position = UDim2.new(drop.Position.X.Scale, 0, y, 0)
                end
            end
            task.wait(0.035)
        end
    end)
    setStatus("Acid Rain visual ON - no damage")
end
createActionButton(Troll, "TOGGLE ACID RAIN // VISUAL ONLY", toggleAcidRain)

local function toggleScreenShake()
    State.Effects.Shake = not State.Effects.Shake
    if State.Effects.Shake then
        RunService:BindToRenderStep(State.ShakeStep, Enum.RenderPriority.Camera.Value + 1, function()
            local camera = workspace.CurrentCamera
            if not camera then return end
            local x = (math.random() - 0.5) * 0.18
            local y = (math.random() - 0.5) * 0.18
            camera.CFrame = camera.CFrame * CFrame.new(x, y, 0)
        end)
        setStatus("Screen shake ON - local camera")
    else
        pcall(function() RunService:UnbindFromRenderStep(State.ShakeStep) end)
        setStatus("Screen shake OFF")
    end
end
createActionButton(Troll, "TOGGLE SCREEN SHAKE", toggleScreenShake)

local function showTimedMessage(name, message, color, seconds, textSize)
    local frame = makeOverlay(name, Color3.fromRGB(0, 0, 0), 0.22, 5)
    local text = make("TextLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.new(1, -28, 0, 140),
        BackgroundTransparency = 1,
        Text = message,
        TextColor3 = color,
        TextSize = textSize or 25,
        Font = Enum.Font.Code,
        TextWrapped = true,
        ZIndex = 6,
    }, frame)
    local line = make("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.63),
        Size = UDim2.new(0.7, 0, 0, 2),
        BackgroundColor3 = color,
        BorderSizePixel = 0,
        ZIndex = 6,
    }, frame)
    task.delay(seconds or 2.5, function()
        if frame and frame.Parent then frame:Destroy() end
    end)
    return frame
end

createActionButton(Troll, "WARNING: HACKER COME IN", function()
    showTimedMessage("WarningOverlay", "⚠ WARNING ⚠\nHACKER COME IN", COLORS.red, 2.8, 29)
    setStatus("Warning overlay shown locally")
end)

createActionButton(Troll, "JUMPSCARE", function()
    local frame = showTimedMessage("Jumpscare", "◉       ◉\n\n      ▱\n\nGET OUT", COLORS.red, 1.6, 34)
    frame.BackgroundColor3 = Color3.fromRGB(68, 0, 8)
    frame.BackgroundTransparency = 0.05
    local message = frame:FindFirstChildWhichIsA("TextLabel")
    if message then
        TweenService:Create(message, TweenInfo.new(0.1, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, 7, true), {
            TextTransparency = 0.65,
        }):Play()
    end
    setStatus("Jumpscare shown locally")
end)

createActionButton(Troll, "FAKE SYSTEM / SERVER CRASH SCREEN", function()
    local frame = makeOverlay("FakeCrash", Color3.fromRGB(0, 0, 0), 0.02, 5)
    make("TextLabel", {
        Position = UDim2.fromOffset(18, 35),
        Size = UDim2.new(1, -36, 1, -70),
        BackgroundTransparency = 1,
        Text = "REXY SYSTEM ALERT\n\n> checking local display...\n> unknown visual signal detected\n> ERROR 0x0000FAKE\n> server: STILL RUNNING\n> players: NOT AFFECTED\n\nTap the button again to close this fake screen.",
        TextColor3 = COLORS.green,
        TextSize = 13,
        Font = Enum.Font.Code,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
        TextWrapped = true,
        ZIndex = 6,
    }, frame)
    setStatus("Fake crash screen ON - game is still running")
end)
createActionButton(Troll, "CLOSE FAKE CRASH SCREEN", function()
    clearOverlay("FakeCrash")
    setStatus("Fake crash screen closed")
end)

createActionButton(Troll, "FAKE TELEPORT ANIMATION", function()
    local frame = makeOverlay("FakeTeleport", Color3.fromRGB(0, 0, 0), 0.12, 5)
    local label = make("TextLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.new(1, -30, 0, 100),
        BackgroundTransparency = 1,
        Text = "TELEPORTING...\n[ LOCAL VISUAL ]",
        TextColor3 = COLORS.green,
        TextSize = 24,
        Font = Enum.Font.Code,
        ZIndex = 6,
    }, frame)
    task.delay(1.8, function()
        if frame and frame.Parent then frame:Destroy() end
    end)
    setStatus("Fake teleport animation - no player moved")
end)

local function toggleTornado()
    State.Effects.Tornado = not State.Effects.Tornado
    if not State.Effects.Tornado then
        clearOverlay("TornadoVisual")
        State.TornadoLines = {}
        setStatus("Tornado visual OFF")
        return
    end
    local frame = makeOverlay("TornadoVisual", Color3.fromRGB(0, 0, 0), 0.84, 2)
    local center = make("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(10, 10),
        BackgroundTransparency = 1,
    }, frame)
    for i = 1, 18 do
        local line = make("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(4, 70 + i * 6),
            BackgroundColor3 = COLORS.green,
            BackgroundTransparency = 0.22 + (i % 4) * 0.1,
            BorderSizePixel = 0,
            Rotation = i * 20,
        }, center)
        State.TornadoLines[#State.TornadoLines + 1] = line
    end
    task.spawn(function()
        local rotation = 0
        while State.Alive and State.Effects.Tornado and frame.Parent do
            rotation = (rotation + 4) % 360
            center.Rotation = rotation
            task.wait(0.03)
        end
    end)
    setStatus("Tornado visual ON - local screen only")
end
createActionButton(Troll, "TOGGLE TORNADO VISUAL", toggleTornado)

local function toggleMatrix()
    State.Effects.Matrix = not State.Effects.Matrix
    if not State.Effects.Matrix then
        clearOverlay("MatrixRain")
        setStatus("Matrix Rain OFF")
        return
    end
    local frame = makeOverlay("MatrixRain", Color3.fromRGB(0, 0, 0), 0.38, 2)
    local columns = {}
    local width = (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize.X) or 390
    local count = math.clamp(math.floor(width / 23), 8, 24)
    for i = 1, count do
        local label = make("TextLabel", {
            Position = UDim2.new((i - 1) / count, 0, math.random(), 0),
            Size = UDim2.new(0, 22, 0, 170),
            BackgroundTransparency = 1,
            Text = "1\n0\n1\n0\n1\n0\n1\n0",
            TextColor3 = COLORS.green,
            TextSize = 13,
            Font = Enum.Font.Code,
            TextYAlignment = Enum.TextYAlignment.Top,
            ZIndex = 3,
        }, frame)
        columns[#columns + 1] = label
    end
    task.spawn(function()
        while State.Alive and State.Effects.Matrix and frame.Parent do
            for _, label in ipairs(columns) do
                local y = label.Position.Y.Scale + 0.018
                if y > 1 then y = -0.2 end
                label.Position = UDim2.new(label.Position.X.Scale, 0, y, 0)
                if math.random() > 0.75 then
                    label.Text = table.concat({math.random(0,1), math.random(0,1), math.random(0,1), math.random(0,1), math.random(0,1)}, "\n")
                end
            end
            task.wait(0.07)
        end
    end)
    setStatus("Matrix Rain ON - local visual")
end
createActionButton(Troll, "TOGGLE MATRIX RAIN", toggleMatrix)

createActionButton(Troll, "RESET ALL LOCAL EFFECTS", function()
    State.Effects.Blackout = false
    State.Effects.AcidRain = false
    State.Effects.Tornado = false
    State.Effects.Matrix = false
    State.Effects.Fog = false
    if State.Effects.Shake then
        State.Effects.Shake = false
        pcall(function() RunService:UnbindFromRenderStep(State.ShakeStep) end)
    end
    for _, name in ipairs({"Blackout", "AcidRain", "WarningOverlay", "Jumpscare", "FakeCrash", "FakeTeleport", "TornadoVisual", "MatrixRain"}) do
        clearOverlay(name)
    end
    State.TornadoLines = {}
    restoreSky()
    for property, value in pairs(State.SavedLighting) do safeSet(Lighting, property, value) end
    setStatus("All local effects stopped and sky restored")
end, true)

-- Credits page.
section(Credits, "CREDITS / ABOUT")
local credit = make("Frame", {
    Size = UDim2.new(1, -4, 0, 150),
    BackgroundColor3 = COLORS.panel,
    BorderSizePixel = 0,
}, Credits)
addCorner(credit, 10)
addStroke(credit, COLORS.green, 1, 0.35)
make("TextLabel", {
    Position = UDim2.fromOffset(14, 12),
    Size = UDim2.new(1, -28, 0, 30),
    BackgroundTransparency = 1,
    Text = "REXY CHAOS HUB",
    TextColor3 = COLORS.green,
    TextSize = 19,
    Font = Enum.Font.Code,
    TextXAlignment = Enum.TextXAlignment.Left,
}, credit)
make("TextLabel", {
    Position = UDim2.fromOffset(14, 50),
    Size = UDim2.new(1, -28, 0, 85),
    BackgroundTransparency = 1,
    Text = "Concept / script assistance: ChatGPT\nTheme: Black + Neon Green Glitch\nVersion: 2.1\nEffects: Local client visuals only\nThanks for using REXY CHAOS HUB.",
    TextColor3 = COLORS.muted,
    TextSize = 11,
    Font = Enum.Font.Code,
    TextXAlignment = Enum.TextXAlignment.Left,
    TextYAlignment = Enum.TextYAlignment.Top,
    TextWrapped = true,
}, credit)

-- Small floating launcher.
local Orb = make("TextButton", {
    Name = "FloatingRButton",
    AnchorPoint = Vector2.new(1, 1),
    Position = UDim2.new(1, -16, 0.72, 0),
    Size = UDim2.fromOffset(58, 58),
    BackgroundColor3 = Color3.fromRGB(4, 24, 12),
    Text = "R",
    TextColor3 = COLORS.green,
    TextSize = 26,
    Font = Enum.Font.Code,
    Visible = true,
    Active = true,
    Selectable = true,
    AutoButtonColor = true,
    ZIndex = 100,
}, Gui)
addCorner(Orb, 40)
addStroke(Orb, COLORS.green, 2, 0.03)
Orb:SetAttribute("TapToOpen", true)
make("UIGradient", {
    Color = ColorSequence.new(Color3.fromRGB(18, 58, 30), Color3.fromRGB(2, 10, 5)),
    Rotation = 45,
}, Orb)

local function showPanel()
    Panel.Visible = true
    if not Pages[State.ActivePage] or not Pages[State.ActivePage].Visible then
        switchPage("Dashboard")
    end
    Orb.Visible = false
    Panel.Size = UDim2.fromOffset(35, 35)
    local camera = workspace.CurrentCamera
    local v = camera and camera.ViewportSize or Vector2.new(390, 780)
    local w = math.clamp(v.X - 26, 285, 460)
    local h = math.clamp(v.Y - 105, 390, 590)
    TweenService:Create(Panel, TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
        Size = UDim2.fromOffset(w, h),
    }):Play()
end

local function hidePanel()
    local tween = TweenService:Create(Panel, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
        Size = UDim2.fromOffset(35, 35),
    })
    tween:Play()
    tween.Completed:Connect(function()
        if State.Alive then
            Panel.Visible = false
            Orb.Visible = true
        end
    end)
end

Orb.Activated:Connect(showPanel)
closeButton.Activated:Connect(hidePanel)
minimizeButton.Activated:Connect(hidePanel)

-- Drag panel from header.
do
    local dragging, dragStart, startPos = false, nil, nil
    Header.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = Panel.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then dragging = false end
            end)
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local d = input.Position - dragStart
            Panel.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end)
end

-- Drag orb on phone.
do
    local dragging, dragStart, startPos = false, nil, nil
    Orb.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = Orb.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then dragging = false end
            end)
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local d = input.Position - dragStart
            Orb.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end)
end

restoreSky = function()
    if State.ActiveSky and State.ActiveSky.Parent then State.ActiveSky:Destroy() end
    State.ActiveSky = nil
    local current = Lighting:FindFirstChildOfClass("Sky")
    if current and State.SavedSky then current:Destroy() end
    if State.SavedSky then
        State.SavedSky.Parent = Lighting
        State.SavedSky = nil
    end
    State.SavedSkyCaptured = false
end

local function cleanup()
    if not State.Alive then return end
    State.Alive = false
    State.Effects.AcidRain = false
    State.Effects.Tornado = false
    State.Effects.Matrix = false
    State.Effects.Blackout = false
    if State.Effects.Shake then
        pcall(function() RunService:UnbindFromRenderStep(State.ShakeStep) end)
    end
    pcall(restoreSky)
    for property, value in pairs(State.SavedLighting) do safeSet(Lighting, property, value) end
    for _, connection in ipairs(State.Connections) do pcall(function() connection:Disconnect() end) end
    pcall(function() Gui:Destroy() end)
    pcall(function() EffectsGui:Destroy() end)
end

switchPage("Dashboard")
Gui.Enabled = true
EffectsGui.Enabled = true
setStatus("READY // TAP THE GREEN R BUTTON")
print("[REXY CHAOS HUB v2.2] Loaded - tap the floating R button")
