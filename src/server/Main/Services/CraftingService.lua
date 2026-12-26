local ReplicatedStorage=game:GetService("ReplicatedStorage")
local Catalog=require(ReplicatedStorage.Shared.ItemCatalog)
local CraftingService={}
CraftingService.__index=CraftingService

function CraftingService.new(context)
    local self=setmetatable({},CraftingService)
    self.Context=context
    return self
end

function CraftingService:Craft(player,itemId)
    if type(itemId)~="string" or #itemId>40 then return false,"Invalid recipe" end
    local recipe=Catalog.Recipes[itemId]
    local item=Catalog.Items[itemId]
    if not recipe or not item then return false,"Unknown recipe" end
    if not self.Context.WorldService:GetStationNear(player,recipe.NeedsStation) then
        return false,"You need a nearby "..recipe.NeedsStation
    end
    local profiles=self.Context.ProfileService
    if not profiles:HasItems(player,recipe.Requires) then return false,"Not enough materials" end
    if not profiles:ConsumeItems(player,recipe.Requires) then return false,"Materials changed; try again" end
    profiles:AddItem(player,itemId,recipe.Gives or 1)
    profiles:Equip(player,itemId)
    if self.Context.QuestService then self.Context.QuestService:Progress(player,"Craft",itemId,1) end
    profiles:Notify(player,"Crafted: "..item.Name,"Success")
    return true
end

return CraftingService
