-- language: Luau, file: chest_tween.lua
-- target: cópia antiga de Blox Fruits com Workspace.Chests (Chest1..Chest3)
-- coleta baús via tween suave, velocidade ajustável em UI

local Players    = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local LP         = Players.LocalPlayer
local Chests     = workspace:WaitForChild("Chests")

-- ============ ESTADO ============
local running   = false
local speed     = 2.0       -- studs por segundo (velocidade base do tween)
local currentTween
local visited   = {}

-- ============ HELPERS ============

local function getHRP()
    local char = LP.Character
    return char and char:FindFirstChild("HumanoidRootPart")
end

-- filtra só Chest1 / Chest2 / Chest3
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
    table.sort(out, function(a, b) return a.obj.Name < b.obj.Name end)
    return out
end

local function stopTween()
    if currentTween then
        pcall(function() currentTween:Cancel() end)
        currentTween = nil
    end
end

-- tween do HRP até a posição alvo, com duração baseada em distância/velocidade
local function tweenTo(targetCFrame)
    local hrp = getHRP()
    if not hrp then return false end

    stopTween()

    local dist = (hrp.Position - targetCFrame.Position).Magnitude
    local duration = math.clamp(dist / speed, 0.15, 8)

    local info = TweenInfo.new(
        duration,
        Enum.EasingStyle.Linear,
        Enum.EasingDirection.Out
    )

    -- ancora um pouco acima do baú para não travar no hitbox
    local goal = targetCFrame + Vector3.new(0, 3, 0)

    currentTween = TweenService:Create(hrp, info, {CFrame = goal})
    currentTween:Play()

    local finished = false
    currentTween.Completed:Connect(function(state)
        if state == Enum.PlaybackState.Completed then
            finished = true
        end
    end)

    -- espera o tween ou aborta se parar
    local t0 = tick()
    while not finished and running do
        task.wait(0.05)
        if tick() - t0 > duration + 2 then break end
    end

    return true
end

-- toca no baú para coletar (clique virtual)
local function collect()
    local VIM = game:GetService("VirtualInputManager")
    VIM:SendMouseButtonEvent(0, 0, 0, true, game, 0)
    task.wait(0.05)
    VIM:SendMouseButtonEvent(0, 0, 0, false, game, 0)
    task.wait(0.1)
end

-- ============ LOOP ============

local function runLoop()
    while running do
        local chests = listChests()
        if #chests == 0 then
            task.wait(1)
            continue
        end

        for _, c in ipairs(chests) do
            if not running then break end
            tweenTo(c.part.CFrame)
            collect()
            task.wait(0.2)
        end

        -- pequena pausa entre ciclos para não spammar
        task.wait(0.5)
    end
end

-- ============ UI ============

local gui = Instance.new("ScreenGui")
gui.Name = "ChestTween"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = game:GetService("CoreGui")

local frame = Instance.new("Frame")
frame.Size = UDim2.fromOffset(240, 150)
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
title.Text = "Chest Tween"
title.TextColor3 = Color3.fromRGB(230, 230, 240)
title.Font = Enum.Font.GothamBold
title.TextSize = 14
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

local speedLabel = Instance.new("TextLabel")
speedLabel.Size = UDim2.new(1, -16, 0, 18)
speedLabel.Position = UDim2.fromOffset(8, 72)
speedLabel.BackgroundTransparency = 1
speedLabel.Text = string.format("Velocidade: %.1f", speed)
speedLabel.TextColor3 = Color3.fromRGB(200, 200, 210)
speedLabel.Font = Enum.Font.Gotham
speedLabel.TextSize = 12
speedLabel.TextXAlignment = Enum.TextXAlignment.Left
speedLabel.Parent = frame

local sliderBg = Instance.new("Frame")
sliderBg.Size = UDim2.new(1, -16, 0, 6)
sliderBg.Position = UDim2.fromOffset(8, 96)
sliderBg.BackgroundColor3 = Color3.fromRGB(50, 50, 60)
sliderBg.BorderSizePixel = 0
sliderBg.Parent = frame
Instance.new("UICorner", sliderBg).CornerRadius = UDim.new(1, 0)

local sliderFill = Instance.new("Frame")
sliderFill.Size = UDim2.new(0.2, 0, 1, 0)   -- speed 2.0 em range 0.5..8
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
status.Size = UDim2.new(1, -16, 0, 18)
status.Position = UDim2.fromOffset(8, 116)
status.BackgroundTransparency = 1
status.Text = "idle"
status.TextColor3 = Color3.fromRGB(160, 160, 175)
status.Font = Enum.Font.Gotham
status.TextSize = 11
status.TextXAlignment = Enum.TextXAlignment.Left
status.Parent = frame

-- ============ SLIDER ============

local SPEED_MIN, SPEED_MAX = 0.5, 8.0
local dragging = false

local function updateSliderFromX(mouseX)
    local abs = sliderBg.AbsolutePosition.X
    local w   = sliderBg.AbsoluteSize.X
    local t   = math.clamp((mouseX - abs) / w, 0, 1)
    speed = SPEED_MIN + t * (SPEED_MAX - SPEED_MIN)
    sliderFill.Size = UDim2.new(t, 0, 1, 0)
    knob.Position   = UDim2.new(t, 0, 0.5, 0)
    speedLabel.Text = string.format("Velocidade: %.1f", speed)
end

local UIS = game:GetService("UserInputService")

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

-- log inicial: quantos baús encontrados
local n = #listChests()
print(string.format("[chest] %d baús (Chest1..Chest3) encontrados em Workspace.Chests", n))
