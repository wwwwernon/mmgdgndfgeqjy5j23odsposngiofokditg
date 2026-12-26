local Players=game:GetService("Players")
local Workspace=game:GetService("Workspace")
local ReplicatedStorage=game:GetService("ReplicatedStorage")
local Config=require(ReplicatedStorage.Shared.Config)
local MobilityService={}
MobilityService.__index=MobilityService

function MobilityService.new(context)
    local self=setmetatable({},MobilityService)
    self.Context=context
    self.Cooldowns={}
    self.Gliding={}
    game:GetService("RunService").Heartbeat:Connect(function() self:Step() end)
    return self
end

function MobilityService:_profile(player)
    return self.Context.ProfileService:Get(player)
end

function MobilityService:_root(player)
    local char=player.Character
    return char and char:FindFirstChild("HumanoidRootPart")
end

function MobilityService:Grapple(player,target)
    local profile=self:_profile(player)
    local root=self:_root(player)
    if not profile or not root or not profile.Equipment.Grapple or profile.Equipment.Grapple=="" then return false end
    local now=os.clock()
    self.Cooldowns[player]=self.Cooldowns[player] or {}
    if now-(self.Cooldowns[player].Grapple or 0)<Config.Mobility.GrappleCooldown then return false end
    if typeof(target)~="Vector3" then return false end
    target=Vector3.new(target.X,target.Y,root.Position.Z)
    local delta=target-root.Position
    if delta.Magnitude>Config.Mobility.GrappleReach or delta.Magnitude<5 then return false end
    local params=RaycastParams.new()
    params.FilterType=Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances={player.Character}
    local hit=Workspace:Raycast(root.Position,delta,params)
    if not hit then return false end
    local direction=(hit.Position-root.Position).Unit
    local impulse=(direction*Config.Mobility.GrappleImpulse+Vector3.new(0,23,0))*root.AssemblyMass
    root:ApplyImpulse(impulse)
    self.Cooldowns[player].Grapple=now
    return true
end

function MobilityService:Glide(player)
    local profile=self:_profile(player)
    local root=self:_root(player)
    if not profile or not root or not profile.Equipment.Glider or profile.Equipment.Glider=="" then return false end
    local groundParams=RaycastParams.new()
    groundParams.FilterType=Enum.RaycastFilterType.Exclude
    groundParams.FilterDescendantsInstances={player.Character}
    local ground=Workspace:Raycast(root.Position,Vector3.new(0,-(root.Size.Y*0.5+1.4),0),groundParams)
    if ground then return false end -- gliding only slows an actual fall; it is not a permanent lift.
    local now=os.clock()
    self.Cooldowns[player]=self.Cooldowns[player] or {}
    if now-(self.Cooldowns[player].Glide or 0)<Config.Mobility.GlideCooldown then return false end
    self.Cooldowns[player].Glide=now
    self.Gliding[player]=now+Config.Mobility.GlideDuration
    return true
end

function MobilityService:Dash(player,direction)
    local profile=self:_profile(player)
    local root=self:_root(player)
    if not profile or not root or not profile.Equipment.Boots or profile.Equipment.Boots=="" then return false end
    local now=os.clock()
    self.Cooldowns[player]=self.Cooldowns[player] or {}
    if now-(self.Cooldowns[player].Dash or 0)<Config.Mobility.DashCooldown then return false end
    direction=direction==-1 and -1 or 1
    local velocity=root.AssemblyLinearVelocity
    root.AssemblyLinearVelocity=Vector3.new(direction*Config.Mobility.DashSpeed,math.max(velocity.Y,1),0)
    self.Cooldowns[player].Dash=now
    return true
end

function MobilityService:Step()
    local now=os.clock()
    for player,finish in pairs(self.Gliding) do
        if now>=finish or not player.Parent then
            self.Gliding[player]=nil
        else
            local root=self:_root(player)
            if root then
                local velocity=root.AssemblyLinearVelocity
                if velocity.Y<Config.Mobility.GlideFallSpeed then
                    root.AssemblyLinearVelocity=Vector3.new(velocity.X,Config.Mobility.GlideFallSpeed,0)
                end
            end
        end
    end
end

function MobilityService:RemovePlayer(player)
    self.Cooldowns[player]=nil
    self.Gliding[player]=nil
end

return MobilityService
