--[[
    BruteAnon V6 - Full Spectrum Audit Framework
    Módulos: DSA (Descompilação), Network Leaks, Remote Fuzzer (13 vetores),
             State Diff, Backdoor Scanner, Post-Exploitation.
    UI: Kavo Library
]]
print("BruteAnon")
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local WS = workspace
local LP = Players.LocalPlayer
local HttpService = game:GetService("HttpService")
local StarterGui = game:GetService("StarterGui")

-- ==================== ESTADO GLOBAL ====================
getgenv().V6 = {
    SpyLogs = {},
    Targets = {},
    TargetMap = {},
    Findings = {},
    DecompiledScripts = {},
    IsRunning = false,
    ActiveLoop = nil,
    StopLoop = false,
    BeforeSnapshot = nil
}

-- ==================== MÓDULO 1: DEEP STATIC ANALYSIS (DSA) ====================
-- 1.1 Tentativa de descompilação (via bytecode)
local function TryDecompile(scriptObj)
    if not getscriptbytecode then return nil end
    local ok, bc = pcall(getscriptbytecode, scriptObj)
    if ok and bc then
        -- Pipeline simplificado: em produção, usar LunaUX/Depile API.
        -- Aqui, retornamos um placeholder para indicar que o bytecode foi obtido.
        return "-- [BYTECODE OBTIDO - Tamanho: " .. #tostring(bc) .. " bytes]\n-- Use um descompilador externo (LunaUX) para source completo."
    end
    return nil
end

-- 1.2 Análise de padrões maliciosos
local function AnalyzePatterns(source, path)
    local patterns = {
        { Pattern = "getfenv", Risk = "HIGH", Desc = "Manipulação de ambiente" },
        { Pattern = "setfenv", Risk = "HIGH", Desc = "Manipulação de ambiente" },
        { Pattern = "loadstring", Risk = "CRITICAL", Desc = "Execução dinâmica" },
        { Pattern = "require%s*%(%s*%d+%s*%)", Risk = "HIGH", Desc = "Require de asset externo" },
        { Pattern = "discord%.com/api/webhooks", Risk = "CRITICAL", Desc = "Webhook do Discord" },
        { Pattern = "HttpGet", Risk = "MEDIUM", Desc = "Requisição HTTP externa" },
        { Pattern = "string%.reverse", Risk = "MEDIUM", Desc = "Possível ofuscação" }
    }
    local found = {}
    for _, p in ipairs(patterns) do
        if string.find(source, p.Pattern) then
            table.insert(found, p)
        end
    end
    if #found > 0 then
        -- Evita duplicatas
        for _, f in ipairs(getgenv().V6.Findings) do
            if f.Path == path and f.Type == "SCRIPT" then return end
        end
        table.insert(getgenv().V6.Findings, { Type = "SCRIPT", Path = path, Details = found, Risk = "HIGH" })
        print("[DSA] Suspeita em " .. path .. ": " .. #found .. " padrões.")
    end
end

-- 1.3 Scanner de StringValues suspeitos (payloads ofuscados)
local function ScanStringValues()
    for _, container in ipairs({RS, StarterGui}) do
        for _, v in ipairs(container:GetDescendants()) do
            if v:IsA("StringValue") and #v.Value > 100 then
                local ok, err = pcall(function() loadstring(v.Value) end)
                if ok then
                    table.insert(getgenv().V6.Findings, {
                        Type = "PAYLOAD",
                        Path = v:GetFullName(),
                        Details = "StringValue contém código Lua executável (" .. #v.Value .. " chars)",
                        Risk = "CRITICAL"
                    })
                    warn("[DSA] PAYLOAD ENCONTRADO: " .. v:GetFullName())
                end
            end
        end
    end
end

function getgenv().V6_ScanScripts()
    local containers = {LP.PlayerScripts, LP.PlayerGui, RS, StarterGui}
    for _, container in ipairs(containers) do
        for _, obj in ipairs(container:GetDescendants()) do
            if obj:IsA("LocalScript") or obj:IsA("ModuleScript") then
                local source = obj.Source
                if (not source or source == "") then
                    source = TryDecompile(obj)
                end
                if source and source ~= "" then
                    AnalyzePatterns(source, obj:GetFullName())
                end
            end
        end
    end
    ScanStringValues()
    print("[DSA] Análise de scripts concluída.")
end

-- ==================== MÓDULO 2: NETWORK OWNERSHIP LEAKS ====================
function getgenv().V6_ScanLeaks()
    local leaks = {}
    for _, v in ipairs(WS:GetDescendants()) do
        if v:IsA("BasePart") and not v.Anchored and v.CanCollide then
            local owner = v:GetNetworkOwner()
            if owner == nil or owner == LP then
                table.insert(leaks, { Path = v:GetFullName(), Obj = v })
            end
        end
    end
    print("[LEAKS] " .. #leaks .. " partes com ownership vazado.")
    return leaks
end

-- ==================== MÓDULO 3: ADVANCED REMOTE FUZZER ====================
-- 3.1 Sniffer de __namecall (captura chamadas reais, com limite)
if hookmetamethod and getnamecallmethod then
    local oldNamecall
    oldNamecall = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
        local method = getnamecallmethod()
        if not checkcaller() and (method == "FireServer" or method == "InvokeServer") then
            local args = {...}
            args.n = select("#", ...)
            local path = self:GetFullName()
            if not getgenv().V6.SpyLogs[path] then getgenv().V6.SpyLogs[path] = {} end
            table.insert(getgenv().V6.SpyLogs[path], args)
            if #getgenv().V6.SpyLogs[path] > 30 then table.remove(getgenv().V6.SpyLogs[path], 1) end
        end
        return oldNamecall(self, ...)
    end))
end

-- 3.2 Geração de 13 payloads maliciosos
local function GeneratePayloads(originalArgs)
    local payloads = {}
    -- 1. Mutação baseada em argumentos reais
    if originalArgs then
        local mutated = {}
        for i = 1, originalArgs.n do
            local arg = originalArgs[i]
            if type(arg) == "number" then table.insert(mutated, -999999999)
            elseif type(arg) == "string" then table.insert(mutated, string.rep("A", 50000))
            elseif type(arg) == "table" then table.insert(mutated, { Exploit = true, Money = 999999 })
            else table.insert(mutated, arg) end
        end
        table.insert(payloads, { Name = "Mutação Real (Negativo/Overflow)", Args = mutated })
    end
    -- 2-13. Payloads clássicos
    table.insert(payloads, { Name = "Direct Bypass", Args = {} })
    table.insert(payloads, { Name = "Nil Injection", Args = { nil } })
    table.insert(payloads, { Name = "Boolean Confusion", Args = { true, false } })
    table.insert(payloads, { Name = "Number Negativo", Args = { -999999999 } })
    table.insert(payloads, { Name = "Number NaN", Args = { 0/0 } })
    table.insert(payloads, { Name = "Number Infinito", Args = { math.huge } })
    table.insert(payloads, { Name = "String Overflow (50KB)", Args = { string.rep("X", 50000) } })
    table.insert(payloads, { Name = "Table Injection", Args = {{ Money = 999999, Level = 2500 }} })
    table.insert(payloads, { Name = "Nested Table Explosion", Args = {{1, 2, {3, 4, {5, 6, {7, 8}}}}} })
    table.insert(payloads, { Name = "Lua Injection", Args = { "loadstring('print(\"HACKED\")')()" } })
    table.insert(payloads, { Name = "Honeypot Fire", Args = { "__HONEYPOT__" } })
    table.insert(payloads, { Name = "Mixed Type Array", Args = { "string", 123, true, {} } })
    return payloads
end

-- 3.3 Execução do Fuzzing em um remote
function getgenv().V6_FuzzRemote(remoteObj, callback)
    local path = remoteObj:GetFullName()
    local originalArgs = getgenv().V6.SpyLogs[path] and getgenv().V6.SpyLogs[path][#getgenv().V6.SpyLogs[path]]
    local payloads = GeneratePayloads(originalArgs)
    local before = getgenv().V6_TakeSnapshot()
    
    for _, p in ipairs(payloads) do
        callback("Enviando: " .. p.Name)
        pcall(function()
            if remoteObj:IsA("RemoteEvent") then
                remoteObj:FireServer(unpack(p.Args))
            else
                remoteObj:InvokeServer(unpack(p.Args))
            end
        end)
        task.wait(0.4)
    end
    
    local after = getgenv().V6_TakeSnapshot()
    local diffs = getgenv().V6_CompareSnapshots(before, after)
    
    if #diffs > 0 then
        local detail = ""
        for _, d in ipairs(diffs) do
            detail = detail .. string.format("%s (%s -> %s) | ", d.Path, tostring(d.Old), tostring(d.New))
        end
        table.insert(getgenv().V6.Findings, {
            Type = "REMOTE", Path = path, Payload = "Múltiplos", Diff = detail, Risk = "CRITICAL"
        })
        callback("🚨 CRÍTICO! " .. detail)
    else
        callback("✅ Seguro.")
    end
end

-- ==================== MÓDULO 4: STATE DIFF ENGINE ====================
function getgenv().V6_TakeSnapshot()
    local snap = {}
    for _, v in ipairs(LP:GetDescendants()) do
        if v:IsA("NumberValue") or v:IsA("IntValue") or v:IsA("StringValue") then
            snap[v:GetFullName()] = v.Value
        elseif v:IsA("Tool") then
            local key = "Tool_" .. v.Name
            snap[key] = (snap[key] or 0) + 1
        end
    end
    return snap
end

function getgenv().V6_CompareSnapshots(old, new)
    local diffs = {}
    for path, oldVal in pairs(old) do
        local newVal = new[path]
        if type(oldVal) == "number" and type(newVal) == "number" then
            if newVal > oldVal then
                table.insert(diffs, { Path = path, Old = oldVal, New = newVal })
            end
        elseif not newVal and type(oldVal) == "number" then
            table.insert(diffs, { Path = path, Old = oldVal, New = "Removido" })
        end
    end
    return diffs
end

-- ==================== MÓDULO 5: AUTO-PILOT (EXECUÇÃO EM LOTE) ====================
function getgenv().V6_AutoPilot()
    getgenv().V6.IsRunning = true
    getgenv().V6.Findings = {}
    
    -- Coleta remotes
    local remotes = {}
    for _, v in ipairs(RS:GetDescendants()) do
        if v:IsA("RemoteEvent") or v:IsA("RemoteFunction") then
            table.insert(remotes, v)
        end
    end
    print("[AUTO] " .. #remotes .. " remotes encontrados. Iniciando Fuzzing...")
    
    for i, remote in ipairs(remotes) do
        if not getgenv().V6.IsRunning then break end
        print(string.format("[AUTO] [%d/%d] Testando: %s", i, #remotes, remote:GetFullName()))
        getgenv().V6_FuzzRemote(remote, function(msg) print("  " .. msg) end)
        task.wait(0.3) -- Respiro entre remotes
    end
    
    print("[AUTO] Finalizado. Achados: " .. #getgenv().V6.Findings)
    getgenv().V6.IsRunning = false
end

-- ==================== INTERFACE (KAVO UI) ====================
local K = loadstring(game:HttpGet("https://raw.githubusercontent.com/xHeptc/Kavo-UI-Library/main/source.lua"))()
local W = K.CreateLib("BruteAnon V6", "DarkTheme")

-- Aba: DSA
local T1 = W:NewTab("Static Analysis")
local S1 = T1:NewSection("Deep Script Analysis")
S1:NewButton("Escanear Scripts (DSA)", "Busca backdoors e payloads", function()
    getgenv().V6_ScanScripts()
end)

-- Aba: Network Leaks
local T2 = W:NewTab("Network Leaks")
local S2 = T2:NewSection("Ownership Scanner")
S2:NewButton("Escanear Leaks", "Partes com ownership vazado", function()
    getgenv().V6_ScanLeaks()
end)
S2:NewButton("Claim All Leaks", "Tenta reivindicar todas as partes", function()
    local leaks = getgenv().V6_ScanLeaks()
    for _, l in ipairs(leaks) do
        pcall(function() l.Obj:SetNetworkOwner(LP) end)
    end
    print("[EXPLOIT] Claim enviado para " .. #leaks .. " partes.")
end)

-- Aba: Fuzzer
local T3 = W:NewTab("Remote Fuzzer")
local S3 = T3:NewSection("Alvos Priorizados")
local DD
DD = S3:NewDropdown("Alvos", "Escolha um remote", {}, function(selected)
    getgenv().V6.SelectedTarget = getgenv().V6.TargetMap[selected]
end)
S3:NewButton("Atualizar Lista", "Recalcula alvos", function()
    local list = {}
    getgenv().V6.TargetMap = {}
    for _, v in ipairs(RS:GetDescendants()) do
        if v:IsA("RemoteEvent") or v:IsA("RemoteFunction") then
            local path = v:GetFullName()
            local score = 0
            local name = string.lower(v.Name)
            for _, kw in ipairs({"purchase","buy","sell","reward","claim","give","admin","command","stat","level","money"}) do
                if string.find(name, kw) then score = score + 10 break end
            end
            if getgenv().V6.SpyLogs[path] then score = score + 20 end
            if score > 0 then
                local str = path .. " [Score: " .. score .. "]"
                table.insert(list, str)
                getgenv().V6.TargetMap[str] = v
            end
        end
    end
    DD:Refresh(list)
end)

local S4 = T3:NewSection("Ataque")
S4:NewButton("Fuzz Alvo Selecionado", "13 payloads + State Diff", function()
    local target = getgenv().V6.SelectedTarget
    if not target then return print("Selecione um alvo.") end
    getgenv().V6_FuzzRemote(target, function(msg) print("[FUZZ] " .. msg) end)
end)
S4:NewButton("Auto-Pilot (Todos os Remotes)", "Varre e fuzza tudo automaticamente", function()
    task.spawn(getgenv().V6_AutoPilot)
end)

-- Aba: Report
local T5 = W:NewTab("Report")
local S5 = T5:NewSection("Relatório Final")
S5:NewButton("Exportar Relatório", "Copia para o clipboard", function()
    local report = "=== BRUTEANON V6 REPORT ===\nTotal Findings: " .. #getgenv().V6.Findings .. "\n\n"
    for _, f in ipairs(getgenv().V6.Findings) do
        report = report .. "[" .. f.Risk .. "] " .. f.Type .. " - " .. f.Path .. "\n"
        if f.Diff then report = report .. "  Diff: " .. f.Diff .. "\n" end
        if f.Details and type(f.Details) == "table" then
            for _, d in ipairs(f.Details) do report = report .. "  - " .. d.Desc .. " (" .. d.Risk .. ")\n" end
        end
    end
    if setclipboard then setclipboard(report); print("[REPORT] Copiado!") else print(report) end
end)
