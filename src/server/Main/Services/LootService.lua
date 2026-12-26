-- Dungeon container loot is separated from world generation and barrel visuals.
local ReplicatedStorage=game:GetService("ReplicatedStorage")
local Items=require(ReplicatedStorage.Shared.ItemCatalog).Items

local LootService={}
LootService.__index=LootService

local RARITY={
    BarrelCommon={Rolls={2,3},RareBonus=0.00,Multiplier=1.0},
    BarrelUncommon={Rolls={3,4},RareBonus=0.06,Multiplier=1.1},
    BarrelRare={Rolls={4,5},RareBonus=0.14,Multiplier=1.25},
    BarrelEpic={Rolls={5,6},RareBonus=0.26,Multiplier=1.5},
}

local BASE_POOL={"Coal","CopperOre","Wood","Fiber","SlimeGel"}
local MID_POOL={"IronOre","Coal","CopperOre","RootBark","CanopyFiber"}
local DEEP_POOL={"GoldOre","IronOre","CinderShard","AncientShard","RootBark"}
local HELL_POOL={"CinderShard","HollowCrystal","AncientShard","GoldOre","Coal"}
local SKY_POOL={"Cloudstone","SkyBloom","TempleFragment","CanopyFiber","HollowCrystal"}

local function choose(rng,pool)
    return pool[rng:NextInteger(1,#pool)]
end

function LootService.new(context)
    return setmetatable({Context=context},LootService)
end

function LootService:OpenDungeonBarrel(player,x,y,barrelId,biome,depth,worldSeed)
    local rarity=RARITY[barrelId] or RARITY.BarrelCommon
    local rng=Random.new((worldSeed or 1)+x*7919+y*104729+(player.UserId%65521))
    local pool
    if depth>=175 then pool=HELL_POOL
    elseif depth>=125 then pool=DEEP_POOL
    elseif depth>=70 then pool=MID_POOL
    else pool=BASE_POOL end
    if biome=="Mushroom" and depth<130 then pool={"MushroomSpore","Fiber","RootBark","BrownMushroom","Coal"} end
    if biome=="Toxic" and depth>=60 then pool={"ToxicSample","IronOre","CinderShard","Coal","HollowCrystal"} end
    if biome=="Jungle" then pool={"JungleFiber","CanopyFiber","RootBark","IronOre","SlimeGel"} end
    if depth<35 and rng:NextNumber()<0.18 then pool={"Apple","Bread","SweetBerries","Carrot","Wheat"} end
    if rng:NextNumber()<rarity.RareBonus then pool={"GoldOre","CinderShard","AncientShard","HollowCrystal","TempleFragment","Cloudstone"} end

    local rolls=rng:NextInteger(rarity.Rolls[1],rarity.Rolls[2])
    local grants={}
    for _=1,rolls do
        local itemId=choose(rng,pool)
        if Items[itemId] then
            local amount=(itemId=="AncientShard" or itemId=="HollowCrystal" or itemId=="TempleFragment" or itemId=="Cloudstone") and 1
                or math.max(1,math.floor(rng:NextInteger(1,3)*rarity.Multiplier))
            grants[itemId]=(grants[itemId] or 0)+amount
        end
    end
    for itemId,amount in pairs(grants) do self.Context.ProfileService:AddItem(player,itemId,amount) end
    self.Context.ProfileService:Notify(player,"Dungeon barrel searched: "..barrelId:gsub("Barrel",""):lower().." cache.", "Success")
    self.Context.ProfileService:Send(player)
    return grants
end

return LootService
