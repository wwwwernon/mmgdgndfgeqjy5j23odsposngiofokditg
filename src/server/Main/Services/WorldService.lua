local Players=game:GetService("Players")
local Workspace=game:GetService("Workspace")
local ReplicatedStorage=game:GetService("ReplicatedStorage")
local Config=require(ReplicatedStorage.Shared.Config)
local Blocks=require(ReplicatedStorage.Shared.BlockCatalog)
local Uploaded=require(ReplicatedStorage.Shared.UploadedAssetIds)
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

-- Extract a wall ID from either:
--   * new 3-layer format: Walls[x][y] = {near, mid, far}  -> returns near layer (may be false/nil)
--   * legacy string format: Walls[x][y] = "StoneWall"     -> returns as-is
local function getWallId(worldData,x,y)
    local col=worldData and worldData.Walls and worldData.Walls[x+1]
    if not col then return nil end
    local entry=col[y+1]
    if not entry then return nil end
    if type(entry)=="table" then
        local near=entry[1]
        if near==false or near==nil then return nil end
        return near
    end
    if entry==false then return nil end
    return entry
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

    -- Build static structures FIRST (protects against renderer state if it fails)
    pcall(function() self:BuildStaticStructures() end)
    -- Load chunks around the hub (use hub.X, not SpawnX, in case they differ)
    local hub=self.Data.Markers.Hub
    self:LoadAroundTile(hub.X,hub.Y)
    -- Async (best-effort) gallery fill and boss altars
    pcall(function() self:BuildGalleryRooms() end)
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
    self.Data.Tiles[x+1][y+1]=id
    self:RefreshTile(x,y)
    return true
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
    return Vector3.new(hub.X*Config.TileSize,hub.Y*Config.TileSize+Config.TileSize*0.72,Config.PlayerZ)
end

function WorldService:TileToWorld(x,y,z)
    return Vector3.new(x*Config.TileSize,y*Config.TileSize,z or Config.VisualZ)
end

function WorldService:WorldToTile(position)
    local size=Config.TileSize
    return math.floor(position.X/size+0.5),math.floor(position.Y/size+0.5)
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
    local wallId=getWallId(self.Data,x,y)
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

    if wallId and (not blockDef or not blockDef.Solid or blockDef.Liquid) then
        AssetResolver:CreateWall(cell,wallId,x,y,Config.TileSize,Config.World.BackgroundZ+Config.TileSize*0.2)
    end
    if not blockId or not blockDef then return cell end

    local visual=AssetResolver:CreateVisual(cell,blockId,x,y,Config.TileSize,blockDef,Config.VisualZ)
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

    if blockDef.Door then
        local anchor=Instance.new("Part")
        anchor.Name="DoorInteraction"
        anchor.Anchored=true
        anchor.Size=Vector3.new(Config.TileSize*1.25,Config.TileSize*2.1,Config.ColliderDepth)
        anchor.Position=Vector3.new(x*Config.TileSize,y*Config.TileSize+Config.TileSize*0.5,Config.PlayerZ)
        anchor.Transparency=1
        anchor.CanCollide=false; anchor.CanTouch=false; anchor.CanQuery=false
        anchor.Parent=cell
        local prompt=Instance.new("ProximityPrompt")
        prompt.Name="OpenDoor"
        prompt.ActionText="Open / close"
        prompt.ObjectText=blockDef.Name or "Door"
        prompt.KeyboardKeyCode=Enum.KeyCode.F
        prompt.HoldDuration=0.05
        prompt.MaxActivationDistance=Config.TileSize*3.5
        prompt.RequiresLineOfSight=false
        prompt.Parent=anchor
        prompt.Triggered:Connect(function(player)
            if self:GetTile(x,y)~=blockId then return end
            if not self:CanInteract(player,x,y,Config.TileSize*4) then return end
            self:SetTile(x,y,nil)
        end)
    end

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
    elseif blockDef.Solid and not blockDef.Liquid then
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
        query.CanCollide=false; query.CanTouch=false; query.CanQuery=true
        query:SetAttribute("GridX",x); query:SetAttribute("GridY",y); query:SetAttribute("BlockId",blockId)
        query.Parent=cell
    end
    return cell
end

function WorldService:_createChunkBackdrop(folder,cx,cy)
    local size=Config.TileSize*Config.World.ChunkSize
    local x0=cx*Config.World.ChunkSize
    local y0=cy*Config.World.ChunkSize
    local centerX=(x0+Config.World.ChunkSize/2-0.5)*Config.TileSize
    local centerY=(y0+Config.World.ChunkSize/2-0.5)*Config.TileSize
    local midTileY=math.clamp(y0+math.floor(Config.World.ChunkSize/2),0,Config.World.Height-1)
    local averageSurface=self:GetSurfaceY(math.clamp(x0+8,0,Config.World.Width-1))
    local color
    if midTileY<18 then color=Color3.fromRGB(39,31,43)
    elseif midTileY<averageSurface-24 then color=Color3.fromRGB(35,39,48)
    elseif midTileY<averageSurface then color=Color3.fromRGB(54,48,42)
    else color=Color3.fromRGB(91,121,133) end
    local backdrop=makePart(folder,"CaveWallBackdrop",Vector3.new(size,size,Config.TileSize*0.2),Vector3.new(centerX,centerY,Config.World.BackgroundZ),color,Enum.Material.Slate,false)
    backdrop.CanQuery=false
    backdrop.CastShadow=false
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
    self:_createChunkBackdrop(folder,cx,cy)
    for x=math.max(0,x0),math.min(Config.World.Width-1,x0+Config.World.ChunkSize-1) do
        for y=math.max(0,y0),math.min(Config.World.Height-1,y0+Config.World.ChunkSize-1) do
            local blockId=self:GetTile(x,y)
            local wallId=getWallId(self.Data,x,y)
            if blockId or wallId then self:_renderCell(folder,x,y,blockId) end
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
    local wallId=getWallId(self.Data,x,y)
    if id or wallId then self:_renderCell(folder,x,y,id) end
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

function WorldService:StartChunkUpdater()
    task.spawn(function()
        while self.WorldFolder and self.WorldFolder.Parent do
            self:UpdateChunksForPlayers()
            task.wait(0.45)
        end
    end)
end

function WorldService:BuildStaticStructures()
    local tile=Config.TileSize
    local hub=self.Data.Markers.Hub
    local main=self.Data.Markers.Galleries[1]
    local test=self.Data.Markers.Galleries[2]
    if not main or not test then
        -- Generator has no galleries; skip entirely. Village still works.
        return
    end

    local function buildRoom(marker,name,accent)
        local folder=Instance.new("Folder")
        folder.Name=name
        folder.Parent=self.StructureFolder
        local x0=marker.X*tile
        local y0=marker.Y*tile
        local w=marker.Width*tile
        local h=marker.Height*tile
        local brickTexture=AssetResolver:GetFaithfulTexture("stone_bricks")
        local plankTexture=AssetResolver:GetFaithfulTexture("oak_planks")
        local function wall(label,size,pos,color,collide,face,textureId)
            local visualPos=Vector3.new(pos.X,pos.Y,Config.VisualZ)
            local p=makePart(folder,label,Vector3.new(size.X,size.Y,Config.VisualDepth),visualPos,color,Enum.Material.Slate,false)
            p.CanQuery=false
            p.CastShadow=true
            if textureId then
                local texture=Instance.new("Texture")
                texture.Name="PixelTexture"
                texture.Face=face or Enum.NormalId.Back
                texture.Texture=textureId
                texture.StudsPerTileU=tile
                texture.StudsPerTileV=tile
                pcall(function() texture.ResampleMode=Enum.ResamplerMode.Pixelated end)
                texture.Parent=p
            end
            if collide~=false then
                local collision=makePart(folder,label.."_Collision",Vector3.new(size.X,size.Y,Config.ColliderDepth),
                    Vector3.new(pos.X,pos.Y,Config.ColliderZ),Color3.new(1,1,1),Enum.Material.SmoothPlastic,true)
                collision.Transparency=1
                collision.CastShadow=false
                collision.CanTouch=false
                collision.CanQuery=false
            end
            return p
        end
        local floorTop=y0+tile*0.5
        wall("PixelStoneFloor",Vector3.new(w,tile,Config.VisualDepth),Vector3.new(x0+w/2,y0,Config.VisualZ),accent,true,Enum.NormalId.Top,plankTexture)
        wall("PixelStoneCeiling",Vector3.new(w,tile,Config.VisualDepth),Vector3.new(x0+w/2,y0+h,Config.VisualZ),accent,true,Enum.NormalId.Back,brickTexture)
        local doorHeight=tile*3
        local doorTop=floorTop+doorHeight
        local ceilingBottom=y0+h-tile*0.5
        local upperHeight=math.max(tile,ceilingBottom-doorTop)
        local upperCenter=(doorTop+ceilingBottom)*0.5
        wall("WestWallAboveDoor",Vector3.new(tile,upperHeight,Config.VisualDepth),Vector3.new(x0,upperCenter,Config.VisualZ),accent,true,Enum.NormalId.Back,brickTexture)
        wall("EastWall",Vector3.new(tile,h,Config.VisualDepth),Vector3.new(x0,y0+h/2,Config.VisualZ),accent,true,Enum.NormalId.Back,brickTexture)
        return folder
    end
    buildRoom(main,"NautilusMainRoom",Color3.fromRGB(50,59,64))
    buildRoom(test,"FaithfulTestRoom",Color3.fromRGB(58,52,48))

    local floorY=(hub.Y-1)*tile
    local function bridge(name,x1,x2)
        if x2<=x1 then return end
        local bridgeThickness=0.28
        local bridgeCenterY=floorY+tile*0.5-bridgeThickness*0.5
        local p=makePart(self.StructureFolder,name,Vector3.new(x2-x1,bridgeThickness,Config.VisualDepth),Vector3.new((x1+x2)/2,bridgeCenterY,Config.VisualZ),Color3.fromRGB(115,89,61),Enum.Material.WoodPlanks,false)
        p.CanQuery=false
        p.CastShadow=true
        local bridgeCollider=makePart(self.StructureFolder,name.."_Collision",Vector3.new(x2-x1,bridgeThickness,Config.ColliderDepth),
            Vector3.new((x1+x2)/2,bridgeCenterY,Config.ColliderZ),Color3.new(1,1,1),Enum.Material.SmoothPlastic,true)
        bridgeCollider.Transparency=1; bridgeCollider.CanTouch=false; bridgeCollider.CanQuery=false; bridgeCollider.CastShadow=false
        local textureId=AssetResolver:GetFaithfulTexture("oak_planks")
        if textureId then
            local texture=Instance.new("Texture")
            texture.Name="FaithfulOakPlanks"; texture.Face=Enum.NormalId.Top; texture.Texture=textureId
            pcall(function() texture.ResampleMode=Enum.ResamplerMode.Pixelated end)
            texture.StudsPerTileU=tile; texture.StudsPerTileV=tile; texture.Parent=p
        end
    end
    -- Bridge starts at hub right edge (hub.X + 19) to gallery edge
    bridge("HubToNautilusGalleryBridge",(hub.X+19)*tile,main.X*tile)
    bridge("GalleryToGalleryBridge",(main.X+main.Width)*tile,test.X*tile)
    bridge("GalleryExitBridge",(test.X+test.Width)*tile,(test.X+test.Width+3)*tile)
end

function WorldService:BuildGalleryRooms()
    local Manifest=require(ReplicatedStorage.Shared.AssetManifest)
    local tile=Config.TileSize
    local modelSet={}
    for _,modelId in ipairs(Manifest.NautilusModelList or {}) do modelSet[modelId]=true end
    for modelId in pairs((Uploaded.Models and Uploaded.Models.Nautilus) or {}) do modelSet[modelId]=true end
    local galleryItems={}
    for modelId in pairs(modelSet) do table.insert(galleryItems,modelId) end
    table.sort(galleryItems)
    local columns=20

    local function labelFor(parent,text,position)
        local board=makePart(parent,"Label_"..text,Vector3.new(tile*1.8,0.82,0.25),position,Color3.fromRGB(22,25,29),Enum.Material.SmoothPlastic,false)
        board.CanQuery=false
        local gui=Instance.new("SurfaceGui")
        gui.Face=Enum.NormalId.Back
        gui.SizingMode=Enum.SurfaceGuiSizingMode.PixelsPerStud
        gui.PixelsPerStud=28
        gui.Parent=board
        local label=Instance.new("TextLabel")
        label.Size=UDim2.fromScale(1,1)
        label.BackgroundTransparency=1
        label.Text=text
        label.TextScaled=true
        label.Font=Enum.Font.Arcade
        label.TextColor3=Color3.fromRGB(242,226,185)
        label.Parent=gui
    end

    local function fallbackTextureName(modelId)
        if Manifest.FaithfulFallback[modelId] then return Manifest.FaithfulFallback[modelId] end
        if Manifest.TextureFallback[modelId] then return Manifest.TextureFallback[modelId] end
        if modelId=="wheat" then return "wheat_stage7" end
        if modelId=="lantern" then return "torch" end
        if modelId=="soul_lantern" then return "soul_torch" end
        if string.find(modelId,"_door$",1) then return modelId.."_bottom" end
        if string.find(modelId,"_leaves$",1) or string.find(modelId,"_ore$",1) then return modelId end
        return modelId
    end

    local function fallbackDef(modelId,textureName)
        return {Name=modelId,Texture=textureName,TopTexture=textureName,SideTexture=textureName,
            FrontTexture=textureName,BottomTexture=textureName,Material=Enum.Material.SmoothPlastic,
            Color=Color3.fromRGB(255,255,255),Solid=false,Placeable=false,Sprite=true}
    end

    local function buildGallery(marker,folderName,faithfulOverride)
        local folder=self.StructureFolder:FindFirstChild(folderName)
        if not folder then return end
        local xBase=marker.X*tile
        local floorTop=marker.Y*tile+tile*0.5
        local seenFallback={}
        local displayIndex=0
        for _,modelId in ipairs(galleryItems) do
            local template=AssetResolver:GetNautilusModel(modelId)
            local textureName=fallbackTextureName(modelId)
            local fallbackTexture=AssetResolver:GetFaithfulTexture(textureName)
            if not template then
                if not fallbackTexture or seenFallback[textureName] then continue end
                seenFallback[textureName]=true
            end
            displayIndex+=1
            local col=(displayIndex-1)%columns
            local row=math.floor((displayIndex-1)/columns)
            local px=xBase+tile*(1.15+col*2.05)
            local rowY=floorTop+row*tile*2.75
            local pedestalHeight=tile*0.45
            local pedestal=makePart(folder,"Pedestal_"..modelId,Vector3.new(tile*1.05,pedestalHeight,tile*1.05),
                Vector3.new(px,rowY+pedestalHeight*0.5,Config.VisualZ),Color3.fromRGB(109,86,62),Enum.Material.WoodPlanks,false)
            pedestal.CanQuery=false
            local sampleY=rowY+tile*0.95
            if template then
                local clone=template:Clone()
                clone.Name="Sample_"..modelId
                clone.Parent=folder
                local parts={}
                if clone:IsA("BasePart") then table.insert(parts,clone) end
                for _,obj in ipairs(clone:GetDescendants()) do if obj:IsA("BasePart") then table.insert(parts,obj) end end
                for _,obj in ipairs(parts) do
                    obj.Anchored=true; obj.CanCollide=false; obj.CanTouch=false; obj.CanQuery=false; obj.CastShadow=true
                end
                local target=Vector3.new(px,sampleY,Config.VisualZ)
                if clone:IsA("Model") then
                    pcall(function() clone:ScaleTo(tile/6) end)
                    clone:PivotTo(clone:GetPivot()+(target-clone:GetBoundingBox().Position))
                else
                    clone.Size=clone.Size*(tile/6)
                    clone.CFrame=CFrame.new(target)*clone.CFrame.Rotation
                end
                if faithfulOverride then AssetResolver:ApplyFaithfulOverride(clone,modelId) end
            else
                local def=fallbackDef(modelId,textureName)
                local cube=AssetResolver:CreateSprite(folder,"Sample_"..modelId,math.floor(px/tile+0.5),math.floor(sampleY/tile+0.5),tile,def,Config.VisualZ)
                cube.Size=Vector3.new(tile*0.95,tile*0.95,0.08)
                cube.Position=Vector3.new(px,sampleY,Config.VisualZ)
            end
            labelFor(folder,modelId,Vector3.new(px,rowY+tile*0.10,10.5))
            if displayIndex%8==0 then task.wait(0.05) end
        end
    end

    local mainMarker=self.Data.Markers.Galleries[1]
    local testMarker=self.Data.Markers.Galleries[2]
    if mainMarker then task.spawn(buildGallery,mainMarker,"NautilusMainRoom",false) end
    if testMarker then task.spawn(buildGallery,testMarker,"FaithfulTestRoom",true) end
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