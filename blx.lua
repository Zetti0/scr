--[[
    BruteAnon V6.2 - Stable Build
    Foco: Prevenir erros de Kavo UI e newcclosure.
]]

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local WS = workspace
local LP = Players.LocalPlayer

getgenv().V6 = {
    SpyLogs = {},
    Findings = {},
    IsRunning = false,
    TargetMap = {}
}

-- ==================== MÓDULO 4: STATE DIFF ENGINE (Movido para cima) ====================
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
            if newVal > oldVal then table.insert(diffs, { Path = path, Old = oldVal, New = newVal }) end
        elseif not newVal and type(oldVal) == "number" then
            table.insert(diffs, { Path = path, Old = oldVal, New = "Removido" })
        end
    end
    return diffs
end

-- ==================== MÓDULO 1: DEEP STATIC ANALYSIS ====================
local function TryDecompile(scriptObj)
    if not getscriptbytecode then return nil end
    local ok, bc = pcall(getscriptbytecode, scriptObj)
    if ok and bc then
        return "-- [BYTECODE OBTIDO - " .. #tostring(bc) .. " bytes]"
    end
    return nil
end

local function AnalyzePatterns(source, path)
    if not source then return end
    local patterns = {
        { Pattern = "getfenv", Risk = "HIGH", Desc = "Manipulação de ambiente" },
        { Pattern = "setfenv", Risk = "HIGH", Desc = "Manipulação de ambiente" },
        { Pattern = "loadstring", Risk = "CRITICAL", Desc = "Execução dinâmica" },
        { Pattern = "require%s*%(%s*%d+%s*%)", Risk = "HIGH", Desc = "Require de asset externo" },
        { Pattern = "discord%.com/api/webhooks", Risk = "CRITICAL", Desc = "Webhook do Discord" }
    }
    local found = {}
    for _, p in ipairs(patterns) do
        if string.find(source, p.Pattern) then table.insert(found, p) end
    end
    if #found > 0 then
        for _, f in ipairs(getgenv().V6.Findings) do
            if f.Path == path and f.Type == "SCRIPT" then return end
        end
        table.insert(getgenv().V6.Findings, { Type = "SCRIPT", Path = path, Details = found, Risk = "HIGH" })
        print("[DSA] Suspeita em " .. path .. ": " .. #found .. " padrões.")
    end
end

function getgenv().V6_ScanScripts()
    local containers = {LP.PlayerScripts, LP.PlayerGui, RS}
    for _, container in ipairs(containers) do
        for _, obj in ipairs(container:GetDescendants()) do
            if obj:IsA("LocalScript") or obj:IsA("ModuleScript") then
                local source = obj.Source
                if (not source or source == "") then source = TryDecompile(obj) end
                if source and source ~= "" then AnalyzePatterns(source, obj:GetFullName()) end
            end
        end
    end
    print("[DSA] Análise de scripts concluída.")
end

-- ==================== MÓDULO 3: ADVANCED REMOTE FUZZER ====================
-- Hook seguro para capturar chamadas
if hookmetamethod and getnamecallmethod then
    local oldNamecall
    oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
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
    end)
end

local function GeneratePayloads(originalArgs)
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
    table.insert(payloads, { Name = "Type Confusion (Table)", Args = { {Money = 999999, Level = 2500} } })
    table.insert(payloads, { Name = "Type Confusion (Boolean)", Args = { true } })
    table.insert(payloads, { Name = "Nil Injection", Args = { nil } })
    table.insert(payloads, { Name = "Lua Injection", Args = { "loadstring('print(\"HACKED\")')()" } })
    table.insert(payloads, { Name = "Nested Table", Args = { {1, 2, {3, 4, {5, 6}}} } })
    return payloads
end

function getgenv().V6_FuzzRemote(remoteObj, callback)
    task.spawn(function()
        local path = remoteObj:GetFullName()
        local originalArgs = getgenv().V6.SpyLogs[path] and getgenv().V6.SpyLogs[path][#getgenv().V6.SpyLogs[path]]
        local payloads = GeneratePayloads(originalArgs)
        local before = getgenv().V6_TakeSnapshot()
        
        for _, p in ipairs(payloads) do
            if not getgenv().V6.IsRunning then break end
            callback("Enviando: " .. p.Name)
            pcall(function()
                if remoteObj:IsA("RemoteEvent") then remoteObj:FireServer(unpack(p.Args))
                else task.spawn(function() remoteObj:InvokeServer(unpack(p.Args)) end) end
            end)
            task.wait(0.4)
        end
        
        local after = getgenv().V6_TakeSnapshot()
        local diffs = getgenv().V6_CompareSnapshots(before, after)
        
        if #diffs > 0 then
            local detail = ""
            for _, d in ipairs(diffs) do detail = detail .. string.format("%s (%s->%s) | ", d.Path, d.Old, d.New) end
            table.insert(getgenv().V6.Findings, { Type = "REMOTE", Path = path, Diff = detail, Risk = "CRITICAL" })
            callback("🚨 CRÍTICO! " .. detail)
        else
            callback("✅ Seguro.")
        end
    end)
end

function getgenv().V6_AutoPilot()
    getgenv().V6.IsRunning = true
    getgenv().V6.Findings = {}
    local remotes = {}
    for _, v in ipairs(RS:GetDescendants()) do
        if v:IsA("RemoteEvent") or v:IsA("RemoteFunction") then table.insert(remotes, v) end
    end
    print("[AUTO] Iniciando Fuzzing em " .. #remotes .. " remotes...")
    
    for i, remote in ipairs(remotes) do
        if not getgenv().V6.IsRunning then break end
        print(string.format("[%d/%d] %s", i, #remotes, remote.Name))
        getgenv().V6_FuzzRemote(remote, function(msg) print("  " .. msg) end)
        task.wait(0.5)
    end
    print("[AUTO] Finalizado. Achados: " .. #getgenv().V6.Findings)
    getgenv().V6.IsRunning = false
end

-- ==================== INTERFACE (COM FALLBACK) ====================
local uiLoaded = pcall(function()
    local K = loadstring(game:HttpGet("https://raw.githubusercontent.com/xHeptc/Kavo-UI-Library/main/source.lua"))()
    local W = K.CreateLib("BruteAnon V6.2", "DarkTheme")
    
    local Tab = W:NewTab("Auto Hacker")
    local Sec = Tab:NewSection("Controle")

    Sec:NewButton("▶ Iniciar Auto-Pilot", "Varre tudo com State Diff", function()
        if getgenv().V6.IsRunning then return print("Já rodando!") end
        task.spawn(getgenv().V6_AutoPilot)
    end)

    Sec:NewButton("⏹ Parar", "Interrompe o scan", function()
        getgenv().V6.IsRunning = false
    end)

    local Rep = W:NewTab("Resultados")
    local Sec2 = Rep:NewSection("Vulnerabilidades Reais")
    Sec2:NewButton("📋 Copiar Relatório", "Copia achados pro clipboard", function()
        if #getgenv().V6.Findings == 0 then return print("Nada encontrado.") end
        local txt = "=== BRUTEANON V6.2 EXPLOITS ===\n\n"
        for _, f in ipairs(getgenv().V6.Findings) do
            txt = txt .. "[CRITICAL] " .. f.Path .. "\n -> " .. tostring(f.Diff) .. "\n\n"
        end
        if setclipboard then setclipboard(txt); print("Relatório copiado!") else print(txt) end
    end)
end)

if not uiLoaded then
    warn("[BRUTE] Kavo UI falhou ao carregar. Criando interface de emergência...")
    local gui = Instance.new("ScreenGui", game:GetService("CoreGui"))
    local btn = Instance.new("TextButton", gui)
    btn.Size = UDim2.new(0, 200, 0, 50)
    btn.Position = UDim2.new(0, 20, 0, 20)
    btn.BackgroundColor3 = Color3.fromRGB(200, 50, 50)
    btn.Text = "Iniciar Auto-Pilot"
    btn.TextColor3 = Color3.new(1,1,1)
    btn.Font = Enum.Font.GothamBold
    btn.MouseButton1Click:Connect(function()
        if getgenv().V6.IsRunning then return print("Já rodando!") end
        btn.Text = "Rodando..."
        task.spawn(getgenv().V6_AutoPilot)
        btn.Text = "Finalizado. Veja o F9."
    end)
end
