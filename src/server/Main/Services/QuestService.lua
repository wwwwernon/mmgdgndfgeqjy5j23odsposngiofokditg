local Config=require(game:GetService("ReplicatedStorage").Shared.Config)
local QuestService={}
QuestService.__index=QuestService

local Tracks={
    Deep={
        {Title="Copper in the Roots",Objective="Mine 8 Copper Ore",Kind="Mine",Target="CopperOre",Amount=8,Reward={Wood=8,Fiber=4}},
        {Title="First Descent",Objective="Reach 24 tiles below the surface",Kind="Depth",Target=24,Amount=1,Reward={IronOre=5}},
        {Title="Iron Age",Objective="Craft an Iron Pickaxe",Kind="Craft",Target="IronPick",Amount=1,Reward={Coal=8}},
        {Title="Rootbound Colossus",Objective="Defeat the guardian of the Verdant Temple",Kind="Boss",Target="RootboundColossus",Amount=1,Reward={AncientShard=2,CinderShard=5}},
        {Title="Cinder Tools",Objective="Craft a Cinder Pickaxe",Kind="Craft",Target="CinderPick",Amount=1,Reward={CinderShard=8}},
        {Title="The Hollow",Objective="Reach 140 tiles below the surface",Kind="Depth",Target=140,Amount=1,Reward={HollowCrystal=8}},
        {Title="A Tool for the Deep",Objective="Craft the Hollow Pickaxe",Kind="Craft",Target="HollowPick",Amount=1,Reward={HollowCrystal=12}},
    },
    High={
        {Title="Up the Boughs",Objective="Reach 18 tiles above the surface",Kind="Height",Target=18,Amount=1,Reward={CanopyFiber=8}},
        {Title="Grapple Line",Objective="Craft a Grapple Rig",Kind="Craft",Target="GrappleRig",Amount=1,Reward={SkyBloom=4}},
        {Title="Wind Shelf",Objective="Craft a Feather Glider",Kind="Craft",Target="FeatherGlider",Amount=1,Reward={Cloudstone=8}},
        {Title="Aerie Sentinel",Objective="Defeat the Cloud Sanctum guardian",Kind="Boss",Target="AerieSentinel",Amount=1,Reward={SkyBloom=12,Cloudstone=8}},
        {Title="Aether Wings",Objective="Craft Aether Wings",Kind="Craft",Target="AetherWings",Amount=1,Reward={SkyBloom=12}},
        {Title="Cloud Reach",Objective="Reach 45 tiles above the surface",Kind="Height",Target=45,Amount=1,Reward={TempleFragment=3}},
    },
}

function QuestService.new(context)
    local self=setmetatable({},QuestService)
    self.Context=context
    return self
end

function QuestService:Initialize(player)
    local profile=self.Context.ProfileService:Get(player)
    if not profile then return end
    if type(profile.Quests)~="table" then profile.Quests={DeepIndex=1,DeepProgress=0,HighIndex=1,HighProgress=0,Completed={}} end
    profile.Quests.DeepIndex=math.clamp(tonumber(profile.Quests.DeepIndex) or 1,1,#Tracks.Deep+1)
    profile.Quests.HighIndex=math.clamp(tonumber(profile.Quests.HighIndex) or 1,1,#Tracks.High+1)
    profile.Quests.DeepProgress=math.max(0,tonumber(profile.Quests.DeepProgress) or 0)
    profile.Quests.HighProgress=math.max(0,tonumber(profile.Quests.HighProgress) or 0)
    profile.Quests.Completed=profile.Quests.Completed or {}
end

function QuestService:_active(profile,trackName)
    local q=profile.Quests
    local index=trackName=="Deep" and q.DeepIndex or q.HighIndex
    return Tracks[trackName][index],index
end

function QuestService:_setProgress(profile,trackName,value)
    if trackName=="Deep" then profile.Quests.DeepProgress=value else profile.Quests.HighProgress=value end
end

function QuestService:_getProgress(profile,trackName)
    return trackName=="Deep" and profile.Quests.DeepProgress or profile.Quests.HighProgress
end

function QuestService:_advance(player,trackName,quest)
    local profile=self.Context.ProfileService:Get(player)
    if not profile then return end
    local q=profile.Quests
    local index=trackName=="Deep" and q.DeepIndex or q.HighIndex
    q.Completed[trackName..":"..tostring(index)]=true
    for itemId,amount in pairs(quest.Reward or {}) do self.Context.ProfileService:AddItem(player,itemId,amount) end
    self:_setProgress(profile,trackName,0)
    if trackName=="Deep" then q.DeepIndex=math.min(q.DeepIndex+1,#Tracks.Deep+1) else q.HighIndex=math.min(q.HighIndex+1,#Tracks.High+1) end
    self.Context.ProfileService:Notify(player,trackName.." frontier advanced: "..quest.Title,"Success")
end

function QuestService:Progress(player,kind,target,amount)
    local profile=self.Context.ProfileService:Get(player)
    if not profile or not profile.Quests then return end
    for _,trackName in ipairs({"Deep","High"}) do
        local quest=self:_active(profile,trackName)
        if quest and quest.Kind==kind and (quest.Target==target or quest.Target==nil) then
            local current=self:_getProgress(profile,trackName)+(amount or 1)
            self:_setProgress(profile,trackName,current)
            if current>=quest.Amount then self:_advance(player,trackName,quest) end
        end
    end
    self.Context.ProfileService:Send(player)
end

function QuestService:CheckMilestones(player,depth,height)
    local profile=self.Context.ProfileService:Get(player)
    if not profile then return end
    if depth>(profile.BestDepth or 0) then profile.BestDepth=depth end
    if height>(profile.BestHeight or 0) then profile.BestHeight=height end
    local bestDepth=profile.BestDepth or depth
    local bestHeight=profile.BestHeight or height
    local deepQuest=self:_active(profile,"Deep")
    if deepQuest and deepQuest.Kind=="Depth" and bestDepth>=deepQuest.Target then
        self:Progress(player,"Depth",deepQuest.Target,1)
    end
    local highQuest=self:_active(profile,"High")
    if highQuest and highQuest.Kind=="Height" and bestHeight>=highQuest.Target then
        self:Progress(player,"Height",highQuest.Target,1)
    end
end

function QuestService:GetSnapshot(player)
    local profile=self.Context.ProfileService:Get(player)
    if not profile then return nil end
    local q=profile.Quests
    local function pack(trackName)
        local quest,index=self:_active(profile,trackName)
        if not quest then return {Complete=true,Title="Frontier Completed",Objective="All goals achieved",Progress=0,Amount=0} end
        local progress=self:_getProgress(profile,trackName)
        return {Complete=false,Index=index,Title=quest.Title,Objective=quest.Objective,Progress=progress,Amount=quest.Amount,Description=quest.Description or ""}
    end
    return {Deep=pack("Deep"),High=pack("High")}
end

return QuestService
