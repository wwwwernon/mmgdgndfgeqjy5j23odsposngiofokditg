-- Procedural vertical sandbox generation. Original multi-pass algorithm inspired by
-- the broad strata/biome/cave/ore/sky-island structure of side-view sandbox worlds.
-- X = horizontal tiles, Y = vertical tiles, tile origin is the centre of a cell.
--
-- This revision adds:
--   * 3-layer background walls: Walls[x][y] = { near, mid, far }
--   * WallCategories[x][y] = "sky" | "mine" | "cave" | "structure"
--   * Fixed hub village at Config.World.SpawnX (HUB_X)
--   * No procedural lobby/gallery footprint; hub is part of the generated world
--   * Cave variety: random holes, small/large worms, 3D noise caves, shafts, crypts
--   * Sky islands above SKY_WALL_Y with TerrariaFlyingIslands-style shape

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Blocks = require(ReplicatedStorage.Shared.BlockCatalog)
local VisualCatalog = require(ReplicatedStorage.Shared.VisualCatalog)
local okPools, WorldAssetPools = pcall(require, ReplicatedStorage.Shared.WorldAssetPools)
if not okPools or type(WorldAssetPools) ~= "table" then WorldAssetPools = {} end
local WorldGenerator = {}
local W, H = Config.World.Width, Config.World.Height

--==========================================================================
-- CONSTANTS
--==========================================================================
local WALL_LAYERS = 3
local WALL_NONE = false

local HUB_X = Config.World.SpawnX or math.clamp(math.floor(W * 0.22), 60, W - 60)
local HUB_HALF_WIDTH = 20
local HUB_SURFACE_TARGET = 228

local SKY_WALL_Y = 246
local MINE_DEEP_Y = 72

--==========================================================================
-- WALL PALETTES (near, mid, far)
--==========================================================================
local BiomeWallPalette = {
    OceanEdge = {"cobblestone", "stone",             "tuff"},
    Frost     = {"packed_ice",  "ice",               "stone"},
    Rootwood  = {"dirt",        "rooted_dirt",       "stone"},
    Sunscar   = {"sandstone",   "cut_sandstone",     "red_sandstone"},
    Verdant   = {"moss_block",  "mossy_cobblestone", "stone"},
    Glowfen   = {"mossy_stone_bricks", "mossy_cobblestone", "tuff"},
    Mushroom  = {"mycelium_side", "mushroom_stem", "mossy_stone_bricks"},
    Jungle    = {"moss_block", "jungle_planks", "rooted_dirt"},
    Toxic     = {"mud", "mossy_stone_bricks", "deepslate"},
    Cinder    = {"basalt_side", "blackstone", "deepslate"},
    Ashlands  = {"blackstone",  "tuff",              "deepslate"},
}
local DeepWallPalette = {"deepslate", "cobbled_deepslate", "deepslate"}

WorldGenerator.WallAliases = {
    StoneWall     = "stone",
    DirtWall      = "dirt",
    CaveWall      = "tuff",
    SandstoneWall = "sandstone",
    MossWall      = "moss_block",
    IceWall       = "packed_ice",
    CinderWall    = "netherrack",
}

--==========================================================================
-- UTILITIES
--==========================================================================
local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

local function wallTextureApproved(wallId)
    if WorldAssetPools.Generated ~= true then return true end
    if WorldAssetPools.WallTextures and WorldAssetPools.WallTextures[wallId] == true then return true end
    if WorldAssetPools.BlockTextures then
        local alias = WorldGenerator.WallAliases[wallId] or wallId
        return WorldAssetPools.BlockTextures[alias] == true
    end
    return true
end

local function textureApproved(textureName)
    if WorldAssetPools.Generated ~= true then return true end
    return WorldAssetPools.BlockTextures and WorldAssetPools.BlockTextures[textureName] == true
end

local function modelApproved(modelId)
    if not modelId or WorldAssetPools.Generated ~= true then return false end
    return WorldAssetPools.ModelIds and WorldAssetPools.ModelIds[modelId] == true
end

local function blockUsable(blockId)
    local def = Blocks[blockId]
    if not def then return false end
    local modelId = def.AssetModel or def.Texture
    if modelApproved(modelId) then return true end
    if def.Texture == nil then return true end
    local keys = {def.Texture, def.TopTexture, def.SideTexture, def.FrontTexture, def.BottomTexture}
    for _, k in ipairs(keys) do
        if k and textureApproved(k) then return true end
    end
    return false
end

local BIOME_BANDS = {
    {"Frost",36,110},{"Rootwood",111,190},{"Mushroom",191,270},
    {"Sunscar",271,350},{"Verdant",351,430},{"Jungle",431,510},
    {"Glowfen",511,590},{"Toxic",591,670},{"Cinder",671,750},{"Ashlands",751,W-25},
}

local function biomeAt(x,seed)
    if x < 24 or x >= W - 24 then return "OceanEdge" end
    local selected=BIOME_BANDS[#BIOME_BANDS][1]
    for index,band in ipairs(BIOME_BANDS) do
        if x>=band[2] and x<=band[3] then selected=band[1]; break end
    end
    -- A noisy 20-tile transition band blends neighboring biome columns without a hard seam.
    for index=1,#BIOME_BANDS-1 do
        local left,right=BIOME_BANDS[index],BIOME_BANDS[index+1]
        local boundary=left[3]
        if math.abs(x-boundary)<=10 then
            local t=clamp((x-(boundary-10))/20,0,1)
            local noise=(math.noise(x*0.13,(seed or 0)*0.001,index*2.7)+1)*0.5
            return noise<t and right[1] or left[1]
        end
    end
    return selected
end

local function makeGrid()
    local grid = table.create(W)
    for x = 1, W do grid[x] = table.create(H) end
    return grid
end

local function makeWallGrid()
    local grid = table.create(W)
    for x = 1, W do
        local col = table.create(H)
        for y = 1, H do col[y] = {WALL_NONE, WALL_NONE, WALL_NONE} end
        grid[x] = col
    end
    return grid
end

--==========================================================================
-- EXPORTED DYNAMITE API
--==========================================================================
function WorldGenerator.CarveBackground(world, x, y, strength)
    if not world or not world.Walls then return 0 end
    if x < 0 or x >= W or y < 0 or y >= H then return 0 end
    local w = world.Walls[x + 1][y + 1]
    if not w or type(w) ~= "table" then return 0 end
    strength = math.clamp(strength or 1, 1, WALL_LAYERS)
    local carved = 0
    for i = 1, strength do
        if w[i] then w[i] = WALL_NONE; carved += 1 end
    end
    return carved
end

function WorldGenerator.GetWallDepth(world, x, y)
    if not world or not world.Walls then return 0 end
    if x < 0 or x >= W or y < 0 or y >= H then return 0 end
    local w = world.Walls[x + 1][y + 1]
    if not w or type(w) ~= "table" then return w and 1 or 0 end
    local n = 0
    for i = 1, WALL_LAYERS do if w[i] then n += 1 end end
    return n
end

--==========================================================================
-- MAIN GENERATOR
--==========================================================================
function WorldGenerator.Generate(seed)
    local rng = Random.new(seed)
    local tiles = makeGrid()
    local walls = makeWallGrid()
    local wallCategories = makeGrid()
    local surface, biomes = table.create(W), table.create(W)
    local markers = {
        Bosses = {}, Stations = {}, SpecialRooms = {},
        DungeonEntrances = {}, SurfaceSettlements = {}, Crypts = {},
        VillageHouses = {}, Villages = {}, LootContainers = {}, FluidSources = {}, Decor = {}, ReservedZones = {},
    }

    local hubLeft = HUB_X - HUB_HALF_WIDTH
    local hubRight = HUB_X + HUB_HALF_WIDTH

    local meta = {
        Seed = seed, Width = W, Height = H, TileSize = Config.TileSize,
        TerrariaSmallScale = 0.2, WallLayers = WALL_LAYERS,
        HubX = HUB_X, HubSurface = HUB_SURFACE_TARGET,
        SkyWallY = SKY_WALL_Y, MineDeepY = MINE_DEEP_Y,
    }

    local function inBounds(x, y) return x >= 0 and x < W and y >= 0 and y < H end
    local function get(x, y)
        if not inBounds(x, y) then return nil end
        return tiles[x + 1][y + 1]
    end
    local function set(x, y, id)
        if inBounds(x, y) then
            if type(id)=="string" then
                id=(VisualCatalog.GenerationAliases and VisualCatalog.GenerationAliases[id]) or id
            end
            tiles[x + 1][y + 1] = id
            return true
        end
        return false
    end

    local function setWallLayers(x, y, near, mid, far)
        if not inBounds(x, y) then return end
        local w = walls[x + 1][y + 1]
        if near ~= nil then w[1] = near end
        if mid ~= nil then w[2] = mid end
        if far ~= nil then w[3] = far end
    end
    local function setWallNear(x, y, id)
        if not inBounds(x, y) then return end
        walls[x + 1][y + 1][1] = id
    end
    local function clearWalls(x, y)
        if not inBounds(x, y) then return end
        local w = walls[x + 1][y + 1]
        w[1] = WALL_NONE; w[2] = WALL_NONE; w[3] = WALL_NONE
    end
    local function getWallNear(x, y)
        if not inBounds(x, y) then return WALL_NONE end
        return walls[x + 1][y + 1][1] or WALL_NONE
    end

    local function addReservedZone(x0, y0, x1, y1, label)
        markers.ReservedZones[#markers.ReservedZones + 1] = {
            X0 = math.min(x0, x1), Y0 = math.min(y0, y1),
            X1 = math.max(x0, x1), Y1 = math.max(y0, y1),
            Label = label or "zone",
        }
    end
    local function isReserved(x, y)
        for _, z in ipairs(markers.ReservedZones) do
            if x >= z.X0 and x <= z.X1 and y >= z.Y0 and y <= z.Y1 then return true end
        end
        return false
    end
    local function inHubZone(x)
        return math.abs(x - HUB_X) <= HUB_HALF_WIDTH
    end

    local function chooseUsable(list, fallback)
        local available = {}
        for _, id in ipairs(list or {}) do
            if blockUsable(id) then table.insert(available, id) end
        end
        if #available > 0 then return available[rng:NextInteger(1, #available)] end
        if fallback and blockUsable(fallback) then return fallback end
        return nil
    end

    local function fillEllipse(cx, cy, rx, ry, id, replaceOnlyAir)
        rx, ry = math.max(1, rx), math.max(1, ry)
        for x = math.floor(cx - rx), math.ceil(cx + rx) do
            for y = math.floor(cy - ry), math.ceil(cy + ry) do
                if inBounds(x, y) and ((x - cx) ^ 2 / (rx * rx) + (y - cy) ^ 2 / (ry * ry) <= 1) then
                    if not replaceOnlyAir or get(x, y) == nil then set(x, y, id) end
                end
            end
        end
    end

    local function fillFloorPool(cx, cy, rx, ry, maxDepth, fluidId)
        rx, ry = math.max(1, rx), math.max(1, ry)
        maxDepth = math.clamp(math.floor(maxDepth or 1), 1, 3)
        fluidId = fluidId or "Water"
        local source = nil
        for ox = -math.ceil(rx), math.ceil(rx) do
            local nx = ox / rx
            if math.abs(nx) <= 1 then
                local x = math.floor(cx + ox)
                local lowerContour = cy - ry * math.sqrt(math.max(0, 1 - nx * nx))
                local supportY = math.floor(lowerContour)
                local scan = 0
                while inBounds(x, supportY) and get(x, supportY) == nil and scan < 5 do
                    supportY -= 1
                    scan += 1
                end
                local supportId = get(x, supportY)
                local supportDef = supportId and Blocks[supportId]
                if supportDef and supportDef.Solid and not supportDef.Liquid then
                    local fillHeight = math.max(1, math.floor(maxDepth * (1 - math.abs(nx) * 0.65)))
                    for dy = 1, fillHeight do
                        local fluidY = supportY + dy
                        if inBounds(x, fluidY) and get(x, fluidY) == nil then
                            set(x, fluidY, fluidId)
                            if not source then source = {X=x,Y=fluidY,Id=fluidId} end
                        else
                            break
                        end
                    end
                end
            end
        end
        if source then markers.FluidSources[#markers.FluidSources+1]=source end
    end

    local function carveEllipse(cx, cy, rx, ry, wallId, category)
        rx, ry = math.max(1, rx), math.max(1, ry)
        local nearId = wallId or "tuff"
        for x = math.floor(cx - rx), math.ceil(cx + rx) do
            for y = math.floor(cy - ry), math.ceil(cy + ry) do
                if inBounds(x, y) and y > Config.World.MinUnderworldY + 2 then
                    local dx, dy = (x - cx) / rx, (y - cy) / ry
                    if dx * dx + dy * dy <= 1 and get(x, y) ~= "Bedrock" and not isReserved(x, y) then
                        set(x, y, nil)
                        setWallNear(x, y, nearId)
                        if category then wallCategories[x + 1][y + 1] = category end
                    end
                end
            end
        end
    end

    --==========================================================================
    -- PASS 1: strata + surface + 3-layer walls
    --==========================================================================
    for x = 0, W - 1 do
        local n1 = math.noise(x * 0.012, seed * 0.001, 0)
        local n2 = math.noise(x * 0.036, seed * 0.002, 8)
        local n3 = math.noise(x * 0.083, seed * 0.003, 21)
        local biome = biomeAt(x, seed)
        local h = math.floor(Config.World.SurfaceBase + n1 * 10.5 + n2 * 5.2 + n3 * 2.4)
        if biome == "Frost" then h = h + 3
        elseif biome == "Sunscar" then h = h - 4
        elseif biome == "Glowfen" or biome == "Mushroom" then h = h - 2
        elseif biome == "Toxic" then h = h - 5
        elseif biome == "Cinder" then h = h - 7
        elseif biome == "Ashlands" then h = h - 4 end
        h = clamp(h, 202, 244)
        surface[x + 1], biomes[x + 1] = h, biome

        local pal = BiomeWallPalette[biome] or BiomeWallPalette.OceanEdge
        local nearPal, midPal, farPal = pal[1], pal[2], pal[3]

        for y = 0, h do
            local id
            if y == 0 then id = "Bedrock"
            elseif y <= (Config.World.HellTopY or 34) then id = "Hellstone"
            elseif y <= 58 then id = "DeepStone"
            elseif y <= h - 78 then id = "Stone"
            elseif y <= h - 16 then
                if biome == "Sunscar" then id = "Sandstone"
                elseif biome == "Frost" then id = "Snow"
                elseif biome == "Glowfen" then id = "MossStone"
                elseif biome == "Mushroom" then id = "Mycelium"
                elseif biome == "Toxic" then id = "ToxicMud"
                elseif biome == "Jungle" then id = "JungleGrass"
                elseif biome == "Cinder" or biome == "Ashlands" then id = "Cinderstone"
                else id = "Dirt" end
            elseif y < h then
                if biome == "Sunscar" then id = "Sand"
                elseif biome == "Frost" then id = "Snow"
                elseif biome == "Glowfen" then id = "MossStone"
                elseif biome == "Mushroom" then id = "Mycelium"
                elseif biome == "Toxic" then id = "ToxicMud"
                elseif biome == "Jungle" then id = "JungleGrass"
                elseif biome == "Cinder" or biome == "Ashlands" then id = "Cinderstone"
                else id = "Dirt" end
            else
                if biome == "Sunscar" then id = "Sand"
                elseif biome == "Frost" then id = "SnowGrass"
                elseif biome == "Glowfen" then id = "MossStone"
                elseif biome == "Mushroom" then id = "Mycelium"
                elseif biome == "Toxic" then id = "ToxicMud"
                elseif biome == "Jungle" then id = "JungleGrass"
                elseif biome == "Cinder" or biome == "Ashlands" then id = "Cinderstone"
                else id = "Grass" end
            end
            set(x, y, id)

            if y <= h - 2 then
                if y <= 58 then
                    setWallLayers(x, y, DeepWallPalette[1], DeepWallPalette[1], DeepWallPalette[1])
                else
                    local depthBelowSurface = h - y
                    local wallId
                    if depthBelowSurface <= 12 then wallId = nearPal
                    elseif depthBelowSurface <= 32 then wallId = "calcite"
                    elseif depthBelowSurface <= 58 then wallId = "smooth_stone"
                    elseif depthBelowSurface <= 92 then wallId = "stone"
                    elseif depthBelowSurface <= 126 then wallId = "cobbled_deepslate"
                    else wallId = "deepslate" end
                    setWallLayers(x, y, wallId, wallId, wallId)
                end
                -- Only underground gets mine/cave category (above surface handled below)
                if y > MINE_DEEP_Y then
                    wallCategories[x + 1][y + 1] = "mine"
                else
                    wallCategories[x + 1][y + 1] = "cave"
                end
            end
        end
        -- Open sky has no block wall. A biome image plane is rendered behind the world instead.
        for y = h + 1, H - 1 do
            wallCategories[x + 1][y + 1] = "sky"
        end
    end

    --==========================================================================
    -- PASS 2: reserve the hub and biome villages before carvers
    --==========================================================================
    -- Hub
    for x = hubLeft, hubRight do
        if x >= 0 and x < W then
            local oldH = surface[x + 1]
            local biome = biomes[x + 1]
            local pal = BiomeWallPalette[biome] or BiomeWallPalette.OceanEdge
            if oldH > HUB_SURFACE_TARGET then
                for y = HUB_SURFACE_TARGET + 1, oldH do
                    set(x, y, nil)
                    clearWalls(x, y)
                end
            elseif oldH < HUB_SURFACE_TARGET then
                for y = oldH + 1, HUB_SURFACE_TARGET do
                    set(x, y, "Dirt")
                    setWallLayers(x, y, pal[1], pal[2], pal[3])
                end
            end
            surface[x + 1] = HUB_SURFACE_TARGET
            for y = 1, HUB_SURFACE_TARGET do
                if walls[x + 1][y + 1][1] == WALL_NONE then
                    setWallLayers(x, y, pal[1], pal[2], pal[3])
                end
            end
            local topBlock = (biome == "Sunscar" and "Sand") or (biome == "Frost" and "SnowGrass")
                or (biome == "Glowfen" and "MossStone") or (biome == "Mushroom" and "Mycelium")
                or (biome == "Toxic" and "ToxicMud") or (biome == "Jungle" and "JungleGrass")
                or ((biome == "Cinder" or biome == "Ashlands") and "Cinderstone") or "Grass"
            set(x, HUB_SURFACE_TARGET, topBlock)
        end
    end
    addReservedZone(hubLeft, math.max(1, HUB_SURFACE_TARGET - 24), hubRight, HUB_SURFACE_TARGET + 14, "hub")
    markers.Hub = {X = HUB_X, Y = HUB_SURFACE_TARGET + 2, Surface = HUB_SURFACE_TARGET}

    -- Biome towns are protected before cave carving and ore placement.
    local villageCenters = {72, 150, 230, 310, 375, 470, 550, 630, 710, 790}
    for _, center in ipairs(villageCenters) do
        local x0, x1 = center - 19, center + 19
        local highSurface = 0
        for x = x0, x1 do highSurface = math.max(highSurface, surface[clamp(x + 1, 1, W)]) end
        addReservedZone(x0, math.max(1, highSurface - 22), x1, highSurface + 14, "village_" .. string.lower(biomes[center + 1]))
    end

    --==========================================================================
    -- PASS 3: oceans
    --==========================================================================
    local function decorateOceanColumn(x)
        local h = surface[x + 1]
        for y = 0, h do if y >= h - 7 then set(x, y, "Sand") end end
        for y = h + 1, math.min(H - 1, h + 8) do set(x, y, "Water") end
        if rng:NextNumber() < 0.58 then
            local aquatic = chooseUsable({
                "BrainCoral", "TubeCoral", "FireCoral", "BubbleCoral", "HornCoral",
                "Kelp", "Seagrass", "TallSeagrass", "SeaPickle",
            }, "Seagrass")
            if aquatic then
                set(x, h + 1, aquatic)
                if aquatic == "Kelp" or aquatic == "TallSeagrass" then
                    local height = rng:NextInteger(2, 4)
                    for dy = 2, height do
                        if get(x, h + dy) == "Water" then set(x, h + dy, aquatic) else break end
                    end
                end
            end
        end
        if get(x, h + 8) == "Water" and rng:NextNumber() < 0.055 and blockUsable("LilyPad") then
            set(x, h + 9, "LilyPad")
        end
    end
    for x = 0, 23 do decorateOceanColumn(x) end
    for x = W - 24, W - 1 do decorateOceanColumn(x) end

    --==========================================================================
    -- PASS 4: random holes
    --==========================================================================
    for i = 1, 150 do
        local x = rng:NextInteger(28, W - 29)
        local h = surface[x + 1]
        local y = rng:NextInteger(42, math.max(44, h - 10))
        if not isReserved(x, y) then
            local r = rng:NextNumber(1.2, 2.8)
            carveEllipse(x, y, r, r * rng:NextNumber(0.7, 1.1), "tuff", "cave")
        end
    end

    --==========================================================================
    -- PASS 5: worms (small & large) with noise-modulated width
    --==========================================================================
    local function carveWorm(x0, y0, steps, baseRadius, radiusVariation, wallId, category)
        local x, y = x0, y0
        local dx = rng:NextNumber(-1, 1)
        local dy = rng:NextNumber(-0.35, 0.35)
        local radius = baseRadius
        for step = 1, steps do
            local noiseW = math.noise(x * 0.08, y * 0.07, step * 0.03 + seed * 0.001)
            local r = clamp(radius + noiseW * radiusVariation, 1.2, baseRadius + radiusVariation)
            carveEllipse(x, y, r, r * 0.82, wallId, category)
            dx = clamp(dx + rng:NextNumber(-0.55, 0.55), -1.45, 1.45)
            dy = clamp(dy + rng:NextNumber(-0.28, 0.28), -0.9, 0.9)
            x += dx; y += dy
            radius = clamp(radius + rng:NextNumber(-0.22, 0.22), baseRadius * 0.65, baseRadius * 1.35)
            if x < 26 or x > W - 27 then break end
            local localSurface = surface[clamp(math.floor(x) + 1, 1, W)]
            if y < 34 or y > localSurface - 5 then dy = -dy * 0.6 end
            y = clamp(y, 34, localSurface - 5)
        end
    end

    for i = 1, 62 do
        local x = rng:NextInteger(30, W - 31)
        local h = surface[x + 1]
        local y = rng:NextInteger(44, math.max(46, h - 12))
        if not isReserved(x, y) then
            carveWorm(x, y, rng:NextInteger(30, 90), rng:NextNumber(1.6, 2.6), 0.9, "tuff", "cave")
        end
    end
    for i = 1, 28 do
        local x = rng:NextInteger(32, W - 33)
        local h = surface[x + 1]
        local y = rng:NextInteger(46, math.max(48, h - 18))
        if not isReserved(x, y) then
            carveWorm(x, y, rng:NextInteger(45, 130), rng:NextNumber(3.2, 5.2), 2.2, "tuff", "cave")
        end
    end

    --==========================================================================
    -- PASS 6: 3D noise caves
    --==========================================================================
    local function carveNoiseCaves(x0, x1, yMin, yMax, threshold, scale, category)
        for x = x0, x1 do
            for y = yMin, yMax do
                if inBounds(x, y) and not isReserved(x, y) then
                    local n = math.noise(x * scale, y * scale, seed * 0.002)
                    local edge = math.noise(x * scale * 2.15 + 19, y * scale * 2.15 - 11, seed * 0.003)
                    local n2 = math.noise(x * scale * 0.4, y * scale * 0.4, 7.3)
                    local localThreshold = threshold + n2 * 0.07 + math.abs(edge) * 0.025
                    if n + edge * 0.18 > localThreshold and get(x, y) ~= "Bedrock" then
                        set(x, y, nil)
                        setWallNear(x, y, "tuff")
                        wallCategories[x + 1][y + 1] = category or "cave"
                    end
                end
            end
        end
    end
    carveNoiseCaves(28, W - 29, 52, 142, 0.53, 0.061, "cave")
    carveNoiseCaves(28, W - 29, 14, 58, 0.50, 0.052, "cave")

    --==========================================================================
    -- PASS 7: shafts + horizontal tunnels
    --==========================================================================
    for shaft = 1, 8 do
        local x = rng:NextInteger(32, W - 33)
        local h = surface[x + 1]
        local bottom = rng:NextInteger(55, 105)
        local y = h - 6
        while y > bottom do
            if not isReserved(x, y) then
                carveEllipse(x + math.floor(math.noise(y * 0.03, shaft) * 3), y, 2.2, 2.8, "tuff", "cave")
            end
            y -= 1.4
        end
    end
    for tunnel = 1, 12 do
        local x = rng:NextInteger(30, W - 31)
        local h = surface[x + 1]
        local y = rng:NextInteger(48, math.max(50, h - 24))
        if not isReserved(x, y) then
            local length = rng:NextInteger(28, 62)
            local direction = rng:NextNumber() < 0.5 and -1 or 1
            local drift = rng:NextNumber(-0.25, 0.25)
            local radius = rng:NextNumber(1.45, 2.15)
            for step = 1, length do
                drift = clamp(drift + rng:NextNumber(-0.38, 0.38), -0.95, 0.95)
                y = clamp(y + drift + math.noise(step * 0.14, tunnel, seed * 0.001) * 1.25, 32, h - 8)
                radius = clamp(radius + rng:NextNumber(-0.14, 0.14), 1.35, 2.55)
                if not isReserved(x, math.floor(y)) then
                    carveEllipse(x, math.floor(y), radius, radius * 0.9, "tuff", "cave")
                end
                x += direction
                if rng:NextNumber() < 0.025 then direction = -direction end
                if x < 28 or x > W - 29 then break end
                h = surface[clamp(x + 1, 1, W)]
            end
        end
    end

    --==========================================================================
    -- PASS 8: crypts connected to the natural cave network
    --==========================================================================
    local cryptPalette = {
        Frost = {Block = "StoneBrick", Texture = "stone_bricks", Door = "SpruceDoor"},
        Rootwood = {Block = "StoneBrick", Texture = "stone_bricks", Door = "OakDoor"},
        Sunscar = {Block = "Sandstone", Texture = "sandstone", Door = "AcaciaDoor"},
        Verdant = {Block = "MossyBrick", Texture = "mossy_stone_bricks", Door = "BambooDoor"},
        Glowfen = {Block = "MossyBrick", Texture = "mossy_stone_bricks", Door = "MangroveDoor"},
        Cinder = {Block = "CinderBrick", Texture = "blackstone", Door = "WarpedDoor"},
        Ashlands = {Block = "CinderBrick", Texture = "deepslate_bricks", Door = "CherryDoor"},
    }

    local function cryptFootprintClear(x0, y0, x1, y1)
        for x = x0 - 3, x1 + 3 do
            for y = y0 - 2, y1 + 2 do
                if not inBounds(x, y) or isReserved(x, y) then return false end
            end
        end
        return true
    end

    local function nearestCave(exitX, exitY, direction)
        local bestX, bestY, bestScore = nil, nil, math.huge
        for distance = 8, 42 do
            local tx = exitX + direction * distance
            if tx > 1 and tx < W - 2 then
                for offset = -18, 18 do
                    local ty = exitY + offset
                    if inBounds(tx, ty) and not isReserved(tx, ty)
                        and get(tx, ty) == nil
                        and wallCategories[tx + 1][ty + 1] == "cave" then
                        local score = distance + math.abs(offset) * 1.4
                        if score < bestScore then bestX, bestY, bestScore = tx, ty, score end
                    end
                end
            end
        end
        if bestX then return bestX, bestY, true end
        return exitX + direction * 24, exitY + math.noise(exitX * 0.07, exitY * 0.09, seed) * 4, false
    end

    local function carveCryptPassage(exitX, exitY, direction, wallTexture)
        local targetX, targetY, connected = nearestCave(exitX, exitY, direction)
        targetX = clamp(math.floor(targetX), 2, W - 3)
        targetY = clamp(math.floor(targetY), Config.World.MinUnderworldY + 4, H - 4)
        local steps = math.max(12, math.ceil(math.max(math.abs(targetX - exitX), math.abs(targetY - exitY))))
        for step = 0, steps do
            local t = step / steps
            local px = math.floor(exitX + (targetX - exitX) * t)
            local py = math.floor(exitY + (targetY - exitY) * t + math.sin(t * math.pi * 2) * 1.25)
            if not isReserved(px, py) then
                local radius = 1.15 + math.abs(math.noise(px * 0.13, py * 0.12, seed * 0.002)) * 0.7
                carveEllipse(px, py, radius, radius * 0.88, wallTexture, "cave")
            end
        end
        return connected
    end

    local function buildCrypt(cx, cy, width, height, biome)
        local x0, y0 = cx - math.floor(width / 2), cy - math.floor(height / 2)
        local x1, y1 = x0 + width - 1, y0 + height - 1
        local palette = cryptPalette[biome] or cryptPalette.Rootwood
        local doorX = rng:NextNumber() < 0.5 and x0 or x1
        local direction = doorX == x0 and -1 or 1

        for x = x0, x1 do
            for y = y0, y1 do
                local edge = x == x0 or x == x1 or y == y0 or y == y1
                if edge then
                    set(x, y, palette.Block)
                else
                    set(x, y, nil)
                    setWallNear(x, y, palette.Texture)
                    wallCategories[x + 1][y + 1] = "structure"
                end
            end
        end
        for x = x0 + 1, x1 - 1 do set(x, y0, palette.Block) end

        -- Two-tile doorway with a biome-matched door sprite.
        local doorY = y0 + 1
        set(doorX, doorY, nil)
        set(doorX, doorY + 1, nil)
        if blockUsable(palette.Door) then set(doorX, doorY, palette.Door) end

        if blockUsable("Chest") then set(x0 + 2, y0 + 1, "Chest") end
        if width >= 8 and blockUsable("Chest") then set(x1 - 3, y0 + 1, "Chest") end
        if blockUsable("Lantern") then set(cx, y0 + 1, "Lantern") end
        if blockUsable("Lantern") then
            set(x0 + 2, y0 + height - 2, "Lantern")
            set(x1 - 2, y0 + height - 2, "Lantern")
        end

        addReservedZone(x0, y0, x1, y1, "crypt")
        local connected = carveCryptPassage(doorX + direction, doorY, direction, palette.Texture)
        markers.Crypts[#markers.Crypts + 1] = {
            X = cx, Y = cy, Width = width, Height = height, Biome = biome,
            DoorX = doorX, DoorY = doorY, ConnectedToCaves = connected,
        }
    end

    for cryptIndex = 1, 12 do
        for attempt = 1, 18 do
            local cx = rng:NextInteger(40, W - 41)
            local cy = rng:NextInteger(55, 115)
            local width = rng:NextInteger(7, 11)
            local height = rng:NextInteger(4, 6)
            local x0, y0 = cx - math.floor(width / 2), cy - math.floor(height / 2)
            local x1, y1 = x0 + width - 1, y0 + height - 1
            local biome = biomes[clamp(cx + 1, 1, W)]
            if not inHubZone(cx) and cryptFootprintClear(x0, y0, x1, y1) then
                buildCrypt(cx, cy, width, height, biome)
                break
            end
        end
    end

    --==========================================================================
    -- PASS 9: ores
    --==========================================================================
    local function oreVeins(id, count, yMin, yMax, radius)
        for n = 1, count do
            local x = rng:NextInteger(24, W - 25)
            local y = rng:NextInteger(yMin, yMax)
            local steps = rng:NextInteger(9, 25)
            local width = rng:NextNumber(radius * 0.65, radius * 1.5)
            for i = 1, steps do
                for ox = -math.ceil(width), math.ceil(width) do
                    for oy = -math.ceil(width), math.ceil(width) do
                        if ox * ox + oy * oy <= width * width and inBounds(x + ox, y + oy) then
                            if not isReserved(x + ox, y + oy) then
                                local tile = get(x + ox, y + oy)
                                if tile == "Stone" or tile == "DeepStone" or tile == "Dirt"
                                    or tile == "Cinderstone" or tile == "MossStone" then
                                    set(x + ox, y + oy, id)
                                end
                            end
                        end
                    end
                end
                x = clamp(x + rng:NextInteger(-2, 2), 18, W - 19)
                y = clamp(y + rng:NextInteger(-2, 2), yMin, yMax)
                width = clamp(width + rng:NextNumber(-0.25, 0.25), radius * 0.55, radius * 1.5)
            end
        end
    end
    oreVeins("CoalOre", 118, 44, 154, 2.0)
    oreVeins("CopperOre", 108, 72, 168, 1.8)
    oreVeins("IronOre", 92, 55, 142, 1.8)
    oreVeins("GoldOre", 58, 30, 108, 1.55)
    oreVeins("DeepCopperOre", 48, 12, 65, 1.5)
    oreVeins("DeepIronOre", 42, 10, 57, 1.5)
    oreVeins("DeepGoldOre", 32, 9, 44, 1.35)
    oreVeins("DeepCoalOre", 34, 12, 50, 1.4)
    oreVeins("DeepCrystalOre", 23, 5, 26, 1.2)

    --==========================================================================
    -- PASS 10: biome pockets + contained water and Hell lava
    --==========================================================================
    for x = 191, 270 do
        for y = 50, math.min(154, surface[x + 1] - 7) do
            if get(x, y) == "Stone" and math.noise(x * 0.11, y * 0.09, seed * 0.004) > 0.43 then set(x, y, "Mycelium") end
        end
    end
    for x = 271, 350 do
        for y = 45, math.min(150, surface[x + 1] - 7) do
            if get(x, y) == "Stone" and math.noise(x * 0.11, y * 0.09, seed * 0.004) > 0.42 then set(x, y, "Sandstone") end
        end
    end
    for x = 351, 510 do
        for y = 48, math.min(150, surface[x + 1] - 7) do
            if get(x, y) == "Stone" and math.noise(x * 0.12, y * 0.11, seed * 0.005) > 0.48 then
                set(x, y, x <= 430 and "MossStone" or "JungleGrass")
            end
        end
    end
    for x = 591, 670 do
        for y = 42, math.min(150, surface[x + 1] - 7) do
            if get(x, y) == "Stone" and math.noise(x * 0.13, y * 0.12, seed * 0.006) > 0.47 then set(x, y, "ToxicMud") end
        end
    end

    for pocket = 1, 20 do
        local x = rng:NextInteger(511, 590)
        local y = rng:NextInteger(44, 118)
        if not isReserved(x, y) then
            local rx, ry = rng:NextNumber(4, 9), rng:NextNumber(2.5, 5)
            carveEllipse(x, y, rx, ry, "mossy_cobblestone", "cave")
            if pocket % 2 == 0 then fillFloorPool(x, y - 1, rx * 0.58, ry * 0.38, 1) end
            for ox = -4, 4 do
                local mushroomX, mushroomY = x + ox, y - 3
                local supportId = get(mushroomX, mushroomY - 1)
                local supportDef = supportId and Blocks[supportId]
                if rng:NextNumber() < 0.34 and get(mushroomX, mushroomY) == nil
                    and supportDef and supportDef.Solid and not supportDef.Liquid then
                    set(mushroomX, mushroomY, rng:NextNumber() < 0.45 and "RedMushroom" or "BrownMushroom")
                end
            end
        end
    end
    for pocket = 1, 12 do
        local x = rng:NextInteger(36, 110)
        local y = rng:NextInteger(48, 142)
        if not isReserved(x, y) then
            carveEllipse(x, y, rng:NextNumber(4, 8), rng:NextNumber(3, 5), "packed_ice", "cave")
            fillFloorPool(x, y - 1, 3, 1.4, 1)
            if get(x, y + 2) == nil then set(x, y + 2, "IceCrystal") end
        end
    end
    for pocket = 1, 12 do
        local x = rng:NextInteger(191, 270)
        local y = rng:NextInteger(42, 128)
        if not isReserved(x, y) then
            local rx, ry = rng:NextNumber(5, 10), rng:NextNumber(3, 6)
            carveEllipse(x, y, rx, ry, "mycelium_side", "cave")
            if pocket % 2 == 0 then fillFloorPool(x, y - 1, rx * 0.5, ry * 0.32, 1) end
            for ox = -math.floor(rx), math.floor(rx) do
                local px, py = x + ox, y - 2
                local supportId = get(px, py - 1)
                local supportDef = supportId and Blocks[supportId]
                if get(px, py) == nil and supportDef and supportDef.Solid and not supportDef.Liquid
                    and rng:NextNumber() < 0.3 then
                    set(px, py, rng:NextNumber() < 0.5 and "BrownMushroom" or "RedMushroom")
                end
            end
        end
    end
    -- Water pools are carved first, then filled from the floor upward; no free-floating water tiles.
    for pool = 1, 12 do
        local x = rng:NextInteger(40, W - 41)
        local y = rng:NextInteger(45, 130)
        if not isReserved(x, y) then
            local rx, ry = rng:NextNumber(4, 8), rng:NextNumber(2, 4)
            carveEllipse(x, y, rx, ry, "tuff", "cave")
            fillFloorPool(x, y - 1, rx * 0.62, ry * 0.38, 1)
        end
    end
    for pool = 1, 18 do
        local x = rng:NextInteger(30, W - 31)
        local y = rng:NextInteger(8, (Config.World.HellTopY or 34) - 5)
        if not isReserved(x, y) then
            local rx, ry = rng:NextNumber(4, 9), rng:NextNumber(2, 3.8)
            carveEllipse(x, y, rx, ry, "netherrack", "cave")
            fillFloorPool(x, y - 1, rx * 0.72, ry * 0.45, 2, "Lava")
        end
    end

    --==========================================================================
    -- PASS 11: surface flora (skips the reserved hub footprint)
    --==========================================================================
    local function inVillageFootprint(x)
        if inHubZone(x) then return true end
        return isReserved(x, surface[x + 1])
    end

    local treeData = {
        Frost = {{Log = "SpruceLog", Leaves = "SpruceLeaves", Sapling = "SpruceSapling", Fence = "SpruceFence"}},
        Rootwood = {
            {Log = "OakLog", Leaves = "OakLeaves", Sapling = "OakSapling", Fence = "OakFence"},
            {Log = "BirchLog", Leaves = "BirchLeaves", Sapling = "BirchSapling", Fence = "BirchFence"},
        },
        Mushroom = {{Log = "MushroomStem", Leaves = "MushroomBlock", Sapling = nil, Fence = "DarkOakFence"}},
        Sunscar = {{Log = "AcaciaLog", Leaves = "AcaciaLeaves", Sapling = "AcaciaSapling", Fence = "AcaciaFence"}},
        Verdant = {{Log = "JungleLog", Leaves = "JungleLeaves", Sapling = "JungleSapling", Fence = "JungleFence"}},
        Jungle = {{Log = "JungleLog", Leaves = "JungleLeaves", Sapling = "JungleSapling", Fence = "JungleFence"}},
        Glowfen = {{Log = "MangroveLog", Leaves = "MangroveLeaves", Sapling = nil, Fence = "MangroveFence"}},
        Toxic = {{Log = "MangroveLog", Leaves = "MangroveLeaves", Sapling = nil, Fence = "MangroveFence"}},
        Cinder = {{Log = "DarkOakLog", Leaves = "DarkOakLeaves", Sapling = nil, Fence = "DarkOakFence"}},
        Ashlands = {
            {Log = "CherryLog", Leaves = "CherryLeaves", Sapling = "CherrySapling", Fence = "CherryFence"},
            {Log = "CherryLog", Leaves = "PoplarLeaves", Sapling = nil, Fence = "CherryFence"},
            {Log = "CherryLog", Leaves = "OrangePoplarLeaves", Sapling = nil, Fence = "CherryFence"},
            {Log = "CherryLog", Leaves = "RedPoplarLeaves", Sapling = nil, Fence = "CherryFence"},
            {Log = "CherryLog", Leaves = "PaleOakLeaves", Sapling = nil, Fence = "CherryFence"},
        },
    }
    local flowerPools = {
        Frost = {"BlueOrchid", "Allium", "AzureBluet", "WhiteTulip"},
        Rootwood = {"Dandelion", "Poppy", "AzureBluet", "OxeyeDaisy", "Allium", "Cornflower"},
        Mushroom = {"BrownMushroom", "RedMushroom", "PinkPetals"},
        Sunscar = {"DeadBush", "CactusFlower"},
        Verdant = {"PinkPetals", "Cornflower", "BlueOrchid", "OrangeTulip", "PinkTulip", "RedTulip", "LilyOfValley", "Sunflower"},
        Jungle = {"PinkPetals", "BlueOrchid", "Fern", "ShortGrass"},
        Glowfen = {"BrownMushroom", "RedMushroom", "LilyPad", "PinkPetals"},
        Toxic = {"BrownMushroom", "DeadBush", "ShortGrass"},
        Cinder = {"CrimsonFungus", "CrimsonRoots", "WarpedFungus", "WarpedRoots"},
        Ashlands = {"CherrySapling", "PinkPetals", "Lilac", "Peony", "RoseBush"},
    }

    for x = 25, W - 26 do
        if not inVillageFootprint(x) and not isReserved(x, surface[x + 1]) then
            local biome = biomes[x + 1]
            local h = surface[x + 1]
            local chance = (biome == "Sunscar" or biome == "OceanEdge") and 0.035 or 0.13
            local selectedTree = nil
            if rng:NextNumber() < chance then
                local variants = treeData[biome] or treeData.Rootwood
                local tree = variants[rng:NextInteger(1, #variants)]
                selectedTree = tree
                local trunkHeight = rng:NextInteger(5, 10)
                for ty = 1, trunkHeight do set(x, h + ty, tree.Log) end
                local crownY = h + trunkHeight
                for ox = -4, 4 do
                    for oy = -3, 4 do
                        if ox * ox + oy * oy * 0.8 <= 14 and rng:NextNumber() > 0.06
                            and get(x + ox, crownY + oy) == nil then
                            set(x + ox, crownY + oy, tree.Leaves)
                        end
                    end
                end
                if biome == "Verdant" and rng:NextNumber() < 0.12 then
                    set(x + rng:NextInteger(-2, 2), h + 1, "BeeNest")
                end
                if biome == "Glowfen" and rng:NextNumber() < 0.32 then
                    local mushroomX=clamp(x+rng:NextInteger(-2,2),0,W-1)
                    local mushroomY=surface[mushroomX+1]+1
                    if get(mushroomX,mushroomY)==nil then
                        set(mushroomX,mushroomY,
                            chooseUsable({"RedMushroom","BrownMushroom","PinkPetals"},"BrownMushroom"))
                    end
                end
                if biome == "Frost" and rng:NextNumber() < 0.22 then
                    set(x + rng:NextInteger(-2, 2), h + 1, "BerryBush")
                end
            elseif rng:NextNumber() < 0.16 then
                local fallback = (biome == "Sunscar" and "DeadBush")
                    or (biome == "Glowfen" and "BrownMushroom") or "ShortGrass"
                local plant = chooseUsable(flowerPools[biome], fallback)
                if plant then set(x, h + 1, plant) end
            end
            if biome == "Sunscar" and rng:NextNumber() < 0.025 then
                set(x, h + 1, "DeadBush")
            end
            if selectedTree and selectedTree.Sapling and get(x, h + 1) == nil
                and rng:NextNumber() < 0.018 then
                if blockUsable(selectedTree.Sapling) then set(x, h + 1, selectedTree.Sapling) end
            end
        end
    end

    --==========================================================================
    -- PASS 12: cave dressing
    --==========================================================================
    for x = 25, W - 26 do
        local biome = biomes[x + 1]
        local top = surface[x + 1] - 10
        for y = 36, top do
            if get(x, y) == nil and not isReserved(x, y) then
                local ceiling = get(x, y + 1)
                local floor = get(x, y - 1)
                local ceilingDef = ceiling and Blocks[ceiling]
                local floorDef = floor and Blocks[floor]
                local wallNear = getWallNear(x, y)
                if ceilingDef and ceilingDef.Solid and not ceilingDef.Liquid and rng:NextNumber() < 0.0035 then
                    local hanging = chooseUsable({
                        "HangingRoots", "CaveVines", "WeepingVines",
                        "TwistingVines", "Vine", "SporeBlossom",
                    }, "HangingRoots")
                    if hanging then
                        set(x, y, hanging)
                        markers.Decor[#markers.Decor + 1] = {
                            BlockId = hanging, X = x, Y = y,
                            Orientation = Vector3.new(0, 0, 0), Rule = "ceiling",
                        }
                    end
                elseif floorDef and floorDef.Solid and not floorDef.Liquid and rng:NextNumber() < 0.003 then
                    local floorDecor = chooseUsable({
                        "DripstoneUp", "BigDripleaf", "SmallDripleaf",
                        "BrownMushroom", "RedMushroom",
                    }, "BrownMushroom")
                    if floorDecor then
                        set(x, y, floorDecor)
                        markers.Decor[#markers.Decor + 1] = {
                            BlockId = floorDecor, X = x, Y = y,
                            Orientation = Vector3.new(0, 0, 0), Rule = "floor",
                        }
                    end
                elseif wallNear and rng:NextNumber() < 0.006 and blockUsable("GlowLichen") then
                    set(x, y, "GlowLichen")
                end
            end
        end
    end

    --==========================================================================
    -- PASS 13: abandoned mine fixtures (continuous rails and ladders)
    --==========================================================================
    for x = 30, W - 31 do
        local top = surface[x + 1] - 12
        for y = 42, top do
            if get(x, y) == nil and not isReserved(x, y) then
                local floorId = get(x, y - 1)
                local floorDef = floorId and Blocks[floorId]
                local hasSolidFloor = floorDef and floorDef.Solid and not floorDef.Liquid
                if hasSolidFloor and rng:NextNumber() < 0.00055 and blockUsable("Rail") then
                    local length = rng:NextInteger(4, 8)
                    local placed = {}
                    for dx = 0, length - 1 do
                        local tx = x + dx
                        local supportId = get(tx, y - 1)
                        local support = supportId and Blocks[supportId]
                        if inBounds(tx, y) and get(tx, y) == nil and not isReserved(tx, y)
                            and support and support.Solid and not support.Liquid then
                            local railId = (dx == length - 1 and rng:NextNumber() < 0.18 and "PoweredRail") or "Rail"
                            if blockUsable(railId) then
                                set(tx, y, railId)
                                placed[#placed + 1] = {X = tx, Y = y, BlockId = railId}
                            end
                        end
                    end
                    for _, item in ipairs(placed) do
                        markers.Decor[#markers.Decor + 1] = {BlockId = item.BlockId, X = item.X, Y = item.Y, Orientation = Vector3.new(0,0,0), Rule = "rail"}
                    end
                    x += math.max(0, length - 1)
                end
            end
        end
    end
    -- Ladders are generated in continuous supported runs, never as isolated one-cell props.
    for shaft = 1, 34 do
        local x = rng:NextInteger(30, W - 31)
        local y = rng:NextInteger(54, 118)
        local length = rng:NextInteger(5, 11)
        local side = rng:NextNumber() < 0.5 and -1 or 1
        local supported = true
        for dy = 0, length - 1 do
            local supportId = get(x + side, y + dy)
            local support = supportId and Blocks[supportId]
            if get(x, y + dy) ~= nil or not support or not support.Solid or support.Liquid or isReserved(x,y+dy) then
                supported = false
                break
            end
        end
        if supported and blockUsable("Ladder") then
            for dy = 0, length - 1 do
                set(x, y + dy, "Ladder")
                markers.Decor[#markers.Decor + 1] = {BlockId="Ladder",X=x,Y=y+dy,Orientation=Vector3.new(0,-90,0),Rule="ladder"}
            end
        end
    end

    --==========================================================================
    -- PASS 14: biome villages with data-driven house/tavern/forge/farm/well roles
    --==========================================================================
    local settlementSpecs = {
        {X=72, Biome="Frost", Door="SpruceDoor", Fence="SpruceFence", Log="SpruceLog", Roof="SpruceLog"},
        {X=150, Biome="Rootwood", Door="OakDoor", Fence="OakFence", Log="OakLog", Roof="OakLog"},
        {X=230, Biome="Mushroom", Door="DarkOakDoor", Fence="DarkOakFence", Log="MushroomStem", Roof="MushroomBlock"},
        {X=310, Biome="Sunscar", Door="AcaciaDoor", Fence="AcaciaFence", Log="AcaciaLog", Roof="Sandstone"},
        {X=375, Biome="Verdant", Door="BambooDoor", Fence="BambooFence", Log="JungleLog", Roof="JungleLog"},
        {X=470, Biome="Jungle", Door="JungleDoor", Fence="JungleFence", Log="JungleLog", Roof="JungleLog"},
        {X=550, Biome="Glowfen", Door="MangroveDoor", Fence="MangroveFence", Log="MangroveLog", Roof="MangroveLog"},
        {X=630, Biome="Toxic", Door="MangroveDoor", Fence="MangroveFence", Log="MangroveLog", Roof="MangroveLog"},
        {X=710, Biome="Cinder", Door="WarpedDoor", Fence="WarpedFence", Log="DarkOakLog", Roof="DarkOakLog"},
        {X=790, Biome="Ashlands", Door="CherryDoor", Fence="CherryFence", Log="CherryLog", Roof="CherryLog"},
    }

    local function biomeGround(biome)
        if biome=="Frost" then return "Snow" end
        if biome=="Sunscar" then return "Sandstone" end
        if biome=="Glowfen" then return "MossStone" end
        if biome=="Mushroom" then return "Mycelium" end
        if biome=="Toxic" then return "ToxicMud" end
        if biome=="Jungle" then return "JungleGrass" end
        if biome=="Cinder" or biome=="Ashlands" then return "Cinderstone" end
        return "Dirt"
    end

    local function buildTownBuilding(centerX, floorY, width, height, spec, kind)
        local x0=centerX-math.floor(width/2)
        local x1=x0+width-1
        local y0=floorY+1
        local y1=floorY+height
        local wallTexture=(spec.Biome=="Frost" and "packed_ice")
            or (spec.Biome=="Sunscar" and "sandstone")
            or (spec.Biome=="Glowfen" and "mossy_stone_bricks")
            or (spec.Biome=="Mushroom" and "mycelium_side")
            or (spec.Biome=="Toxic" and "mud")
            or (spec.Biome=="Jungle" and "jungle_planks")
            or ((spec.Biome=="Cinder" or spec.Biome=="Ashlands") and "blackstone")
            or "oak_planks"

        for x=x0,x1 do set(x,floorY,biomeGround(spec.Biome)) end
        for y=y0,y1 do set(x0,y,spec.Log); set(x1,y,spec.Log) end
        for x=x0,x1 do set(x,y1,spec.Roof) end

        for x=x0+1,x1-1 do
            for y=y0,y1-1 do
                set(x,y,nil)
                setWallLayers(x,y,wallTexture,"stone_bricks","stone")
                wallCategories[x+1][y+1]="structure"
            end
        end

        -- Two clear cells for a tall door sprite.
        local doorX = centerX
        set(doorX,y0,nil)
        set(doorX,y0+1,nil)
        setWallLayers(doorX,y0,false,false,false)
        setWallLayers(doorX,y0+1,false,false,false)
        if blockUsable(spec.Door) then set(doorX,y0,spec.Door) end

        local furniture=(kind=="tavern" and {"Barrel","Cake","Bookshelf","Lantern"})
            or (kind=="forge" and {"Furnace","CraftingTable","Barrel","Lantern"})
            or {"Bookshelf","Chest","Lantern","Barrel"}
        local slots={x0+2,x0+4,x1-4,x1-2}
        for i,itemId in ipairs(furniture) do
            local fx=slots[i]
            if fx and fx~=doorX and blockUsable(itemId) then set(fx,y0,itemId) end
        end

        markers.VillageHouses[#markers.VillageHouses+1]={
            X=centerX,Y=floorY,Width=width,Height=height,Biome=spec.Biome,Type=kind,
        }
    end

    for _,spec in ipairs(settlementSpecs) do
        local center=spec.X
        local x0,x1=center-19,center+19
        local groundY=0
        for x=x0,x1 do groundY=math.max(groundY,surface[x+1]) end

        local groundBlock=biomeGround(spec.Biome)
        for x=x0,x1 do
            local old=surface[x+1]
            if old<groundY then
                for y=old+1,groundY do set(x,y,groundBlock) end
            elseif old>groundY then
                for y=groundY+1,old do set(x,y,nil); clearWalls(x,y) end
            end
            surface[x+1]=groundY
            -- Clear build volume only; interior wall cells are added per-house below.
            for y=groundY+1,groundY+12 do set(x,y,nil) end
        end

        -- Main road and four building templates: two houses, tavern and forge.
        for x=x0,x1 do set(x,groundY,(spec.Biome=="Sunscar" and "Sandstone") or "StoneBrick") end
        buildTownBuilding(center-11,groundY,7,5,spec,"house")
        buildTownBuilding(center-3,groundY,9,6,spec,"tavern")
        buildTownBuilding(center+6,groundY,7,5,spec,"forge")
        buildTownBuilding(center+13,groundY,7,5,spec,"house")

        -- Enclosed farm/livestock pen with a simple hay feed point.
        local fence=blockUsable(spec.Fence) and spec.Fence or "OakFence"
        for x=center-18,center-16 do
            set(x,groundY+1,fence)
            if x==center-18 or x==center-16 then set(x,groundY+2,fence) end
        end
        if blockUsable("HayBlock") then
            set(center-17,groundY+1,"HayBlock")
            set(center-17,groundY+2,"HayBlock")
        end

        -- Stone well in the open yard; the two street lamps stand on the farm-side edge.
        local wellX=center+18
        for dx=-1,1 do
            for dy=0,1 do
                if math.abs(dx)==1 or dy==0 then set(wellX+dx,groundY+1+dy,"StoneBrick") end
            end
        end
        set(wellX,groundY+1,"Water")
        markers.FluidSources[#markers.FluidSources+1]={X=wellX,Y=groundY+1,Id="Water"}
        for _,lx in ipairs({center-19,center-15}) do
            set(lx,groundY+1,fence)
            if blockUsable("Lantern") then set(lx,groundY+2,"Lantern") end
        end

        markers.SurfaceSettlements[#markers.SurfaceSettlements+1]={
            X=center,Y=groundY,Biome=spec.Biome,Houses=4,HasFarm=true,HasWell=true,
        }
        markers.Villages[#markers.Villages+1]={
            X=center,Y=groundY,Biome=spec.Biome,X0=x0,X1=x1,
        }
    end

    --==========================================================================
    -- PASS 15: sky archipelago (noise-shaped islands, taper, lakes, roots, loot)
    --==========================================================================
    local function buildFloatingIsland(cx,cy,baseRx,baseRy)
        local minX,maxX=math.floor(cx-baseRx),math.ceil(cx+baseRx)
        local minY,maxY=math.floor(cy-baseRy),math.ceil(cy+baseRy)
        local topByX={}

        for x=minX,maxX do
            local nx=(x-cx)/math.max(1,baseRx)
            local top=nil
            for y=minY,maxY do
                if inBounds(x,y) then
                    local ny=(y-cy)/math.max(1,baseRy)
                    local broad=math.noise(x*0.095,y*0.11,seed*0.003+cx*0.013)
                    local detail=math.noise(x*0.22+31,y*0.19-17,seed*0.006)
                    -- ny<0 is the underside in this coordinate system: taper toward a pointed base.
                    local taper=ny<0 and (1-math.abs(ny)*0.52) or 1
                    local horizontal=taper*(1+broad*0.16+detail*0.09)
                    local vertical=1+broad*0.10
                    if math.abs(nx)<=horizontal and math.abs(ny)<=vertical
                        and (nx*nx)/(horizontal*horizontal)+(ny*ny)/(vertical*vertical)<=1+detail*0.12 then
                        set(x,y,"Cloudstone")
                        wallCategories[x+1][y+1]="sky"
                        if top==nil or y>top then top=y end
                    end
                end
            end
            topByX[x]=top
        end

        -- A shallow pool is placed on the top surface of selected islands.
        if rng:NextNumber()<0.38 then
            local lakeX=cx+rng:NextInteger(-math.max(1,math.floor(baseRx*0.32)),math.max(1,math.floor(baseRx*0.32)))
            local lakeWidth=rng:NextInteger(2,math.max(2,math.floor(baseRx*0.30)))
            for x=lakeX-lakeWidth,lakeX+lakeWidth do
                local top=topByX[x]
                if top and inBounds(x,top+1) then
                    set(x,top+1,"Water")
                    if math.abs(x-lakeX)<lakeWidth then set(x,top+2,"Water") end
                end
            end
        end

        -- Hanging roots grow from the lowest contour of the island.
        if rng:NextNumber()<0.72 then
            for ox=-math.floor(baseRx*0.58),math.floor(baseRx*0.58) do
                if rng:NextNumber()<0.31 then
                    local rootX=cx+ox
                    local bottom=nil
                    for y=minY,maxY do
                        if inBounds(rootX,y) and get(rootX,y)=="Cloudstone" then
                            if bottom==nil or y<bottom then bottom=y end
                        end
                    end
                    if bottom then
                        local length=rng:NextInteger(2,6)
                        local rootId=chooseUsable({"HangingRoots","CaveVines","WeepingVines","Vine"},"Rootwood")
                        for dy=1,length do
                            local yy=bottom-dy
                            if inBounds(rootX,yy) and get(rootX,yy)==nil then set(rootX,yy,rootId) else break end
                        end
                    end
                end
            end
        end

        if rng:NextNumber()<0.30 and blockUsable("Chest") then
            local chestX=cx+rng:NextInteger(-math.max(1,math.floor(baseRx*0.45)),math.max(1,math.floor(baseRx*0.45)))
            local top=topByX[chestX]
            if top then set(chestX,top+1,"Chest") end
        end
        markers.SpecialRooms[#markers.SpecialRooms+1]={
            Id="SkyIsland",X=cx,Y=cy,Width=baseRx*2,Height=baseRy*2,
        }
    end

    local skyIslands={}
    local islandTarget=rng:NextInteger(10,14)
    for attempt=1,90 do
        if #skyIslands>=islandTarget then break end
        local cx=rng:NextInteger(38,W-39)
        local rx=rng:NextInteger(5,13)
        local ry=rng:NextInteger(2,5)
        local minCenter=math.max(SKY_WALL_Y+5,Config.World.SkyStartY or SKY_WALL_Y+5)
        local maxCenter=H-ry-4
        if maxCenter>minCenter then
            local cy=rng:NextInteger(minCenter,maxCenter)
            local separated=true
            for _,island in ipairs(skyIslands) do
                if math.abs(cx-island.X)<rx+island.RX+8
                    and math.abs(cy-island.Y)<ry+island.RY+5 then separated=false; break end
            end
            if separated and not isReserved(cx,cy) then
                buildFloatingIsland(cx,cy,rx,ry)
                skyIslands[#skyIslands+1]={X=cx,Y=cy,RX=rx,RY=ry}
            end
        end
    end

    -- A starter island is always above the fixed hub and linked by platforms.
    local apexX=HUB_X-9
    local apexY=math.min(H-9,SKY_WALL_Y+22)
    buildFloatingIsland(apexX,apexY,11,4)
    set(apexX,apexY+5,"Chest")
    markers.Stations[#markers.Stations+1]={Id="AerieCache",X=apexX,Y=apexY+5}

    --==========================================================================
    -- PASS 16: multi-floor geometric dungeons
    --==========================================================================
    local function buildDungeon(id,x0,y0,w,h,wall,floor,bossId,shape,decor)
        local x1,y1=x0+w-1,y0+h-1
        local cx=(x0+x1)*0.5
        local cy=(y0+y1)*0.5
        local function inside(x,y)
            local nx=math.abs((x-cx)/(w*0.5))
            local ny=(y-cy)/(h*0.5)
            if shape=="diamond" then return nx+ny<=1.03 end
            if shape=="triangle" then return nx<=(ny+1)*0.52 and ny>=-1 end
            if shape=="inverted" then return nx<=(1-ny)*0.52 and ny<=1 end
            if shape=="hexagon" then return nx*0.86+ny*0.5<=1 and ny<=1 end
            return nx*nx+ny*ny<=1.05
        end

        local wallTexture=({
            AncientBrick="gilded_blackstone", RootwoodBrick="mossy_stone_bricks",
            Sandstone="sandstone", CrystalBrick="calcite", JungleBrick="mossy_stone_bricks",
            MossyBrick="mossy_stone_bricks", SkyBrick="calcite", CinderBrick="blackstone",
        })[wall] or "stone_bricks"

        for x=x0,x1 do
            for y=y0,y1 do
                if inside(x,y) then
                    local edge=not inside(x-1,y) or not inside(x+1,y) or not inside(x,y-1) or not inside(x,y+1)
                    if edge then
                        set(x,y,wall)
                    else
                        set(x,y,nil)
                        setWallNear(x,y,wallTexture)
                        wallCategories[x+1][y+1]="structure"
                    end
                end
            end
        end

        local floors={y0+5,y0+14,y0+23}
        for floorIndex,floorY in ipairs(floors) do
            for x=x0+1,x1-1 do
                if inside(x,floorY) then set(x,floorY,floor) end
            end
        end

        -- Two complete, walkable stair flights connect the three floors.
        for step=1,8 do
            local xA=math.floor(cx-3+step)
            local yA=floors[1]+step
            if inside(xA,yA) then set(xA,yA,floor) end
            local xB=math.floor(cx+3-step)
            local yB=floors[2]+step
            if inside(xB,yB) then set(xB,yB,floor) end
        end

        -- Front/side entrance on the first floor; upper door tile is kept clear.
        local entryY=y0+6
        local entryX=nil
        for x=x0,x1 do
            if inside(x,entryY) and not inside(x-1,entryY) then entryX=x; break end
        end
        entryX=entryX or (x0+2)
        set(entryX,entryY,nil)
        set(entryX,entryY+1,nil)
        setWallLayers(entryX,entryY,false,false,false)
        setWallLayers(entryX,entryY+1,false,false,false)
        local doorByWall={
            AncientBrick="IronDoor",RootwoodBrick="OakDoor",Sandstone="AcaciaDoor",
            CrystalBrick="BirchDoor",JungleBrick="JungleDoor",MossyBrick="MangroveDoor",
            SkyBrick="CherryDoor",CinderBrick="WarpedDoor",
        }
        local doorId=doorByWall[wall] or "OakDoor"
        if blockUsable(doorId) then set(entryX,entryY,doorId) end

        local barrelByFloor={"BarrelCommon","BarrelUncommon","BarrelRare"}
        for floorIndex,floorY in ipairs(floors) do
            local barrelX=math.floor(cx+(floorIndex==2 and 5 or -5))
            local barrelId=barrelByFloor[floorIndex]
            if inside(barrelX,floorY+1) and blockUsable(barrelId) then
                set(barrelX,floorY+1,barrelId)
                markers.LootContainers[#markers.LootContainers+1]={
                    Id=id.."_Barrel"..floorIndex,X=barrelX,Y=floorY+1,Rarity=barrelId,
                    Dungeon=id,Floor=floorIndex,
                }
            end
            if floorIndex==2 and inside(math.floor(cx+5),floorY+1) then set(math.floor(cx+5),floorY+1,"Chest") end
            if blockUsable("Lantern") then
                local lx=math.floor((x0+x1)*0.5)
                if inside(lx,floorY+2) then set(lx,floorY+2,"Lantern") end
            end
        end

        local bossY=floors[3]+1
        local bossX=inside(x1-6,bossY) and (x1-6) or math.floor(cx)
        if inside(bossX,bossY) then set(bossX,bossY,"Spawner") end
        for _,entry in ipairs(decor or {}) do
            local dx,dy,id2=x0+entry[1],y0+entry[2],entry[3]
            if inside(dx,dy) then set(dx,dy,id2) end
        end

        addReservedZone(x0,y0,x1,y1,"dungeon_"..id)
        markers.Bosses[#markers.Bosses+1]={Id=bossId,X=bossX,Y=bossY+1,Room=id}
        markers.SpecialRooms[#markers.SpecialRooms+1]={
            Id=id,X=x0,Y=y0,Width=w,Height=h,Wall=wall,Shape=shape,Floors=3,
        }
        return {Id=id,X=x0,Y=y0,Width=w,Height=h,Wall=wall,DoorId=doorId,EntryX=entryX,EntryY=entryY}
    end

    local function connectDungeon(room,surfaceX,surfaceY)
        local shaftX=room.EntryX-5
        local meetY=room.EntryY
        local low,high=math.min(surfaceY-1,meetY),math.max(surfaceY-1,meetY)
        for y=low,high do
            for dx=-1,1 do
                set(shaftX+dx,y,nil)
                setWallNear(shaftX+dx,y,"tuff")
                wallCategories[shaftX+dx+1][y+1]="cave"
            end
        end
        for y=meetY-1,meetY+1 do
            for x=shaftX+2,room.EntryX do
                set(x,y,nil)
                setWallNear(x,y,room.Wall=="CinderBrick" and "blackstone" or "stone_bricks")
                wallCategories[x+1][y+1]="structure"
            end
        end
        -- A continuous ladder run reaches every level of the shaft.
        if blockUsable("Ladder") then
            for y=low+1,high-1 do set(shaftX,y,"Ladder") end
        end
        markers.DungeonEntrances[#markers.DungeonEntrances+1]={Dungeon=room.Id,X=shaftX,Y=surfaceY}
    end

    local dungeonRooms={
        buildDungeon("FrostVault",38,164,42,30,"AncientBrick","StoneBrick","FrostboundWarden","diamond",{{8,6,"Bookshelf"},{30,14,"IceCrystal"}}),
        buildDungeon("RootwoodHollow",118,136,42,30,"RootwoodBrick","MossyBrick","RootboundColossus","oval",{{8,6,"BeeNest"},{29,15,"Bookshelf"}}),
        buildDungeon("MyceliumCatacomb",198,122,42,30,"MossyBrick","MossyBrick","SporeMatron","diamond",{{9,7,"BrownMushroom"},{28,17,"RedMushroom"}}),
        buildDungeon("SunscarVault",278,112,42,30,"Sandstone","Sandstone","DuneBurrower","triangle",{{8,7,"BarrelRare"},{29,16,"Cactus"}}),
        buildDungeon("VerdantTemple",358,100,42,30,"JungleBrick","StoneBrick","ThornMatriarch","hexagon",{{8,7,"BeeNest"},{29,16,"ChiseledBookshelf"}}),
        buildDungeon("JungleCanopyCrypt",438,90,42,30,"RootwoodBrick","StoneBrick","VineStalker","oval",{{8,7,"JungleLeaves"},{29,16,"BeeNest"}}),
        buildDungeon("DrownedReliquary",518,80,42,30,"MossyBrick","Sandstone","MireOracle","diamond",{{8,7,"Seagrass"},{29,16,"Kelp"}}),
        buildDungeon("ToxicWorks",598,64,42,30,"CinderBrick","StoneBrick","ToxicAlchemist","triangle",{{8,7,"BarrelRare"},{29,16,"BarrelUncommon"}}),
        buildDungeon("CinderForge",678,4,46,30,"CinderBrick","Obsidian","CinderWyrm","hexagon",{{8,7,"BlastFurnace"},{31,17,"SmithingTable"}}),
        buildDungeon("AshenPyramid",758,42,42,30,"AncientBrick","StoneBrick","AshenGuardian","triangle",{{8,7,"BarrelEpic"},{29,16,"Spawner"}}),
        buildDungeon("CloudSanctum",398,274,46,34,"SkyBrick","Cloudstone","AerieSentinel","inverted",{{8,7,"SoulLantern"},{32,18,"BarrelRare"}}),
        buildDungeon("CloudObservatory",92,278,50,34,"SkyBrick","Cloudstone","AerieSentinel","diamond",{{9,7,"SoulLantern"},{36,20,"BarrelEpic"}}),
        buildDungeon("HangingCitadel",650,276,52,36,"SkyBrick","Cloudstone","AerieSentinel","inverted",{{9,7,"SoulLantern"},{38,22,"BarrelRare"}}),
    }
    for _,room in ipairs(dungeonRooms) do
        if room.Y < SKY_WALL_Y then
            local surfaceX=room.EntryX-5
            connectDungeon(room,surfaceX,surface[clamp(surfaceX+1,1,W)])
        end
    end

    --==========================================================================
    -- PASS 17: fixed hub village
    --==========================================================================
    local hubFloorY = HUB_SURFACE_TARGET + 1
    local hubLeftX = HUB_X - HUB_HALF_WIDTH + 2
    local hubRightX = HUB_X + HUB_HALF_WIDTH - 2
    local biome = biomes[clamp(HUB_X + 1, 1, W)]
    local roadBlock = "StoneBrick"
    local wallBlock = (biome == "Frost" and "SprucePlanks")
        or (biome == "Sunscar" and "Sandstone")
        or (biome == "Glowfen" and "MangrovePlanks")
        or (biome == "Mushroom" and "DarkOakPlanks")
        or (biome == "Toxic" and "MangrovePlanks")
        or ((biome == "Cinder" or biome == "Ashlands") and "DarkOakPlanks") or "OakPlanks"
    local roofBlock = (biome == "Frost" and "SpruceLog")
        or (biome == "Sunscar" and "Sandstone")
        or (biome == "Mushroom" and "MushroomBlock")
        or (biome == "Toxic" and "MangroveLog")
        or ((biome == "Cinder" or biome == "Ashlands") and "DarkOakLog") or "OakLog"

    -- Road
    for x = hubLeftX, hubRightX do set(x, hubFloorY, roadBlock) end

    local function buildHouse(hx, floorY, w, h, doorId, furnitureList)
        local x0, x1 = hx - math.floor(w / 2), hx + math.floor(w / 2)
        local y0, y1 = floorY + 1, floorY + h
        for x = x0, x1 do set(x, floorY, wallBlock) end
        for y = y0, y1 do set(x0, y, wallBlock); set(x1, y, wallBlock) end
        for x = x0, x1 do set(x, y1, roofBlock) end
        local doorX = hx < HUB_X and x1 or x0
        set(doorX, y0, nil); set(doorX, y0 + 1, nil)
        setWallLayers(doorX, y0, false, false, false)
        setWallLayers(doorX, y0 + 1, false, false, false)
        if blockUsable(doorId) then set(doorX, y0, doorId) end
        for x = x0 + 1, x1 - 1 do
            for y = y0, y1 - 1 do
                if get(x, y) == nil then
                    setWallLayers(x, y, "dirt", "rooted_dirt", "stone")
                    wallCategories[x + 1][y + 1] = "structure"
                end
            end
        end
        local slots = {
            {x0 + 2, y0, "CraftingTable"}, {x1 - 2, y0, "Furnace"},
            {x0 + 1, y1 - 1, "Lantern"}, {x1 - 1, y1 - 1, "Chest"},
        }
        for _, slot in ipairs(slots) do
            if blockUsable(slot[3]) and get(slot[1], slot[2]) == nil then set(slot[1], slot[2], slot[3]) end
        end
        for i, fid in ipairs(furnitureList or {}) do
            local fx = x0 + 2 + (i - 1) * 2
            if fx < x1 - 1 and blockUsable(fid) and get(fx, y0) == nil then set(fx, y0, fid) end
        end
        markers.VillageHouses[#markers.VillageHouses + 1] = {X = hx, Y = floorY, Width = w, Height = h}
    end

    set(HUB_X, hubFloorY, "StoneBrick")
    set(HUB_X, hubFloorY + 1, "Water")
    markers.FluidSources[#markers.FluidSources + 1] = {X=HUB_X,Y=hubFloorY+1,Id="Water"}
    set(HUB_X - 1, hubFloorY, "StoneBrick")
    set(HUB_X + 1, hubFloorY, "StoneBrick")

    for _, off in ipairs({-14, -7, 7, 14}) do
        buildHouse(HUB_X + off, hubFloorY, 5, 4, "OakDoor", {"Bookshelf", "Barrel", "Cake"})
    end
    for _, lx in ipairs({HUB_X - 10, HUB_X + 10}) do
        set(lx, hubFloorY, "OakFence")
        set(lx, hubFloorY + 1, "Lantern")
    end
    set(HUB_X - 3, hubFloorY, "CraftingTable")
    set(HUB_X + 3, hubFloorY, "Furnace")
    markers.Stations[#markers.Stations + 1] = {Id = "HubWorkbench", X = HUB_X - 3, Y = hubFloorY}
    markers.Stations[#markers.Stations + 1] = {Id = "HubFurnace", X = HUB_X + 3, Y = hubFloorY}
    markers.Stations[#markers.Stations + 1] = {Id = "HubWell", X = HUB_X, Y = hubFloorY + 1}

    -- Final terrain invariant: grass-topped dirt is only the uppermost ground tile.
    for x = 0, W - 1 do
        for y = 0, H - 2 do
            local id = get(x, y)
            if id == "Grass" and y < surface[x + 1] then set(x, y, "Dirt")
            elseif id == "SnowGrass" and y < surface[x + 1] then set(x, y, "Snow") end
        end
    end

    -- No gallery/lobby tiles are carved out of the world.
    return {
        Tiles = tiles,
        Walls = walls,                     -- 3-layer {near, mid, far}
        WallCategories = wallCategories,   -- "sky" | "mine" | "cave" | "structure"
        Surface = surface,
        Biomes = biomes,
        Markers = markers,
        Meta = meta,
    }
end

return WorldGenerator