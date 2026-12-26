local Players=game:GetService("Players")
local Workspace=game:GetService("Workspace")
local RunService=game:GetService("RunService")
local Debris=game:GetService("Debris")
local ReplicatedStorage=game:GetService("ReplicatedStorage")
local Config=require(ReplicatedStorage.Shared.Config)
local Blocks=require(ReplicatedStorage.Shared.BlockCatalog)
local AssetResolver=require(script.Parent.AssetResolver)

local EnemyService={}
EnemyService.__index=EnemyService

local EnemyDefs={
    Mossling={Name="Mossling",Health=34,Speed=9.0,Jump=30,Damage=8,Color=Color3.fromRGB(89,161,91),Size=Vector3.new(3.0,1.9,1.1),Loot={SlimeGel=1,Fiber=1},Fly=false,Sprite="slime"},
    FrostMite={Name="Frost Mite",Health=42,Speed=10.0,Jump=32,Damage=11,Color=Color3.fromRGB(160,207,225),Size=Vector3.new(3.0,1.8,1.1),Loot={SlimeGel=1,IceBlock=1},Fly=false,Sprite="cave_spider"},
    SandPouncer={Name="Sand Pouncer",Health=38,Speed=10.8,Jump=34,Damage=10,Color=Color3.fromRGB(198,159,93),Size=Vector3.new(3.1,1.8,1.1),Loot={SlimeGel=1,CanopyFiber=1},Fly=false,Sprite="spider"},
    CinderSlug={Name="Cinder Slug",Health=65,Speed=7.6,Jump=28,Damage=17,Color=Color3.fromRGB(221,91,47),Size=Vector3.new(3.8,2.2,1.35),Loot={SlimeGel=2,CinderShard=1},Fly=false,Sprite="slime"},
    GlowTadpole={Name="Glow Tadpole",Health=30,Speed=8.5,Jump=30,Damage=8,Color=Color3.fromRGB(128,217,180),Size=Vector3.new(2.7,1.7,1.05),Loot={SlimeGel=1,SkyBloom=1},Fly=false,Sprite="axolotl_wild"},
    SkyMoth={Name="Sky Moth",Health=48,Speed=11.5,Jump=0,Damage=12,Color=Color3.fromRGB(173,164,220),Size=Vector3.new(2.8,2.3,0.65),Loot={CanopyFiber=2,SkyBloom=1},Fly=true,Sprite="bee"},
    RootStalker={Name="Root Stalker",Health=58,Speed=11.2,Jump=42,Damage=13,Color=Color3.fromRGB(105,119,78),Size=Vector3.new(3.0,2.4,1.2),Loot={RootBark=1,CanopyFiber=1},Fly=false,Sprite="spider"},
    MireLeech={Name="Mire Leech",Health=46,Speed=8.5,Jump=25,Damage=12,Color=Color3.fromRGB(80,164,147),Size=Vector3.new(2.8,1.7,1.1),Loot={SlimeGel=1,SkyBloom=1},Fly=false,Sprite="axolotl_wild"},
    AshCrawler={Name="Ash Crawler",Health=74,Speed=8.2,Jump=35,Damage=18,Color=Color3.fromRGB(114,76,67),Size=Vector3.new(3.6,2.0,1.4),Loot={CinderShard=1,Coal=2},Fly=false,Sprite="slime"},
}

local BossDefs={
    FrostboundWarden={Name="Frostbound Warden",BossSprite="boss_frostbound_warden",Health=520,Speed=10.5,Jump=52,Damage=19,Color=Color3.fromRGB(127,196,226),Size=Vector3.new(8,9,2.2),Loot={AncientShard=2,IceBlock=12},Fly=false,Sprite="stray",ProjectileCount=3,ProjectileSpread=0.22,ProjectileSpeed=30,ProjectileTexture="generic_0"},
    DuneBurrower={Name="Dune Burrower",BossSprite="boss_dune_burrower",Health=560,Speed=12.0,Jump=48,Damage=22,Color=Color3.fromRGB(214,157,86),Size=Vector3.new(9,5.5,2.1),Loot={AncientShard=2,GoldOre=10},Fly=false,Sprite="husk",ProjectileCount=3,ProjectileSpread=0.32,ProjectileSpeed=29,ProjectileTexture="generic_2"},
    RootboundColossus={Name="Rootbound Colossus",BossSprite="boss_rootbound_colossus",Health=680,Speed=9.5,Jump=60,Damage=26,Color=Color3.fromRGB(82,137,78),Size=Vector3.new(9,10,2.4),Loot={AncientShard=3,RootBark=14},Fly=false,Sprite="warden",ProjectileCount=2,ProjectileSpread=0.12,ProjectileSpeed=26,ProjectileTexture="cherry_0"},
    AerieSentinel={Name="Aerie Sentinel",BossSprite="boss_aerie_sentinel",Health=610,Speed=12.5,Jump=0,Damage=20,Color=Color3.fromRGB(144,194,225),Size=Vector3.new(6,7,1.6),Loot={TempleFragment=3,SkyBloom=16},Fly=true,Sprite="allay",ProjectileCount=5,ProjectileSpread=0.48,ProjectileSpeed=33,ProjectileTexture="glitter_0"},
    CinderWyrm={Name="Cinder Wyrm",BossSprite="boss_cinder_wyrm",Health=760,Speed=13.0,Jump=58,Damage=28,Color=Color3.fromRGB(208,79,43),Size=Vector3.new(10,6,2.5),Loot={CinderShard=18,HollowCrystal=3},Fly=false,Sprite="slime",ProjectileCount=4,ProjectileSpread=0.36,ProjectileSpeed=37,ProjectileTexture="flame"},
    PrismSeer={Name="Prism Seer",BossSprite="boss_prism_seer",Health=590,Speed=10.4,Jump=38,Damage=23,Color=Color3.fromRGB(147,131,222),Size=Vector3.new(6.6,6.8,2.0),Loot={HollowCrystal=8,AncientShard=2},Fly=false,Sprite="warden",ProjectileCount=4,ProjectileSpread=0.42,ProjectileSpeed=31,ProjectileTexture="enchanted_hit"},
    ThornMatriarch={Name="Thorn Matriarch",BossSprite="boss_thorn_matriarch",Health=720,Speed=9.6,Jump=54,Damage=25,Color=Color3.fromRGB(83,143,82),Size=Vector3.new(8.5,8,2.3),Loot={RootBark=16,TempleFragment=2},Fly=false,Sprite="spider",ProjectileCount=3,ProjectileSpread=0.26,ProjectileSpeed=27,ProjectileTexture="cherry_0"},
    MireOracle={Name="Mire Oracle",BossSprite="boss_mire_oracle",Health=650,Speed=9.2,Jump=30,Damage=21,Color=Color3.fromRGB(82,174,157),Size=Vector3.new(6.8,6.2,2.0),Loot={SkyBloom=12,TempleFragment=2},Fly=false,Sprite="axolotl_wild",ProjectileCount=3,ProjectileSpread=0.28,ProjectileSpeed=24,ProjectileTexture="bubble"},
    SporeMatron={Name="Spore Matron",BossSprite="boss_spore_matron",Health=640,Speed=8.8,Jump=34,Damage=22,Color=Color3.fromRGB(157,111,178),Size=Vector3.new(7.5,7.2,2.1),Loot={MushroomSpore=16,AncientShard=2},Fly=false,Sprite="spider",ProjectileCount=4,ProjectileSpread=0.35,ProjectileSpeed=25,ProjectileTexture="generic_0"},
    VineStalker={Name="Vine Stalker",BossSprite="boss_vine_stalker",Health=690,Speed=11.4,Jump=50,Damage=24,Color=Color3.fromRGB(73,132,79),Size=Vector3.new(8,7.5,2.2),Loot={JungleFiber=14,RootBark=8},Fly=false,Sprite="spider",ProjectileCount=3,ProjectileSpread=0.3,ProjectileSpeed=28,ProjectileTexture="cherry_0"},
    ToxicAlchemist={Name="Toxic Alchemist",BossSprite="boss_toxic_alchemist",Health=710,Speed=9.4,Jump=36,Damage=26,Color=Color3.fromRGB(126,171,89),Size=Vector3.new(6.8,7.4,2.0),Loot={ToxicSample=16,CinderShard=4},Fly=false,Sprite="witch",ProjectileCount=4,ProjectileSpread=0.4,ProjectileSpeed=27,ProjectileTexture="bubble"},
    AshenGuardian={Name="Ashen Guardian",BossSprite="boss_ashen_guardian",Health=790,Speed=10.2,Jump=48,Damage=29,Color=Color3.fromRGB(103,91,92),Size=Vector3.new(8.8,9.0,2.4),Loot={AncientShard=4,HollowCrystal=3},Fly=false,Sprite="stray",ProjectileCount=4,ProjectileSpread=0.32,ProjectileSpeed=34,ProjectileTexture="flame"},
}

local function addNameplate(root,text,isBoss)
    local gui=Instance.new("BillboardGui")
    gui.Name="Nameplate"
    gui.Size=UDim2.fromOffset(isBoss and 220 or 120,36)
    gui.StudsOffset=Vector3.new(0,root.Size.Y*0.8+1,0)
    gui.AlwaysOnTop=true
    gui.Parent=root
    local label=Instance.new("TextLabel")
    label.Size=UDim2.fromScale(1,1)
    label.BackgroundTransparency=1
    label.Text=text
    label.TextColor3=isBoss and Color3.fromRGB(255,199,142) or Color3.fromRGB(232,239,222)
    label.TextStrokeTransparency=0.25
    label.TextScaled=true
    label.Font=Enum.Font.Arcade
    label.Parent=gui
end

function EnemyService.new(context)
    local self=setmetatable({},EnemyService)
    self.Context=context
    self.Folder=Workspace:FindFirstChild("FrontierEnemies") or Instance.new("Folder")
    self.Folder.Name="FrontierEnemies"
    self.Folder.Parent=Workspace
    self.Enemies={}
    self.NextSpawn={}
    self.NextContact={}
    self.LastThink=0
    self.Rng=Random.new()
    RunService.Heartbeat:Connect(function(dt) self:Step(dt) end)
    return self
end

function EnemyService:GetEnemy(enemyId)
    local entry=self.Enemies[enemyId]
    return entry and entry.Model or nil
end

function EnemyService:_groundAt(tileX,aroundY,bodyHeight)
    local world=self.Context.WorldService
    local halfHeight=(bodyHeight or 3)*0.5
    local startY=math.clamp(math.floor(aroundY),2,Config.World.Height-2)
    for y=startY,math.max(1,startY-72),-1 do
        local id=world:GetTile(tileX,y)
        local def=id and Blocks[id]
        if def and def.Solid and not def.Liquid then
            local above=world:GetTile(tileX,y+1)
            if not above or not Blocks[above] or not Blocks[above].Solid then
                -- Tile centres are y*TileSize; the top is +TileSize/2.
                -- Place the body's bottom just above that surface instead of spawning it 1.05 tiles high.
                local centerY=y*Config.TileSize+Config.TileSize*0.5+halfHeight+0.12
                return Vector3.new(tileX*Config.TileSize,centerY,Config.PlayerZ)
            end
        end
    end
    -- No nearby solid floor (e.g. a large flooded cavity): skip this spawn rather than
    -- putting an enemy at surface height where it looks like it is hovering in the cave.
    return nil
end

function EnemyService:_isSafeZone(tileX,tileY)
    local markers=self.Context.WorldService.Data.Markers
    local hub=markers.Hub
    if math.abs(tileX-hub.X)<=11 and math.abs(tileY-hub.Y)<=12 then return true end
    for _,gallery in ipairs(markers.Galleries) do
        if tileX>=gallery.X-2 and tileX<=gallery.X+gallery.Width+2
            and tileY>=gallery.Y-2 and tileY<=gallery.Y+gallery.Height+2 then
            return true
        end
    end
    return false
end

function EnemyService:_chooseKind(player)
    local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    if not root then return "Mossling" end
    local tileX=math.clamp(math.floor(root.Position.X/Config.TileSize+0.5),0,Config.World.Width-1)
    local depth,height=self.Context.WorldService:GetDepthHeight(player)
    local biome=self.Context.WorldService:GetBiome(tileX)
    if height>27 then return "SkyMoth" end
    if biome=="Cinder" or biome=="Ashlands" or depth>118 then return "AshCrawler" end
    if depth>70 then return "CinderSlug" end
    if biome=="Frost" then return "FrostMite" end
    if biome=="Sunscar" then return "SandPouncer" end
    if biome=="Rootwood" or biome=="Verdant" then return "RootStalker" end
    if biome=="Glowfen" then return "MireLeech" end
    return "Mossling"
end

function EnemyService:_spawn(kind,position,isBoss,bossOwner)
    local def=(isBoss and BossDefs or EnemyDefs)[kind]
    if not def then return nil end
    local id=game:GetService("HttpService"):GenerateGUID(false)
    local model=Instance.new("Model")
    model.Name=(isBoss and "Boss_" or "Enemy_")..kind
    model:SetAttribute("EnemyId",id)
    model:SetAttribute("EnemyType",kind)
    model:SetAttribute("IsBoss",isBoss==true)
    model:SetAttribute("Health",def.Health)
    model:SetAttribute("MaxHealth",def.Health)
    model:SetAttribute("OwnerUserId",bossOwner and bossOwner.UserId or 0)
    model.Parent=self.Folder

    local root=Instance.new("Part")
    root.Name="Root"
    -- Bosses use a flat rectangular gameplay hitbox: the visible art is a 2D billboard sprite.
    root.Shape=isBoss and Enum.PartType.Block or Enum.PartType.Ball
    root.Size=def.Size
    root.Position=position
    root.Color=def.Color
    root.Material=isBoss and Enum.Material.Slate or Enum.Material.Plastic
    root.Anchored=def.Fly==true
    root.CanCollide=not def.Fly
    root.CanTouch=false
    root.CanQuery=true
    root.CastShadow=false
    root.CustomPhysicalProperties=PhysicalProperties.new(isBoss and 1.5 or 0.8,0.92,0,1,1)
    root:SetAttribute("EnemyId",id)
    root:SetAttribute("EnemyType",kind)
    root.Parent=model
    model.PrimaryPart=root
    if not def.Fly then
        pcall(function() root:SetNetworkOwner(nil) end)
    end
    -- A dedicated generated boss sprite takes priority over the temporary mob-texture fallback.
    -- Keep the physical root queryable: mouse picking and server-side CombatService damage use this
    -- rectangular hitbox, not the non-physical BillboardGui image.
    local bossSpriteTexture=isBoss and def.BossSprite and AssetResolver:GetEntityTexture(def.BossSprite) or nil
    local spriteTexture=bossSpriteTexture or (def.Sprite and AssetResolver:GetEntityTexture(def.Sprite))
    if spriteTexture then
        root.Transparency=1 -- invisible physical controller; the imported Faithful sprite is the visible mob.
        local sprite=Instance.new("BillboardGui")
        sprite.Name=isBoss and "BossSprite2D" or "FaithfulSprite"
        sprite.Adornee=root
        sprite.AlwaysOnTop=false
        sprite.LightInfluence=0
        sprite.MaxDistance=420
        sprite.Size=UDim2.fromOffset(
            math.max(72,def.Size.X*(isBoss and 44 or 38)),
            math.max(60,def.Size.Y*(isBoss and 44 or 38))
        )
        sprite.StudsOffset=Vector3.new(0,0,0)
        sprite.Parent=root
        local image=Instance.new("ImageLabel")
        image.Name="Sprite"
        image.BackgroundTransparency=1
        image.BorderSizePixel=0
        image.Image=spriteTexture
        -- Dedicated boss art is already fully coloured; only tint legacy placeholder mob sprites.
        image.ImageColor3=bossSpriteTexture and Color3.new(1,1,1) or (def.Color or Color3.new(1,1,1))
        image.ScaleType=Enum.ScaleType.Fit
        image.ResampleMode=Enum.ResamplerMode.Pixelated
        image.ImageTransparency=0
        image.Size=UDim2.fromScale(1,1)
        image.Parent=sprite
    end
    addNameplate(root,def.Name,isBoss)

    -- Minimal pixel eyes are retained only when no sprite has been uploaded yet.
    if not spriteTexture then for side=-1,1,2 do
        local eye=Instance.new("Part")
        eye.Name="Eye"
        eye.Size=Vector3.new(0.38,0.48,0.2)
        eye.Color=Color3.fromRGB(24,28,30)
        eye.Material=Enum.Material.SmoothPlastic
        eye.Anchored=false
        eye.CanCollide=false
        eye.CanTouch=false
        eye.CanQuery=false
        eye.Massless=true
        eye.CFrame=root.CFrame*CFrame.new(side*root.Size.X*0.18,root.Size.Y*0.1,root.Size.Z*0.44)
        eye.Parent=model
        local weld=Instance.new("WeldConstraint")
        weld.Part0=root; weld.Part1=eye; weld.Parent=eye
    end end
    self.Enemies[id]={Model=model,Def=def,Kind=kind,IsBoss=isBoss==true,Owner=bossOwner,State="Patrol",
        NextJump=os.clock()+self.Rng:NextNumber(0.5,2),NextSpecial=os.clock()+self.Rng:NextNumber(2.2,4.0),
        Direction=self.Rng:NextInteger(0,1)==0 and -1 or 1,LastAttack=0,FlyPhase=self.Rng:NextNumber(0,6)}
    return id,model
end

function EnemyService:SpawnForPlayer(player)
    local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    if not root then return end
    local near=0
    for _,entry in pairs(self.Enemies) do
        if not entry.IsBoss and entry.Model.PrimaryPart and (entry.Model.PrimaryPart.Position-root.Position).Magnitude<Config.Enemies.ActivationRange then near+=1 end
    end
    if near>=Config.Enemies.MaxNearPlayer then return end
    local playerTileX=math.clamp(math.floor(root.Position.X/Config.TileSize+0.5),0,Config.World.Width-1)
    local playerTileY=math.floor(root.Position.Y/Config.TileSize+0.5)
    if self:_isSafeZone(playerTileX,playerTileY) then return end
    local offset=self.Rng:NextInteger(12,25)*(self.Rng:NextNumber()<0.5 and -1 or 1)
    local tx=math.clamp(playerTileX+offset,12,Config.World.Width-13)
    local ty=playerTileY
    local kind=self:_chooseKind(player)
    local def=EnemyDefs[kind]
    local position=self:_groundAt(tx,ty,def and def.Size.Y or 3)
    if not position then return end
    if def and def.Fly then position=position+Vector3.new(0,30,0) end
    self:_spawn(kind,position,false,nil)
end

function EnemyService:SpawnBoss(player,bossId)
    local def=BossDefs[bossId]
    if not def then return false end
    local profile=self.Context.ProfileService:Get(player)
    if profile and profile.Bosses and profile.Bosses[bossId] then
        self.Context.ProfileService:Notify(player,"This guardian was already defeated in your profile. The world altar is dormant.","Info")
        return false
    end
    for _,entry in pairs(self.Enemies) do
        if entry.IsBoss and entry.Kind==bossId and entry.Model.Parent then
            self.Context.ProfileService:Notify(player,"A guardian is already active in this server.","Warning")
            return false
        end
    end
    local marker
    for _,candidate in ipairs(self.Context.WorldService.Data.Markers.Bosses) do if candidate.Id==bossId then marker=candidate; break end end
    local pos
    if marker then
        if def.Fly then
            pos=Vector3.new(marker.X*Config.TileSize,(marker.Y+5)*Config.TileSize,Config.PlayerZ)
        else
            pos=self:_groundAt(marker.X,marker.Y+3,def.Size.Y)
        end
    else
        local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
        if not root then return false end
        pos=root.Position+Vector3.new(24,12,0)
    end
    if def.Fly then pos+=Vector3.new(0,18,0) end
    local id=self:_spawn(bossId,pos,true,player)
    self.Context.ProfileService:Notify(player,"Guardian awakened: "..def.Name,"Warning")
    return id~=nil
end

function EnemyService:Damage(enemyId,amount,attacker)
    local entry=self.Enemies[enemyId]
    if not entry or not entry.Model.Parent then return false end
    local model=entry.Model
    local hp=math.max(0,(model:GetAttribute("Health") or entry.Def.Health)-amount)
    model:SetAttribute("Health",hp)
    local root=model.PrimaryPart
    if root then
        if attacker then self.Context.StateRemote:FireClient(attacker,{Type="EnemyHit",Position=root.Position}) end
        local billboard=root:FindFirstChild("Nameplate")
        local label=billboard and billboard:FindFirstChildWhichIsA("TextLabel")
        if label then label.Text=entry.Def.Name.."  "..hp.."/"..entry.Def.Health end
        if attacker and attacker.Character and attacker.Character:FindFirstChild("HumanoidRootPart") then
            local delta=root.Position-attacker.Character.HumanoidRootPart.Position
            if not entry.Def.Fly and delta.Magnitude>0 then
                root:ApplyImpulse(Vector3.new(math.sign(delta.X)*root.AssemblyMass*13,root.AssemblyMass*4,0))
            end
        end
    end
    if hp<=0 then
        if attacker and root then self.Context.StateRemote:FireClient(attacker,{Type="EnemyDefeated",Position=root.Position}) end
        if attacker then
            local profile=self.Context.ProfileService:Get(attacker)
            if profile then
                profile.Kills=(profile.Kills or 0)+1
                if entry.IsBoss then
                    profile.Bosses[entry.Kind]=true
                    if self.Context.QuestService then self.Context.QuestService:Progress(attacker,"Boss",entry.Kind,1) end
                else
                    if self.Context.QuestService then self.Context.QuestService:Progress(attacker,"Kill",entry.Kind,1) end
                end
                for itemId,count in pairs(entry.Def.Loot or {}) do self.Context.ProfileService:AddItem(attacker,itemId,count) end
                self.Context.ProfileService:Notify(attacker,entry.Def.Name.." defeated","Success")
                self.Context.ProfileService:Send(attacker)
            end
        end
        self.Enemies[enemyId]=nil
        model:Destroy()
    end
    return true
end

function EnemyService:_nearestPlayer(position)
    local best,bestDistance=nil,math.huge
    for _,player in ipairs(Players:GetPlayers()) do
        local character=player.Character
        local root=character and character:FindFirstChild("HumanoidRootPart")
        local humanoid=character and character:FindFirstChildOfClass("Humanoid")
        if root and humanoid and humanoid.Health>0 then
            local d=(root.Position-position).Magnitude
            if d<bestDistance then best=player; bestDistance=d end
        end
    end
    return best,bestDistance
end

function EnemyService:_isGrounded(entry)
    local root=entry.Model.PrimaryPart
    if not root then return false end
    local params=RaycastParams.new()
    params.FilterType=Enum.RaycastFilterType.Exclude
    local exclude={entry.Model}
    for _,player in ipairs(Players:GetPlayers()) do if player.Character then table.insert(exclude,player.Character) end end
    params.FilterDescendantsInstances=exclude
    params.IgnoreWater=true
    local hit=Workspace:Raycast(root.Position,Vector3.new(0,-(root.Size.Y*0.55+1.2),0),params)
    return hit~=nil
end

function EnemyService:_stepGround(entry,now)
    local root=entry.Model.PrimaryPart
    if not root then return end
    local target,distance=self:_nearestPlayer(root.Position)
    local direction=entry.Direction
    if target and distance<Config.Enemies.ActivationRange then
        local targetRoot=target.Character and target.Character:FindFirstChild("HumanoidRootPart")
        if targetRoot and math.abs(targetRoot.Position.Y-root.Position.Y)<Config.TileSize*7 then
            direction=targetRoot.Position.X>=root.Position.X and 1 or -1
            entry.Direction=direction
        else target=nil end
    else target=nil end

    local grounded=self:_isGrounded(entry)
    local velocity=root.AssemblyLinearVelocity
    local speed=target and entry.Def.Speed or entry.Def.Speed*0.42
    if not target and now>(entry.NextPatrol or 0) then
        entry.Direction=-entry.Direction
        direction=entry.Direction
        entry.NextPatrol=now+self.Rng:NextNumber(1.6,3.6)
    end
    local obstacleParams=RaycastParams.new()
    obstacleParams.FilterType=Enum.RaycastFilterType.Exclude
    obstacleParams.FilterDescendantsInstances={entry.Model}
    local obstacle=Workspace:Raycast(root.Position+Vector3.new(0,-root.Size.Y*0.22,0),Vector3.new(direction*(root.Size.X*0.55+1.5),0,0),obstacleParams)
    local jumpDue=now>=(entry.NextJump or 0)
    local aggressive=entry.IsBoss and target~=nil
    local shouldJump=grounded and (obstacle~=nil or (target and distance<Config.TileSize*3.5) or jumpDue)
    root.AssemblyLinearVelocity=Vector3.new(direction*speed,velocity.Y,0)
    if shouldJump then
        entry.State="Leap"
        local hp=root:GetAttribute("Health") or entry.Def.Health
        local phaseScale=(entry.IsBoss and hp<entry.Def.Health*0.5) and 1.18 or 1
        root:ApplyImpulse(Vector3.new(direction*root.AssemblyMass*(entry.IsBoss and 9 or 4),root.AssemblyMass*entry.Def.Jump*phaseScale,0))
        entry.NextJump=now+self.Rng:NextNumber(entry.IsBoss and 1.65 or 1.35,entry.IsBoss and 2.5 or 2.8)
    else
        entry.State=target and "Hunt" or "Patrol"
    end
end

function EnemyService:_stepFly(entry,now)
    local root=entry.Model.PrimaryPart
    if not root then return end
    local target,distance=self:_nearestPlayer(root.Position)
    if target and distance<Config.Enemies.ActivationRange then
        local targetRoot=target.Character and target.Character:FindFirstChild("HumanoidRootPart")
        if targetRoot then
            local offset=targetRoot.Position+Vector3.new(0,13+math.sin(now*2+entry.FlyPhase)*4,0)-root.Position
            local desired=offset.Unit*entry.Def.Speed
            root.CFrame=CFrame.new(root.Position+desired*0.06,root.Position+Vector3.new(desired.X,0,desired.Z))
        end
    else
        local hover=Vector3.new(math.sin(now+entry.FlyPhase)*0.4,math.cos(now*1.6+entry.FlyPhase)*0.35,0)
        root.CFrame=root.CFrame+hover
    end
end

function EnemyService:_fireBossProjectile(entry,target)
    local root=entry.Model and entry.Model.PrimaryPart
    local targetRoot=target and target.Character and target.Character:FindFirstChild("HumanoidRootPart")
    if not root or not targetRoot then return end
    local delta=targetRoot.Position-root.Position
    if delta.Magnitude<1 then return end
    local projectile=Instance.new("Part")
    projectile.Name="GuardianProjectile"
    projectile.Shape=Enum.PartType.Ball
    local baseDirection=Vector3.new(delta.X,delta.Y+3,0).Unit
    local count=entry.Def.ProjectileCount or 1
    local spread=math.rad(entry.Def.ProjectileSpread or 0)
    local speed=entry.Def.ProjectileSpeed or 34
    local textureName=entry.Def.ProjectileTexture or (entry.Kind=="MireOracle" and "bubble" or entry.Kind=="FrostboundWarden" and "snowflake" or "flame")
    local trailTexture=AssetResolver:GetEffect(textureName) or AssetResolver:GetEffect("spark_0")
    for shot=1,count do
        local offset=count==1 and 0 or ((shot-1)/(count-1)-0.5)*2*spread
        local direction=Vector3.new(
            baseDirection.X*math.cos(offset)-baseDirection.Y*math.sin(offset),
            baseDirection.X*math.sin(offset)+baseDirection.Y*math.cos(offset),
            0
        ).Unit
        local projectile=Instance.new("Part")
        projectile.Name="GuardianProjectile_"..entry.Kind
        projectile.Shape=Enum.PartType.Ball
        projectile.Size=Vector3.new(1.55,1.55,1.25)
        projectile.Material=Enum.Material.Neon
        projectile.Color=entry.Def.ProjectileColor or entry.Def.Color
        projectile.Anchored=false
        projectile.CanCollide=false
        projectile.CanTouch=true
        projectile.CanQuery=false
        projectile.Massless=true
        projectile.CFrame=CFrame.new(root.Position+baseDirection*(root.Size.X*0.5+1.5))
        projectile.Parent=self.Folder
        projectile.AssemblyLinearVelocity=direction*speed
        projectile:SetNetworkOwner(nil)
        if trailTexture then
            local emitter=Instance.new("ParticleEmitter")
            emitter.Texture=trailTexture
            emitter.Rate=22
            emitter.Lifetime=NumberRange.new(0.12,0.28)
            emitter.Speed=NumberRange.new(0,0)
            emitter.Size=NumberSequence.new(0.38)
            emitter.LightEmission=0.4
            emitter.Parent=projectile
        end
        local hitOnce=false
        projectile.Touched:Connect(function(hit)
            if hitOnce then return end
            local character=hit:FindFirstAncestorOfClass("Model")
            local player=character and Players:GetPlayerFromCharacter(character)
            if not player then return end
            hitOnce=true
            local humanoid=character:FindFirstChildOfClass("Humanoid")
            if humanoid and humanoid.Health>0 then humanoid:TakeDamage(math.max(5,math.floor(entry.Def.Damage*0.65))) end
            projectile:Destroy()
        end)
        Debris:AddItem(projectile,4.5)
    end
end

function EnemyService:Step(dt)
    local now=os.clock()
    if now-self.LastThink<Config.Enemies.ThinkInterval then return end
    self.LastThink=now
    for id,entry in pairs(self.Enemies) do
        local model=entry.Model
        local root=model and model.PrimaryPart
        if not model or not model.Parent or not root then
            self.Enemies[id]=nil
        elseif root.Position.Y < -Config.TileSize*3 then
            model:Destroy(); self.Enemies[id]=nil
        else
            if entry.Def.Fly then self:_stepFly(entry,now) else self:_stepGround(entry,now) end
            local target,distance=self:_nearestPlayer(root.Position)
            if target and distance<root.Size.Magnitude*0.5+3 and now-(entry.LastAttack or 0)>(entry.IsBoss and 1.55 or 1.2) then
                local humanoid=target.Character and target.Character:FindFirstChildOfClass("Humanoid")
                if humanoid then humanoid:TakeDamage(entry.Def.Damage) end
                entry.LastAttack=now
            end
            if entry.IsBoss then
                if target and distance<Config.Enemies.ActivationRange*1.35 and now>=(entry.NextSpecial or 0) then
                    self:_fireBossProjectile(entry,target)
                    entry.NextSpecial=now+self.Rng:NextNumber(3.2,5.1)
                    -- Enrage at half health: shorter jumps and more frequent shots.
                    local hp=model:GetAttribute("Health") or entry.Def.Health
                    if hp<entry.Def.Health*0.5 then entry.NextSpecial=now+self.Rng:NextNumber(2.0,3.0) end
                end
            elseif not target or distance>Config.Enemies.DespawnRange then
                model:Destroy(); self.Enemies[id]=nil
            end
        end
    end
    for _,player in ipairs(Players:GetPlayers()) do
        if now-(self.NextSpawn[player] or 0)>Config.Enemies.SpawnInterval then
            self.NextSpawn[player]=now
            self:SpawnForPlayer(player)
        end
    end
end

function EnemyService:RemovePlayer(player)
    self.NextSpawn[player]=nil
    for id,entry in pairs(self.Enemies) do
        if entry.Owner==player then
            entry.Model:Destroy()
            self.Enemies[id]=nil
        end
    end
end

return EnemyService
