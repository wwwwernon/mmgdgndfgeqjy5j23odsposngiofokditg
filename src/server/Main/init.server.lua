-- Server bootstrap: single shared world, server-authoritative digging/combat, persistent player progression.
local Players=game:GetService("Players")
Players.CharacterAutoLoads=false
local ReplicatedStorage=game:GetService("ReplicatedStorage")
local RunService=game:GetService("RunService")
local Lighting=game:GetService("Lighting")

local Config=require(ReplicatedStorage.Shared.Config)
local ItemCatalog=require(ReplicatedStorage.Shared.ItemCatalog)
local ProfileServiceClass=require(script:WaitForChild("Services"):WaitForChild("ProfileService"))
local LootServiceClass=require(script:WaitForChild("Services"):WaitForChild("LootService"))
local QuestServiceClass=require(script:WaitForChild("Services"):WaitForChild("QuestService"))
local WorldServiceClass=require(script:WaitForChild("Services"):WaitForChild("WorldService"))
local MiningServiceClass=require(script:WaitForChild("Services"):WaitForChild("MiningService"))
local CraftingServiceClass=require(script:WaitForChild("Services"):WaitForChild("CraftingService"))
local EnemyServiceClass=require(script:WaitForChild("Services"):WaitForChild("EnemyService"))
local CombatServiceClass=require(script:WaitForChild("Services"):WaitForChild("CombatService"))
local MobilityServiceClass=require(script:WaitForChild("Services"):WaitForChild("MobilityService"))

local function getOrCreate(parent,className,name)
    local found=parent:FindFirstChild(name)
    if found and found.ClassName==className then return found end
    if found then found:Destroy() end
    local obj=Instance.new(className)
    obj.Name=name
    obj.Parent=parent
    return obj
end

local remotes=getOrCreate(ReplicatedStorage,"Folder","FrontierRemotes")
local actionRemote=getOrCreate(remotes,"RemoteEvent","Action")
local stateRemote=getOrCreate(remotes,"RemoteEvent","State")
local notifyRemote=getOrCreate(remotes,"RemoteEvent","Notify")
local context={ActionRemote=actionRemote,StateRemote=stateRemote,NotifyRemote=notifyRemote}

context.ProfileService=ProfileServiceClass.new(context)
context.QuestService=QuestServiceClass.new(context)
context.LootService=LootServiceClass.new(context)
context.WorldService=WorldServiceClass.new(context)
context.MiningService=MiningServiceClass.new(context)
context.CraftingService=CraftingServiceClass.new(context)
context.EnemyService=EnemyServiceClass.new(context)
context.CombatService=CombatServiceClass.new(context)
context.MobilityService=MobilityServiceClass.new(context)

-- Ravenlok-inspired voxel lighting: warm key light, cool ambient shadows and restrained glow.
-- Roblox does not expose custom HLSL/GLSL shaders; these native post effects are the supported equivalent.
Lighting.ClockTime=16.8
Lighting.Brightness=2.25
Lighting.GlobalShadows=true
Lighting.ShadowSoftness=0.32
Lighting.Ambient=Color3.fromRGB(91,91,119)
Lighting.OutdoorAmbient=Color3.fromRGB(134,139,166)
Lighting.FogColor=Color3.fromRGB(103,91,139)
Lighting.FogStart=760
Lighting.FogEnd=2050
Lighting.EnvironmentDiffuseScale=0.42
Lighting.EnvironmentSpecularScale=0.34
Lighting.ExposureCompensation=0.08
pcall(function() Lighting.Technology=Enum.Technology.Future end)

local colorGrade=Lighting:FindFirstChild("VF_ColorGrade") or Instance.new("ColorCorrectionEffect")
colorGrade.Name="VF_ColorGrade"
colorGrade.Brightness=0.005
colorGrade.Contrast=0.14
colorGrade.Saturation=0.18
colorGrade.TintColor=Color3.fromRGB(255,244,238)
colorGrade.Parent=Lighting

local pixelBloom=Lighting:FindFirstChild("VF_PixelBloom") or Instance.new("BloomEffect")
pixelBloom.Name="VF_PixelBloom"
pixelBloom.Intensity=0.28
pixelBloom.Size=24
pixelBloom.Threshold=1.12
pixelBloom.Parent=Lighting

local sunRays=Lighting:FindFirstChild("VF_SunRays") or Instance.new("SunRaysEffect")
sunRays.Name="VF_SunRays"
sunRays.Intensity=0.075
sunRays.Spread=0.82
sunRays.Parent=Lighting

local atmosphere=Lighting:FindFirstChild("VF_Atmosphere") or Lighting:FindFirstChildOfClass("Atmosphere") or Instance.new("Atmosphere")
atmosphere.Name="VF_Atmosphere"
atmosphere.Density=0.2
atmosphere.Offset=0.12
atmosphere.Color=Color3.fromRGB(205,195,231)
atmosphere.Decay=Color3.fromRGB(78,68,112)
atmosphere.Glare=0.16
atmosphere.Haze=1.25
atmosphere.Parent=Lighting

local function leaderstats(player,profile)
    local folder=Instance.new("Folder")
    folder.Name="leaderstats"
    folder.Parent=player
    local depth=Instance.new("IntValue")
    depth.Name="BestDepth"
    depth.Value=profile.BestDepth or 0
    depth.Parent=folder
    local height=Instance.new("IntValue")
    height.Name="BestHeight"
    height.Value=profile.BestHeight or 0
    height.Parent=folder
end

local function configureCharacter(player,character)
    if character:GetAttribute("VF_Configured") then return end
    character:SetAttribute("VF_Configured",true)
    -- Anchor the root immediately if Roblox has already created it; otherwise anchor it as soon as it appears.
    local root=character:FindFirstChild("HumanoidRootPart") or character:WaitForChild("HumanoidRootPart",8)
    local humanoid=character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid",8)
    if not humanoid or not root then return end
    root.Anchored=true
    root.AssemblyLinearVelocity=Vector3.zero
    local waitStart=os.clock()
    while player.Parent and player:GetAttribute("ProfileReady")~=true and os.clock()-waitStart<20 do task.wait(0.1) end
    if not player.Parent then return end
    player:SetAttribute("VF_RespawnQueued",false)

    humanoid.WalkSpeed=Config.Movement.WalkSpeed
    humanoid.UseJumpPower=true
    humanoid.JumpPower=Config.Movement.JumpPower
    humanoid.AutoRotate=false
    humanoid.MaxHealth=120
    humanoid.Health=humanoid.MaxHealth
    humanoid.DisplayDistanceType=Enum.HumanoidDisplayDistanceType.None
    humanoid:SetStateEnabled(Enum.HumanoidStateType.Climbing,false)
    humanoid:SetStateEnabled(Enum.HumanoidStateType.Swimming,true)

    -- Pin Roblox's respawn service to the same fixed hub SpawnLocation on every life.
    player.RespawnLocation=context.WorldService.SpawnLocation

    -- Load the real hub chunk, then override any initial/default character placement before release.
    local hub=context.WorldService.Data.Markers.Hub
    local ground=context.WorldService:GetSpawnPosition()
    local standingHeight=humanoid.HipHeight+root.Size.Y*0.5+0.08
    local spawn=Vector3.new(ground.X,ground.Y+standingHeight,ground.Z)
    context.WorldService:LoadAroundTile(hub.X,hub.Y)
    root.Anchored=true
    root.CFrame=CFrame.new(spawn)
    root.AssemblyLinearVelocity=Vector3.zero
    task.wait(0.18)
    if root.Parent then
        root.CFrame=CFrame.new(spawn)
        root.AssemblyLinearVelocity=Vector3.zero
        root.Anchored=false
    end
    player:SetAttribute("InExpedition",true)
    player:SetAttribute("WorldSeed",context.WorldService.Seed)
    humanoid.Died:Connect(function()
        if player:GetAttribute("VF_RespawnQueued") then return end
        player:SetAttribute("VF_RespawnQueued",true)
        task.delay(Players.RespawnTime, function()
            if player.Parent then
                player.RespawnLocation=context.WorldService.SpawnLocation
                player:LoadCharacter()
            end
        end)
    end)
end

local function onPlayerAdded(player)
    player:SetAttribute("ProfileReady",false)
    -- Set before the first CharacterAdded; keep it assigned for every automatic respawn.
    player.RespawnLocation=context.WorldService.SpawnLocation
    player.CharacterAdded:Connect(function(character)
        task.spawn(configureCharacter,player,character)
    end)
    task.spawn(function()
        local profile=context.ProfileService:Load(player)
        context.QuestService:Initialize(player)
        if not player.Parent then return end
        leaderstats(player,profile)
        player:SetAttribute("BestDepth",profile.BestDepth or 0)
        player:SetAttribute("BestHeight",profile.BestHeight or 0)
        player:SetAttribute("ProfileReady",true)
        player.RespawnLocation=context.WorldService.SpawnLocation
        context.ProfileService:Send(player)
        notifyRemote:FireClient(player,{Message="Fresh expedition seed generated. The hub and the full dig world are one continuous map.",Kind="Info"})
        if player.Character then task.spawn(configureCharacter,player,player.Character)
        else player:LoadCharacter() end
    end)
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _,player in ipairs(Players:GetPlayers()) do task.spawn(onPlayerAdded,player) end

Players.PlayerRemoving:Connect(function(player)
    context.ProfileService:Remove(player)
    context.MiningService:RemovePlayer(player)
    context.EnemyService:RemovePlayer(player)
    context.MobilityService:RemovePlayer(player)
    context.WorldService:RemovePlayer(player)
end)

local actionCooldown={}
local function allowed(player,action,delay)
    actionCooldown[player]=actionCooldown[player] or {}
    local now=os.clock()
    if now-(actionCooldown[player][action] or 0)<delay then return false end
    actionCooldown[player][action]=now
    return true
end

actionRemote.OnServerEvent:Connect(function(player,action,a,b,c)
    if type(action)~="string" then return end
    if not player:GetAttribute("ProfileReady") then return end
    if action=="Mine" then
        if allowed(player,"Mine",0.08) then context.MiningService:Mine(player,a,b) end
    elseif action=="Place" then
        if allowed(player,"Place",0.1) then context.MiningService:Place(player,a,b,c) end
    elseif action=="Craft" then
        if allowed(player,"Craft",0.3) then
            local ok,message=context.CraftingService:Craft(player,a)
            if not ok then context.ProfileService:Notify(player,message or "Cannot craft","Warning") end
        end
    elseif action=="Attack" then
        context.CombatService:Attack(player,a)
    elseif action=="Grapple" then
        context.MobilityService:Grapple(player,a)
    elseif action=="Glide" then
        if not context.MobilityService:Glide(player) then context.ProfileService:Notify(player,"A glider/wings and a ready cooldown are required.","Warning") end
    elseif action=="Dash" then
        context.MobilityService:Dash(player,a)
    elseif action=="Equip" then
        if type(a)=="string" and #a<=40 then
            if context.ProfileService:Equip(player,a) then
                context.ProfileService:Notify(player,"Equipped "..a..".","Success")
            else
                context.ProfileService:Notify(player,"Item cannot be equipped.","Warning")
            end
        end
    elseif action=="UseItem" then
        if allowed(player,"UseItem",0.45) and type(a)=="string" then
            if not context.ProfileService:UseItem(player,a) then context.ProfileService:Notify(player,"This item cannot be used right now.","Warning") end
        end
    elseif action=="RequestState" then
        if allowed(player,"RequestState",0.5) then context.ProfileService:Send(player) end
    elseif action=="StartExpedition" then
        context.WorldService:StartExpedition(player)
        context.ProfileService:Notify(player,"You are already in the shared world. The expedition flag only tracks exploration.","Info")
    end
end)

local accumulator=0
RunService.Heartbeat:Connect(function(dt)
    accumulator+=dt
    if accumulator<0.6 then return end
    accumulator=0
    for _,player in ipairs(Players:GetPlayers()) do
        local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
        local humanoid=player.Character and player.Character:FindFirstChildOfClass("Humanoid")
        if root and humanoid and humanoid.Health>0 then
            local velocity=root.AssemblyLinearVelocity
            if math.abs(velocity.Z)>0.02 then root.AssemblyLinearVelocity=Vector3.new(velocity.X,velocity.Y,0) end
            if math.abs(root.Position.Z-Config.PlayerZ)>Config.Movement.PlaneTolerance then
                local cf=root.CFrame
                root.CFrame=CFrame.new(root.Position.X,root.Position.Y,Config.PlayerZ)*cf.Rotation
            end
            local depth,height=context.WorldService:GetDepthHeight(player)
            player:SetAttribute("CurrentDepth",depth)
            player:SetAttribute("CurrentHeight",height)
            local profile=context.ProfileService:Get(player)
            if profile then
                local oldDepth=profile.BestDepth or 0
                local oldHeight=profile.BestHeight or 0
                context.QuestService:CheckMilestones(player,depth,height)
                if profile.BestDepth~=oldDepth or profile.BestHeight~=oldHeight then
                    player:SetAttribute("BestDepth",profile.BestDepth)
                    player:SetAttribute("BestHeight",profile.BestHeight)
                    local stats=player:FindFirstChild("leaderstats")
                    if stats then
                        local d=stats:FindFirstChild("BestDepth")
                        local h=stats:FindFirstChild("BestHeight")
                        if d then d.Value=profile.BestDepth end
                        if h then h.Value=profile.BestHeight end
                    end
                    context.ProfileService:Send(player)
                end
            end
        end
    end
end)

task.spawn(function()
    while true do task.wait(75); context.ProfileService:SaveAll() end
end)

game:BindToClose(function()
    context.ProfileService:SaveAll()
    task.wait(1.5)
end)

print("[VerticalFrontier] Generated one continuous world. Seed="..tostring(context.WorldService.Seed))
