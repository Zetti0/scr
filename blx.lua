--[[ BruteAnon V6 - Full Auto Fuzzer ]]--
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local WS = workspace
local LP = Players.LocalPlayer
local HttpService = game:GetService("HttpService")

getgenv().V6 = {
    SpyLogs = {},
    Targets = {},
    TargetMap = {},
    Findings = {},
    IsRunning = false,
    ActiveLoop = nil
}

-- 1. SNAPSHOT & STATE DIFF
function getgenv().V6_Snap()
    local s = {}
    for _, v in ipairs(LP:GetDescendants()) do
        if v:IsA("NumberValue") or v:IsA("IntValue") or v:IsA("StringValue") then
            s[v:GetFullName()] = v.Value
        elseif v:IsA("Tool") then
            s["Tool_" .. v.Name] = (s["Tool_" .. v.Name] or 0) + 1
        end
    end
    return s
end

function getgenv().V6_Diff(old, new)
    local diffs = {}
    for k, v in pairs(old) do
        if type(v) == "number" and type(new[k]) == "number" and new[k] > v then
            table.insert(diffs, k .. " (" .. v .. " -> " .. new[k] .. ")")
        elseif not new[k] and type(v) == "number" then
            table.insert(diffs, k .. " (Removido)")
        end
    end
    return diffs
end

-- 2. SNIFFER
pcall(function()
    local oldNamecall
    oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
        local method = getnamecallmethod()
        if not checkcaller() and (method == "FireServer" or method == "InvokeServer") then
            local args = {...}
            args.n = select("#", ...)
            local path = self:GetFullName()
            getgenv().V6.SpyLogs[path] = getgenv().V6.SpyLogs[path] or {}
            table.insert(getgenv().V6.SpyLogs[path], args)
            if #getgenv().V6.SpyLogs[path] > 30 then table.remove(getgenv().V6.SpyLogs[path], 1) end
        end
        return oldNamecall(self, ...)
    end)
end)

-- 3. PAYLOADS
function getgenv().V6_GenPayloads(origArgs)
    local p = {}
    if origArgs then
        local mut = {}
        for i = 1, origArgs.n do
            local arg = origArgs[i]
            if type(arg) == "number" then table.insert(mut, -999999)
            elseif type(arg) == "string" then table.insert(mut, string.rep("A", 50000))
            elseif type(arg) == "table" then table.insert(mut, {Exploit = true, Money = 99999})
            else table.insert(mut, arg) end
        end
        table.insert(p, {N = "Mutação", A = mut})
    end
    table.insert(p, {N = "Bypass", A = {}})
    table.insert(p, {N = "Negative", A = {-999999}})
    table.insert(p, {N = "Overflow", A = {string.rep("X", 50000)}})
    table.insert(p, {N = "TableInj", A = {{Money = 99999, Level = 2500}}})
    table.insert(p, {N = "NaN", A = {0/0}})
    table.insert(p, {N = "Inf", A = {math.huge}})
    table.insert(p, {N = "LuaInj", A = {"loadstring('print(1)')()"}})
    return p
end

-- 4. AUTO FUZZER
function getgenv().V6_Fuzz(remote, callback)
    task.spawn(function()
        local path = remote:GetFullName()
        local origArgs = getgenv().V6.SpyLogs[path] and getgenv().V6.SpyLogs[path][#getgenv().V6.SpyLogs[path]]
        local payloads = getgenv().V6_GenPayloads(origArgs)
        local before = getgenv().V6_Snap()
        
        for _, p in ipairs(payloads) do
            if not getgenv().V6.IsRunning then break end
            callback("Enviando: " .. p.N)
            pcall(function()
                if remote:IsA("RemoteEvent") then remote:FireServer(unpack(p.A))
                else task.spawn(function() remote:InvokeServer(unpack(p.A)) end) end
            end)
            task.wait(0.4)
        end
        
        local after = getgenv().V6_Snap()
        local diffs = getgenv().V6_Diff(before, after)
        
        if #diffs > 0 then
            local detail = table.concat(diffs, " | ")
            table.insert(getgenv().V6.Findings, {Remote = path, Diff = detail})
            callback("🚨 CRÍTICO: " .. detail)
        else
            callback("✅ Seguro.")
        end
    end)
end

function getgenv().V6_Auto()
    getgenv().V6.IsRunning = true
    getgenv().V6.Findings = {}
    local remotes = {}
    for _, v in ipairs(RS:GetDescendants()) do
        if v:IsA("RemoteEvent") or v:IsA("RemoteFunction") then table.insert(remotes, v) end
    end
    print("[AUTO] Testando " .. #remotes .. " remotes...")
    
    for i, remote in ipairs(remotes) do
        if not getgenv().V6.IsRunning then break end
        print("[" .. i .. "/" .. #remotes .. "] " .. remote.Name)
        getgenv().V6_Fuzz(remote, function(m) print("  " .. m) end)
        task.wait(0.5)
    end
    print("[AUTO] Fim. Achados: " .. #getgenv().V6.Findings)
    getgenv().V6.IsRunning = false
end

-- 5. UI (KAVO + FALLBACK)
local success, err = pcall(function()
    local K = loadstring(game:HttpGet("https://raw.githubusercontent.com/xHeptc/Kavo-UI-Library/main/source.lua"))()
    local W = K.CreateLib("BruteAnon V6", "DarkTheme")
    local Tab = W:NewTab("Auto Hacker")
    local Sec = Tab:NewSection("Controle")
    Sec:NewButton("▶ Iniciar Auto-Pilot", "Varre tudo com State Diff", function()
        if getgenv().V6.IsRunning then return print("Já rodando!") end
        task.spawn(getgenv().V6_Auto)
    end)
    Sec:NewButton("⏹ Parar", "Interrompe", function() getgenv().V6.IsRunning = false end)
    
    local Rep = W:NewTab("Resultados")
    local Sec2 = Rep:NewSection("Vulnerabilidades Reais")
    Sec2:NewButton("📋 Copiar Relatório", "Copia pro clipboard", function()
        if #getgenv().V6.Findings == 0 then return print("Nada encontrado.") end
        local txt = "=== BRUTEANON V6 ===\n\n"
        for _, f in ipairs(getgenv().V6.Findings) do txt = txt .. f.Remote .. "\n -> " .. f.Diff .. "\n\n" end
        if setclipboard then setclipboard(txt) print("Copiado!") else print(txt) end
    end)
end)

if not success then
    warn("[BRUTE] Kavo falhou. Criando UI de emergência...")
    local gui = Instance.new("ScreenGui")
    gui.Parent = gethui and gethui() or game:GetService("CoreGui")
    local btn = Instance.new("TextButton", gui)
    btn.Size = UDim2.new(0, 200, 0, 50)
    btn.Position = UDim2.new(0, 20, 0, 20)
    btn.BackgroundColor3 = Color3.fromRGB(200, 50, 50)
    btn.Text = "▶ Iniciar Auto-Pilot"
    btn.TextColor3 = Color3.new(1,1,1)
    btn.Font = Enum.Font.GothamBold
    btn.MouseButton1Click:Connect(function()
        if getgenv().V6.IsRunning then return print("Já rodando!") end
        btn.Text = "Rodando..."
        task.spawn(getgenv().V6_Auto)
        btn.Text = "▶ Iniciar Auto-Pilot"
    end)
end
print("[BRUTE] V6 Carregado com sucesso.")
