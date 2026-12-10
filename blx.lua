-- [[ ANON HUB - Pro ]] --
-- Integração total: Auto Quest, Combate, Chest, Auto Stats e Hacks
-- Hospede no GitHub e use via loadstring

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local LocalPlayer = Players.LocalPlayer
local Enemies = workspace:WaitForChild("Enemies")
local combo = 1

-- Tenta carregar o módulo de quests do jogo
local QuestsData = nil
pcall(function()
    QuestsData = require(RS:WaitForChild("Modules"):WaitForChild("Quests"))
end)

local Remotes = RS:WaitForChild("Remotes")
local QuestRequest = Remotes:FindFirstChild("QuestRequest")
local QuestEvent = Remotes:FindFirstChild("QuestEvent")

-- Configurações Iniciais
getgenv().Config = {
    AF_Enabled = false,
    AA_Enabled = false,
    AutoQuest = false,
    IgnoreBoss = false,
    ManualMob = "Desert Bandit",
    SelectedTool = "Combat",
    HitsPerCycle = 2,
    SafetyDelay = 0.02,
    NoCooldown = false,
    MaxMastery = false,
    AutoChest = false,
    AutoStats = false,
    Stats = { Melee = true, Defense = true, Sword = false, Gun = false, ["Blox Fruit"] = false }
}

local CONFIG_FILE = "anon_hub_config.json"
local function SaveConfig()
    if writefile then pcall(function() writefile(CONFIG_FILE, HttpService:JSONEncode(getgenv().Config)) end) end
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

local currentQuestKey, startedQuestKey = nil, nil
local currentEnemyName = nil
local lastQuestTry = 0

if QuestEvent then
    QuestEvent.OnClientEvent:Connect(function(action, data)
        if action == "Complete" or action == "Abandon" then
            startedQuestKey = nil
            currentQuestKey = nil
        end
    end)
end

local function GetToolsList()
    local list = {}
    local backpack = LocalPlayer:FindFirstChild("Backpack")
    local char = LocalPlayer.Character
    for _, container in pairs({backpack, char}) do
        if container then
            for _, v in pairs(container:GetChildren()) do
                if v:IsA("Tool") and not table.find(list, v.Name) then table.insert(list, v.Name) end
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

local function GetValue(name, default)
    local v = LocalPlayer:FindFirstChild(name)
    return v and v.Value or default
end

-- ==========================================
-- LÓGICA DE QUESTS E MOVIMENTAÇÃO
-- ==========================================
local function GetBestQuest()
    if not QuestsData then return nil end
    local level = GetValue("Level", 1)
    local best = nil
    local maxLevel = game.PlaceId == 75616037906915 and 675 or math.huge
    for group, quests in pairs(QuestsData) do
        if type(quests) == "table" and group ~= "BartiloQuest" then
            for index, quest in ipairs(quests) do
                if quest.LevelReq and quest.Task and quest.LevelReq <= maxLevel then
                    if level >= quest.LevelReq then
                        local enemy, count = next(quest.Task)
                        if not (getgenv().Config.IgnoreBoss and count == 1) then
                            if not best or quest.LevelReq > best.LevelReq then
                                best = {Group = group, Index = index, Enemy = enemy, LevelReq = quest.LevelReq}
                            end
                        end
                    end
                end
            end
        end
    end
    return best
end

local function StartQuest(quest)
    if not quest or not QuestRequest then return end
    local key = quest.Group .. ":" .. quest.Index
    if key == currentQuestKey then return end
    if startedQuestKey == key or os.clock() - lastQuestTry < 2 then return end
    lastQuestTry = os.clock()
    currentQuestKey = key
    currentEnemyName = quest.Enemy
    task.spawn(function()
        local ok, result = pcall(QuestRequest.InvokeServer, QuestRequest, "StartQuest", {Table = quest.Group, Number = quest.Index})
        if ok and result == "Accepted" then startedQuestKey = key end
    end)
end

-- Pega a posição de spawn do mob no mapa
local function GetSpawnPosition(name)
    local origin = workspace:FindFirstChild("_WorldOrigin")
    local spawns = origin and origin:FindFirstChild("EnemySpawns")
    if not spawns then return nil end
    local fallback
    for _, obj in ipairs(spawns:GetDescendants()) do
        if obj:IsA("BasePart") or obj:IsA("Attachment") then
            local pos = obj:IsA("Attachment") and obj.WorldPosition or obj.Position
            if obj.Name == name then return pos end
            if string.find(string.lower(obj.Name), string.lower(name), 1, true) then fallback = pos end
        end
    end
    return fallback
end

-- ==========================================
-- LÓGICA DE AUTO STATS
-- ==========================================
local STATS_LIST = {"Melee", "Defense", "Sword", "Gun", "Blox Fruit"}
local function AutoAllocateStats()
    local points = GetValue("AvailablePoints", 0)
    if points <= 0 then return end
    local level = GetValue("Level", 1)
    local maxStat = math.max(750, level)
    local selected = {}
    for _, name in ipairs(STATS_LIST) do
        if getgenv().Config.Stats[name] and GetValue(name, 1) < maxStat then table.insert(selected, name) end
    end
    if #selected == 0 then return end
    local remote = Remotes:FindFirstChild("RequestAddStat")
    if not remote then return end
    local share = math.floor(points / #selected)
    local extra = points % #selected
    for i, name in ipairs(selected) do
        local amount = share + (i <= extra and 1 or 0)
        if amount > 0 then remote:FireServer(name, amount) end
    end
end

-- ==========================================
-- LÓGICA DE COMBATE
-- ==========================================
local originalMastery = setmetatable({}, { __mode = "k" })

local function AttackWithReset()
    local tool = GetSelectedTool()
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hum or not tool then return end
    local remote = tool:FindFirstChild("Remote")
    if not remote or not remote:IsA("RemoteEvent") then return end
    for i = 1, getgenv().Config.HitsPerCycle do
        if tool.Parent ~= char then hum:EquipTool(tool) end
        remote:FireServer(combo)
        combo = combo % 4 + 1
        hum:UnequipTools()
        if getgenv().Config.SafetyDelay > 0 then task.wait(getgenv().Config.SafetyDelay) else RunService.Heartbeat:Wait() end
        hum:EquipTool(tool)
    end
    combo = 1
end

local function ClearCooldowns()
    for _, container in pairs({LocalPlayer.Character, LocalPlayer:FindFirstChild("Backpack")}) do
        if container then
            for _, tool in pairs(container:GetChildren()) do
                if tool:IsA("Tool") then
                    for name in pairs(tool:GetAttributes()) do
                        if string.sub(name, 1, 9) == "Cooldown_" then tool:SetAttribute(name, nil) end
                    end
                end
            end
        end
    end
end

local function MaxMastery()
    for _, container in pairs({LocalPlayer.Character, LocalPlayer:FindFirstChild("Backpack")}) do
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

-- ==========================================
-- LÓGICA DE AUTO CHEST (TOUCH)
-- ==========================================
local function CollectChests()
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then return end
    local chestsFolder = workspace:FindFirstChild("Chests")
    if not chestsFolder then return end
    for _, chest in ipairs(chestsFolder:GetChildren()) do
        local touchPart = chest
        if not touchPart:FindFirstChildWhichIsA("TouchTransmitter") then
            for _, v in ipairs(chest:GetDescendants()) do
                if v:IsA("BasePart") and v:FindFirstChildWhichIsA("TouchTransmitter") then touchPart = v break end
            end
        end
        if touchPart and touchPart:IsA("BasePart") and touchPart:FindFirstChildWhichIsA("TouchTransmitter") then
            pcall(function()
                firetouchinterest(hrp, touchPart, 0)
                task.wait(0.01)
                firetouchinterest(hrp, touchPart, 1)
            end)
        end
    end
end

-- ==========================================
-- LOOP PRINCIPAL
-- ==========================================
local function GetNearestMob(mobName)
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then return nil end
    local closest, minDist = nil, math.huge
    for _, mob in ipairs(Enemies:GetChildren()) do
        if mob.Name:find(mobName, 1, true) then
            local hum = mob:FindFirstChildOfClass("Humanoid")
            local root = mob:FindFirstChild("HumanoidRootPart")
            if hum and hum.Health > 0 and root then
                local dist = (root.Position - hrp.Position).Magnitude
                if dist < minDist then closest, minDist = mob, dist end
            end
        end
    end
    return closest
end

task.spawn(function()
    local lastCooldownClear = 0
    local lastChestCheck = 0
    local lastStatsCheck = 0
    
    while true do
        local char = LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        
        if getgenv().Config.NoCooldown and os.clock() - lastCooldownClear > 0.5 then
            ClearCooldowns(); lastCooldownClear = os.clock()
        end
        if getgenv().Config.MaxMastery then MaxMastery() end

        if getgenv().Config.AutoStats and os.clock() - lastStatsCheck > 2 then
            AutoAllocateStats(); lastStatsCheck = os.clock()
        end

        if getgenv().Config.AutoChest and os.clock() - lastChestCheck > 1 then
            CollectChests(); lastChestCheck = os.clock()
        end

        if getgenv().Config.AF_Enabled and hrp then
            local targetMobName = getgenv().Config.ManualMob
            if getgenv().Config.AutoQuest and QuestsData then
                local quest = GetBestQuest()
                if quest then
                    StartQuest(quest)
                    targetMobName = quest.Enemy
                end
            end

            local mob = GetNearestMob(targetMobName)
            if mob then
                local mobRoot = mob:FindFirstChild("HumanoidRootPart")
                if mobRoot then
                    hrp.CFrame = mobRoot.CFrame * CFrame.new(0, 3, 0)
                    hrp.AssemblyLinearVelocity = Vector3.zero
                    if not getgenv().Config.AA_Enabled then AttackWithReset() end
                end
            else
                -- Se não achar o mob, vai para a posição de spawn dele!
                local spawnPos = GetSpawnPosition(targetMobName)
                if spawnPos then
                    hrp.CFrame = CFrame.new(spawnPos) + Vector3.new(0, 10, 0)
                    hrp.AssemblyLinearVelocity = Vector3.zero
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

local FarmTab = Window:NewTab("Farm")
local FarmSection = FarmTab:NewSection("Auto Farm")
FarmSection:NewToggle("Ativar Auto Farm", "Farm automático", function(state) getgenv().Config.AF_Enabled = state; SaveConfig() end)
FarmSection:NewToggle("Auto Quest (Inteligente)", "Pega a melhor quest para o seu nível", function(state) getgenv().Config.AutoQuest = state; SaveConfig() end)
FarmSection:NewToggle("Ignorar Boss Quests", "Pula as quests de boss (1 kill)", function(state) getgenv().Config.IgnoreBoss = state; SaveConfig() end)
FarmSection:NewTextBox("Nome do Mob (Manual)", "Fallback se Auto Quest estiver desligado", function(txt) getgenv().Config.ManualMob = txt; SaveConfig() end)

local ChestSection = FarmTab:NewSection("Auto Chest (Distância)")
ChestSection:NewToggle("Ativar Auto Chest", "Coleta baús usando TouchInterest", function(state) getgenv().Config.AutoChest = state; SaveConfig() end)

local StatsTab = Window:NewTab("Stats")
local StatsSection = StatsTab:NewSection("Distribuição de Pontos")
StatsSection:NewToggle("Ativar Auto Stats", "Distribui os pontos automaticamente", function(state) getgenv().Config.AutoStats = state; SaveConfig() end)
for _, statName in ipairs(STATS_LIST) do
    StatsSection:NewToggle("Pontos em " .. statName, "Colocar pontos em " .. statName, function(state) getgenv().Config.Stats[statName] = state; SaveConfig() end)
end

local CombatTab = Window:NewTab("Combate")
local CombatSection = CombatTab:NewSection("Combate e Ataque")
local ToolDropdown = CombatSection:NewDropdown("Selecionar Tool", "Escolha a arma", GetToolsList(), function(current) getgenv().Config.SelectedTool = current; SaveConfig() end)
CombatSection:NewButton("Atualizar Lista de Tools", "Puxa as tools da mochila", function() ToolDropdown:Refresh(GetToolsList()) end)
CombatSection:NewSlider("Hits por Ciclo", "Quantos hits com reset", 10, 1, function(v) getgenv().Config.HitsPerCycle = v; SaveConfig() end)
CombatSection:NewSlider("Delay de Segurança", "0 = Automático (1 Frame)", 0.1, 0, function(v) getgenv().Config.SafetyDelay = tonumber(string.format("%.2f", v)); SaveConfig() end)
CombatSection:NewToggle("Ativar Ataque Automático", "M1 spam com cooldown reset", function(state) getgenv().Config.AA_Enabled = state; SaveConfig() end)
CombatSection:NewToggle("Remover Cooldown", "Limpa os atributos Cooldown_ (Skills)", function(state) getgenv().Config.NoCooldown = state; SaveConfig() end)
CombatSection:NewToggle("Maestria Máxima", "Força 600 de maestria", function(state) getgenv().Config.MaxMastery = state; if not state then RestoreMastery() end; SaveConfig() end)

local ConfigTab = Window:NewTab("Configurações")
local ConfigSection = ConfigTab:NewSection("Sistema")
ConfigSection:NewButton("Salvar Configurações", "Salva no seu executor", function() SaveConfig(); print("Configurações salvas!") end)
ConfigSection:NewButton("Resetar Configurações", "Volta ao padrão", function() if delfile then pcall(function() delfile(CONFIG_FILE) end) print("Resetado!") end end)

print("[ANON HUB] Script carregado com sucesso!")
