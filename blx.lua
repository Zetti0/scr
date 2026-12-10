-- [[ ANON HUB - Pro ]] --
-- Combate Avançado (Cooldown Reset + NoCooldown + MaxMastery) + Auto Farm
-- Hospede no GitHub e use via loadstring

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local LocalPlayer = Players.LocalPlayer
local Enemies = workspace:WaitForChild("Enemies")
local combo = 1

-- Configurações Iniciais (Padrão)
getgenv().Config = {
    AF_Enabled = false,
    AA_Enabled = false,
    FarmDist = 3,
    MobName = "Desert Bandit",
    SelectedTool = "Combat",
    HitsPerCycle = 2,
    SafetyDelay = 0.02,
    NoCooldown = false,
    MaxMastery = false
}

-- Sistema de Salvar/Carregar (JSON)
local CONFIG_FILE = "anon_hub_config.json"
local function SaveConfig()
    if writefile then
        pcall(function() writefile(CONFIG_FILE, HttpService:JSONEncode(getgenv().Config)) end)
    end
end

local function LoadConfig()
    if isfile and isfile(CONFIG_FILE) then
        pcall(function()
            local data = HttpService:JSONDecode(readfile(CONFIG_FILE))
            for k, v in pairs(data) do getgenv().Config[k] = v end
        end)
    end
end
LoadConfig()

-- Funções de Utilidade
local function GetToolsList()
    local list = {}
    local backpack = LocalPlayer:FindFirstChild("Backpack")
    local char = LocalPlayer.Character
    for _, container in pairs({backpack, char}) do
        if container then
            for _, v in pairs(container:GetChildren()) do
                if v:IsA("Tool") and not table.find(list, v.Name) then 
                    table.insert(list, v.Name) 
                end
            end
        end
    end
    if #list == 0 then table.insert(list, "Combat") end
    return list
end

local function GetSelectedTool()
    local backpack = LocalPlayer:FindFirstChild("Backpack")
    local char = LocalPlayer.Character
    local name = getgenv().Config.SelectedTool
    for _, container in pairs({char, backpack}) do
        if container then
            for _, v in pairs(container:GetChildren()) do
                if v:IsA("Tool") and v.Name:find(name, 1, true) then return v end
            end
        end
    end
    return nil
end

-- Lógica de Ataque com Reset de Cooldown
local function AttackWithReset()
    local tool = GetSelectedTool()
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    
    if not hum or not tool then return end
    local remote = tool:FindFirstChild("Remote")
    if not remote or not remote:IsA("RemoteEvent") then return end

    for i = 1, getgenv().Config.HitsPerCycle do
        if tool.Parent ~= char then hum:EquipTool(tool) end
        
        -- Hit
        remote:FireServer(combo)
        combo = combo % 4 + 1

        -- Truque de Cooldown
        hum:UnequipTools()
        
        if getgenv().Config.SafetyDelay > 0 then
            task.wait(getgenv().Config.SafetyDelay)
        else
            RunService.Heartbeat:Wait()
        end
        hum:EquipTool(tool)
    end
    combo = 1
end

-- ==========================================
-- FUNÇÕES DE REMOÇÃO DE COOLDOWN E MAESTRIA
-- ==========================================
local originalMastery = setmetatable({}, { __mode = "k" })

local function ClearCooldowns()
    local containers = {LocalPlayer.Character, LocalPlayer:FindFirstChild("Backpack")}
    for _, container in pairs(containers) do
        if container then
            for _, tool in pairs(container:GetChildren()) do
                if tool:IsA("Tool") then
                    for name in pairs(tool:GetAttributes()) do
                        if string.sub(name, 1, 9) == "Cooldown_" then
                            tool:SetAttribute(name, nil)
                        end
                    end
                end
            end
        end
    end
end

local function MaxMastery()
    local containers = {LocalPlayer.Character, LocalPlayer:FindFirstChild("Backpack")}
    for _, container in pairs(containers) do
        if container then
            for _, tool in pairs(container:GetChildren()) do
                if tool:IsA("Tool") then
                    local m = tool:FindFirstChild("Mastery")
                    if m and (m:IsA("NumberValue") or m:IsA("IntValue")) then
                        if originalMastery[tool] == nil then originalMastery[tool] = m.Value end
                        if m.Value ~= 600 then m.Value = 600 end
                    end
                end
            end
        end
    end
end

local function RestoreMastery()
    for tool, original in pairs(originalMastery) do
        local m = tool:FindFirstChild("Mastery")
        if m then m.Value = original end
    end
    table.clear(originalMastery)
end

-- Lógica de Farm
local function GetNearestMob()
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then return nil end
    
    local closest, minDist = nil, math.huge
    for _, mob in ipairs(Enemies:GetChildren()) do
        if mob.Name:find(getgenv().Config.MobName, 1, true) then
            local hum = mob:FindFirstChildOfClass("Humanoid")
            local root = mob:FindFirstChild("HumanoidRootPart")
            if hum and hum.Health > 0 and root then
                local dist = (root.Position - hrp.Position).Magnitude
                if dist < minDist then 
                    closest, minDist = mob, dist 
                end
            end
        end
    end
    return closest
end

-- Loop Principal
task.spawn(function()
    local lastCooldownClear = 0
    while true do
        local char = LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        
        -- Aplica Maestria / Cooldown
        if getgenv().Config.NoCooldown and os.clock() - lastCooldownClear > 0.5 then
            ClearCooldowns()
            lastCooldownClear = os.clock()
        end
        if getgenv().Config.MaxMastery then
            MaxMastery()
        end

        if getgenv().Config.AF_Enabled and hrp then
            local mob = GetNearestMob()
            if mob then
                local mobRoot = mob:FindFirstChild("HumanoidRootPart")
                if mobRoot then
                    hrp.CFrame = mobRoot.CFrame * CFrame.new(0, getgenv().Config.FarmDist, 0)
                    hrp.AssemblyLinearVelocity = Vector3.zero
                    if not getgenv().Config.AA_Enabled then AttackWithReset() end
                end
            end
        elseif getgenv().Config.AA_Enabled then
            AttackWithReset()
        end
        task.wait(0.05)
    end
end)

-- ==========================================
-- INTERFACE (KAVO UI)
-- ==========================================
local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/xHeptc/Kavo-UI-Library/main/source.lua"))()
local Window = Library.CreateLib("ANON HUB - Pro", "DarkTheme")

-- Aba Farm
local FarmTab = Window:NewTab("Farm")
local FarmSection = FarmTab:NewSection("Auto Farm")

FarmSection:NewToggle("Ativar Auto Farm", "Farm automático", function(state)
    getgenv().Config.AF_Enabled = state
    SaveConfig()
end)

FarmSection:NewSlider("Altura do TP", "Studs acima do mob", 10, 1, function(v)
    getgenv().Config.FarmDist = v
    SaveConfig()
end)

FarmSection:NewTextBox("Nome do Mob", "Ex: Desert Bandit", function(txt)
    getgenv().Config.MobName = txt
    SaveConfig()
end)

-- Aba Combate
local CombatTab = Window:NewTab("Combate")
local CombatSection = CombatTab:NewSection("Combate e Ataque")

local ToolDropdown = CombatSection:NewDropdown("Selecionar Tool", "Escolha a arma", GetToolsList(), function(current)
    getgenv().Config.SelectedTool = current
    SaveConfig()
end)

CombatSection:NewButton("Atualizar Lista de Tools", "Puxa as tools da mochila", function()
    ToolDropdown:Refresh(GetToolsList())
end)

CombatSection:NewSlider("Hits por Ciclo", "Quantos hits com reset", 10, 1, function(v)
    getgenv().Config.HitsPerCycle = v
    SaveConfig()
end)

CombatSection:NewSlider("Delay de Segurança", "0 = Automático (1 Frame)", 0.1, 0, function(v)
    getgenv().Config.SafetyDelay = tonumber(string.format("%.2f", v))
    SaveConfig()
end)

CombatSection:NewToggle("Ativar Ataque Automático", "M1 spam com cooldown reset", function(state)
    getgenv().Config.AA_Enabled = state
    SaveConfig()
end)

CombatSection:NewToggle("Remover Cooldown", "Limpa os atributos Cooldown_ (Skills)", function(state)
    getgenv().Config.NoCooldown = state
    if not state then
        -- Se quiser restaurar os cooldowns originais, o servidor vai reaplicar naturalmente ao usar.
    end
    SaveConfig()
end)

CombatSection:NewToggle("Maestria Máxima", "Força 600 de maestria em todas as tools", function(state)
    getgenv().Config.MaxMastery = state
    if not state then
        RestoreMastery() -- Restaura os valores originais se desligar
    end
    SaveConfig()
end)

-- Aba de Configurações
local ConfigTab = Window:NewTab("Configurações")
local ConfigSection = ConfigTab:NewSection("Sistema")

ConfigSection:NewButton("Salvar Configurações", "Salva no seu executor", function()
    SaveConfig()
    print("Configurações salvas com sucesso!")
end)

ConfigSection:NewButton("Resetar Configurações", "Volta ao padrão", function()
    if delfile then
        pcall(function() delfile(CONFIG_FILE) end)
        print("Configurações resetadas! Reexecute o script.")
    end
end)

print("[ANON HUB] Script carregado com sucesso!")
