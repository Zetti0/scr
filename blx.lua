--[[
    BruteAnon V4.1 - Framework de Auditoria Ofensiva (Patch Notes)
    - Corrigido UI Dropdown (Mapeamento Objeto -> String)
    - Corrigido State Diff (Busca recursiva por Beli/Level)
    - Corrigido Network Leaks (Retorna Objetos, sintaxe CanCollide)
    - Sniffer com limite de memória (Máx 50 logs por remote)
    - Detect Rate Limit real (via Timeout/Retorno)
    - Botões de Stop Exploit e Claim All Leaks
    - Removido falso decompilador, foco em getscriptbytecode nativo
]]

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local WS = workspace
local LP = Players.LocalPlayer
local HttpService = game:GetService("HttpService")

-- ==================== ESTADO GLOBAL ====================
getgenv().SpyLogs = {}
getgenv().Targets = {}
getgenv().TargetMap = {}
getgenv().Findings = {}
getgenv().ExploitState = {
    Target = nil,
    ActiveLoop = nil,
    StopExploit = false
}

-- ==================== MÓDULO 1: RECONHECIMENTO ====================
-- 1.1 Sniffer (Limite de 50 logs por remote)
if hookmetamethod and getnamecallmethod then
    local oldNamecall
    oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
        local method = getnamecallmethod()
        if not checkcaller() and (method == "FireServer" or method == "InvokeServer") then
            local args = {...}
            args.n = select("#", ...)
            local path = self:GetFullName()
            if not getgenv().SpyLogs[path] then getgenv().SpyLogs[path] = {} end
            table.insert(getgenv().SpyLogs[path], args)
            if #getgenv().SpyLogs[path] > 50 then table.remove(getgenv().SpyLogs[path], 1) end
        end
        return oldNamecall(self, ...)
    end)
end

-- 1.2 Scanner de Network Ownership (Retorna Tabela de Objetos)
function ScanNetworkLeaks()
    local leaks = {}
    for _, v in ipairs(WS:GetDescendants()) do
        if v:IsA("BasePart") and not v.Anchored and v.CanCollide then
            local owner = v:GetNetworkOwner()
            if owner == nil or owner == LP then
                table.insert(leaks, { Path = v:GetFullName(), Obj = v })
            end
        end
    end
    return leaks
end

-- 1.3 Detector de Rate Limit Realista
function DetectRateLimit(remote)
    local isLimited = false
    local start = os.clock()
    for i = 1, 10 do
        if remote:IsA("RemoteFunction") then
            local ok, res = pcall(function() return remote:InvokeServer() end)
            if not ok or res == nil then isLimited = true break end
        else
            remote:FireServer()
        end
        task.wait(0.05)
    end
    if os.clock() - start < 0.2 then isLimited = true end
    return isLimited
end

-- ==================== MÓDULO 2: INTELIGÊNCIA DE ALVOS ====================
function BuildTargetList()
    getgenv().Targets = {}
    getgenv().TargetMap = {}
    local riskKeywords = {"purchase","buy","sell","trade","reward","claim","give","admin","command","update","stat","level","money","cash"}
    
    for _, v in ipairs(RS:GetDescendants()) do
        if v:IsA("RemoteEvent") or v:IsA("RemoteFunction") then
            local path = v:GetFullName()
            local lowerName = string.lower(v.Name)
            local score = 0
            for _, kw in ipairs(riskKeywords) do
                if string.find(lowerName, kw) then score = score + 10 break end
            end
            if getgenv().SpyLogs[path] then score = score + 20 end
            
            if score > 0 then
                table.insert(getgenv().Targets, { Obj = v, Path = path, Score = score })
            end
        end
    end
    table.sort(getgenv().Targets, function(a, b) return a.Score > b.Score end)
end

-- ==================== MÓDULO 3: ANÁLISE DE SCRIPTS ====================
function AnalyzeScriptSource(source, path)
    if not source then return end
    local patterns = {
        { Pattern = "getfenv", Risk = "HIGH", Desc = "Manipulação de ambiente" },
        { Pattern = "setfenv", Risk = "HIGH", Desc = "Manipulação de ambiente" },
        { Pattern = "loadstring", Risk = "CRITICAL", Desc = "Execução dinâmica" },
        { Pattern = "require%s*%(%s*%d+%s*%)", Risk = "HIGH", Desc = "Require externo" }
    }
    local found = {}
    for _, p in ipairs(patterns) do
        if string.find(source, p.Pattern) then
            table.insert(found, p)
        end
    end
    if #found > 0 then
        -- Evita duplicatas no relatório
        for _, f in ipairs(getgenv().Findings) do
            if f.Path == path and f.Type == "SCRIPT" then return end
        end
        table.insert(getgenv().Findings, { Type = "SCRIPT", Path = path, Details = found })
        print("[SCRIPT] Suspeita em " .. path .. ": " .. #found .. " padrões encontrados.")
    end
end

function ScanScripts()
    local containers = {LP.PlayerScripts, LP.PlayerGui}
    for _, container in ipairs(containers) do
        for _, obj in ipairs(container:GetDescendants()) do
            if obj:IsA("LocalScript") or obj:IsA("ModuleScript") then
                local source = obj.Source
                if (not source or source == "") and getscriptbytecode then
                    local ok, bc = pcall(getscriptbytecode, obj)
                    if ok and bc then source = "-- [Bytecode detectado, use um decompilador externo]\n" .. tostring(bc):sub(1, 100) end
                end
                if source and source ~= "" then AnalyzeScriptSource(source, obj:GetFullName()) end
            end
        end
    end
    print("[RECON] Análise de scripts concluída.")
end

-- ==================== MÓDULO 4: FUZZING E STATE DIFF ====================
-- Busca recursiva pelo valor do jogador
local function FindValueRecursive(parent, targetNames)
    for _, v in ipairs(parent:GetDescendants()) do
        if (v:IsA("NumberValue") or v:IsA("IntValue")) and table.find(targetNames, v.Name) then
            return v.Value
        end
    end
    return 0
end

function GetPlayerState()
    local state = { Beli = 0, Level = 0, Items = {} }
    state.Beli = FindValueRecursive(LP, {"Beli", "Money", "Cash"})
    state.Level = FindValueRecursive(LP, {"Level"})
    local backpack = LP:FindFirstChild("Backpack")
    if backpack then
        for _, v in pairs(backpack:GetChildren()) do
            state.Items[v.Name] = (state.Items[v.Name] or 0) + 1
        end
    end
    return state
end

function GeneratePayloads(originalArgs)
    local payloads = {}
    if originalArgs then
        local mutated = {}
        for i = 1, originalArgs.n do
            local arg = originalArgs[i]
            if type(arg) == "number" then table.insert(mutated, -999999999)
            elseif type(arg) == "string" then table.insert(mutated, string.rep("A", 50000))
            elseif type(arg) == "table" then table.insert(mutated, { Exploit = true, Money = 999999 })
            else table.insert(mutated, arg) end
        end
        table.insert(payloads, { Name = "Mutação Real", Args = mutated })
    end
    table.insert(payloads, { Name = "Direct Bypass", Args = {} })
    table.insert(payloads, { Name = "Number Negativo", Args = { -999999999 } })
    table.insert(payloads, { Name = "String Overflow", Args = { string.rep("X", 50000) } })
    return payloads
end

function ExecuteFuzz(remoteObj, callback)
    task.spawn(function()
        local targetPath = remoteObj:GetFullName()
        local originalArgs = getgenv().SpyLogs[targetPath] and getgenv().SpyLogs[targetPath][#getgenv().SpyLogs[targetPath]]
        local payloads = GeneratePayloads(originalArgs)
        local before = GetPlayerState()
        
        for _, p in ipairs(payloads) do
            callback("Enviando: " .. p.Name)
            pcall(function()
                if remoteObj:IsA("RemoteEvent") then remoteObj:FireServer(unpack(p.Args)) 
                else remoteObj:InvokeServer(unpack(p.Args)) end
            end)
            task.wait(0.5)
        end
        
        local after = GetPlayerState()
        local success, msg = false, ""
        if after.Beli > before.Beli then success = true; msg = "💰 Beli: " .. before.Beli .. " -> " .. after.Beli
        elseif after.Level > before.Level then success = true; msg = "📈 Level: " .. before.Level .. " -> " .. after.Level
        else
            for item, count in pairs(after.Items) do
                if (before.Items[item] or 0) < count then success = true; msg = "📦 Item: " .. item break end
            end
        end
        
        if success then
            table.insert(getgenv().Findings, { Type = "REMOTE", Path = targetPath, Details = msg, Risk = "CRITICAL" })
            callback("🚨 CRÍTICO! " .. msg)
        else
            callback("✅ Seguro (nenhuma alteração de estado).")
        end
    end)
end

-- ==================== MÓDULO 5: PÓS-EXPLORAÇÃO ====================
function ToggleExploitLoop(remoteObj, args)
    if getgenv().ExploitState.ActiveLoop then
        getgenv().ExploitState.StopExploit = true
        task.cancel(getgenv().ExploitState.ActiveLoop)
        getgenv().ExploitState.ActiveLoop = nil
        print("[EXPLOIT] Loop parado.")
        return
    end
    
    getgenv().ExploitState.StopExploit = false
    getgenv().ExploitState.ActiveLoop = task.spawn(function()
        while not getgenv().ExploitState.StopExploit do
            pcall(function()
                if remoteObj:IsA("RemoteEvent") then remoteObj:FireServer(unpack(args)) 
                else remoteObj:InvokeServer(unpack(args)) end
            end)
            task.wait(1.0)
        end
    end)
    print("[EXPLOIT] Loop iniciado.")
end

-- ==================== INTERFACE (Kavo UI) ====================
local K = loadstring(game:HttpGet("https://raw.githubusercontent.com/xHeptc/Kavo-UI-Library/main/source.lua"))()
local W = K.CreateLib("BruteAnon V4.1", "DarkTheme")

-- Aba Recon
local TRecon = W:NewTab("Recon")
local SRecon = TRecon:NewSection("Reconhecimento")
SRecon:NewButton("Escanear Network Leaks", "Partes com ownership vazado", function()
    local leaks = ScanNetworkLeaks()
    print("[RECON] " .. #leaks .. " leaks encontrados.")
    for _, l in ipairs(leaks) do print("  - " .. l.Path) end
end)
SRecon:NewButton("Escanear Scripts", "Analisa LocalScripts", function()
    ScanScripts()
end)
SRecon:NewButton("Detectar Rate Limit", "Testa o alvo selecionado", function()
    if not getgenv().ExploitState.Target then return print("Selecione um alvo.") end
    local limited = DetectRateLimit(getgenv().ExploitState.Target)
    print("[RECON] Rate limit detectado: " .. tostring(limited))
end)
SRecon:NewButton("Claim All Network Leaks", "Tenta roubar partes vazadas", function()
    local leaks = ScanNetworkLeaks()
    for _, l in ipairs(leaks) do
        pcall(function() l.Obj:SetNetworkOwner(LP) end)
    end
    print("[EXPLOIT] Tentativa de claim enviada para " .. #leaks .. " partes.")
end)

-- Aba Targets
local TTargets = W:NewTab("Targets")
local STargets = TTargets:NewSection("Alvos Priorizados")
local DD
DD = STargets:NewDropdown("Alvos", "Escolha um remote", {}, function(selected)
    getgenv().ExploitState.Target = getgenv().TargetMap[selected]
    if getgenv().ExploitState.Target then
        print("[TARGET] Selecionado: " .. selected)
    end
end)
STargets:NewButton("Atualizar Lista de Alvos", "Recalcula o Risk Score", function()
    BuildTargetList()
    local list = {}
    for _, t in ipairs(getgenv().Targets) do
        local str = t.Path .. " [Score: " .. t.Score .. "]"
        table.insert(list, str)
        getgenv().TargetMap[str] = t.Obj
    end
    DD:Refresh(list)
end)

-- Aba Attack
local TAttack = W:NewTab("Attack")
local SAttack = TAttack:NewSection("Fuzzing e Exploração")
SAttack:NewButton("Executar Fuzzing no Alvo", "State Diff em tempo real", function()
    local target = getgenv().ExploitState.Target
    if not target then return print("Selecione um alvo na aba Targets.") end
    ExecuteFuzz(target, function(msg) print("[FUZZ] " .. msg) end)
end)
SAttack:NewButton("Iniciar / Parar Loop de Exploit", "Spam controlado", function()
    local target = getgenv().ExploitState.Target
    if not target then return print("Selecione um alvo.") end
    local args = {}
    local logs = getgenv().SpyLogs[target:GetFullName()]
    if logs and #logs > 0 then
        local realArgs = logs[#logs]
        for i = 1, realArgs.n do table.insert(args, realArgs[i]) end
    end
    ToggleExploitLoop(target, args)
end)

-- Aba Scripts
local TScripts = W:NewTab("Scripts")
local SScripts = TScripts:NewSection("Análise de Scripts")
SScripts:NewButton("Listar Findings de Scripts", "Mostra suspeitas", function()
    for _, f in ipairs(getgenv().Findings) do
        if f.Type == "SCRIPT" then
            print("[SCRIPT] " .. f.Path)
            for _, d in ipairs(f.Details) do print("  - " .. d.Desc .. " (" .. d.Risk .. ")") end
        end
    end
end)

-- Aba Report
local TReport = W:NewTab("Report")
local SReport = TReport:NewSection("Relatório Final")
SReport:NewButton("Exportar Relatório", "Copia para o clipboard", function()
    local report = "=== BRUTEANON V4.1 REPORT ===\nTotal Findings: " .. #getgenv().Findings .. "\n\n"
    for _, f in ipairs(getgenv().Findings) do
        report = report .. "[" .. f.Risk .. "] " .. f.Type .. " - " .. f.Path .. "\n"
        if type(f.Details) == "string" then report = report .. "  " .. f.Details .. "\n"
        else
            for _, d in ipairs(f.Details) do report = report .. "  - " .. d.Desc .. " (" .. d.Risk .. ")\n" end
        end
    end
    if setclipboard then setclipboard(report); print("[REPORT] Relatório copiado!") else print(report) end
end)
SReport:NewButton("Limpar Findings", "Zera o relatório atual", function()
    getgenv().Findings = {}
    print("[REPORT] Findings limpos.")
end)
