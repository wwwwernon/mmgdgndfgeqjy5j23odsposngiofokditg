local ReplicatedStorage=game:GetService("ReplicatedStorage")
local Config=require(ReplicatedStorage.Shared.Config)
local Items=require(ReplicatedStorage.Shared.ItemCatalog).Items
local CombatService={}
CombatService.__index=CombatService

function CombatService.new(context)
    local self=setmetatable({},CombatService)
    self.Context=context
    self.LastAttack={}
    return self
end

function CombatService:Attack(player,enemyId)
    if type(enemyId)~="string" or #enemyId>80 then return false end
    local now=os.clock()
    if now-(self.LastAttack[player] or 0)<Config.Combat.Cooldown then return false end
    self.LastAttack[player]=now
    local target=self.Context.EnemyService:GetEnemy(enemyId)
    if not target or not target.PrimaryPart then return false end
    local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    if not root or (root.Position-target.PrimaryPart.Position).Magnitude>Config.Combat.Reach then return false end
    local profile=self.Context.ProfileService:Get(player)
    if not profile then return false end
    local weapon=Items[profile.Equipment.Weapon or "WoodenBlade"]
    local damage=weapon and weapon.Damage or 6
    return self.Context.EnemyService:Damage(enemyId,damage,player)
end

return CombatService
