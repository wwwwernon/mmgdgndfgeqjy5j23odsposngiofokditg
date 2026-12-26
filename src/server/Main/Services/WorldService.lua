local Players=game:GetService("Players")
local Workspace=game:GetService("Workspace")
local ReplicatedStorage=game:GetService("ReplicatedStorage")
local Config=require(ReplicatedStorage.Shared.Config)
local Blocks=require(ReplicatedStorage.Shared.BlockCatalog)
local Uploaded=require(ReplicatedStorage.Shared.UploadedAssetIds)
local VisualCatalog=require(ReplicatedStorage.Shared.VisualCatalog)
local Generator=require(script.Parent.WorldGenerator)
local AssetResolver=require(script.Parent.AssetResolver)

local WorldService={}
WorldService.__index=WorldService

local function tileKey(x,y) return tostring(x)..":"..tostring(y) end
local function chunkKey(cx,cy) return tostring(cx)..":"..tostring(cy) end
local function makePart(parent,name,size,position,color,material,collide)
    local p=Instance.new("Part")
    p.Name=name
    p.Anchored=true
    p.Size=size
    p.Position=position
    p.Color=color
    p.Material=material or Enum.Material.SmoothPlastic
    p.TopSurface=Enum.SurfaceType.Smooth
    p.BottomSurface=Enum.SurfaceType.Smooth
    p.CanCollide=collide==true
    p.CanTouch=false
    p.CanQuery=false
    p.Parent=parent
    return p
end

-- Wall cells are legacy strings or {near, mid, far}; all depths are preserved.
local function getWallLayers(worldData,x,y)
    local col=worldData and worldData.Walls and worldData.Walls[x+1]
    local entry=col and col[y+1]
    if type(entry)=="table" then return entry end
    if entry and entry~=false then return {entry,false,false} end
    return nil
end

local function hasWall(worldData,x,y)
    local layers=getWallLayers(worldData,x,y)
    if not layers then return false end
    for i=1,3 do if layers[i] and layers[i]~=false then return true end end
    return false
end

local function getWallCategory(worldData,x,y)
    local col=worldData and worldData.WallCategories and worldData.WallCategories[x+1]
    return col and col[y+1] or "mine"
end

function WorldService.new(context)
    local self=setmetatable({},WorldService)
    self.Context=context
    self.Seed=Random.new():NextInteger(1,2147483000)
    self.Data=Generator.Generate(self.Seed)
    self.LoadedChunks={}
    self.PlayerChunks={}
    self.TileDamage={}
    self.HazardTouchAt={}
    self.OpenedChests={}
    self.OpenDoors={}
    self.FluidQueue={}
    self.FluidQueued={}
    self.FluidHead=1
    self.FluidTail=0
    for _,source in ipairs(self.Data.Markers.FluidSources or {}) do
        self:QueueFluid(source.X,source.Y,source.Id,0)
    end
    self.WorldFolder=Workspace:FindFirstChild("GeneratedWorld")
    if self.WorldFolder then self.WorldFolder:Destroy() end
    self.WorldFolder=Instance.new("Folder")
    self.WorldFolder.Name="GeneratedWorld"
    self.WorldFolder.Parent=Workspace
    self.ChunkFolder=Instance.new("Folder")
    self.ChunkFolder.Name="Chunks"
    self.ChunkFolder.Parent=self.WorldFolder
    self.StructureFolder=Instance.new("Folder")
    self.StructureFolder.Name="Structures"
    self.StructureFolder.Parent=self.WorldFolder
    self.MarkerFolder=Instance.new("Folder")
    self.MarkerFolder.Name="Markers"
    self.MarkerFolder.Parent=self.WorldFolder
    self.BackgroundFolder=Instance.new("Folder")
    self.BackgroundFolder.Name="BiomeBackgrounds"
    self.BackgroundFolder.Parent=self.WorldFolder

    self:CreateHubSpawn()
    self:BuildBackgroundImages()

    -- The spawn hub is generated as normal tiles; no gallery/lobby shells are created.
    local hub=self.Data.Markers.Hub
    self:LoadAroundTile(hub.X,hub.Y)
    pcall(function() self:BuildBossAltars() end)
    self:StartChunkUpdater()
    return self
end

function WorldService:RemovePlayer(player)
    self.OpenedChests[player.UserId]=nil
    self.HazardTouchAt[player.UserId]=nil
end

function WorldService:GetTile(x,y)
    if x<0 or x>=Config.World.Width or y<0 or y>=Config.World.Height then return nil end
    return self.Data.Tiles[x+1][y+1]
end

function WorldService:SetTile(x,y,id)
    if x<0 or x>=Config.World.Width or y<0 or y>=Config.World.Height then return false end
    local previous=self.Data.Tiles[x+1][y+1]
    if previous~=id then self.OpenDoors[tileKey(x,y)]=nil end
    self.Data.Tiles[x+1][y+1]=id
    if id=="Water" or id=="Lava" then self:QueueFluid(x,y,id,0) end
    self:RefreshTile(x,y)
    return true
end

function WorldService:ExplodeAt(centerX,centerY,radius,wallStrength)
    centerX=math.floor(tonumber(centerX) or -1)
    centerY=math.floor(tonumber(centerY) or -1)
    radius=math.clamp(math.floor(tonumber(radius) or 5),2,9)
    wallStrength=math.clamp(math.floor(tonumber(wallStrength) or 3),1,3)
    if centerX<0 or centerX>=Config.World.Width or centerY<0 or centerY>=Config.World.Height then return 0 end

    local changed={}
    local removed=0
    for dx=-radius,radius do
        for dy=-radius,radius do
            local x,y=centerX+dx,centerY+dy
            if dx*dx+dy*dy<=radius*radius and x>=0 and x<Config.World.Width and y>=0 and y<Config.World.Height then
                local protected=false
                for _,zone in ipairs(self.Data.Markers.ReservedZones or {}) do
                    if zone.Label=="hub" and x>=zone.X0 and x<=zone.X1 and y>=zone.Y0 and y<=zone.Y1 then
                        protected=true
                        break
                    end
                end
                if not protected then
                    local id=self.Data.Tiles[x+1][y+1]
                    if id and id~="Bedrock" then
                        self.Data.Tiles[x+1][y+1]=nil
                        removed+=1
                        changed[x..":"..y]={x,y}
                    end
                    local wallRemoved=Generator.CarveBackground(self.Data,x,y,wallStrength)
                    if wallRemoved>0 then
                        removed+=wallRemoved
                        changed[x..":"..y]={x,y}
                    end
                end
            end
        end
    end
    for _,point in pairs(changed) do self:RefreshTile(point[1],point[2]) end
    return removed
end

function WorldService:GetBlockDefinition(id)
    return Blocks[id] or Blocks.Stone
end

function WorldService:GetBiome(x)
    x=math.clamp(x,0,Config.World.Width-1)
    return self.Data.Biomes[x+1] or "Rootwood"
end

function WorldService:GetSurfaceY(x)
    x=math.clamp(x,0,Config.World.Width-1)
    return self.Data.Surface[x+1] or Config.World.SurfaceBase
end

function WorldService:GetSpawnPosition()
    local hub=self.Data.Markers.Hub
    -- Return the exact top face of the hub's ground tile; character hip height is added by init.server.lua.
    return Vector3.new(hub.X*Config.TileSize,(hub.Surface+0.5)*Config.TileSize,Config.PlayerZ)
end

function WorldService:CreateHubSpawn()
    local old=Workspace:FindFirstChild("VF_HubSpawn")
    if old then old:Destroy() end

    -- Disable template SpawnLocations so Roblox cannot select a random Studio pad.
    for _,obj in ipairs(Workspace:GetDescendants()) do
        if obj:IsA("SpawnLocation") then
            pcall(function() obj.Enabled=false end)
        end
    end

    local hub=self.Data.Markers.Hub
    local spawn=Instance.new("SpawnLocation")
    spawn.Name="VF_HubSpawn"
    spawn.Anchored=true
    spawn.Size=Vector3.new(Config.TileSize*2,1,Config.TileSize*2)
    spawn.Position=Vector3.new(hub.X*Config.TileSize,(hub.Surface+0.5)*Config.TileSize-0.5,Config.PlayerZ)
    spawn.Transparency=1
    spawn.CanCollide=false
    spawn.CanTouch=false
    spawn.CanQuery=false
    spawn.Neutral=true
    spawn.Duration=0
    spawn.Enabled=true
    spawn.Parent=Workspace
    self.SpawnLocation=spawn
    return spawn
end

function WorldService:BuildBackgroundImages()
    if not self.BackgroundFolder then return end
    self.BackgroundFolder:ClearAllChildren()

    local byBiome=VisualCatalog.Backgrounds and VisualCatalog.Backgrounds.ByBiome or {}
    local fallback=(VisualCatalog.Backgrounds and VisualCatalog.Backgrounds.Fallback) or nil
    local x=0
    while x<Config.World.Width do
        local biome=self.Data.Biomes[x+1] or "Rootwood"
        local x0=x
        while x+1<Config.World.Width and self.Data.Biomes[x+2]==biome do x+=1 end
        local x1=x
        local image=byBiome[biome] or fallback
        if image then
            local surfaceTotal=0
            for column=x0,x1 do surfaceTotal+=self.Data.Surface[column+1] or Config.World.SurfaceBase end
            local averageSurface=math.floor(surfaceTotal/(x1-x0+1))
            local bottomY=math.clamp(averageSurface+2,0,Config.World.Height-1)
            local topY=Config.World.Height-1
            local width=(x1-x0+1)*Config.TileSize
            local height=(topY-bottomY+1)*Config.TileSize
            local panel=Instance.new("Part")
            panel.Name="BiomeBackdrop_"..biome.."_"..x0
            panel.Anchored=true
            panel.Size=Vector3.new(width,height,0.06)
            panel.Position=Vector3.new((x0+x1)*0.5*Config.TileSize,(bottomY+topY)*0.5*Config.TileSize,Config.World.BackgroundZ-0.42)
            panel.Transparency=1
            panel.CanCollide=false
            panel.CanTouch=false
            panel.CanQuery=false
            panel.CastShadow=false
            panel.Parent=self.BackgroundFolder

            local surfaceGui=Instance.new("SurfaceGui")
            surfaceGui.Name="BiomeBackdropGui"
            surfaceGui.Face=Enum.NormalId.Back
            surfaceGui.SizingMode=Enum.SurfaceGuiSizingMode.PixelsPerStud
            surfaceGui.PixelsPerStud=4
            surfaceGui.LightInfluence=0
            surfaceGui.AlwaysOnTop=false
            surfaceGui.Parent=panel

            local picture=Instance.new("ImageLabel")
            picture.Name="BiomeBackdropImage"
            picture.BackgroundTransparency=1
            picture.BorderSizePixel=0
            picture.Size=UDim2.fromScale(1,1)
            picture.Image=image
            picture.ImageColor3=Color3.new(1,1,1)
            picture.ScaleType=Enum.ScaleType.Crop
            picture.ResampleMode=Enum.ResamplerMode.Pixelated
            picture.Parent=surfaceGui
        end
        x=x1+1
    end
end

function WorldService:TileToWorld(x,y,z)
    return Vector3.new(x*Config.TileSize,y*Config.TileSize,z or Config.VisualZ)
end

function WorldService:WorldToTile(position)
    local size=Config.TileSize
    return math.floor(position.X/size+0.5),math.floor(position.Y/size+0.5)
end

function WorldService:QueueFluid(x,y,fluid,sideDistance)
    if fluid~="Water" and fluid~="Lava" then return end
    if x<0 or x>=Config.World.Width or y<0 or y>=Config.World.Height then return end
    local key=tileKey(x,y)
    if self.FluidQueued[key] then return end
    self.FluidQueued[key]=true
    self.FluidTail+=1
    self.FluidQueue[self.FluidTail]={X=x,Y=y,Id=fluid,SideDistance=sideDistance or 0}
end

function WorldService:StepFluids()
    local budget=48
    local processed=0
    while processed<budget and self.FluidHead<=self.FluidTail do
        local node=self.FluidQueue[self.FluidHead]
        self.FluidQueue[self.FluidHead]=nil
        self.FluidHead+=1
        processed+=1
        local x,y,id=node.X,node.Y,node.Id
        self.FluidQueued[tileKey(x,y)]=nil
        if self:GetTile(x,y)==id then
            local belowY=y-1
            if belowY>=1 and self:GetTile(x,belowY)==nil then
                self:SetTile(x,belowY,id)
                self:QueueFluid(x,belowY,id,node.SideDistance)
            elseif (node.SideDistance or 0)<6 then
                local first=((x+y)%2==0) and -1 or 1
                for _,direction in ipairs({first,-first}) do
                    local nx=x+direction
                    local supportId=self:GetTile(nx,y-1)
                    local support=supportId and Blocks[supportId]
                    if nx>=0 and nx<Config.World.Width and self:GetTile(nx,y)==nil
                        and ((support and support.Solid and not support.Liquid) or supportId==id) then
                        self:SetTile(nx,y,id)
                        self:QueueFluid(nx,y,id,(node.SideDistance or 0)+1)
                    end
                end
            end
        end
    end
    if self.FluidHead>self.FluidTail then
        self.FluidQueue={}
        self.FluidHead=1
        self.FluidTail=0
    elseif self.FluidHead>128 then
        local remaining={}
        for i=self.FluidHead,self.FluidTail do
            local node=self.FluidQueue[i]
            if node then remaining[#remaining+1]=node end
        end
        self.FluidQueue=remaining
        self.FluidHead=1
        self.FluidTail=#remaining
    end

    for _,player in ipairs(Players:GetPlayers()) do
        local character=player.Character
        local root=character and character:FindFirstChild("HumanoidRootPart")
        local humanoid=character and character:FindFirstChildOfClass("Humanoid")
        if root and humanoid and humanoid.Health>0 then
            local tx,ty=self:WorldToTile(root.Position)
            local inWater=self:GetTile(tx,ty)=="Water" or self:GetTile(tx,ty-1)=="Water"
            if inWater then
                humanoid:ChangeState(Enum.HumanoidStateType.Swimming)
                local velocity=root.AssemblyLinearVelocity
                local vertical=humanoid.Jump and 5.5 or math.max(velocity.Y,-2.0)
                root.AssemblyLinearVelocity=Vector3.new(velocity.X,vertical,0)
            elseif humanoid:GetState()==Enum.HumanoidStateType.Swimming then
                humanoid:ChangeState(Enum.HumanoidStateType.Running)
            end
        end
    end
end

function WorldService:_getChunkFolder(cx,cy)
    return self.LoadedChunks[chunkKey(cx,cy)]
end

function WorldService:_connectHazard(part,damage)
    if not damage or damage<=0 then return end
    part.CanTouch=true
    part.Touched:Connect(function(hit)
        local character=hit and hit:FindFirstAncestorOfClass("Model")
        local player=character and Players:GetPlayerFromCharacter(character)
        local humanoid=character and character:FindFirstChildOfClass("Humanoid")
        if not player or not humanoid or humanoid.Health<=0 then return end
        local now=os.clock()
        local last=self.HazardTouchAt[player.UserId] or 0
        if now-last<0.9 then return end
        self.HazardTouchAt[player.UserId]=now
        humanoid:TakeDamage(damage)
    end)
end

function WorldService:_renderCell(parent,x,y,blockId)
    local blockDef=blockId and Blocks[blockId] or nil
    if blockId and not blockDef then
        warn("[World] Unknown block ID in generator: "..tostring(blockId).."; using Stone cube")
        blockId="Stone"
        blockDef=Blocks.Stone
    end

    local cell=Instance.new("Folder")
    cell.Name="Cell_"..x.."_"..y
    cell:SetAttribute("GridX",x)
    cell:SetAttribute("GridY",y)
    cell:SetAttribute("BlockId",blockId or "Air")
    cell.Parent=parent

    if (not blockDef or not blockDef.Solid or blockDef.Liquid) then
        local wallLayers=getWallLayers(self.Data,x,y)
        local category=getWallCategory(self.Data,x,y)
        if wallLayers and wallLayers[1] and wallLayers[1]~=false then
            local surfaceY=self:GetSurfaceY(x)
            local depthFactor=math.clamp((surfaceY-y)/math.max(1,surfaceY-14),0,1)
            AssetResolver:CreateWall(cell,wallLayers[1],x,y,Config.TileSize,Config.World.BackgroundZ,category,depthFactor)
        end
    end
    if not blockId or not blockDef then return cell end

    if blockDef and blockDef.Door then
        cell:SetAttribute("DoorOpen",self.OpenDoors[tileKey(x,y)]==true)
    end
    local visualZ=(blockDef and blockDef.Decorative and Config.DecorZ) or Config.VisualZ
    local visual=AssetResolver:CreateVisual(cell,blockId,x,y,Config.TileSize,blockDef,visualZ)
    if visual then
        visual:SetAttribute("GridX",x)
        visual:SetAttribute("GridY",y)
        visual:SetAttribute("BlockId",blockId)
        if blockDef.Platform and visual:IsA("BasePart") then
            visual.Size=Vector3.new(Config.TileSize,Config.TileSize*0.11,Config.VisualDepth)
            visual.Position=Vector3.new(x*Config.TileSize,y*Config.TileSize+Config.TileSize*0.5-Config.TileSize*0.055,Config.VisualZ)
        end
    end

    if blockId=="Lantern" or blockId=="SoulLantern" or blockId=="JackOLantern" or blockId=="Spawner" then
        local lightPart=visual and (visual:IsA("BasePart") and visual or visual:FindFirstChildWhichIsA("BasePart",true))
        if lightPart then
            local point=Instance.new("PointLight")
            point.Name="PixelWorldLight"
            point.Color=(blockId=="SoulLantern" and Color3.fromRGB(100,190,255))
                or (blockId=="Spawner" and Color3.fromRGB(181,93,255))
                or (blockId=="JackOLantern" and Color3.fromRGB(255,132,62))
                or Color3.fromRGB(255,205,126)
            point.Brightness=blockId=="Spawner" and 1.5 or 1.1
            point.Range=blockId=="Spawner" and 12 or 9
            point.Shadows=true
            point.Parent=lightPart
            local flame=AssetResolver:GetEffect("flame")
            if flame and (blockId=="Lantern" or blockId=="SoulLantern" or blockId=="JackOLantern") then
                local emitter=Instance.new("ParticleEmitter")
                emitter.Name="PixelFlame"
                emitter.Texture=flame
                emitter.Rate=4
                emitter.Lifetime=NumberRange.new(0.25,0.5)
                emitter.Speed=NumberRange.new(0.15,0.6)
                emitter.Size=NumberSequence.new({NumberSequenceKeypoint.new(0,0.18),NumberSequenceKeypoint.new(1,0)})
                emitter.LightEmission=0.8
                emitter.Parent=lightPart
            end
        end
    end

    if blockId=="Chest" then
        local anchor=Instance.new("Part")
        anchor.Name="CacheInteraction"
        anchor.Anchored=true
        anchor.Size=Vector3.new(Config.TileSize*1.1,Config.TileSize*1.1,Config.ColliderDepth)
        anchor.Position=Vector3.new(x*Config.TileSize,y*Config.TileSize,Config.PlayerZ)
        anchor.Transparency=1
        anchor.CanCollide=false; anchor.CanTouch=false; anchor.CanQuery=false
        anchor.Parent=cell
        local prompt=Instance.new("ProximityPrompt")
        prompt.Name="OpenCache"
        prompt.ActionText="Open cache"
        prompt.ObjectText="Expedition supply"
        prompt.KeyboardKeyCode=Enum.KeyCode.F
        prompt.HoldDuration=0.25
        prompt.MaxActivationDistance=Config.TileSize*4
        prompt.RequiresLineOfSight=false
        prompt.Parent=anchor
        prompt.Triggered:Connect(function(player)
            if self:GetTile(x,y)~="Chest" then return end
            local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
            if not root or not self:CanInteract(player,x,y,Config.TileSize*4.5) then return end
            self.OpenedChests[player.UserId]=self.OpenedChests[player.UserId] or {}
            local chestKey=tileKey(x,y)
            if self.OpenedChests[player.UserId][chestKey] then
                self.Context.ProfileService:Notify(player,"This cache is already empty in this expedition.","Info")
                return
            end
            self.OpenedChests[player.UserId][chestKey]=true
            local rng=Random.new(self.Seed+x*109+y*7919+player.UserId%997)
            local depth,height=self:GetDepthHeight(player)
            local pool
            if height>22 then pool={"SkyBloom","Cloudstone","CanopyFiber","TempleFragment"}
            elseif depth>90 then pool={"CinderShard","HollowCrystal","AncientShard","Coal"}
            elseif depth>45 then pool={"IronOre","GoldOre","AncientShard","RootBark"}
            else pool={"CopperOre","Coal","Wood","Fiber","SlimeGel"} end
            if depth<26 and (self:GetBiome(x)=="Rootwood" or self:GetBiome(x)=="Frost" or self:GetBiome(x)=="Verdant") and rng:NextNumber()<0.42 then
                pool={"Apple","Bread","SweetBerries","Carrot","Wheat"}
            elseif depth<45 and self:GetBiome(x)=="Glowfen" and rng:NextNumber()<0.35 then
                pool={"GlowBerries","CookedBeef","SweetBerries","BakedPotato"}
            end
            local rewardCount=rng:NextInteger(2,4)
            local grants={}
            for i=1,rewardCount do
                local itemId=pool[rng:NextInteger(1,#pool)]
                local amount=(itemId=="AncientShard" or itemId=="HollowCrystal" or itemId=="TempleFragment") and 1 or rng:NextInteger(2,5)
                grants[itemId]=(grants[itemId] or 0)+amount
            end
            for itemId,amount in pairs(grants) do self.Context.ProfileService:AddItem(player,itemId,amount) end
            self.Context.ProfileService:Notify(player,"Cache opened: supplies recovered.","Success")
            self.Context.ProfileService:Send(player)
        end)
    end

    if blockId=="BarrelCommon" or blockId=="BarrelUncommon" or blockId=="BarrelRare" or blockId=="BarrelEpic" then
        local anchor=Instance.new("Part")
        anchor.Name="BarrelInteraction"
        anchor.Anchored=true
        anchor.Size=Vector3.new(Config.TileSize*1.1,Config.TileSize*1.1,Config.ColliderDepth)
        anchor.Position=Vector3.new(x*Config.TileSize,y*Config.TileSize,Config.PlayerZ)
        anchor.Transparency=1
        anchor.CanCollide=false; anchor.CanTouch=false; anchor.CanQuery=false
        anchor.Parent=cell
        local prompt=Instance.new("ProximityPrompt")
        prompt.Name="OpenDungeonBarrel"
        prompt.ActionText="Search barrel"
        prompt.ObjectText=blockDef.Name or "Dungeon barrel"
        prompt.KeyboardKeyCode=Enum.KeyCode.F
        prompt.HoldDuration=0.25
        prompt.MaxActivationDistance=Config.TileSize*4
        prompt.RequiresLineOfSight=false
        prompt.Parent=anchor
        prompt.Triggered:Connect(function(player)
            if self:GetTile(x,y)~=blockId or not self:CanInteract(player,x,y,Config.TileSize*4.5) then return end
            if self.Context.LootService then
                self.Context.LootService:OpenDungeonBarrel(player,x,y,blockId,self:GetBiome(x),math.max(0,self:GetSurfaceY(x)-y),self.Seed)
            end
            self:SetTile(x,y,nil)
        end)
    end

    -- Doors open and close automatically from player proximity; no key prompt is needed.

    if blockDef.Platform then
        local platform=Instance.new("Part")
        platform.Name="PlatformCollision"
        platform.Anchored=true
        platform.Size=Vector3.new(Config.TileSize,0.18,Config.ColliderDepth)
        platform.Position=Vector3.new(x*Config.TileSize,y*Config.TileSize+Config.TileSize*0.5-0.09,Config.ColliderZ)
        platform.Transparency=1
        platform.CanCollide=true; platform.CanTouch=(blockDef.Hazard or 0)>0; platform.CanQuery=true
        platform:SetAttribute("GridX",x); platform:SetAttribute("GridY",y); platform:SetAttribute("BlockId",blockId)
        platform.Parent=cell
        if (blockDef.Hazard or 0)>0 then self:_connectHazard(platform,blockDef.Hazard) end
    elseif blockDef.Solid and not blockDef.Liquid
        and not (blockDef.Door and self.OpenDoors[tileKey(x,y)]==true) then
        local collider=Instance.new("Part")
        collider.Name="Collision"
        collider.Anchored=true
        collider.Size=Vector3.new(Config.TileSize,blockDef.Door and Config.TileSize*2 or Config.TileSize,Config.ColliderDepth)
        collider.Position=Vector3.new(x*Config.TileSize,y*Config.TileSize+(blockDef.Door and Config.TileSize*0.5 or 0),Config.ColliderZ)
        collider.Transparency=1; collider.CastShadow=false
        collider.CanCollide=true; collider.CanTouch=(blockDef.Hazard or 0)>0; collider.CanQuery=true
        collider:SetAttribute("GridX",x); collider:SetAttribute("GridY",y); collider:SetAttribute("BlockId",blockId)
        collider.Parent=cell
        if (blockDef.Hazard or 0)>0 then self:_connectHazard(collider,blockDef.Hazard) end
    elseif blockDef.Liquid then
        local liquid=nil
        if visual and visual:IsA("BasePart") then liquid=visual
        elseif visual then liquid=visual:FindFirstChildWhichIsA("BasePart",true) end
        if liquid then
            liquid.CanCollide=false; liquid.CanTouch=false; liquid.CanQuery=false
            liquid.Transparency=0.28
            liquid.Material=blockId=="Lava" and Enum.Material.Neon or Enum.Material.Glass
            liquid.Color=blockId=="Lava" and Color3.fromRGB(255,87,24) or Color3.fromRGB(70,157,205)
            liquid.Size=Vector3.new(Config.TileSize,Config.TileSize,Config.VisualDepth)
            liquid.Position=Vector3.new(x*Config.TileSize,y*Config.TileSize,Config.VisualZ)
            for _,decal in ipairs(liquid:GetChildren()) do if decal:IsA("Decal") then decal.Transparency=0.28 end end
        end
        if (blockDef.Hazard or 0)>0 then
            local trigger=Instance.new("Part")
            trigger.Name="LiquidHazard"
            trigger.Anchored=true
            trigger.Size=Vector3.new(Config.TileSize,Config.TileSize,Config.ColliderDepth)
            trigger.Position=Vector3.new(x*Config.TileSize,y*Config.TileSize,Config.ColliderZ)
            trigger.Transparency=1
            trigger.CanCollide=false; trigger.CanTouch=true; trigger.CanQuery=false
            trigger.Parent=cell
            self:_connectHazard(trigger,blockDef.Hazard)
        end
    else
        local query=Instance.new("Part")
        query.Name="QueryTarget"
        query.Anchored=true
        query.Size=Vector3.new(Config.TileSize,Config.TileSize,Config.ColliderDepth)
        query.Position=Vector3.new(x*Config.TileSize,y*Config.TileSize,Config.ColliderZ)
        query.Transparency=1
        query.CanCollide=false; query.CanTouch=false; query.CanQuery=not (blockDef.Decorative or blockDef.NonMineable)
        query:SetAttribute("GridX",x); query:SetAttribute("GridY",y); query:SetAttribute("BlockId",blockId)
        query.Parent=cell
    end
    return cell
end

function WorldService:LoadChunk(cx,cy)
    local key=chunkKey(cx,cy)
    if self.LoadedChunks[key] then return self.LoadedChunks[key] end
    local x0=cx*Config.World.ChunkSize
    local y0=cy*Config.World.ChunkSize
    if x0>=Config.World.Width or x0+Config.World.ChunkSize<=0 or y0>=Config.World.Height or y0+Config.World.ChunkSize<=0 then return nil end
    local folder=Instance.new("Folder")
    folder.Name="Chunk_"..cx.."_"..cy
    folder:SetAttribute("ChunkX",cx)
    folder:SetAttribute("ChunkY",cy)
    folder.Parent=self.ChunkFolder
    self.LoadedChunks[key]=folder
    for x=math.max(0,x0),math.min(Config.World.Width-1,x0+Config.World.ChunkSize-1) do
        for y=math.max(0,y0),math.min(Config.World.Height-1,y0+Config.World.ChunkSize-1) do
            local blockId=self:GetTile(x,y)
            if blockId or hasWall(self.Data,x,y) then self:_renderCell(folder,x,y,blockId) end
        end
    end
    return folder
end

function WorldService:UnloadChunk(cx,cy)
    local key=chunkKey(cx,cy)
    local folder=self.LoadedChunks[key]
    if folder then
        folder:Destroy()
        self.LoadedChunks[key]=nil
    end
end

function WorldService:LoadAroundTile(tileX,tileY)
    local cx=math.floor(tileX/Config.World.ChunkSize)
    local cy=math.floor(tileY/Config.World.ChunkSize)
    for dx=-Config.World.RenderRadiusX,Config.World.RenderRadiusX do
        for dy=-Config.World.RenderRadiusY,Config.World.RenderRadiusY do
            self:LoadChunk(cx+dx,cy+dy)
        end
    end
end

function WorldService:RefreshTile(x,y)
    local cx=math.floor(x/Config.World.ChunkSize)
    local cy=math.floor(y/Config.World.ChunkSize)
    local folder=self:_getChunkFolder(cx,cy)
    if not folder then return end
    local name="Cell_"..x.."_"..y
    local old=folder:FindFirstChild(name)
    if old then old:Destroy() end
    local id=self:GetTile(x,y)
    if id or hasWall(self.Data,x,y) then self:_renderCell(folder,x,y,id) end
end

function WorldService:EnsureChunksForCharacter(character)
    local root=character and character:FindFirstChild("HumanoidRootPart")
    if not root then return end
    local x,y=self:WorldToTile(root.Position)
    self:LoadAroundTile(x,y)
end

function WorldService:UpdateChunksForPlayers()
    local wanted={}
    for _,player in ipairs(Players:GetPlayers()) do
        local character=player.Character
        local root=character and character:FindFirstChild("HumanoidRootPart")
        if root then
            local tx,ty=self:WorldToTile(root.Position)
            local cx=math.floor(tx/Config.World.ChunkSize)
            local cy=math.floor(ty/Config.World.ChunkSize)
            for dx=-Config.World.RenderRadiusX,Config.World.RenderRadiusX do
                for dy=-Config.World.RenderRadiusY,Config.World.RenderRadiusY do
                    local x,y=cx+dx,cy+dy
                    if x>=0 and y>=0 and x*Config.World.ChunkSize<Config.World.Width and y*Config.World.ChunkSize<Config.World.Height then
                        local key=chunkKey(x,y)
                        wanted[key]=true
                        self:LoadChunk(x,y)
                    end
                end
            end
        end
    end
    for key,folder in pairs(self.LoadedChunks) do
        if not wanted[key] then
            local cx=folder:GetAttribute("ChunkX") or 0
            local cy=folder:GetAttribute("ChunkY") or 0
            local keep=false
            for _,player in ipairs(Players:GetPlayers()) do
                local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
                if root then
                    local tx,ty=self:WorldToTile(root.Position)
                    local pcx=math.floor(tx/Config.World.ChunkSize)
                    local pcy=math.floor(ty/Config.World.ChunkSize)
                    if math.abs(pcx-cx)<=Config.World.UnloadRadiusX and math.abs(pcy-cy)<=Config.World.UnloadRadiusY then keep=true; break end
                end
            end
            if not keep then self:UnloadChunk(cx,cy) end
        end
    end
end

function WorldService:UpdateAutomaticDoors()
    local tileSize=Config.TileSize
    local openCandidates={}
    local playerRoots={}

    for _,player in ipairs(Players:GetPlayers()) do
        local character=player.Character
        local root=character and character:FindFirstChild("HumanoidRootPart")
        local humanoid=character and character:FindFirstChildOfClass("Humanoid")
        if root and humanoid and humanoid.Health>0 then
            table.insert(playerRoots,root)
            local tx,ty=self:WorldToTile(root.Position)
            for dx=-3,3 do
                for dy=-2,2 do
                    local x,y=tx+dx,ty+dy
                    local id=self:GetTile(x,y)
                    local def=id and Blocks[id]
                    if def and def.Door then
                        local doorPosition=Vector3.new(x*tileSize,y*tileSize+tileSize*0.5,root.Position.Z)
                        local offset=root.Position-doorPosition
                        if math.abs(offset.X)<=tileSize*1.7 and math.abs(offset.Y)<=tileSize*1.55 then
                            openCandidates[tileKey(x,y)]={X=x,Y=y}
                        end
                    end
                end
            end
        end
    end

    local function playerNear(x,y,distance)
        local doorPosition=Vector3.new(x*tileSize,y*tileSize+tileSize*0.5,Config.PlayerZ)
        for _,root in ipairs(playerRoots) do
            local offset=root.Position-doorPosition
            if math.abs(offset.X)<=distance and math.abs(offset.Y)<=distance then return true end
        end
        return false
    end

    for key,isOpen in pairs(self.OpenDoors) do
        if isOpen and not openCandidates[key] then
            local sx,sy=string.match(key,"^(-?%d+):(-?%d+)$")
            local x,y=tonumber(sx),tonumber(sy)
            if not x or not y or not playerNear(x,y,tileSize*2.35) then
                self.OpenDoors[key]=nil
                if x and y then self:RefreshTile(x,y) end
            end
        end
    end

    for key,door in pairs(openCandidates) do
        if self.OpenDoors[key]~=true then
            self.OpenDoors[key]=true
            self:RefreshTile(door.X,door.Y)
        end
    end
end

function WorldService:StartChunkUpdater()
    task.spawn(function()
        while self.WorldFolder and self.WorldFolder.Parent do
            self:UpdateChunksForPlayers()
            self:UpdateAutomaticDoors()
            self:StepFluids()
            task.wait(0.35)
        end
    end)
end

function WorldService:BuildBossAltars()
    for _,boss in ipairs(self.Data.Markers.Bosses) do
        local altar=makePart(self.MarkerFolder,"BossAltar_"..boss.Id,Vector3.new(Config.TileSize*1.1,Config.TileSize*0.65,7),Vector3.new(boss.X*Config.TileSize,boss.Y*Config.TileSize-Config.TileSize*0.9,Config.VisualZ+Config.VisualDepth*0.7),Color3.fromRGB(117,87,63),Enum.Material.Slate,true)
        altar:SetAttribute("BossId",boss.Id)
        local prompt=Instance.new("ProximityPrompt")
        prompt.ActionText="Challenge Guardian"
        prompt.ObjectText=boss.Room
        prompt.KeyboardKeyCode=Enum.KeyCode.F
        prompt.HoldDuration=0.5
        prompt.MaxActivationDistance=15
        prompt.Parent=altar
        prompt.Triggered:Connect(function(player)
            if self.Context.EnemyService then self.Context.EnemyService:SpawnBoss(player,boss.Id) end
        end)
    end
end

function WorldService:GetStationNear(player,stationId)
    local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    if not root then return false end
    local targetId=stationId=="Workbench" and "CraftingTable" or stationId
    local range=Config.TileSize*5
    for _,marker in ipairs(self.Data.Markers.Stations) do
        if marker.Id==stationId then
            local pos=Vector3.new(marker.X*Config.TileSize,marker.Y*Config.TileSize,Config.PlayerZ)
            if (root.Position-pos).Magnitude<=range then return true end
        end
    end
    for _,folder in ipairs(self.ChunkFolder:GetChildren()) do
        for _,cell in ipairs(folder:GetChildren()) do
            if cell:IsA("Folder") and cell:GetAttribute("BlockId")==targetId then
                local x=cell:GetAttribute("GridX") or 0
                local y=cell:GetAttribute("GridY") or 0
                local pos=Vector3.new(x*Config.TileSize,y*Config.TileSize,Config.PlayerZ)
                if (root.Position-pos).Magnitude<=range then return true end
            end
        end
    end
    return false
end

function WorldService:CanInteract(player,x,y,range)
    local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    if not root then return false end
    local pos=Vector3.new(x*Config.TileSize,y*Config.TileSize,Config.PlayerZ)
    return (root.Position-pos).Magnitude <= (range or Config.Mining.Reach)
end

function WorldService:StartExpedition(player)
    player:SetAttribute("InExpedition",true)
    local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    if root then self:LoadAroundTile(self:WorldToTile(root.Position)) end
end

function WorldService:GetDepthHeight(player)
    local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    if not root then return 0,0 end
    local _,tileY=self:WorldToTile(root.Position)
    local surface=self:GetSurfaceY(math.floor(root.Position.X/Config.TileSize+0.5))
    return math.max(0,surface-tileY),math.max(0,tileY-surface)
end

return WorldService