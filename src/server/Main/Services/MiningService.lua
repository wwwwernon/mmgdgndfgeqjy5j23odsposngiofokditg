local ReplicatedStorage=game:GetService("ReplicatedStorage")
local Config=require(ReplicatedStorage.Shared.Config)
local Blocks=require(ReplicatedStorage.Shared.BlockCatalog)
local Items=require(ReplicatedStorage.Shared.ItemCatalog).Items
local MiningService={}
MiningService.__index=MiningService

function MiningService.new(context)
    local self=setmetatable({},MiningService)
    self.Context=context
    self.LastMine={}
    self.Damage={}
    self.LastPlace={}
    return self
end

local function key(x,y) return tostring(x)..":"..tostring(y) end

function MiningService:GetPickPower(player)
    local profile=self.Context.ProfileService:Get(player)
    if not profile then return 0 end
    local item=Items[profile.Equipment.Pickaxe or "WoodenPick"]
    return item and item.Power or 1
end

function MiningService:Mine(player,x,y)
    if type(x)~="number" or type(y)~="number" then return false end
    x=math.floor(x); y=math.floor(y)
    local now=os.clock()
    if now-(self.LastMine[player] or 0)<Config.Mining.RepeatDelay then return false end
    self.LastMine[player]=now
    if not self.Context.WorldService:CanInteract(player,x,y,Config.Mining.Reach) then return false end
    local world=self.Context.WorldService
    local blockId=world:GetTile(x,y)
    if not blockId then return false end
    local def=Blocks[blockId]
    if not def or blockId=="Bedrock" or def.Liquid or def.Decorative or def.NonMineable then return false end
    local power=self:GetPickPower(player)
    if power<(def.MinPick or 0) then
        self.Context.ProfileService:Notify(player,"Your pickaxe is not strong enough for "..def.Name,"Warning")
        return false
    end
    local tileKey=key(x,y)
    local required=math.max(1,(def.Hardness or 1)*1.3)
    local newDamage=(self.Damage[tileKey] or 0)+power
    self.Damage[tileKey]=newDamage
    self.Context.StateRemote:FireClient(player,{Type="BlockDamage",X=x,Y=y,Damage=math.min(1,newDamage/required)})
    if newDamage>=required then
        self.Damage[tileKey]=nil
        world:SetTile(x,y,nil)
        self.Context.StateRemote:FireClient(player,{Type="BlockMined",X=x,Y=y,BlockId=blockId})
        if def.Drop then self.Context.ProfileService:AddItem(player,def.Drop,1) end
        if self.Context.QuestService and def.Drop then self.Context.QuestService:Progress(player,"Mine",def.Drop,1) end
        self.Context.ProfileService:Notify(player,"Mined "..def.Name,"Success")
        return true
    end
    return false
end

function MiningService:Place(player,x,y,itemId)
    if type(itemId)~="string" or #itemId>40 then return false end
    x=math.floor(tonumber(x) or -9999); y=math.floor(tonumber(y) or -9999)
    local now=os.clock()
    if now-(self.LastPlace[player] or 0)<0.14 then return false end
    self.LastPlace[player]=now
    local item=Items[itemId]
    if not item or item.Type~="Block" or not item.Block then return false end
    if x<0 or x>=Config.World.Width or y<0 or y>=Config.World.Height then return false end
    if not self.Context.WorldService:CanInteract(player,x,y,Config.Mining.PlaceReach) then return false end
    local world=self.Context.WorldService
    if world:GetTile(x,y)~=nil then return false end
    local adjacent = world:GetTile(x+1,y) or world:GetTile(x-1,y) or world:GetTile(x,y+1) or world:GetTile(x,y-1)
    if not adjacent then return false end
    local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    local target=world:TileToWorld(x,y,Config.PlayerZ)
    if root and (root.Position-target).Magnitude < Config.TileSize*0.78 then return false end
    if not self.Context.ProfileService:HasItems(player,{[itemId]=1}) then return false end
    local def=Blocks[item.Block]
    if not def or not def.Placeable then return false end
    if not self.Context.ProfileService:ConsumeItems(player,{[itemId]=1}) then return false end
    world:SetTile(x,y,item.Block)
    self.Context.ProfileService:Send(player)
    return true
end

function MiningService:RemovePlayer(player)
    self.LastMine[player]=nil
    self.LastPlace[player]=nil
end

return MiningService
