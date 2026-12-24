-- language: Luau, file: ChileProject_Full.lua, target: Roblox LocalScript (StarterPlayerScripts)
-- ОДИН файл. Меню CHILE PROJECT.
-- Fly Car теперь ОДНА функция: летит + проходит сквозь стены (NoClip техники).
-- NoClip персонажа, Fly Player, ESP, AutoEscape, меню, тень, подпись — не тронуты.
-- Внизу меню: Создатель — https://t.me/Gde_Chile
-- Положить в StarterPlayerScripts как LocalScript.

print("[CHILE PROJECT] Loaded — Fly Car with NoClip")

local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local PhysicsService = game:GetService("PhysicsService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local running = true
local connections = {}

local function connect(signal, callback)
    local c = signal:Connect(callback)
    connections[#connections + 1] = c
    return c
end

-- ══════════════════════════════════════════════════════════════════════════
--  СОСТОЯНИЕ
-- ══════════════════════════════════════════════════════════════════════════
local settings = {
    espEnabled = false,
    autoEscapeEnabled = true,
    noclipEnabled = false,
    flyVehicleEnabled = false,
    flyPlayerEnabled = false,
    vehicleSpeed = 80,
    playerSpeed = 32,
    verticalSpeed = 30,
    flyPulse = true,
    flyPulsePeriod = 0.8,
    flyPulseHold = 0.06,
}

local mode = nil
local root, seat, humanoid
local attachment, velocity, rotation
local flightConnection
local oldAutoRotate, oldPlatformStand
local anchoredOriginal = nil
local autoKey
local focused = true
local keys = {}
local elapsed = 0
local interval = 1 / 20
local pulseTimer = 0
local pulseHold = 0

local UI = nil
local toast_fn = nil
local sync_switch_fn = nil

-- ══════════════════════════════════════════════════════════════════════════
--  CollisionGroup (общая для персонажа и техники)
-- ══════════════════════════════════════════════════════════════════════════
local NOCLIP_GROUP = "ChileNoclip"
local noclipGroupReady = false

local function ensure_noclip_group()
    if noclipGroupReady then return end
    pcall(function()
        PhysicsService:RegisterCollisionGroup(NOCLIP_GROUP)
        PhysicsService:CollisionGroupSetCollidable(NOCLIP_GROUP, "Default", false)
        PhysicsService:CollisionGroupSetCollidable(NOCLIP_GROUP, NOCLIP_GROUP, false)
    end)
    noclipGroupReady = true
end

-- ══════════════════════════════════════════════════════════════════════════
--  NOCLIP ПЕРСОНАЖА (не трогаю)
-- ══════════════════════════════════════════════════════════════════════════
local noclipOriginal = {}
local noclipChar = nil
local noclipConns = {}
local noclipLoopConn = nil

local function noclipApplyPart(part)
    if not part or not part:IsA("BasePart") then return end
    if noclipOriginal[part] == nil then
        noclipOriginal[part] = { collides = part.CanCollide, group = part.CollisionGroup }
    end
    if part.CanCollide then pcall(function() part.CanCollide = false end) end
    pcall(function() part.CollisionGroup = NOCLIP_GROUP end)
end

local function noclipApplyAssembly(part)
    if not part then return end
    local parts = part:GetConnectedParts(true)
    for _, p in ipairs(parts) do
        if p:IsA("BasePart") then noclipApplyPart(p) end
    end
    if part:IsA("BasePart") then noclipApplyPart(part) end
end

local function noclipApplyCharacter(char)
    if not char then return end
    for _, d in ipairs(char:GetDescendants()) do
        if d:IsA("BasePart") then noclipApplyPart(d) end
    end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if hum and hum.RootPart then noclipApplyAssembly(hum.RootPart) end
end

local function noclipRestoreAll()
    for part, original in pairs(noclipOriginal) do
        if part and part.Parent then
            pcall(function() part.CanCollide = original.collides end)
            pcall(function() part.CollisionGroup = original.group end)
        end
    end
    table.clear(noclipOriginal)
end

local function noclipBindCharacter(char)
    for _, c in ipairs(noclipConns) do c:Disconnect() end
    table.clear(noclipConns)
    noclipChar = char
    if not char then return end
    noclipConns[#noclipConns + 1] = char.DescendantAdded:Connect(function(d)
        if settings.noclipEnabled and d:IsA("BasePart") then noclipApplyPart(d) end
    end)
    noclipConns[#noclipConns + 1] = char.ChildAdded:Connect(function(c)
        if settings.noclipEnabled and c:IsA("BasePart") then noclipApplyPart(c) end
    end)
    if settings.noclipEnabled then
        task.defer(function() noclipApplyCharacter(char) end)
    end
end

local function noclipEnable()
    ensure_noclip_group()
    settings.noclipEnabled = true
    local char = player.Character
    if char then
        noclipBindCharacter(char)
        noclipApplyCharacter(char)
    end
    if not noclipLoopConn then
        noclipLoopConn = RunService.Stepped:Connect(function()
            if not settings.noclipEnabled then return end
            local ch = player.Character
            if not ch then return end
            for _, d in ipairs(ch:GetDescendants()) do
                if d:IsA("BasePart") and (d.CanCollide or d.CollisionGroup ~= NOCLIP_GROUP) then
                    noclipApplyPart(d)
                end
            end
            local hum = ch:FindFirstChildOfClass("Humanoid")
            if hum and hum.RootPart then noclipApplyAssembly(hum.RootPart) end
        end)
    end
    print("[NoClip] ON")
end

local function noclipDisable()
    settings.noclipEnabled = false
    if noclipLoopConn then noclipLoopConn:Disconnect(); noclipLoopConn = nil end
    noclipRestoreAll()
    print("[NoClip] OFF")
end

connect(player.CharacterAdded, function(char)
    task.wait(0.15)
    noclipBindCharacter(char)
    if settings.noclipEnabled then
        ensure_noclip_group()
        noclipApplyCharacter(char)
    end
end)
if player.Character then noclipBindCharacter(player.Character) end

-- ══════════════════════════════════════════════════════════════════════════
--  NOCLIP ТЕХНИКИ (встроен в Fly Car)
-- ══════════════════════════════════════════════════════════════════════════
local vehicleNoclipOriginal = {}
local vehicleNoclipConn = nil

local function vehicleNoclipApplyPart(part)
    if not part or not part:IsA("BasePart") then return end
    if vehicleNoclipOriginal[part] == nil then
        vehicleNoclipOriginal[part] = {
            collides = part.CanCollide,
            group = part.CollisionGroup,
            massless = part.Massless,
        }
    end
    if part.CanCollide then pcall(function() part.CanCollide = false end) end
    pcall(function() part.CollisionGroup = NOCLIP_GROUP end)
    pcall(function() part.Massless = true end)
end

local function vehicleNoclipStart(base)
    ensure_noclip_group()
    if vehicleNoclipConn then return end
    vehicleNoclipConn = RunService.Stepped:Connect(function()
        if mode ~= "vehicle" then return end
        if not root or not root.Parent then return end
        local parts = root:GetConnectedParts(true)
        for _, p in ipairs(parts) do
            if p:IsA("BasePart") then vehicleNoclipApplyPart(p) end
        end
        if root:IsA("BasePart") then vehicleNoclipApplyPart(root) end
        for part in pairs(vehicleNoclipOriginal) do
            if part and part.Parent then
                if part.CanCollide then pcall(function() part.CanCollide = false end) end
                pcall(function() part.CollisionGroup = NOCLIP_GROUP end)
            end
        end
    end)
    if base then vehicleNoclipApplyPart(base) end
end

local function vehicleNoclipStop()
    if vehicleNoclipConn then vehicleNoclipConn:Disconnect(); vehicleNoclipConn = nil end
    for part, original in pairs(vehicleNoclipOriginal) do
        if part and part.Parent then
            pcall(function() part.CanCollide = original.collides end)
            pcall(function() part.CollisionGroup = original.group end)
            pcall(function() part.Massless = original.massless end)
        end
    end
    table.clear(vehicleNoclipOriginal)
end

-- ══════════════════════════════════════════════════════════════════════════
--  FLY
-- ══════════════════════════════════════════════════════════════════════════
local function restore(label, callback)
    local ok, err = pcall(callback)
    if not ok then warn("[Fly] " .. label .. ": " .. tostring(err)) end
end

local function stopFly()
    local was_vehicle = (mode == "vehicle")
    local was_player = (mode == "player")
    mode = nil
    settings.flyVehicleEnabled = false
    settings.flyPlayerEnabled = false
    elapsed = 0
    pulseTimer = 0
    pulseHold = 0
    table.clear(keys)

    local connection = flightConnection
    flightConnection = nil
    if connection then restore("Heartbeat", function() connection:Disconnect() end) end

    local mover, align, anchor = velocity, rotation, attachment
    velocity, rotation, attachment = nil, nil, nil
    if mover then restore("LinearVelocity", function() mover:Destroy() end) end
    if align then restore("AlignOrientation", function() align:Destroy() end) end
    if anchor then restore("FlightAttachment", function() anchor:Destroy() end) end

    vehicleNoclipStop()

    if root and anchoredOriginal ~= nil then
        restore("Anchored", function() root.Anchored = anchoredOriginal end)
    end
    anchoredOriginal = nil

    local hum, turn, stand = humanoid, oldAutoRotate, oldPlatformStand
    root, seat, humanoid = nil, nil, nil
    oldAutoRotate, oldPlatformStand = nil, nil
    if hum and turn ~= nil then restore("AutoRotate", function() hum.AutoRotate = turn end) end
    if hum and stand ~= nil then restore("PlatformStand", function() hum.PlatformStand = stand end) end

    if was_vehicle then
        if sync_switch_fn then sync_switch_fn("fly_vehicle", false) end
        if toast_fn then toast_fn("Fly Car: ВЫКЛ", false) end
    elseif was_player then
        if sync_switch_fn then sync_switch_fn("fly_player", false) end
        if toast_fn then toast_fn("Fly Player: ВЫКЛ", false) end
    end
end

local function updateFly(dt)
    elapsed += dt
    if elapsed < interval then return end
    dt = math.min(elapsed, 0.15)
    elapsed = 0

    if not root or not root.Parent
        or not humanoid or not humanoid.Parent
        or humanoid.Health <= 0
        or (mode == "vehicle" and humanoid.SeatPart ~= seat)
        or not velocity or not velocity.Parent
        or not rotation or not rotation.Parent then
        stopFly()
        return
    end

    local camera = workspace.CurrentCamera
    if not camera then return end

    local cf = camera.CFrame
    local forward = cf.LookVector
    local right = cf.RightVector
    local direction = Vector3.zero
    local vertical = 0
    local steering = 0

    local speed = (mode == "vehicle") and settings.vehicleSpeed or settings.playerSpeed

    if focused and not UIS:GetFocusedTextBox() then
        if keys[Enum.KeyCode.W] then direction += forward end
        if keys[Enum.KeyCode.S] then direction -= forward end
        if keys[Enum.KeyCode.A] then direction -= right; steering -= 1 end
        if keys[Enum.KeyCode.D] then direction += right; steering += 1 end
        if keys[Enum.KeyCode.Space] then vertical += settings.verticalSpeed end
        if keys[Enum.KeyCode.LeftControl] or keys[Enum.KeyCode.RightControl] then
            vertical -= settings.verticalSpeed
        end
    end

    local moving = direction.Magnitude > 0
    if moving then direction = direction.Unit * speed end

    local target = direction + Vector3.new(0, vertical, 0)

    if settings.flyPulse then
        pulseTimer += dt
        if pulseHold > 0 then
            pulseHold -= dt
            target = Vector3.zero
        elseif pulseTimer >= settings.flyPulsePeriod then
            pulseTimer = 0
            pulseHold = settings.flyPulseHold
        end
    end

    local current = velocity.VectorVelocity
    local difference = (current - target).Magnitude

    if difference > 0.1 then
        velocity.VectorVelocity = current:Lerp(target, 1 - math.exp(-4 * dt))
    elseif difference > 0 then
        velocity.VectorVelocity = target
    end

    local flat = Vector3.new(forward.X, 0, forward.Z)
    if flat.Magnitude < 0.001 then return end

    local targetRotation = CFrame.lookAt(Vector3.zero, flat.Unit)
    if mode == "vehicle" then
        local bank = math.rad(-steering * 6)
        local pitch = moving and math.rad(math.clamp(forward.Y * 8, -8, 8)) or 0
        targetRotation *= CFrame.Angles(pitch, 0, bank)
    end

    if rotation.CFrame.LookVector:Dot(targetRotation.LookVector) < 0.99999
        or rotation.CFrame.UpVector:Dot(targetRotation.UpVector) < 0.99999 then
        rotation.CFrame = rotation.CFrame:Lerp(targetRotation, 1 - math.exp(-3 * dt))
    end
end

local function find_vehicle_root(seatPart)
    if not seatPart then return nil, nil end
    local model = seatPart.Parent
    if model and model:IsA("Model") then
        for _, name in ipairs({ "PrimaryPart", "HumanoidRootPart", "Chassis", "Body", "Base" }) do
            local p = model:FindFirstChild(name)
            if p and p:IsA("BasePart") then return p, model end
        end
        if model.PrimaryPart then return model.PrimaryPart, model end
        for _, d in ipairs(model:GetDescendants()) do
            if d:IsA("BasePart") and d ~= seatPart then return d, model end
        end
        return seatPart.AssemblyRootPart or seatPart, model
    end
    return seatPart.AssemblyRootPart or seatPart, model
end

local function startFly(newMode)
    stopFly()
    local character = player.Character
    local hum = character and character:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then return false end

    local currentSeat = hum.SeatPart
    local part, model

    if newMode == "vehicle" then
        if not currentSeat then
            print("[Vehicle Fly] no seat — sit in a vehicle first")
            return false
        end
        part, model = find_vehicle_root(currentSeat)
        if not part then
            print("[Vehicle Fly] vehicle root not found")
            return false
        end
    else
        if currentSeat then
            print("[Player Fly] you are seated — leave the seat first")
            return false
        end
        part = character:FindFirstChild("HumanoidRootPart")
    end

    if not part then return false end
    if part.Anchored then
        anchoredOriginal = part.Anchored
        part.Anchored = false
    else
        anchoredOriginal = nil
    end

    humanoid, seat, root = hum, currentSeat, part
    local mass = math.max(part.AssemblyMass, 5)
    print(string.format("[Vehicle Fly] seat=%s model=%s root=%s anchored=%s mass=%.1f",
        tostring(currentSeat and currentSeat.Name), tostring(model and model.Name),
        part:GetFullName(), tostring(part.Anchored), mass))

    attachment = Instance.new("Attachment")
    attachment.Name = "FlightAttachment"
    if currentSeat and newMode == "vehicle" then
        pcall(function()
            attachment.CFrame = part.CFrame:ToObjectSpace(currentSeat.CFrame).Rotation
        end)
    end
    attachment.Parent = part

    velocity = Instance.new("LinearVelocity")
    velocity.Attachment0 = attachment
    velocity.RelativeTo = Enum.ActuatorRelativeTo.World
    velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
    velocity.ForceLimitsEnabled = true
    velocity.ForceLimitMode = Enum.ForceLimitMode.PerAxis
    velocity.MaxAxesForce = Vector3.new(
        mass * 180, mass * (workspace.Gravity + 180), mass * 180
    )
    velocity.VectorVelocity = part.AssemblyLinearVelocity
    velocity.Parent = part

    rotation = Instance.new("AlignOrientation")
    rotation.Attachment0 = attachment
    rotation.Mode = Enum.OrientationAlignmentMode.OneAttachment
    rotation.RigidityEnabled = false
    rotation.MaxTorque = mass * 5000
    rotation.MaxAngularVelocity = 2.5
    rotation.Responsiveness = 10
    rotation.CFrame = attachment.WorldCFrame.Rotation
    rotation.Parent = part

    if newMode == "player" then
        oldAutoRotate = hum.AutoRotate
        oldPlatformStand = hum.PlatformStand
        hum.AutoRotate = false
        hum.PlatformStand = true
        settings.flyPlayerEnabled = true
        settings.flyVehicleEnabled = false
    else
        settings.flyVehicleEnabled = true
        settings.flyPlayerEnabled = false
    end

    mode = newMode
    pulseTimer = 0
    pulseHold = 0

    if newMode == "vehicle" then
        vehicleNoclipStart(part)
        print("[Vehicle Fly + NoClip] ON")
    else
        print("[Player Fly] ON")
    end

    flightConnection = RunService.Heartbeat:Connect(updateFly)
    return true
end

-- ══════════════════════════════════════════════════════════════════════════
--  ESP (не трогаю)
-- ══════════════════════════════════════════════════════════════════════════
local espEntries = {}
local espContainer = nil
local statusKeys = { "Status", "Role", "Job", "Rank", "Faction", "Occupation" }
local starKeys = { "Stars", "Star", "Wanted", "WantedLevel", "Level" }

local function cleanText(value)
    if value == nil then return nil end
    value = tostring(value)
    value = value:gsub("<[^>]+>", ""):match("^%s*(.-)%s*$")
    if value == "" then return nil end
    return value
end

local function makeStars(value)
    if value == nil then return nil end
    local text = cleanText(value)
    if not text then return nil end
    if text:find("★", 1, true) or text:find("⭐", 1, true) then return text end
    local number = tonumber(text)
    if number then
        local count = math.clamp(math.floor(number), 0, 5)
        if count > 0 then return string.rep("★", count) end
    end
    return nil
end

local function readStars(p, char)
    for _, owner in ipairs({p, char}) do
        for _, key in ipairs(starKeys) do
            local stars = makeStars(owner:GetAttribute(key))
            if stars then return stars end
            local object = owner:FindFirstChild(key)
            if object and (object:IsA("IntValue") or object:IsA("NumberValue") or object:IsA("StringValue")) then
                stars = makeStars(object.Value)
                if stars then return stars end
            end
        end
    end
    for _, gui in ipairs(char:GetDescendants()) do
        if gui:IsA("BillboardGui") then
            for _, obj in ipairs(gui:GetDescendants()) do
                if obj:IsA("TextLabel") or obj:IsA("TextButton") then
                    local text = cleanText(obj.ContentText)
                    if text and (text:find("★", 1, true) or text:find("⭐", 1, true)) then return text end
                end
            end
        end
    end
    return nil
end

local function readStatus(p, char)
    for _, owner in ipairs({p, char}) do
        for _, key in ipairs(statusKeys) do
            local value = cleanText(owner:GetAttribute(key))
            if value then return value end
            local object = owner:FindFirstChild(key)
            if object and object:IsA("StringValue") then
                value = cleanText(object.Value)
                if value then return value end
            end
        end
    end
    for _, gui in ipairs(char:GetDescendants()) do
        if gui:IsA("BillboardGui") then
            local hasName, labels = false, {}
            for _, obj in ipairs(gui:GetDescendants()) do
                if obj:IsA("TextLabel") or obj:IsA("TextButton") then
                    local value = cleanText(obj.ContentText)
                    if value == p.Name or value == p.DisplayName or value == "@" .. p.Name then
                        hasName = true
                    elseif value and not value:match("^%d") and not makeStars(value) then
                        labels[#labels + 1] = { text = value, color = obj.TextColor3 }
                    end
                end
            end
            if hasName and #labels >= 1 then return labels[1].text, labels[1].color end
        end
    end
    if p.Team then return p.Team.Name end
    return "Статус неизвестен"
end

local function makeLabel(parent, y, h, size, color)
    local label = Instance.new("TextLabel")
    label.BackgroundTransparency = 1
    label.Position = UDim2.fromOffset(0, y)
    label.Size = UDim2.new(1, 0, 0, h)
    label.Font = Enum.Font.GothamBold
    label.TextColor3 = color
    label.TextStrokeColor3 = Color3.new(0, 0, 0)
    label.TextStrokeTransparency = 0
    label.TextScaled = false
    label.TextWrapped = false
    label.TextSize = size
    label.Parent = parent
    return label
end

local function removeESP(p)
    local entry = espEntries[p]
    if entry then
        if entry.gui then entry.gui:Destroy() end
        if entry.highlight then entry.highlight:Destroy() end
        espEntries[p] = nil
    end
end

local function cleanupESPAll()
    settings.espEnabled = false
    for p in pairs(espEntries) do removeESP(p) end
    if espContainer and espContainer.Parent then espContainer:Destroy() end
    espContainer = nil
end

local function refreshNameESP()
    if not running or not settings.espEnabled then return end
    local guiParent = player:FindFirstChildOfClass("PlayerGui")
    if not guiParent then return end
    if not espContainer or not espContainer.Parent then
        espContainer = Instance.new("Folder")
        espContainer.Name = "ChileESPHighlights"
        espContainer.Parent = guiParent
    end
    for p, entry in pairs(espEntries) do
        if p.Parent ~= Players or not p.Character or p.Character ~= entry.char
            or not entry.head or not entry.head:IsDescendantOf(entry.char)
            or not entry.gui.Parent then
            removeESP(p)
        end
    end
    for _, p in ipairs(Players:GetPlayers()) do
        if p == player then continue end
        local char = p.Character
        local head = char and char:FindFirstChild("Head")
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not head or not head:IsA("BasePart") or (hum and hum.Health <= 0) then
            removeESP(p); continue
        end
        local entry = espEntries[p]
        if not entry then
            local gui = Instance.new("BillboardGui")
            gui.Name = "ChileESPNameStatus"
            gui.Adornee = head
            gui.AlwaysOnTop = true
            gui.Size = UDim2.fromOffset(180, 46)
            gui.StudsOffsetWorldSpace = Vector3.new(0, 2.1, 0)
            gui.LightInfluence = 0
            gui.MaxDistance = 1200
            gui.Parent = guiParent
            local stars = makeLabel(gui, 0, 14, 13, Color3.fromRGB(255, 30, 30))
            local nick = makeLabel(gui, 14, 16, 15, Color3.new(1, 1, 1))
            local status = makeLabel(gui, 30, 16, 13, Color3.fromRGB(0, 220, 0))

            local highlight = Instance.new("Highlight")
            highlight.Name = "ChileESP_HL"
            highlight.Adornee = char
            highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            highlight.FillColor = Color3.fromRGB(255, 255, 255)
            highlight.FillTransparency = 0.82
            highlight.OutlineColor = Color3.fromRGB(255, 255, 255)
            highlight.OutlineTransparency = 0
            highlight.Parent = espContainer

            entry = { gui = gui, stars = stars, nick = nick, status = status,
                      highlight = highlight, char = char, head = head }
            espEntries[p] = entry
        end
        entry.nick.Text = p.Name
        local starsText = readStars(p, char)
        entry.stars.Visible = starsText ~= nil
        entry.stars.Text = starsText or ""
        local statusText, statusColor = readStatus(p, char)
        entry.status.Text = statusText
        entry.status.TextColor3 = statusColor or Color3.fromRGB(0, 220, 0)
    end
end

-- ══════════════════════════════════════════════════════════════════════════
--  АВТО-ЭСКЕЙП (не трогаю)
-- ══════════════════════════════════════════════════════════════════════════
local function setupAutoEscape()
    local ok, virtual = pcall(function() return UIS:CreateVirtualInput() end)
    if not ok or not virtual then warn("AUTOESCAPE: unavailable") return end
    local gui = player:WaitForChild("PlayerGui")
    if not running then return end

    local labels, cached = {}, {}
    local title, panel
    local dirty = true
    local lastObject, lastKey, stable, lastPress, lastPanelSearch, lastMatch = nil, nil, 0, 0, -math.huge, 0
    local keyMap = {}
    for i = 65, 90 do keyMap[string.char(i)] = Enum.KeyCode[string.char(i)] end

    local function isText(obj) return obj:IsA("TextLabel") or obj:IsA("TextButton") end
    local function textOf(obj) return obj.ContentText:match("^%s*(.-)%s*$") end
    local function isTitle(obj)
        local t = textOf(obj)
        return t == "Освободиться" or t:lower() == "break free" or t:lower() == "escape"
    end
    local function visible(obj)
        local n = obj
        while n and n ~= gui do
            if n:IsA("GuiObject") and not n.Visible then return false end
            if n:IsA("LayerCollector") and not n.Enabled then return false end
            n = n.Parent
        end
        return n == gui
    end

    connect(gui.DescendantAdded, function(obj)
        if not isText(obj) then return end
        labels[obj] = true
        if panel and obj:IsDescendantOf(panel) then dirty = true end
    end)
    connect(gui.DescendantRemoving, function(obj)
        labels[obj] = nil
        if obj == title or obj == panel then
            title, panel = nil, nil; table.clear(cached); dirty = true
        elseif panel and obj:IsDescendantOf(panel) then dirty = true end
    end)

    for i, obj in ipairs(gui:GetDescendants()) do
        if not running then return end
        if isText(obj) and obj:IsDescendantOf(gui) then labels[obj] = true end
        if i % 200 == 0 then task.wait() end
    end

    local function findTitle()
        for obj in pairs(labels) do
            if obj.Parent and isTitle(obj) and visible(obj) then return obj end
        end
    end
    local function collect(node)
        local r = {}
        for _, o in ipairs(node:GetDescendants()) do if isText(o) then r[#r + 1] = o end end
        return r
    end
    local function getActive(objects)
        if not title or not visible(title) then return end
        local tx = title.AbsolutePosition.X
        local ty = title.AbsolutePosition.Y + title.AbsoluteSize.Y / 2
        local unit = math.max(title.TextBounds.Y, 8)
        local items = {}
        for _, obj in ipairs(objects) do
            if obj.Parent and obj ~= title then
                local t = textOf(obj)
                if #t == 1 then
                    local key = keyMap[t:upper()]
                    if key then
                        local pos, size = obj.AbsolutePosition, obj.AbsoluteSize
                        local x, y = pos.X + size.X / 2, pos.Y + size.Y / 2
                        if x > tx - unit and x < tx + unit * 22
                            and y > ty + unit * 0.5 and y < ty + unit * 6
                            and visible(obj) then
                            local h = obj.TextBounds.Y
                            if h > 0 then
                                items[#items + 1] = { obj = obj, key = key, x = x, y = y, h = h, size = size.Y }
                            end
                        end
                    end
                end
            end
        end
        if #items < 4 then return end
        table.sort(items, function(a, b) return a.x < b.x end)
        for i = 1, #items - 3 do
            local first = items[i]
            local count, lastX, largestOther, largestSize = 1, first.x, 0, 0
            local tolerance = math.max(unit * 0.65, first.h * 0.5)
            for j = i + 1, #items do
                local item = items[j]
                if item.x - lastX > unit * 6 then break end
                if math.abs(item.y - first.y) <= tolerance then
                    count += 1; lastX = item.x
                    largestOther = math.max(largestOther, item.h)
                    largestSize = math.max(largestSize, item.size)
                    if count > 4 then break end
                end
            end
            if count == 4 and (first.h >= largestOther * 1.12
                or (first.h >= largestOther and first.size >= largestSize * 1.2)) then
                return first.obj, first.key
            end
        end
    end
    local function findPanel()
        local node = title and title.Parent
        while node and node:IsA("GuiObject") do
            local objects = collect(node)
            local obj, key = getActive(objects)
            if obj then panel = node; cached = objects; dirty = false; return obj, key end
            node = node.Parent
        end
    end

    while running and gui.Parent do
        if not settings.autoEscapeEnabled then task.wait(0.5) continue end
        if not focused or UIS:GetFocusedTextBox() then stable = 0; task.wait(1); continue end
        if not title or not visible(title) or not isTitle(title) then
            title = findTitle(); panel = nil; dirty = true; table.clear(cached)
            lastObject, lastKey, stable, lastPanelSearch = nil, nil, 0, -math.huge
        end
        if not title then task.wait(1); continue end
        local obj, key
        local now = os.clock()
        if panel and panel.Parent then
            if dirty then cached = collect(panel); dirty = false end
            obj, key = getActive(cached)
            if obj then lastMatch = now elseif now - lastMatch > 1.5 then panel = nil; table.clear(cached) end
        elseif now - lastPanelSearch >= 1 then
            lastPanelSearch = now; obj, key = findPanel()
            if obj then lastMatch = now end
        end
        if obj and key then
            if obj == lastObject and key == lastKey then stable += 1
            else lastObject, lastKey = obj, key; stable = 1 end
            if stable >= 2 and now - lastPress >= 0.22 and visible(obj)
                and keyMap[textOf(obj):upper()] == key then
                autoKey = key
                local pressed = pcall(function() virtual:SendKey(true, key, false) end)
                task.wait(0.025)
                local released = pcall(function() virtual:SendKey(false, key, false) end)
                autoKey = nil
                if not pressed or not released then warn("AUTOESCAPE: input error"); break end
                lastPress = os.clock(); stable = 0
            end
            task.wait(0.09)
        else
            lastObject, lastKey, stable = nil, nil, 0; task.wait(0.25)
        end
    end
end

-- ══════════════════════════════════════════════════════════════════════════
--  МЕНЮ
-- ══════════════════════════════════════════════════════════════════════════
local C = {
    panel     = Color3.fromRGB(16, 18, 24),
    panel_top = Color3.fromRGB(24, 27, 36),
    card      = Color3.fromRGB(27, 31, 41),
    card_top  = Color3.fromRGB(34, 39, 51),
    border    = Color3.fromRGB(58, 66, 84),
    text      = Color3.fromRGB(244, 247, 252),
    muted     = Color3.fromRGB(160, 172, 190),
    accent    = Color3.fromRGB(70, 139, 255),
    accent2   = Color3.fromRGB(0, 200, 255),
    green     = Color3.fromRGB(60, 200, 120),
    danger    = Color3.fromRGB(255, 113, 113),
    bind_bg   = Color3.fromRGB(110, 110, 118),
    bind_bg_hover = Color3.fromRGB(85, 85, 92),
    bind_border   = Color3.fromRGB(160, 160, 170),
    esp_accent    = Color3.fromRGB(0, 200, 255),
    car_accent    = Color3.fromRGB(70, 139, 255),
    player_accent = Color3.fromRGB(60, 200, 120),
    noclip_accent = Color3.fromRGB(170, 110, 255),
    escape_accent = Color3.fromRGB(255, 170, 60),
}

UI = {
    gui = nil, panel = nil, header = nil, drag = nil, toast = nil,
    binds = {
        menu = Enum.KeyCode.F2,
        esp = Enum.KeyCode.F1,
        fly_vehicle = Enum.KeyCode.F,
        fly_player = Enum.KeyCode.G,
        noclip = Enum.KeyCode.N,
        escape = Enum.KeyCode.F5,
    },
    binding = nil, bind_buttons = {},
    switches = {},
}

local function make(class, parent, props)
    local o = Instance.new(class)
    for k, v in pairs(props or {}) do o[k] = v end
    o.Parent = parent
    return o
end
local function round(obj, r) make("UICorner", obj, { CornerRadius = UDim.new(0, r) }) end
local function border(obj, color, transparency)
    make("UIStroke", obj, { Color = color or C.border, Thickness = 1, Transparency = transparency or 0.25 })
end

toast_fn = function(text, ok)
    if UI.toast and UI.toast.Parent then UI.toast:Destroy() end
    if not UI.gui then return end
    local t = make("Frame", UI.gui, {
        Size = UDim2.fromOffset(380, 46), Position = UDim2.new(0.5, -190, 1, -74),
        BackgroundColor3 = ok and C.green or C.danger,
        BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 80,
    })
    round(t, 12)
    local bg = make("Frame", t, {
        Size = UDim2.fromScale(1, 1), BackgroundColor3 = ok and C.green or C.danger,
        BackgroundTransparency = 0, BorderSizePixel = 0, ZIndex = 79,
    })
    round(bg, 12)
    local dot = make("Frame", t, {
        Size = UDim2.fromOffset(10, 10), Position = UDim2.fromOffset(16, 18),
        BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 82,
    })
    round(dot, 5)
    make("TextLabel", t, {
        BackgroundTransparency = 1, Text = text,
        Position = UDim2.fromOffset(34, 0), Size = UDim2.new(1, -34, 1, 0),
        TextSize = 14, Font = Enum.Font.GothamMedium, TextColor3 = C.text,
        TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 81,
    })
    UI.toast = t
    local startPos = UDim2.new(0.5, -190, 1, -50)
    local endPos = UDim2.new(0.5, -190, 1, -74)
    t.Position = startPos
    TweenService:Create(t, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
        Position = endPos,
    }):Play()
    task.delay(2.2, function()
        if t and t.Parent then
            TweenService:Create(t, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
                Position = startPos,
            }):Play()
            task.delay(0.2, function()
                if t and t.Parent then t:Destroy() end
                if UI.toast == t then UI.toast = nil end
            end)
        end
    end)
end

local function toast(text, ok)
    if toast_fn then toast_fn(text, ok) end
end

sync_switch_fn = function(field, value)
    local sw = UI.switches[field]
    if sw then sw(value) end
end

local function bind_label(field)
    local key = UI.binds[field]
    local name = key and key.Name or "—"
    if field == "menu" then return "МЕНЮ: " .. name end
    return name
end

local function refresh_bind_buttons()
    for field, btn in pairs(UI.bind_buttons) do
        if btn and btn.Parent then
            if UI.binding == field then
                btn.Text = "…"
                btn.TextColor3 = C.text
                btn.BackgroundColor3 = C.green
            else
                btn.Text = bind_label(field)
                btn.TextColor3 = C.text
                btn.BackgroundColor3 = (field == "menu") and C.bind_bg or C.bind_bg_hover
            end
        end
    end
end

local function make_bind(parent, field, x, y, width)
    local btn = make("TextButton", parent, {
        Text = bind_label(field),
        AutoButtonColor = false, Font = Enum.Font.GothamBold, TextSize = 12,
        TextColor3 = C.text,
        BackgroundColor3 = (field == "menu") and C.bind_bg or C.bind_bg_hover,
        BackgroundTransparency = 0,
        BorderSizePixel = 0,
        Position = UDim2.fromOffset(x, y),
        Size = UDim2.fromOffset(width or 64, 28),
        ZIndex = 25,
    })
    round(btn, 8)
    border(btn, C.bind_border, 0.2)
    UI.bind_buttons[field] = btn
    btn.Activated:Connect(function()
        UI.binding = (UI.binding == field) and nil or field
        refresh_bind_buttons()
    end)
    return btn
end

local function make_switch(field, row, y, initial, changed)
    local sw = make("TextButton", row, {
        Position = UDim2.fromOffset(380, y), Size = UDim2.fromOffset(48, 26),
        BackgroundColor3 = C.card, BorderSizePixel = 0, Text = "", AutoButtonColor = false, ZIndex = 25,
    })
    round(sw, 13)
    local knob = make("Frame", sw, {
        Size = UDim2.fromOffset(20, 20), BackgroundColor3 = C.text, BorderSizePixel = 0, ZIndex = 26,
    })
    round(knob, 10)
    make("UIStroke", knob, { Color = Color3.fromRGB(0, 0, 0), Thickness = 1, Transparency = 0.6 })
    local cur = initial
    local function set(v)
        cur = v
        sw.BackgroundColor3 = v and C.accent or Color3.fromRGB(58, 62, 74)
        knob.Position = UDim2.fromOffset(v and 25 or 3, 3)
        knob.BackgroundColor3 = v and Color3.new(1, 1, 1) or C.text
    end
    set(initial)
    UI.switches[field] = set
    sw.Activated:Connect(function()
        changed(not cur)
    end)
    return set
end

local function make_slider(row, y, initial, minv, maxv, fmt, changed)
    local lbl = make("TextLabel", row, {
        BackgroundTransparency = 1, Text = fmt(initial),
        Position = UDim2.fromOffset(330, y), Size = UDim2.fromOffset(60, 24),
        Font = Enum.Font.Code, TextSize = 13, TextColor3 = C.text,
        TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 25,
    })
    local slider = make("TextButton", row, {
        Position = UDim2.fromOffset(140, y), Size = UDim2.fromOffset(180, 24),
        BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = 25, Active = true,
    })
    local bar = make("Frame", slider, {
        Position = UDim2.new(0, 0, 0.5, -3), Size = UDim2.new(1, 0, 0, 6),
        BackgroundColor3 = Color3.fromRGB(52, 58, 72), BorderSizePixel = 0, ZIndex = 25,
    })
    round(bar, 3)
    local fill = make("Frame", bar, {
        Size = UDim2.fromScale(0, 1), BackgroundColor3 = C.accent, BorderSizePixel = 0, ZIndex = 26,
    })
    round(fill, 3)
    make("UIGradient", fill, {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, C.accent),
            ColorSequenceKeypoint.new(1, C.accent2),
        }),
    })
    local thumb = make("Frame", bar, {
        Size = UDim2.fromOffset(14, 14), AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0, 0.5), BackgroundColor3 = C.text, BorderSizePixel = 0, ZIndex = 27,
    })
    round(thumb, 7)
    make("UIStroke", thumb, { Color = Color3.fromRGB(0, 0, 0), Thickness = 1, Transparency = 0.5 })
    local cur = initial
    local function visual(v)
        local t = (v - minv) / (maxv - minv)
        fill.Size = UDim2.fromScale(t, 1); thumb.Position = UDim2.fromScale(t, 0.5); lbl.Text = fmt(v)
    end
    local function set(v) v = math.clamp(v, minv, maxv); cur = v; visual(v); changed(v) end
    visual(initial)
    local dragging = false
    local function from_x(x)
        local a, w = bar.AbsolutePosition.X, bar.AbsoluteSize.X
        if w <= 0 then return end
        set(minv + (maxv - minv) * math.clamp((x - a) / w, 0, 1))
    end
    connect(slider.InputBegan, function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true; from_x(input.Position.X)
        end
    end)
    connect(UIS.InputChanged, function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            from_x(input.Position.X)
        end
    end)
    connect(UIS.InputEnded, function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)
    return set
end

local function set_enabled(field, value)
    if field == "esp" then
        settings.espEnabled = value
        if value then refreshNameESP() else cleanupESPAll() end
        toast("ESP: " .. (value and "ВКЛ" or "ВЫКЛ"), value)
        sync_switch_fn("esp", settings.espEnabled)
    elseif field == "fly_vehicle" then
        if value then
            local ok = startFly("vehicle")
            if ok then toast("Fly Car: ВКЛ", true) else toast("Fly Car: нет машины", false) end
            sync_switch_fn("fly_vehicle", mode == "vehicle")
        else
            if mode == "vehicle" then
                stopFly()
            else
                settings.flyVehicleEnabled = false
                sync_switch_fn("fly_vehicle", false)
                toast("Fly Car: ВЫКЛ", false)
            end
        end
    elseif field == "fly_player" then
        if value then
            local ok = startFly("player")
            if ok then toast("Fly Player: ВКЛ", true) else toast("Fly Player: ошибка", false) end
            sync_switch_fn("fly_player", mode == "player")
        else
            if mode == "player" then
                stopFly()
            else
                settings.flyPlayerEnabled = false
                sync_switch_fn("fly_player", false)
                toast("Fly Player: ВЫКЛ", false)
            end
        end
    elseif field == "noclip" then
        if value then noclipEnable() else noclipDisable() end
        toast("NoClip: " .. (value and "ВКЛ" or "ВЫКЛ"), value)
        sync_switch_fn("noclip", settings.noclipEnabled)
    elseif field == "escape" then
        settings.autoEscapeEnabled = value
        toast("Авто-эскейп: " .. (value and "ВКЛ" or "ВЫКЛ"), value)
        sync_switch_fn("escape", settings.autoEscapeEnabled)
    end
end

local function card(parent, y, accent_color)
    local f = make("Frame", parent, {
        Position = UDim2.fromOffset(12, y), Size = UDim2.fromOffset(496, 56),
        BackgroundColor3 = C.card, BorderSizePixel = 0, ZIndex = 21,
    })
    round(f, 10)
    border(f, C.border, 0.4)
    make("UIGradient", f, {
        Rotation = 90,
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, C.card_top),
            ColorSequenceKeypoint.new(1, C.card),
        }),
    })
    local stripe = make("Frame", f, {
        Size = UDim2.fromOffset(4, 44), Position = UDim2.fromOffset(6, 6),
        BackgroundColor3 = accent_color, BorderSizePixel = 0, ZIndex = 24,
    })
    round(stripe, 2)
    return f
end

local function build_menu()
    local WIDTH, HEIGHT = 520, 660
    local gui = make("ScreenGui", player:WaitForChild("PlayerGui"), {
        Name = "CHILE PROJECT", IgnoreGuiInset = true, ResetOnSpawn = false,
        DisplayOrder = 950, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    })
    UI.gui = gui

    local panel = make("Frame", gui, {
        Size = UDim2.fromOffset(WIDTH, HEIGHT), Position = UDim2.fromScale(0.5, 0.5),
        AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = C.panel,
        BorderSizePixel = 0, Active = true, Visible = true, ZIndex = 20,
    })
    round(panel, 16)
    border(panel, C.border, 0.3)
    make("UIGradient", panel, {
        Rotation = 90,
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, C.panel_top),
            ColorSequenceKeypoint.new(1, C.panel),
        }),
    })
    UI.panel = panel

    local shadow = make("ImageLabel", panel, {
        Name = "Shadow",
        Position = UDim2.fromScale(0.5, 0.5),
        AnchorPoint = Vector2.new(0.5, 0.5),
        Size = UDim2.fromOffset(WIDTH + 60, HEIGHT + 60),
        BackgroundTransparency = 1,
        Image = "rbxassetid://6014261993",
        ImageColor3 = Color3.new(0, 0, 0),
        ImageTransparency = 0.45,
        ScaleType = Enum.ScaleType.Slice,
        SliceCenter = Rect.new(49, 49, 450, 450),
        ZIndex = 0,
    })

    local header = make("Frame", panel, {
        Size = UDim2.fromOffset(WIDTH, 46), BackgroundTransparency = 1, Active = true, ZIndex = 22,
    })
    UI.header = header

    local title = make("TextLabel", header, {
        Text = "CHILE PROJECT", Font = Enum.Font.GothamBold, TextSize = 19,
        TextColor3 = Color3.new(1, 1, 1), TextXAlignment = Enum.TextXAlignment.Left,
        BackgroundTransparency = 1, Position = UDim2.fromOffset(18, 0),
        Size = UDim2.fromOffset(260, 46), ZIndex = 23,
    })
    make("UIGradient", title, {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, C.accent),
            ColorSequenceKeypoint.new(1, Color3.new(1, 1, 1)),
        }),
    })

    make_bind(header, "menu", WIDTH - 190, 9, 100)

    local close = make("TextButton", header, {
        Text = "×", AutoButtonColor = false, Font = Enum.Font.GothamMedium, TextSize = 24,
        TextColor3 = C.muted, BackgroundColor3 = C.card, BorderSizePixel = 0,
        Position = UDim2.fromOffset(WIDTH - 46, 10), Size = UDim2.fromOffset(33, 30), ZIndex = 24,
    })
    round(close, 8)
    border(close, C.border, 0.4)
    close.Activated:Connect(function() panel.Visible = false end)

    make("TextLabel", panel, {
        BackgroundTransparency = 1, Text = "FlyV4 Full — AntiFly-aware • ESP • NoClip • AutoEscape",
        Position = UDim2.fromOffset(18, 48), Size = UDim2.fromOffset(460, 18),
        Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = C.muted,
        TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 23,
    })

    local esp_card = card(panel, 76, C.esp_accent)
    make("TextLabel", esp_card, {
        BackgroundTransparency = 1, Text = "ESP — ник, звёзды, статус, Highlight",
        Position = UDim2.fromOffset(18, 0), Size = UDim2.fromOffset(260, 56),
        Font = Enum.Font.GothamMedium, TextSize = 13, TextColor3 = C.text,
        TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 23,
    })
    make_bind(esp_card, "esp", 290, 14)
    make_switch("esp", esp_card, 15, settings.espEnabled, function(v) set_enabled("esp", v) end)

    local car_card = card(panel, 138, C.car_accent)
    make("TextLabel", car_card, {
        BackgroundTransparency = 1, Text = "Fly Car + NoClip (сквозь стены)",
        Position = UDim2.fromOffset(18, 0), Size = UDim2.fromOffset(260, 56),
        Font = Enum.Font.GothamMedium, TextSize = 13, TextColor3 = C.text,
        TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 23,
    })
    make_bind(car_card, "fly_vehicle", 290, 14)
    make_switch("fly_vehicle", car_card, 15, settings.flyVehicleEnabled, function(v) set_enabled("fly_vehicle", v) end)

    local plr_card = card(panel, 200, C.player_accent)
    make("TextLabel", plr_card, {
        BackgroundTransparency = 1, Text = "Fly Player",
        Position = UDim2.fromOffset(18, 0), Size = UDim2.fromOffset(260, 56),
        Font = Enum.Font.GothamMedium, TextSize = 13, TextColor3 = C.text,
        TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 23,
    })
    make_bind(plr_card, "fly_player", 290, 14)
    make_switch("fly_player", plr_card, 15, settings.flyPlayerEnabled, function(v) set_enabled("fly_player", v) end)

    local nc_card = card(panel, 262, C.noclip_accent)
    make("TextLabel", nc_card, {
        BackgroundTransparency = 1, Text = "NoClip — проход сквозь стены (персонаж)",
        Position = UDim2.fromOffset(18, 0), Size = UDim2.fromOffset(260, 56),
        Font = Enum.Font.GothamMedium, TextSize = 13, TextColor3 = C.text,
        TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 23,
    })
    make_bind(nc_card, "noclip", 290, 14)
    make_switch("noclip", nc_card, 15, settings.noclipEnabled, function(v) set_enabled("noclip", v) end)

    local esc_card = card(panel, 324, C.escape_accent)
    make("TextLabel", esc_card, {
        BackgroundTransparency = 1, Text = "Авто-эскейп",
        Position = UDim2.fromOffset(18, 0), Size = UDim2.fromOffset(260, 56),
        Font = Enum.Font.GothamMedium, TextSize = 13, TextColor3 = C.text,
        TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 23,
    })
    make_bind(esc_card, "escape", 290, 14)
    make_switch("escape", esc_card, 15, settings.autoEscapeEnabled, function(v) set_enabled("escape", v) end)

    local speed_card = make("Frame", panel, {
        Position = UDim2.fromOffset(12, 388), Size = UDim2.fromOffset(WIDTH - 24, 144),
        BackgroundColor3 = C.card, BorderSizePixel = 0, ZIndex = 21,
    })
    round(speed_card, 10); border(speed_card, C.border, 0.4)
    make("UIGradient", speed_card, {
        Rotation = 90,
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, C.card_top),
            ColorSequenceKeypoint.new(1, C.card),
        }),
    })

    make("TextLabel", speed_card, {
        BackgroundTransparency = 1, Text = "Скорость техники",
        Position = UDim2.fromOffset(18, 8), Size = UDim2.fromOffset(140, 24),
        Font = Enum.Font.GothamMedium, TextSize = 12, TextColor3 = C.muted,
        TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 23,
    })
    make_slider(speed_card, 8, settings.vehicleSpeed, 20, 200,
        function(v) return tostring(math.floor(v + 0.5)) end,
        function(v) settings.vehicleSpeed = v end)

    make("TextLabel", speed_card, {
        BackgroundTransparency = 1, Text = "Скорость персонажа",
        Position = UDim2.fromOffset(18, 50), Size = UDim2.fromOffset(140, 24),
        Font = Enum.Font.GothamMedium, TextSize = 12, TextColor3 = C.muted,
        TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 23,
    })
    make_slider(speed_card, 50, settings.playerSpeed, 10, 80,
        function(v) return tostring(math.floor(v + 0.5)) end,
        function(v) settings.playerSpeed = v end)

    make("TextLabel", speed_card, {
        BackgroundTransparency = 1, Text = "Вертикальная",
        Position = UDim2.fromOffset(18, 92), Size = UDim2.fromOffset(140, 24),
        Font = Enum.Font.GothamMedium, TextSize = 12, TextColor3 = C.muted,
        TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 23,
    })
    make_slider(speed_card, 92, settings.verticalSpeed, 10, 120,
        function(v) return tostring(math.floor(v + 0.5)) end,
        function(v) settings.verticalSpeed = v end)

    local sep = make("Frame", panel, {
        Position = UDim2.fromOffset(18, HEIGHT - 46), Size = UDim2.fromOffset(WIDTH - 36, 1),
        BackgroundColor3 = C.border, BackgroundTransparency = 0.5, BorderSizePixel = 0, ZIndex = 22,
    })

    make("TextLabel", panel, {
        Name = "CreatorLabel",
        BackgroundTransparency = 1,
        Text = "🔗  Создатель — https://t.me/Gde_Chile",
        Position = UDim2.fromOffset(12, HEIGHT - 38),
        Size = UDim2.fromOffset(WIDTH - 24, 26),
        Font = Enum.Font.GothamMedium, TextSize = 12,
        TextColor3 = Color3.fromRGB(190, 200, 220),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextYAlignment = Enum.TextYAlignment.Center,
        ZIndex = 23,
    })

    local trigger = make("TextButton", gui, {
        Text = "CHILE", Size = UDim2.fromOffset(80, 34),
        Position = UDim2.new(0, 12, 0, 12), BackgroundColor3 = C.accent,
        BorderSizePixel = 0, Font = Enum.Font.GothamBold, TextSize = 13,
        TextColor3 = C.text, AutoButtonColor = false, ZIndex = 30,
    })
    round(trigger, 8)
    border(trigger, C.accent2, 0.3)
    trigger.Activated:Connect(function() panel.Visible = not panel.Visible end)

    header.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            UI.drag = { input = input, start = Vector2.new(input.Position.X, input.Position.Y),
                        center = panel.AbsolutePosition + panel.AbsoluteSize / 2 }
        end
    end)
    connect(UIS.InputChanged, function(input)
        local d = UI.drag
        if d and (input.UserInputType == Enum.UserInputType.MouseMovement or input == d.input) then
            local delta = Vector2.new(input.Position.X, input.Position.Y) - d.start
            local center = d.center + delta
            local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
            local half = panel.AbsoluteSize / 2
            local x = vp.X >= 2 * half.X and math.clamp(center.X, half.X, vp.X - half.X) or vp.X / 2
            local y = vp.Y >= 2 * half.Y and math.clamp(center.Y, half.Y, vp.Y - half.Y) or vp.Y / 2
            panel.Position = UDim2.fromOffset(x, y)
        end
    end)
    connect(UIS.InputEnded, function(input)
        local d = UI.drag
        if d and (input == d.input or input.UserInputType == Enum.UserInputType.MouseButton1) then UI.drag = nil end
    end)
end

-- ══════════════════════════════════════════════════════════════════════════
--  ВВОД
-- ══════════════════════════════════════════════════════════════════════════
connect(UIS.InputBegan, function(input, processed)
    if input.UserInputType == Enum.UserInputType.Keyboard and UI.binding then
        if input.KeyCode == Enum.KeyCode.Escape then
            UI.binding = nil; refresh_bind_buttons(); return
        end
        UI.binds[UI.binding] = input.KeyCode
        toast("Бинд " .. UI.binding .. ": " .. input.KeyCode.Name, true)
        UI.binding = nil
        refresh_bind_buttons()
        return
    end

    if input.KeyCode == Enum.KeyCode.G then
        if processed or not focused or keys[Enum.KeyCode.G] then return end
    end
    if UIS:GetFocusedTextBox() then return end
    if input.KeyCode == autoKey then return end

    if input.KeyCode == UI.binds.menu then
        if UI.panel then UI.panel.Visible = not UI.panel.Visible end
        return
    end

    keys[input.KeyCode] = true

    if input.KeyCode == UI.binds.esp then
        set_enabled("esp", not settings.espEnabled)
    elseif input.KeyCode == UI.binds.fly_vehicle then
        if mode == "vehicle" then set_enabled("fly_vehicle", false) else set_enabled("fly_vehicle", true) end
    elseif input.KeyCode == UI.binds.fly_player then
        if mode == "player" then set_enabled("fly_player", false) else set_enabled("fly_player", true) end
    elseif input.KeyCode == UI.binds.noclip then
        set_enabled("noclip", not settings.noclipEnabled)
    elseif input.KeyCode == UI.binds.escape then
        set_enabled("escape", not settings.autoEscapeEnabled)
    end
end, Enum.ContextActionResult.Pass)

connect(UIS.InputEnded, function(input)
    if input.KeyCode ~= autoKey then keys[input.KeyCode] = nil end
end)
connect(UIS.WindowFocusReleased, function() focused = false; stopFly() end)
connect(UIS.WindowFocused, function() focused = true end)
connect(player.CharacterRemoving, function() stopFly(); table.clear(keys) end)
connect(player.CharacterAdded, function(character)
    if mode == "player" and (not humanoid or humanoid.Parent ~= character) then stopFly() end
    keys[Enum.KeyCode.G] = nil
end)
connect(Players.PlayerRemoving, function(p) removeESP(p) end)

-- ══════════════════════════════════════════════════════════════════════════
--  СТАРТ
-- ══════════════════════════════════════════════════════════════════════════
build_menu()
refresh_bind_buttons()
task.spawn(setupAutoEscape)
task.spawn(function()
    while running do
        task.wait(0.5)
        if running and settings.espEnabled then refreshNameESP() end
    end
end)

shared.ChileFullUnload = function()
    running = false
    stopFly()
    cleanupESPAll()
    noclipDisable()
    for _, c in ipairs(connections) do c:Disconnect() end
    table.clear(connections)
    if UI.gui and UI.gui.Parent then UI.gui:Destroy() end
end

print("[SCRIPT] Loaded: F1 ESP | F Fly Car + NoClip | G Fly Player | N NoClip | F5 AutoEscape | F2 Menu")
