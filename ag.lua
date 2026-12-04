-- language: Luau, file: chest_farm_v3.lua
-- target: Workspace.Chests (Chest1..Chest3)
-- 3 modos: tween (suave) | fake TP (snap+volta) | insta TP (snap+fica)

local Players      = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UIS          = game:GetService("UserInputService")
local LP           = Players.LocalPlayer
local Chests       = workspace:WaitForChild("Chests")

-- ============ ESTADO ============
local running   = false
local speed     = 2.0
local mode      = "tween"      -- "tween" | "faketp" | "instatp"
local currentTween
local visited   = {}
local VISIT_TTL = 30

-- ============ HELPERS ============

local function getHRP()
    local char = LP.Character
    return char and char:FindFirstChild("HumanoidRootPart")
end

local function listChests()
    local out = {}
    for _, obj in ipairs(Chests:GetChildren()) do
        if obj.Name:match("^Chest[123]$") then
            local part = obj:FindFirstChild("Root")
                      or obj:FindFirstChild("Handle")
                      or (obj:IsA("BasePart") and obj)
                      or obj.PrimaryPart
            if part then
                out[#out+1] = {obj = obj, part = part}
            end
        end
    end
    return out
end

local function markVisited(obj) visited[obj] = tick() end

local function pruneVisited()
    local now = tick()
    for obj, t in pairs(visited) do
        if now - t > VISIT_TTL or not obj.Parent then
            visited[obj] = nil
        end
    end
end

local function sortedByDistance(fromPos)
    local all = listChests()
    local fresh = {}
    for _, c in ipairs(all) do
        if not visited[c.obj] then fresh[#fresh+1] = c end
    end
    local pool = (#fresh > 0) and fresh or all
    table.sort(pool, function(a, b)
        return (a.part.Position - fromPos).Magnitude < (b.part.Position - fromPos).Magnitude
    end)
    return pool
end

local function stopTween()
    if currentTween then
        pcall(function() currentTween:Cancel() end)
        currentTween = nil
    end
end

local function collect()
    -- tenta ProximityPrompt próximo primeiro (mais confiável em cópias antigas)
    local hrp = getHRP()
    if hrp then
        for _, child in ipairs(Chests:GetChildren()) do
            local prompt = child:FindFirstChildWhichIsA("ProximityPrompt", true)
            if prompt then
                local base = prompt.Parent
                if base and base:IsA("BasePart") then
                    if (base.Position - hrp.Position).Magnitude < 12 then
                        pcall(function()
                            prompt:InputHoldBegin()
                            task.wait(0.05)
                            prompt:InputHoldEnd()
                        end)
                        return
                    end
                end
            end
        end
    end
    -- fallback: clique virtual
    local VIM = game:GetService("VirtualInputManager")
    VIM:SendMouseButtonEvent(0, 0, 0, true, game, 0)
    task.wait(0.04)
    VIM:SendMouseButtonEvent(0, 0, 0, false, game, 0)
    task.wait(0.08)
end

-- ============ MODOS DE MOVIMENTO ============

local function doTween(targetPart)
    local hrp = getHRP()
    if not hrp then return false end

    stopTween()
    local dist     = (hrp.Position - targetPart.Position).Magnitude
    local duration = math.clamp(dist / speed, 0.12, 10)

    currentTween = TweenService:Create(
        hrp,
        TweenInfo.new(duration, Enum.EasingStyle.Linear),
        {CFrame = CFrame.new(targetPart.Position + Vector3.new(0, 3, 0))}
    )
    currentTween:Play()

    local done = false
    local conn
    conn = currentTween.Completed:Connect(function(s)
        if s == Enum.PlaybackState.Completed then done = true end
        conn:Disconnect()
    end)

    local t0 = tick()
    while not done and running do
        task.wait(0.03)
        if tick() - t0 > duration + 2 then break end
    end

    collect()
    return true
end

local function doFakeTP(targetPart)
    local hrp = getHRP()
    if not hrp then return false end

    local savedCF = hrp.CFrame
    local savedVel = hrp.AssemblyLinearVelocity

    -- snap pra cima do baú
    hrp.CFrame = CFrame.new(targetPart.Position + Vector3.new(0, 3, 0), targetPart.Position)
    hrp.AssemblyLinearVelocity = Vector3.zero

    task.wait(0.12)   -- servidor registra proximidade
    collect()
    task.wait(0.08)

    -- volta pra origem — "fake": ninguém viu você sair
    hrp.CFrame = savedCF
    hrp.AssemblyLinearVelocity = savedVel

    task.wait(0.05)
    return true
end

local function doInstaTP(targetPart)
    local hrp = getHRP()
    if not hrp then return false end

    hrp.CFrame = CFrame.new(targetPart.Position + Vector3.new(0, 3, 0), targetPart.Position)
    hrp.AssemblyLinearVelocity = Vector3.zero

    task.wait(0.12)
    collect()
    task.wait(0.08)
    return true
end

local function travelTo(part)
    if mode == "tween" then
        return doTween(part)
    elseif mode == "faketp" then
        return doFakeTP(part)
    elseif mode == "instatp" then
        return doInstaTP(part)
    end
end

-- ============ LOOP ============

local function runLoop()
    while running do
        local hrp = getHRP()
        if not hrp then task.wait(0.5) continue end

        pruneVisited()
        local pool = sortedByDistance(hrp.Position)
        if #pool == 0 then task.wait(1) continue end

        local target = pool[1]
        print(string.format("[chest] %s  mode=%s  %.0f studs",
            target.obj.Name, mode, (target.part.Position - hrp.Position).Magnitude))

        travelTo(target.part)
        markVisited(target.obj)

        task.wait(0.08)
    end
end

-- ============ UI ============

local gui = Instance.new("ScreenGui")
gui.Name = "ChestFarmV3"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = game:GetService("CoreGui")

local frame = Instance.new("Frame")
frame.Size = UDim2.fromOffset(280, 215)
frame.Position = UDim2.new(0, 20, 0, 20)
frame.BackgroundColor3 = Color3.fromRGB(20, 20, 24)
frame.BorderSizePixel = 0
frame.Parent = gui
Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)

local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(60, 60, 70)
stroke.Thickness = 1
stroke.Parent = frame

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -16, 0, 24)
title.Position = UDim2.fromOffset(8, 6)
title.BackgroundTransparency = 1
title.Text = "Chest Farm — 3 modes"
title.TextColor3 = Color3.fromRGB(230, 230, 240)
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = frame

local btn = Instance.new("TextButton")
btn.Size = UDim2.new(1, -16, 0, 32)
btn.Position = UDim2.fromOffset(8, 34)
btn.BackgroundColor3 = Color3.fromRGB(80, 180, 110)
btn.Text = "Start"
btn.TextColor3 = Color3.new(1, 1, 1)
btn.Font = Enum.Font.GothamBold
btn.TextSize = 14
btn.BorderSizePixel = 0
btn.Parent = frame
Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)

-- ============ SELETOR DE MODO ============

local modeRow = Instance.new("Frame")
modeRow.Size = UDim2.new(1, -16, 0, 26)
modeRow.Position = UDim2.fromOffset(8, 72)
modeRow.BackgroundTransparency = 1
modeRow.Parent = frame

local modeLayout = Instance.new("UIListLayout")
modeLayout.FillDirection = Enum.FillDirection.Horizontal
modeLayout.Padding = UDim.new(0, 4)
modeLayout.Parent = modeRow

local modeButtons = {}
local modeOrder  = {"tween", "faketp", "instatp"}
local modeLabels = {tween = "Tween", faketp = "Fake TP", instatp = "Insta TP"}

local COL_ACTIVE   = Color3.fromRGB(80, 130, 200)
local COL_INACTIVE = Color3.fromRGB(50, 50, 60)

for _, key in ipairs(modeOrder) do
    local b = Instance.new("TextButton")
    b.Size = UDim2.fromOffset(82, 24)
    b.BackgroundColor3 = (key == mode) and COL_ACTIVE or COL_INACTIVE
    b.Text = modeLabels[key]
    b.TextColor3 = Color3.new(1, 1, 1)
    b.Font = Enum.Font.GothamBold
    b.TextSize = 11
    b.BorderSizePixel = 0
    b.Parent = modeRow
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 5)
    modeButtons[key] = b

    b.MouseButton1Click:Connect(function()
        mode = key
        for k, bb in pairs(modeButtons) do
            bb.BackgroundColor3 = (k == key) and COL_ACTIVE or COL_INACTIVE
        end
    end)
end

-- ============ SLIDER DE VELOCIDADE ============

local speedLabel = Instance.new("TextLabel")
speedLabel.Size = UDim2.new(1, -16, 0, 18)
speedLabel.Position = UDim2.fromOffset(8, 104)
speedLabel.BackgroundTransparency = 1
speedLabel.Text = string.format("Velocidade (tween): %.1f", speed)
speedLabel.TextColor3 = Color3.fromRGB(200, 200, 210)
speedLabel.Font = Enum.Font.Gotham
speedLabel.TextSize = 12
speedLabel.TextXAlignment = Enum.TextXAlignment.Left
speedLabel.Parent = frame

local sliderBg = Instance.new("Frame")
sliderBg.Size = UDim2.new(1, -16, 0, 6)
sliderBg.Position = UDim2.fromOffset(8, 128)
sliderBg.BackgroundColor3 = Color3.fromRGB(50, 50, 60)
sliderBg.BorderSizePixel = 0
sliderBg.Parent = frame
Instance.new("UICorner", sliderBg).CornerRadius = UDim.new(1, 0)

local sliderFill = Instance.new("Frame")
sliderFill.Size = UDim2.new(0.2, 0, 1, 0)
sliderFill.BackgroundColor3 = Color3.fromRGB(255, 120, 80)
sliderFill.BorderSizePixel = 0
sliderFill.Parent = sliderBg
Instance.new("UICorner", sliderFill).CornerRadius = UDim.new(1, 0)

local knob = Instance.new("Frame")
knob.Size = UDim2.fromOffset(14, 14)
knob.AnchorPoint = Vector2.new(0.5, 0.5)
knob.Position = UDim2.new(0.2, 0, 0.5, 0)
knob.BackgroundColor3 = Color3.fromRGB(240, 240, 250)
knob.BorderSizePixel = 0
knob.Parent = sliderBg
Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

local status = Instance.new("TextLabel")
status.Size = UDim2.new(1, -16, 0, 60)
status.Position = UDim2.fromOffset(8, 146)
status.BackgroundTransparency = 1
status.Text = "idle"
status.TextColor3 = Color3.fromRGB(160, 160, 175)
status.Font = Enum.Font.Gotham
status.TextSize = 11
status.TextXAlignment = Enum.TextXAlignment.Left
status.TextYAlignment = Enum.TextYAlignment.Top
status.TextWrapped = true
status.Parent = frame

-- slider logic
local SPEED_MIN, SPEED_MAX = 0.5, 8.0
local dragging = false

local function updateSliderFromX(mouseX)
    local abs = sliderBg.AbsolutePosition.X
    local w   = sliderBg.AbsoluteSize.X
    local t   = math.clamp((mouseX - abs) / w, 0, 1)
    speed = SPEED_MIN + t * (SPEED_MAX - SPEED_MIN)
    sliderFill.Size = UDim2.new(t, 0, 1, 0)
    knob.Position   = UDim2.new(t, 0, 0.5, 0)
    speedLabel.Text = string.format("Velocidade (tween): %.1f", speed)
end

knob.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
    end
end)

sliderBg.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = true
        updateSliderFromX(input.Position.X)
    end
end)

UIS.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
                  or input.UserInputType == Enum.UserInputType.Touch) then
        updateSliderFromX(input.Position.X)
    end
end)

UIS.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.Touch then
        dragging = false
    end
end)

-- ============ TOGGLE ============

btn.MouseButton1Click:Connect(function()
    running = not running
    if running then
        btn.Text = "Stop"
        btn.BackgroundColor3 = Color3.fromRGB(180, 80, 80)
        status.Text = "coletando…"
        task.spawn(runLoop)
    else
        stopTween()
        btn.Text = "Start"
        btn.BackgroundColor3 = Color3.fromRGB(80, 180, 110)
        status.Text = "idle"
    end
end)

-- status ao vivo
task.spawn(function()
    while gui.Parent do
        if running then
            local hrp = getHRP()
            if hrp then
                local pool = sortedByDistance(hrp.Position)
                if #pool > 0 then
                    local d = (pool[1].part.Position - hrp.Position).Magnitude
                    status.Text = string.format(
                        "modo: %s\npróximo: %s (%.0f studs)\nfila: %d",
                        mode, pool[1].obj.Name, d, #pool)
                end
            end
        end
        task.wait(0.5)
    end
end)

local n = #listChests()
print(string.format("[chest] %d baús — modos: tween | faketp | instatp", n))
