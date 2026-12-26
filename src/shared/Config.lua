-- Vertical Frontier: a side-view sandbox inspired by Terraria's system layout.
-- Coordinates: X = horizontal, Y = vertical, Z = depth. One world contains the hub and expedition.
local Config = {}

Config.GameName = "Vertical Frontier"
-- 3.1-stud tile brings a standard Roblox avatar to roughly 1.75-2 tiles tall.
-- All X/Y world coordinates derive from this scale, preserving the Terraria-like world aspect.
Config.TileSize = 3.1
Config.PlayerZ = 0.9
Config.VisualZ = -0.15
Config.VisualDepth = 2.0
Config.ColliderZ = 0.9
Config.ColliderDepth = 2.2
Config.DecorZ = -0.55
Config.World = {
    Width = 840,             -- 1:5 tile scale of Terraria Small (4200 x 1200); same 3.5:1 aspect.
    Height = 320,
    ChunkSize = 16,
    RenderRadiusX = 2,
    RenderRadiusY = 1,
    UnloadRadiusX = 3,
    UnloadRadiusY = 2,
    SpawnX = 420,
    SeaLevelOffset = 8,
    SurfaceBase = 220,
    MinUnderworldY = 3,
    WorldBottomY = 0,
    SkyStartY = 252,
    SkyMaxY = 318,
    HellTopY = 34,
    -- Wall plane touches the rear face of foreground visuals; image plane sits behind it.
    BackgroundZ = -1.25,
    LobbyWidth = 17,
    LobbyHeight = 8,
}

Config.Camera = {
    FieldOfView = 34,
    Distance = 43.4,
    SideOffset = 4.96,
    HeightOffset = 2.1,
    Smoothness = 13,
}

Config.Movement = {
    WalkSpeed = 19.0,
    JumpPower = 58,
    MaxHorizontalSpeed = 24,
    PlaneTolerance = 0.06,
}

Config.Mining = {
    Reach = 15.5,
    PlaceReach = 15.5,
    RepeatDelay = 0.18,
}

Config.Combat = {
    Reach = 11.6,
    Cooldown = 0.36,
    ContactDamage = 10,
}

Config.Mobility = {
    GrappleReach = 46.5,
    GrappleCooldown = 2.6,
    GrappleImpulse = 65.1,
    GlideDuration = 2.7,
    GlideCooldown = 7.0,
    GlideFallSpeed = -7.0,
    DashDuration = 0.16,
    DashCooldown = 2.2,
    DashSpeed = 49.6,
}

Config.Progression = {
    -- World is a 1:5 tile-scale layout of Terraria Small (4200 x 1200): 840 x 240,
    -- same 3.5:1 ratio. Surface ~184, sky cap 238, underworld bottom 0.
    DeepBands = {
        {Name="Rootway", MinDepth=0, MaxDepth=42, PickPower=1, Defense=0},
        {Name="Iron Galleries", MinDepth=43, MaxDepth=95, PickPower=2, Defense=3},
        {Name="Cinder Fault", MinDepth=96, MaxDepth=154, PickPower=3, Defense=7},
        {Name="The Hollow", MinDepth=155, MaxDepth=219, PickPower=4, Defense=11},
    },
    HighBands = {
        {Name="Lower Boughs", MinHeight=0, MaxHeight=24, Mobility="None"},
        {Name="Crownwalk", MinHeight=25, MaxHeight=50, Mobility="GrappleRig"},
        {Name="Wind Shelf", MinHeight=51, MaxHeight=76, Mobility="FeatherGlider"},
        {Name="Cloud Reach", MinHeight=77, MaxHeight=98, Mobility="AetherWings"},
    },
}

Config.Enemies = {
    SpawnInterval = 4.0,
    MaxNearPlayer = 8,
    ActivationRange = 86.8,
    DespawnRange = 142.6,
    ThinkInterval = 0.12,
}

return Config
