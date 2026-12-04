-- language: Luau, file: chest_tween_v2.lua
-- target: cópia antiga de Blox Fruits com Workspace.Chests (Chest1..Chest3)
-- coleta nearest-first: baús próximos primeiro, longes depois; velocidade ajustável

local Players      = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UIS          = game:GetService("UserInputService")
local LP           = Players.LocalPlayer
local Chests       = workspace:WaitForChild("Chests")

-- ============ ESTADO ============
local running    = false
local speed      = 2.0
local currentTween
local visited    = {}       -- [obj] = tick() da última coleta
local VISIT_TTL  = 30       -- segundos antes de considerar o baú de novo

-- ============ HELPERS ============

local function getHRP()
    local char = LP.Character
    return char and char:FindFirstChild("HumanoidRootPart")
end

-- filtra só Chest1..Chest3, retorna {obj, part}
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

-- marca visitado e limpa expirados
local function markVisited(obj)
    visited[obj] = tick()
end

local function pruneVisited()
    local now = tick()
    for obj, t in pairs(visited) do
        if now - t > VISIT_TTL then
            visited[obj] = nil
        end
        -- se o baú sumiu do Workspace, remove da tabela
        if not obj.Parent then
            visited[obj] = nil
        end
    end
end

-- retorna baús não visitados, ordenados por distância ao HRP
-- se todos foram visitados, retorna todos (fallback após TTL)
local function sortedByDistance(fromPos)
    local all = listChests()
    local fresh = {}
    for _, c in ipairs(all) do
        if not visited[c.obj] then
            fresh[#fresh+1] = c
        end
    end
    local pool = (#fresh > 0) and fresh or all

    table.sort(pool, function(a, b)
        local da = (a.part.Position - fromPos).Magnitude
        local db = (b.part.Position - fromPos).Magnitude
        return da < db
    end)
    return pool
end

local function stopTween()
    if currentTween then
        pcall(function() currentTween:Cancel() end)
        currentTween = nil
    end
end

local function tweenTo(targetCFrame)
    local hrp = getHRP()
    if not hrp then return false end

    stopTween()

    local dist     = (hrp.Position - targetCFrame.Position).Magnitude
    local duration = math.clamp(dist / speed, 0.12, 10)
    local goal     = targetCFrame + Vector3.new(0, 3, 0)

    currentTween = TweenService:Create(
        hrp,
        TweenInfo.new(duration, Enum.EasingStyle.Linear),
        {CFrame = goal}
    )
    currentTween:Play()

    local done = false
    local conn
    conn = currentTween.Completed:Connect(function(state)
        if state == Enum.PlaybackState.Completed then done = true end
        conn:Disconnect()
    end)

    local t0 = tick()
    while not done and running do
        task.wait(0.03)
        if tick() - t0 > duration + 2 then break end
    end

    return true
end

local function collect()
    local VIM = game:GetService("VirtualInputManager")
    VIM:SendMouseButtonEvent(0, 0, 0, true, game, 0)
    task.wait(0.04)
    VIM:SendMouseButtonEvent(0, 0, 0, false, game, 0)
    task.wait(0.08)
end

-- ============ LOOP ============

local function runLoop()
    while running do
        local hrp = getHRP()
        if not hrp then task.wait(0.5) continue end

        pruneVisited()

        -- re-ordena a cada iteração: sempre o mais próximo do ponto ATUAL
        local pool = sortedByDistance(hrp.Position)
        if #pool == 0 then
            task.wait(1)
            continue
        end

        local target = pool[1]
        local dist   = (target.part.Position - hrp.Position).Magnitude

        -- log discreto no console: qual baú, quão longe
        print(string.format("[chest] %s  %.0f studs  (%d na fila)",
            target.obj.Name, dist, #pool))

        tweenTo(target.part.CFrame)
        collect()
        markVisited(target.obj)

        task.wait(0.1)
    end
end

-- ============ UI ============

local gui = Instance.new("ScreenGui")
gui.Name = "ChestTweenV2"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = game:GetService("CoreGui")

local frame = Instance.new("Frame")
frame.Size = UDim2.fromOffset(260, 170)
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
title.Text = "Chest Tween — nearest first"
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
status.Size = UDim2.new(1, -16, 0, 32)
status.Position = UDim2.fromOffset(8, 116)
status.BackgroundTransparency = 1
status.Text = "idle"
status.TextColor3 = Color3.fromRGB(160, 160, 175)
status.Font = Enum.Font.Gotham
status.TextSize = 11
status.TextXAlignment = Enum.TextXAlignment.Left
status.TextYAlignment = Enum.TextYAlignment.Top
status.TextWrapped = true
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
        status.Text = "coletando (near→far)…"
        task.spawn(runLoop)
    else
        stopTween()
        btn.Text = "Start"
        btn.BackgroundColor3 = Color3.fromRGB(80, 180, 110)
        status.Text = "idle"
    end
end)

-- status ao vivo: quantos baús na fila e qual é o próximo
task.spawn(function()
    while gui.Parent do
        if running then
            local hrp = getHRP()
            if hrp then
                local pool = sortedByDistance(hrp.Position)
                if #pool > 0 then
                    local d = (pool[1].part.Position - hrp.Position).Magnitude
                    status.Text = string.format("próximo: %s  (%.0f studs)\nfila: %d baús",
                        pool[1].obj.Name, d, #pool)
                end
            end
        end
        task.wait(0.5)
    end
end)

-- log inicial
local n = #listChests()
print(string.format("[chest] %d baús encontrados — nearest-first ativo", n))
