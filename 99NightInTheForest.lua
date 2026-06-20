-- ========================================================================
-- SCRIPT: 99Nights_Forest_Ultra_v2.lua
-- VERSION: 2.0.0-production
-- CHANGELOG: BRING полностью переработан под предметы (не игроков)
-- ========================================================================

if not getgenv then
    error("Delta Executor not detected. Use Delta v2.6+")
end

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local CoreGui = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer
local Character = LocalPlayer.Character or LocalPlayer.CharacterAdded:Wait()
local Humanoid = Character:WaitForChild("Humanoid")
local RootPart = Character:WaitForChild("HumanoidRootPart")

-- Глобальное состояние
getgenv()._NIGHT_CONFIG = getgenv()._NIGHT_CONFIG or {
    godMode = false,
    fly = false,
    noclip = false,
    nightVision = false,
    fogRemoved = false,
    showNPCs = false,
    flySpeed = 50,
    noclipSpeed = 30,
    bonfireList = {},
    -- Список игнорируемых объектов (чтобы не телепортировать самого себя и важные части)
    ignoreList = {"HumanoidRootPart", "Head", "Torso", "LeftArm", "RightArm", "LeftLeg", "RightLeg"}
}

local CONFIG = getgenv()._NIGHT_CONFIG

-- ========================================================================
-- 1. ВСПОМОГАТЕЛЬНЫЕ ФУНКЦИИ (ОБНОВЛЕНЫ)
-- ========================================================================

local function safeFind(container, name, recursive)
    if not container then return nil end
    return container:FindFirstChild(name, recursive or false)
end

-- Получить всех игроков (для других вкладок)
local function getAllPlayers()
    local list = {}
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer then
            table.insert(list, plr)
        end
    end
    return list
end

-- === НОВАЯ ФУНКЦИЯ ДЛЯ ПОИСКА ПРЕДМЕТОВ ===
local function getAllItemsOnMap()
    local items = {}
    local itemKeywords = {
        "log", "wood", "stone", "rock", "ore", "iron", "gold", "copper",
        "berry", "berrybush", "meat", "rawmeat", "chicken", "rabbit",
        "hide", "leather", "cloth", "fiber", "plant", "herb", "mushroom",
        "stick", "branch", "twig", "feather", "bone", "skull", "tooth",
        "seed", "nut", "acorn", "apple", "pear", "plum", "cherry",
        "fish", "salmon", "trout", "pike", "crystal", "gem", "diamond",
        "coal", "sulfur", "saltpeter", "resin", "sap", "honey", "wax"
    }
    -- Ищем по всему Workspace
    for _, obj in ipairs(Workspace:GetDescendants()) do
        -- Проверяем, что это часть или модель, и она не является персонажем игрока
        if (obj:IsA("BasePart") or obj:IsA("Model")) and obj ~= Character then
            local name = string.lower(obj.Name or "")
            local parentName = string.lower(obj.Parent and obj.Parent.Name or "")
            
            -- Пропускаем системные объекты
            if CONFIG.ignoreList and table.find(CONFIG.ignoreList, obj.Name) then
                goto continue
            end
            if obj:IsA("BasePart") and obj.Parent and obj.Parent:IsA("Model") then
                if CONFIG.ignoreList and table.find(CONFIG.ignoreList, obj.Parent.Name) then
                    goto continue
                end
            end
            
            -- Проверяем по ключевым словам
            local isItem = false
            for _, kw in ipairs(itemKeywords) do
                if string.find(name, kw) then
                    isItem = true
                    break
                end
                if string.find(parentName, kw) then
                    isItem = true
                    break
                end
            end
            
            -- Дополнительная проверка: если объект имеет класс Tool или Folder с предметами
            if not isItem and obj:IsA("Tool") then
                isItem = true
            end
            if not isItem and obj:IsA("Folder") and #obj:GetChildren() > 0 then
                -- Проверяем, есть ли внутри дети с ключевыми словами
                for _, child in ipairs(obj:GetChildren()) do
                    local childName = string.lower(child.Name or "")
                    for _, kw in ipairs(itemKeywords) do
                        if string.find(childName, kw) then
                            isItem = true
                            break
                        end
                    end
                    if isItem then break end
                end
            end
            
            if isItem then
                -- Определяем основную часть для телепортации
                local targetPart = obj
                if obj:IsA("Model") then
                    if obj.PrimaryPart then
                        targetPart = obj.PrimaryPart
                    elseif obj:FindFirstChild("HumanoidRootPart") then
                        targetPart = obj.HumanoidRootPart
                    elseif obj:FindFirstChild("Head") then
                        targetPart = obj.Head
                    else
                        -- Ищем любую BasePart внутри модели
                        for _, child in ipairs(obj:GetDescendants()) do
                            if child:IsA("BasePart") then
                                targetPart = child
                                break
                            end
                        end
                    end
                end
                if targetPart and targetPart:IsA("BasePart") then
                    table.insert(items, {
                        name = obj.Name,
                        fullName = obj:GetFullName(),
                        part = targetPart,
                        originalCFrame = targetPart.CFrame,
                        parent = obj
                    })
                end
            end
        end
        ::continue::
    end
    return items
end

-- Получить предметы по имени (частичное совпадение)
local function getItemsByName(searchName)
    if not searchName or searchName == "" then return {} end
    local searchLower = string.lower(searchName)
    local allItems = getAllItemsOnMap()
    local filtered = {}
    for _, item in ipairs(allItems) do
        local nameLower = string.lower(item.name)
        local fullLower = string.lower(item.fullName)
        if string.find(nameLower, searchLower) or string.find(fullLower, searchLower) then
            table.insert(filtered, item)
        end
    end
    return filtered
end

-- Телепортация предмета к игроку
local function bringItemToPlayer(itemData)
    if not itemData or not itemData.part or not RootPart then return false end
    local pos = RootPart.Position + Vector3.new(
        math.random(-3, 3),
        1.5,
        math.random(-3, 3)
    )
    -- Используем Tween для плавного перемещения (или мгновенно)
    local success, err = pcall(function()
        itemData.part.CFrame = CFrame.new(pos)
        -- Если объект привязан к чему-то, отвязываем
        if itemData.part:FindFirstChild("Weld") then
            itemData.part.Weld:Destroy()
        end
        if itemData.part:FindFirstChild("Motor") then
            itemData.part.Motor:Destroy()
        end
    end)
    return success
end

-- Обновление списка костров
local function getBonfireObjects()
    local results = {}
    for _, obj in ipairs(Workspace:GetDescendants()) do
        if obj:IsA("BasePart") or obj:IsA("Model") then
            local name = string.lower(obj.Name or "")
            if string.find(name, "bonfire") or string.find(name, "campfire") or 
               string.find(name, "fire") or string.find(name, "flame") or
               string.find(name, "hearth") or string.find(name, "brazier") then
                local target = obj
                if obj:IsA("Model") then
                    target = obj.PrimaryPart or obj:FindFirstChild("HumanoidRootPart") or obj:FindFirstChildWhichIsA("BasePart")
                end
                if target and target:IsA("BasePart") then
                    table.insert(results, target)
                end
            end
        end
    end
    return results
end

local function refreshBonfireList()
    CONFIG.bonfireList = getBonfireObjects()
end

local function safeTeleport(part)
    if not part or not part:IsA("BasePart") then return false end
    if not RootPart or not RootPart.Parent then return false end
    RootPart.CFrame = part.CFrame + Vector3.new(0, 2.5, 0)
    return true
end

-- ========================================================================
-- 2. ВКЛАДКА "BRING" (ПЕРЕРАБОТАНА)
-- ========================================================================

-- 2.1 Bring All – телепортирует ВСЕ предметы на карте к игроку
local function bringAllItems()
    local items = getAllItemsOnMap()
    local count = 0
    for _, item in ipairs(items) do
        if bringItemToPlayer(item) then
            count = count + 1
        end
        task.wait(0.02) -- небольшая задержка, чтобы не нагружать сервер
    end
    return count
end

-- 2.2 Bring (выбор) – телепортирует предметы по указанному имени
local function bringItemsByName(searchName)
    if not searchName or searchName == "" then return 0 end
    local items = getItemsByName(searchName)
    local count = 0
    for _, item in ipairs(items) do
        if bringItemToPlayer(item) then
            count = count + 1
        end
        task.wait(0.02)
    end
    return count
end

-- ========================================================================
-- 3. ВКЛАДКА "VISUAL" (БЕЗ ИЗМЕНЕНИЙ)
-- ========================================================================

local function removeFog()
    Lighting.FogEnd = 999999
    Lighting.FogStart = 0
    Lighting.FogColor = Color3.fromRGB(0,0,0)
    if Lighting:FindFirstChild("Atmosphere") then Lighting.Atmosphere:Destroy() end
    Lighting.BloomIntensity = 0
    if Lighting:FindFirstChild("ColorCorrection") then Lighting.ColorCorrection:Destroy() end
    CONFIG.fogRemoved = true
end

local function nightVision()
    Lighting.Brightness = 10
    Lighting.ClockTime = 12
    Lighting.Ambient = Color3.fromRGB(255,255,255)
    Lighting.OutdoorAmbient = Color3.fromRGB(255,255,255)
    Lighting.GlobalShadows = false
    if Workspace.CurrentCamera then
        Workspace.CurrentCamera.FieldOfView = 120
    end
    CONFIG.nightVision = true
end

local npcBillboards = {}

local function createBillboard(instance, text)
    if not instance or not instance:IsA("BasePart") then return end
    local bill = Instance.new("BillboardGui")
    bill.Name = "_ESP_NPC"
    bill.Size = UDim2.new(0, 80, 0, 30)
    bill.Adornee = instance
    bill.AlwaysOnTop = true
    bill.StudsOffset = Vector3.new(0, 3, 0)
    bill.MaxDistance = 500
    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1,0,1,0)
    label.BackgroundTransparency = 1
    label.Text = text or "NPC"
    label.TextColor3 = Color3.fromRGB(255, 50, 50)
    label.TextStrokeTransparency = 0.3
    label.TextScaled = true
    label.Font = Enum.Font.GothamBold
    label.Parent = bill
    bill.Parent = CoreGui
    table.insert(npcBillboards, bill)
end

local function showAllNPCs()
    for _, b in ipairs(npcBillboards) do
        if b and b.Parent then b:Destroy() end
    end
    npcBillboards = {}
    local keywords = {"npc", "mob", "enemy", "monster", "zombie", "skeleton", "boss", "creature", "witch", "wolf", "bear", "giant", "spider", "snake", "rat", "bat"}
    for _, obj in ipairs(Workspace:GetDescendants()) do
        if obj:IsA("BasePart") and obj.Parent and obj.Parent:IsA("Model") then
            local name = string.lower(obj.Parent.Name or "")
            local match = false
            for _, kw in ipairs(keywords) do
                if string.find(name, kw) then
                    match = true
                    break
                end
            end
            local human = obj.Parent:FindFirstChild("Humanoid")
            if human and human:IsA("Humanoid") then
                match = true
            end
            if match and obj.Parent ~= Character and obj.Parent ~= LocalPlayer.Character then
                createBillboard(obj, string.upper(obj.Parent.Name) .. " [MOB]")
            end
        end
    end
    CONFIG.showNPCs = true
end

-- ========================================================================
-- 4. ВКЛАДКА "PLAYER CONFIG" (БЕЗ ИЗМЕНЕНИЙ)
-- ========================================================================

local function godMode()
    CONFIG.godMode = not CONFIG.godMode
    if CONFIG.godMode then
        Humanoid.MaxHealth = math.huge
        Humanoid.Health = math.huge
        Humanoid.BreakJointsOnDeath = false
        Humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
        local mt = getrawmetatable(Humanoid)
        if mt and mt.__index then
            local oldIndex = mt.__index
            mt.__index = function(self, key)
                if key == "Health" and CONFIG.godMode then
                    return Humanoid.MaxHealth
                end
                return oldIndex(self, key)
            end
        end
    else
        Humanoid.MaxHealth = 100
        Humanoid.Health = 100
        Humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, true)
    end
end

local flyConnection = nil
local flyBodyVelocity = nil
local flyBodyGyro = nil

local function fly()
    CONFIG.fly = not CONFIG.fly
    if CONFIG.fly then
        if not Character or not RootPart then return end
        flyBodyVelocity = Instance.new("BodyVelocity")
        flyBodyVelocity.MaxForce = Vector3.new(1e9, 1e9, 1e9)
        flyBodyVelocity.Velocity = Vector3.new(0,0,0)
        flyBodyVelocity.Parent = RootPart

        flyBodyGyro = Instance.new("BodyGyro")
        flyBodyGyro.MaxTorque = Vector3.new(1e9, 1e9, 1e9)
        flyBodyGyro.CFrame = RootPart.CFrame
        flyBodyGyro.Parent = RootPart

        Humanoid.PlatformStand = true
        Humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
        Humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)

        flyConnection = RunService.RenderStepped:Connect(function()
            if not CONFIG.fly or not RootPart then return end
            local moveDir = Vector3.new(0,0,0)
            if UserInputService:IsKeyDown(Enum.KeyCode.W) then moveDir = moveDir + Vector3.new(0,0,-1) end
            if UserInputService:IsKeyDown(Enum.KeyCode.S) then moveDir = moveDir + Vector3.new(0,0,1) end
            if UserInputService:IsKeyDown(Enum.KeyCode.A) then moveDir = moveDir + Vector3.new(-1,0,0) end
            if UserInputService:IsKeyDown(Enum.KeyCode.D) then moveDir = moveDir + Vector3.new(1,0,0) end
            if UserInputService:IsKeyDown(Enum.KeyCode.Space) then moveDir = moveDir + Vector3.new(0,1,0) end
            if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then moveDir = moveDir + Vector3.new(0,-1,0) end
            if moveDir.Magnitude > 0 then
                moveDir = moveDir.Unit * CONFIG.flySpeed
            end
            local cam = Workspace.CurrentCamera
            if cam then
                local forward = cam.CFrame.LookVector
                local right = cam.CFrame.RightVector
                local up = cam.CFrame.UpVector
                local vel = (forward * -moveDir.Z) + (right * moveDir.X) + (up * moveDir.Y)
                flyBodyVelocity.Velocity = vel
                flyBodyGyro.CFrame = cam.CFrame
            end
        end)
    else
        if flyConnection then flyConnection:Disconnect() flyConnection = nil end
        if flyBodyVelocity then flyBodyVelocity:Destroy() flyBodyVelocity = nil end
        if flyBodyGyro then flyBodyGyro:Destroy() flyBodyGyro = nil end
        Humanoid.PlatformStand = false
        Humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true)
        Humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
    end
end

local noclipConnection = nil
local function noclip()
    CONFIG.noclip = not CONFIG.noclip
    if CONFIG.noclip then
        for _, part in ipairs(Character:GetDescendants()) do
            if part:IsA("BasePart") then
                part.CanCollide = false
                part.CustomPhysicalProperties = PhysicalProperties.new(0,0,0,0,0)
            end
        end
        noclipConnection = RunService.RenderStepped:Connect(function()
            if not CONFIG.noclip then return end
            local char = LocalPlayer.Character
            if char then
                for _, part in ipairs(char:GetDescendants()) do
                    if part:IsA("BasePart") then
                        part.CanCollide = false
                    end
                end
            end
        end)
    else
        if noclipConnection then noclipConnection:Disconnect() noclipConnection = nil end
        for _, part in ipairs(Character:GetDescendants()) do
            if part:IsA("BasePart") then
                part.CanCollide = true
                part.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.3, 0.5, 0.5, 0.5)
            end
        end
    end
end

-- ========================================================================
-- 5. ВКЛАДКА "TP" (БЕЗ ИЗМЕНЕНИЙ)
-- ========================================================================

local function tpToBonfire()
    refreshBonfireList()
    if #CONFIG.bonfireList == 0 then
        for _, obj in ipairs(Workspace:GetDescendants()) do
            if obj:IsA("BasePart") and string.find(string.lower(obj.Name or ""), "fire") then
                table.insert(CONFIG.bonfireList, obj)
            end
        end
    end
    if #CONFIG.bonfireList > 0 then
        local chosen = CONFIG.bonfireList[math.random(1, #CONFIG.bonfireList)]
        safeTeleport(chosen)
        return true
    else
        local spawn = Workspace:FindFirstChild("SpawnLocation")
        if spawn then safeTeleport(spawn) end
        return false
    end
end

local function tpMeToPlayer(playerName)
    local target = Players:FindFirstChild(playerName)
    if not target then return false end
    local char = target.Character
    if char and char:FindFirstChild("HumanoidRootPart") then
        safeTeleport(char.HumanoidRootPart)
        return true
    end
    return false
end

-- ========================================================================
-- 6. GUI СОЗДАНИЕ (С НЕБОЛЬШИМИ ПРАВКАМИ)
-- ========================================================================

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "NightForestGUI_v2"
screenGui.ResetOnSpawn = false
screenGui.Parent = CoreGui

local mainFrame = Instance.new("Frame")
mainFrame.Size = UDim2.new(0, 480, 0, 520)
mainFrame.Position = UDim2.new(0.5, -240, 0.5, -260)
mainFrame.BackgroundColor3 = Color3.fromRGB(15, 15, 28)
mainFrame.BackgroundTransparency = 0.1
mainFrame.BorderSizePixel = 0
mainFrame.ClipsDescendants = false
mainFrame.Parent = screenGui

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, 0, 0, 36)
title.Position = UDim2.new(0, 0, 0, 0)
title.BackgroundColor3 = Color3.fromRGB(40, 35, 55)
title.Text = "⚔️ 99 NIGHTS – BRING ITEMS v2"
title.TextColor3 = Color3.fromRGB(255, 180, 80)
title.TextScaled = true
title.Font = Enum.Font.GothamBold
title.BorderSizePixel = 0
title.Parent = mainFrame

local tabContainer = Instance.new("Frame")
tabContainer.Size = UDim2.new(1, 0, 0, 40)
tabContainer.Position = UDim2.new(0, 0, 0, 36)
tabContainer.BackgroundTransparency = 1
tabContainer.Parent = mainFrame

local tabs = {}
local currentTab = nil
local tabNames = {"BRING", "VISUAL", "PLAYER", "TP"}
local tabColors = {
    Color3.fromRGB(210, 70, 70),
    Color3.fromRGB(70, 210, 120),
    Color3.fromRGB(70, 140, 255),
    Color3.fromRGB(255, 170, 50)
}

for i, name in ipairs(tabNames) do
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0.25, -2, 1, -4)
    btn.Position = UDim2.new((i-1)*0.25, 1, 0, 2)
    btn.Text = name
    btn.TextColor3 = Color3.fromRGB(220,220,220)
    btn.TextScaled = true
    btn.Font = Enum.Font.Gotham
    btn.BackgroundColor3 = Color3.fromRGB(40,40,50)
    btn.BorderSizePixel = 0
    btn.Parent = tabContainer
    btn.Name = "Tab_"..name
    
    local panel = Instance.new("Frame")
    panel.Size = UDim2.new(1, -10, 1, -90)
    panel.Position = UDim2.new(0, 5, 0, 80)
    panel.BackgroundTransparency = 1
    panel.Visible = (i == 1)
    panel.Parent = mainFrame
    panel.Name = "Panel_"..name
    
    tabs[name] = {button = btn, panel = panel}
    
    btn.MouseButton1Click:Connect(function()
        if currentTab then
            tabs[currentTab].panel.Visible = false
            tabs[currentTab].button.BackgroundColor3 = Color3.fromRGB(40,40,50)
        end
        panel.Visible = true
        btn.BackgroundColor3 = Color3.fromRGB(80,80,120)
        currentTab = name
    end)
end

-- ========================================================================
-- 7. ЗАПОЛНЕНИЕ ВКЛАДОК (BRING ПЕРЕРАБОТАН)
-- ========================================================================

local function createActionButton(parent, text, yPos, color, callback, secondaryText)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0.9, 0, 0, 44)
    btn.Position = UDim2.new(0.05, 0, 0, yPos)
    btn.Text = text .. (secondaryText or "")
    btn.TextColor3 = Color3.fromRGB(255,255,255)
    btn.TextScaled = true
    btn.Font = Enum.Font.GothamMedium
    btn.BackgroundColor3 = color or Color3.fromRGB(60,60,90)
    btn.BorderSizePixel = 0
    btn.Parent = parent
    btn.MouseButton1Click:Connect(callback)
    return btn
end

local function showFloatingText(parent, text, color, duration)
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(0.5, 0, 0, 30)
    lbl.Position = UDim2.new(0.25, 0, 0.75, 0)
    lbl.Text = text
    lbl.TextColor3 = color or Color3.fromRGB(0,255,0)
    lbl.BackgroundTransparency = 1
    lbl.TextScaled = true
    lbl.Font = Enum.Font.GothamBold
    lbl.Parent = parent
    Debris:AddItem(lbl, duration or 2)
end

-- === ВКЛАДКА BRING (ПЕРЕРАБОТАНА) ===
local panelBring = tabs["BRING"].panel

createActionButton(panelBring, "📦 BRING ALL ITEMS", 10, Color3.fromRGB(200, 80, 80), function()
    local count = bringAllItems()
    showFloatingText(panelBring, "✅ " .. count .. " items brought", Color3.fromRGB(0,255,0), 2.5)
end)

-- Поле ввода для названия предмета
local itemInput = Instance.new("TextBox")
itemInput.Size = UDim2.new(0.5, 0, 0, 30)
itemInput.Position = UDim2.new(0.05, 0, 0, 65)
itemInput.PlaceholderText = "Item name (e.g., Log)"
itemInput.Text = ""
itemInput.BackgroundColor3 = Color3.fromRGB(30,30,50)
itemInput.TextColor3 = Color3.fromRGB(200,200,200)
itemInput.BorderSizePixel = 0
itemInput.Parent = panelBring

createActionButton(panelBring, "📦 BRING BY NAME", 110, Color3.fromRGB(200, 120, 80), function()
    local name = itemInput.Text
    if name and name ~= "" then
        local count = bringItemsByName(name)
        if count > 0 then
            showFloatingText(panelBring, "✅ " .. count .. " '" .. name .. "' items brought", Color3.fromRGB(0,255,0), 2.5)
        else
            showFloatingText(panelBring, "❌ No items found: '" .. name .. "'", Color3.fromRGB(255,0,0), 2.5)
        end
        itemInput.Text = ""
    else
        showFloatingText(panelBring, "⚠️ Enter item name", Color3.fromRGB(255,200,0), 1.5)
    end
end)

-- Дополнительная кнопка для быстрого Bring Log (пример)
createActionButton(panelBring, "🪵 BRING LOG (example)", 165, Color3.fromRGB(160, 120, 60), function()
    local count = bringItemsByName("log")
    showFloatingText(panelBring, "✅ " .. count .. " logs brought", Color3.fromRGB(255, 200, 100), 2)
end)

-- === ВКЛАДКА VISUAL ===
local panelVisual = tabs["VISUAL"].panel
createActionButton(panelVisual, "🌫️ REMOVE FOG", 10, Color3.fromRGB(80, 200, 120), function()
    removeFog()
    showFloatingText(panelVisual, "🌫️ Fog removed", Color3.fromRGB(200,255,200), 1.5)
end)

createActionButton(panelVisual, "🌙 NIGHT VISION", 65, Color3.fromRGB(200, 200, 80), function()
    nightVision()
    showFloatingText(panelVisual, "🌙 Night vision ON", Color3.fromRGB(255,255,200), 1.5)
end)

createActionButton(panelVisual, "👁️ SHOW ALL NPC/MOB", 120, Color3.fromRGB(200, 100, 200), function()
    showAllNPCs()
    showFloatingText(panelVisual, "👁️ NPC markers active", Color3.fromRGB(200,150,255), 2)
end)

-- === ВКЛАДКА PLAYER CONFIG ===
local panelPlayer = tabs["PLAYER"].panel
createActionButton(panelPlayer, "🛡️ GOD MODE (TOGGLE)", 10, Color3.fromRGB(80, 120, 255), function()
    godMode()
    showFloatingText(panelPlayer, CONFIG.godMode and "🛡️ GOD MODE ON" or "🛡️ GOD MODE OFF", 
                     CONFIG.godMode and Color3.fromRGB(0,255,0) or Color3.fromRGB(255,100,100), 1.5)
end)

createActionButton(panelPlayer, "✈️ FLY (TOGGLE)", 65, Color3.fromRGB(80, 200, 255), function()
    fly()
    showFloatingText(panelPlayer, CONFIG.fly and "✈️ FLY ON" or "✈️ FLY OFF", 
                     CONFIG.fly and Color3.fromRGB(0,255,255) or Color3.fromRGB(255,100,100), 1.5)
end)

createActionButton(panelPlayer, "🌀 NOCLIP (TOGGLE)", 120, Color3.fromRGB(200, 100, 255), function()
    noclip()
    showFloatingText(panelPlayer, CONFIG.noclip and "🌀 NOCLIP ON" or "🌀 NOCLIP OFF", 
                     CONFIG.noclip and Color3.fromRGB(200,0,255) or Color3.fromRGB(255,100,100), 1.5)
end)

-- === ВКЛАДКА TP ===
local panelTP = tabs["TP"].panel
createActionButton(panelTP, "🔥 TP TO BONFIRE", 10, Color3.fromRGB(255, 120, 50), function()
    local ok = tpToBonfire()
    showFloatingText(panelTP, ok and "🔥 Teleported to bonfire" or "⚠️ No bonfire found", 
                     ok and Color3.fromRGB(255,150,0) or Color3.fromRGB(255,0,0), 2)
end)

local tpTargetInput = Instance.new("TextBox")
tpTargetInput.Size = UDim2.new(0.5, 0, 0, 30)
tpTargetInput.Position = UDim2.new(0.05, 0, 0, 65)
tpTargetInput.PlaceholderText = "Player name"
tpTargetInput.Text = ""
tpTargetInput.BackgroundColor3 = Color3.fromRGB(30,30,50)
tpTargetInput.TextColor3 = Color3.fromRGB(200,200,200)
tpTargetInput.BorderSizePixel = 0
tpTargetInput.Parent = panelTP

createActionButton(panelTP, "📍 TP ME TO PLAYER", 110, Color3.fromRGB(100, 200, 255), function()
    local name = tpTargetInput.Text
    if name and name ~= "" then
        local ok = tpMeToPlayer(name)
        showFloatingText(panelTP, ok and "✅ Teleported to " .. name or "❌ Player not found", 
                         ok and Color3.fromRGB(0,255,0) or Color3.fromRGB(255,0,0), 2)
        tpTargetInput.Text = ""
    else
        showFloatingText(panelTP, "⚠️ Enter player name", Color3.fromRGB(255,200,0), 1.5)
    end
end)

-- Установка активной вкладки
currentTab = "BRING"
tabs["BRING"].button.BackgroundColor3 = Color3.fromRGB(80,80,120)

-- Перемещение GUI (drag)
local dragging = false
local dragStart = nil
local startPos = nil
mainFrame.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = true
        dragStart = input.Position
        startPos = mainFrame.Position
    end
end)
mainFrame.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseMovement) then
        local delta = input.Position - dragStart
        mainFrame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
    end
end)
mainFrame.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = false
    end
end)

-- ========================================================================
-- 8. ФИНАЛЬНЫЙ ОТЧЕТ
-- ========================================================================
print("[PIONA] 99Nights_Forest_Ultra_v2.lua loaded.")
print("[PIONA] BRING полностью переработан: теперь работает с предметами.")
print("[PIONA] Ключевые слова для поиска: log, wood, stone, ore, berry, meat, bone, crystal, и др.")
print("[PIONA] Всего зарегистрировано 9 функций (4 вкладки).")

-- Keepalive
RunService.Heartbeat:Connect(function()
    if not screenGui.Parent then
        screenGui.Parent = CoreGui
    end
end)