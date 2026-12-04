-- language: Luau, file: bf_quest_module.lua
-- target: Blox Fruits (First Sea + início do Second Sea, nível 1 → 750)
-- remote principal: ReplicatedStorage.Remotes.CommF_
-- dependências: Workspace.Enemies, PlayerGui.Main.Quest, Player.Data.Level

local Players = game:GetService("Players")
local RS      = game:GetService("ReplicatedStorage")
local LP      = Players.LocalPlayer

local CommF   = RS:WaitForChild("Remotes"):WaitForChild("CommF_")
local Enemies = workspace:WaitForChild("Enemies")

-- ============ TABELA DE QUESTS (1 → 750) ============
-- Baseada na lista de leveling quests do First Sea e início do Second Sea.
-- Se a sua cópia usar nomes de quest diferentes, ajuste o campo `quest`.
local QUESTS = {
    -- First Sea
    {lv=0,   quest="BanditQuest1",   mob="Bandit",            npc="Bandit Quest Giver"},
    {lv=10,  quest="MonkeyQuest1",   mob="Monkey",            npc="Adventurer"},
    {lv=15,  quest="MonkeyQuest1",   mob="Gorilla",           npc="Adventurer"}, -- mesma quest, inimigo diferente
    {lv=20,  quest="MonkeyQuest1",   mob="Gorilla King",      npc="Adventurer"},
    {lv=30,  quest="PirateQuest1",   mob="Pirate",            npc="Pirate Adventurer"}, -- “BuggyQuest1” em algumas builds
    {lv=40,  quest="PirateQuest1",   mob="Cutlass Brute",     npc="Pirate Adventurer"},
    {lv=55,  quest="PirateQuest1",   mob="Iron Mace Chef",    npc="Pirate Adventurer"},
    {lv=60,  quest="DesertQuest1",   mob="Desert Bandit",     npc="Desert Adventurer"},
    {lv=75,  quest="DesertQuest1",   mob="Desert Officer",    npc="Desert Adventurer"},
    {lv=90,  quest="SnowQuest1",     mob="Snow Bandit",       npc="Villager"},
    {lv=100, quest="SnowQuest1",     mob="Snowman",           npc="Villager"},
    {lv=105, quest="SnowQuest1",     mob="Yeti",              npc="Villager"},
    {lv=120, quest="MarineQuest1",   mob="Chief Petty Officer", npc="Marine"},
    {lv=130, quest="MarineQuest1",   mob="Vice Admiral",      npc="Marine"},
    {lv=150, quest="SkyQuest1",      mob="Sky Bandit",        npc="Sky Adventurer"},
    {lv=175, quest="SkyQuest1",      mob="Dark Master",       npc="Sky Adventurer"},
    {lv=190, quest="PrisonQuest1",   mob="Prisoner",          npc="Jail Keeper"},
    {lv=210, quest="PrisonQuest1",   mob="Dangerous Prisoner",npc="Jail Keeper"},
    {lv=225, quest="PrisonQuest1",   mob="Ruthless Prisoner", npc="Head Jailer"},
    {lv=230, quest="PrisonQuest1",   mob="Warden",            npc="Head Jailer"},
    {lv=250, quest="ColosseumQuest1",mob="Toga Warrior",      npc="Colosseum Quest Giver"},
    {lv=275, quest="ColosseumQuest1",mob="Gladiator",         npc="Colosseum Quest Giver"},
    {lv=300, quest="MagmaQuest1",    mob="Military Soldier",  npc="The Mayor"},
    {lv=325, quest="MagmaQuest1",    mob="Military Spy",      npc="The Mayor"},
    {lv=350, quest="MagmaQuest1",    mob="Magma General",     npc="The Mayor"},
    {lv=375, quest="FishmanQuest1",  mob="Fishman Warrior",   npc="King Neptune"},
    {lv=400, quest="FishmanQuest1",  mob="Fishman Commando",  npc="King Neptune"},
    {lv=425, quest="FishmanQuest1",  mob="Fishman Lord",      npc="King Neptune"},
    {lv=450, quest="SkyQuest2",      mob="God's Guard",       npc="Mole"},
    {lv=475, quest="SkyQuest2",      mob="Shanda",            npc="Mole"},
    {lv=500, quest="SkyQuest2",      mob="Sky Warlord",       npc="Mole"},
    {lv=525, quest="SkyQuest3",      mob="Royal Squad",       npc="Sky Quest Giver 2"},
    {lv=550, quest="SkyQuest3",      mob="Royal Soldier",     npc="Sky Quest Giver 2"},
    {lv=575, quest="SkyQuest3",      mob="Lightning God",     npc="Sky Quest Giver 2"},
    {lv=625, quest="FountainQuest1", mob="Galley Pirate",     npc="Freezeburg Quest Giver"},
    {lv=650, quest="FountainQuest1", mob="Galley Captain",    npc="Freezeburg Quest Giver"},
    {lv=675, quest="FountainQuest1", mob="Cyborg",            npc="Freezeburg Quest Giver"},
    -- Second Sea (até 750)
    {lv=700, quest="RaiderQuest1",   mob="Raider",            npc="Area 1 Quest Giver"},
    {lv=725, quest="RaiderQuest1",   mob="Mercenary",         npc="Area 1 Quest Giver"},
    {lv=750, quest="RaiderQuest1",   mob="Diamond",           npc="Area 1 Quest Giver"},
}

-- ============ HELPERS ============

local function getLevel()
    local data = LP:FindFirstChild("Data")
    return data and data:FindFirstChild("Level") and data.Level.Value or 1
end

local function getQuestForLevel(lv)
    local best = QUESTS[1]
    for _, q in ipairs(QUESTS) do
        if lv >= q.lv then best = q else break end
    end
    return best
end

local function teleport(cf)
    local char = LP.Character
    if not char then return false end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    if not hrp then return false end
    hrp.CFrame = cf
    return true
end

-- Procura o NPC pelo nome no Workspace (inclui descendentes)
local function findNPC(name)
    for _, obj in ipairs(workspace:GetDescendants()) do
        if obj.Name == name and obj:IsA("Model") then
            local head = obj:FindFirstChild("Head") or obj:FindFirstChild("HumanoidRootPart")
            if head then return head end
        end
    end
    return nil
end

-- Ativa Buso se ainda não tiver
local function ensureBuso()
    local char = LP.Character
    if char and not char:FindFirstChild("HasBuso") then
        pcall(function()
            CommF:InvokeServer("Buso")
        end)
        task.wait(0.3)
    end
end

-- Equipa a arma na mochila (primeira Tool)
local function equipWeapon()
    local char = LP.Character
    if not char then return end
    local backpack = LP:FindFirstChild("Backpack")
    if not backpack then return end
    for _, tool in ipairs(backpack:GetChildren()) do
        if tool:IsA("Tool") then
            pcall(function()
                char.Humanoid:EquipTool(tool)
            end)
            return
        end
    end
end

-- Ataca com clique virtual (funciona com a maioria das armas)
local function attack()
    local VIM = game:GetService("VirtualInputManager")
    VIM:SendMouseButtonEvent(0, 0, 0, true, game, 0)
    task.wait(0.05)
    VIM:SendMouseButtonEvent(0, 0, 0, false, game, 0)
end

-- Verifica se a quest está ativa na UI
local function hasActiveQuest()
    local gui = LP:FindFirstChild("PlayerGui")
    local main = gui and gui:FindFirstChild("Main")
    local quest = main and main:FindFirstChild("Quest")
    return quest and quest.Visible
end

-- ============ LOOP PRINCIPAL ============

local running = true

task.spawn(function()
    while running do
        local lv = getLevel()
        local q = getQuestForLevel(lv)

        if not q then
            task.wait(2)
            continue
        end

        ensureBuso()
        equipWeapon()

        -- 1. Se não há quest ativa, vai até o NPC e inicia
        if not hasActiveQuest() then
            local npcHead = findNPC(q.npc)
            if npcHead then
                teleport(CFrame.new(npcHead.Position + Vector3.new(0, 3, 0)))
                task.wait(1.2)
                pcall(function()
                    CommF:InvokeServer("StartQuest", q.quest, 1)
                end)
                task.wait(0.5)
            end
        end

        -- 2. Se a quest está ativa, farma o inimigo correspondente
        if hasActiveQuest() then
            for _, enemy in ipairs(Enemies:GetChildren()) do
                if enemy.Name:find(q.mob, 1, true) then
                    local root = enemy:FindFirstChild("HumanoidRootPart")
                    local hum = enemy:FindFirstChild("Humanoid")
                    if root and hum and hum.Health > 0 then
                        -- teleporta para cima do inimigo
                        teleport(root.CFrame * CFrame.new(0, 30, 0))
                        task.wait(0.1)
                        attack()
                        task.wait(0.1)
                    end
                end
            end
        end

        task.wait(0.2)
    end
end)
