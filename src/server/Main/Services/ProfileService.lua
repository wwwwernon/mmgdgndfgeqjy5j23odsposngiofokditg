local DataStoreService=game:GetService("DataStoreService")
local Players=game:GetService("Players")
local ProfileService={}
ProfileService.__index=ProfileService

local DEFAULT={
    Version=1,
    Inventory={WoodenPick=1,WoodenBlade=1,WovenVest=1,DirtBlock=24,WoodBlock=16,StoneBlock=16,SandBlock=8,IceBlock=6,MossBlock=6,Wood=12,Fiber=8,Coal=3,Torch=8},
    Equipment={Pickaxe="WoodenPick",Weapon="WoodenBlade",Armor="WovenVest",Grapple="",Glider="",Boots=""},
    BestDepth=0,BestHeight=0,Kills=0,Bosses={},
    Quests={DeepIndex=1,DeepProgress=0,HighIndex=1,HighProgress=0,Completed={}},
}

local function deepCopy(value)
    if type(value)~="table" then return value end
    local out={}
    for key,v in pairs(value) do out[key]=deepCopy(v) end
    return out
end

local function mergeDefaults(target,defaults)
    for key,value in pairs(defaults) do
        if target[key]==nil then target[key]=deepCopy(value)
        elseif type(value)=="table" and type(target[key])=="table" then mergeDefaults(target[key],value) end
    end
    return target
end

function ProfileService.new(context)
    local self=setmetatable({},ProfileService)
    self.Context=context
    self.Profiles={}
    local ok,store=pcall(function() return DataStoreService:GetDataStore("VerticalFrontier_Profile_v3") end)
    self.Store=ok and store or nil
    if not self.Store then warn("[Profiles] DataStore unavailable. Enable Studio API access for persistent test saves.") end
    return self
end

function ProfileService:Get(player)
    return self.Profiles[player.UserId]
end

function ProfileService:Load(player)
    local data=nil
    if self.Store then
        local ok,result=pcall(function() return self.Store:GetAsync("u:"..player.UserId) end)
        if ok and type(result)=="table" then data=result
        elseif not ok then warn("[Profiles] Load failed for "..player.Name..": "..tostring(result)) end
    end
    data=mergeDefaults(data or deepCopy(DEFAULT),DEFAULT)
    data.Version=DEFAULT.Version
    self.Profiles[player.UserId]=data
    return data
end

function ProfileService:AddItem(player,itemId,amount)
    local profile=self:Get(player)
    if not profile or type(itemId)~="string" then return false end
    amount=math.floor(tonumber(amount) or 0)
    if amount<=0 then return false end
    profile.Inventory[itemId]=(profile.Inventory[itemId] or 0)+amount
    self:Send(player)
    return true
end

function ProfileService:HasItems(player,requirements)
    local profile=self:Get(player)
    if not profile then return false end
    for itemId,amount in pairs(requirements) do
        if (profile.Inventory[itemId] or 0)<amount then return false end
    end
    return true
end

function ProfileService:ConsumeItems(player,requirements)
    local profile=self:Get(player)
    if not profile or not self:HasItems(player,requirements) then return false end
    for itemId,amount in pairs(requirements) do
        profile.Inventory[itemId]=(profile.Inventory[itemId] or 0)-amount
        if profile.Inventory[itemId]<=0 then profile.Inventory[itemId]=nil end
    end
    return true
end

function ProfileService:Equip(player,itemId)
    local profile=self:Get(player)
    if not profile then return false end
    if (profile.Inventory[itemId] or 0)<=0 then return false end
    local Items=require(game:GetService("ReplicatedStorage").Shared.ItemCatalog).Items
    local def=Items[itemId]
    if not def then return false end
    if def.Type=="Pickaxe" then profile.Equipment.Pickaxe=itemId
    elseif def.Type=="Weapon" then profile.Equipment.Weapon=itemId
    elseif def.Type=="Armor" then profile.Equipment.Armor=itemId
    elseif def.Type=="Grapple" then profile.Equipment.Grapple=itemId
    elseif def.Type=="Glider" then profile.Equipment.Glider=itemId
    elseif def.Type=="Boots" then profile.Equipment.Boots=itemId
    else return false end
    self:Send(player)
    return true
end

function ProfileService:UseItem(player,itemId)
    local profile=self:Get(player)
    if not profile or type(itemId)~="string" or #itemId>48 then return false end
    if (profile.Inventory[itemId] or 0)<=0 then return false end
    local Items=require(game:GetService("ReplicatedStorage").Shared.ItemCatalog).Items
    local def=Items[itemId]
    if not def or def.Type~="Consumable" then return false end

    if def.UseEffect=="Dynamite" then
        local character=player.Character
        local root=character and character:FindFirstChild("HumanoidRootPart")
        local world=self.Context.WorldService
        if not root or not world then return false end
        local x,y=world:WorldToTile(root.Position)
        y=math.max(1,y-1)
        local removed=world:ExplodeAt(x,y,def.Radius or 5,def.WallPower or 3)
        if removed<=0 then
            self:Notify(player,"There is nothing breakable in the blast area.","Info")
            return false
        end
        profile.Inventory[itemId]-=1
        if profile.Inventory[itemId]<=0 then profile.Inventory[itemId]=nil end
        self:Notify(player,"Dynamite cleared foreground blocks and background walls.","Success")
        self:Send(player)
        return true
    end

    local character=player.Character
    local humanoid=character and character:FindFirstChildOfClass("Humanoid")
    if not humanoid or humanoid.Health<=0 or humanoid.Health>=humanoid.MaxHealth then
        self:Notify(player,"You do not need healing right now.","Info")
        return false
    end
    profile.Inventory[itemId]-=1
    if profile.Inventory[itemId]<=0 then profile.Inventory[itemId]=nil end
    local before=humanoid.Health
    humanoid.Health=math.min(humanoid.MaxHealth,before+(def.Heal or 0))
    self:Notify(player,def.Name.." restored "..math.floor(humanoid.Health-before).." HP.","Success")
    self:Send(player)
    return true
end

function ProfileService:Send(player)
    local profile=self:Get(player)
    if not profile then return end
    local quest=self.Context.QuestService and self.Context.QuestService:GetSnapshot(player) or nil
    self.Context.StateRemote:FireClient(player,{
        Type="Profile", Inventory=deepCopy(profile.Inventory), Equipment=deepCopy(profile.Equipment),
        BestDepth=profile.BestDepth or 0,BestHeight=profile.BestHeight or 0,Kills=profile.Kills or 0,Quest=quest,
    })
end

function ProfileService:Notify(player,message,kind)
    self.Context.NotifyRemote:FireClient(player,{Message=tostring(message),Kind=kind or "Info"})
end

function ProfileService:Save(player)
    local profile=self:Get(player)
    if not profile or not self.Store then return false end
    local snapshot=deepCopy(profile)
    snapshot.SavedAt=os.time()
    local ok,err=pcall(function()
        self.Store:UpdateAsync("u:"..player.UserId,function() return snapshot end)
    end)
    if not ok then warn("[Profiles] Save failed for "..player.Name..": "..tostring(err)); return false end
    return true
end

function ProfileService:SaveAll()
    for _,player in ipairs(Players:GetPlayers()) do self:Save(player) end
end

function ProfileService:Remove(player)
    self:Save(player)
    self.Profiles[player.UserId]=nil
end

return ProfileService
