-- Procedural vertical sandbox generation. Original multi-pass algorithm inspired by
-- the broad strata/biome/cave/ore/sky-island structure of side-view sandbox worlds.
-- X = horizontal tiles, Y = vertical tiles, tile origin is the centre of a cell.
--
-- This revision adds:
--   * 3-layer background walls: Walls[x][y] = { near, mid, far }
--   * WallCategories[x][y] = "sky" | "mine" | "cave" | "structure"
--   * Fixed hub village at Config.World.SpawnX (HUB_X)
--   * Showcase galleries (2 rooms) adjacent to hub — required by WorldService
--   * Cave variety: random holes, small/large worms, 3D noise caves, shafts, crypts
--   * Sky islands above SKY_WALL_Y with TerrariaFlyingIslands-style shape

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Blocks = require(ReplicatedStorage.Shared.BlockCatalog)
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
local HUB_SURFACE_TARGET = 192

-- Showcase galleries (WorldService reads Markers.Galleries).
local GALLERY_WIDTH = 42
local GALLERY_HEIGHT = 34
local GALLERY_MAIN_OFFSET = 22
local GALLERY_TEST_OFFSET = 67

local SKY_WALL_Y = 200
local MINE_DEEP_Y = 60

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
    Cinder    = {"netherrack",  "basalt_side",       "blackstone"},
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

local function biomeAt(x)
    if x < 24 or x >= W - 24 then return "OceanEdge" end
    if x >= 36 and x <= 137 then return "Frost" end
    if x >= 138 and x <= 289 then return "Rootwood" end
    if x >= 290 and x <= 405 then return "Sunscar" end
    if x >= 406 and x <= 559 then return "Verdant" end
    if x >= 560 and x <= 697 then return "Glowfen" end
    if x >= 698 and x <= 780 then return "Cinder" end
    return "Ashlands"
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
        Bosses = {}, Stations = {}, Galleries = {}, SpecialRooms = {},
        DungeonEntrances = {}, SurfaceSettlements = {}, Crypts = {},
        VillageHouses = {}, Decor = {}, ReservedZones = {},
    }

    local mainGalleryX = HUB_X + GALLERY_MAIN_OFFSET
    local testGalleryX = HUB_X + GALLERY_TEST_OFFSET
    local hubLeft = HUB_X - HUB_HALF_WIDTH
    local hubRight = HUB_X + HUB_HALF_WIDTH
    local galleryEnd = testGalleryX + GALLERY_WIDTH

    local meta = {
        Seed = seed, Width = W, Height = H, TileSize = Config.TileSize,
        TerrariaSmallScale = 0.2, WallLayers = WALL_LAYERS,
        HubX = HUB_X, HubSurface = HUB_SURFACE_TARGET,
        MainGalleryX = mainGalleryX, TestGalleryX = testGalleryX,
        SkyWallY = SKY_WALL_Y, MineDeepY = MINE_DEEP_Y,
    }

    local function inBounds(x, y) return x >= 0 and x < W and y >= 0 and y < H end
    local function get(x, y)
        if not inBounds(x, y) then return nil end
        return tiles[x + 1][y + 1]
    end
    local function set(x, y, id)
        if inBounds(x, y) then tiles[x + 1][y + 1] = id; return true end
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
        local biome = biomeAt(x)
        local h = math.floor(Config.World.SurfaceBase + n1 * 10.5 + n2 * 5.2 + n3 * 2.4)
        if biome == "Frost" then h = h + 3
        elseif biome == "Sunscar" then h = h - 4
        elseif biome == "Glowfen" then h = h - 2
        elseif biome == "Cinder" then h = h - 7
        elseif biome == "Ashlands" then h = h - 4 end
        h = clamp(h, 166, 204)
        surface[x + 1], biomes[x + 1] = h, biome

        local pal = BiomeWallPalette[biome] or BiomeWallPalette.OceanEdge
        local nearPal, midPal, farPal = pal[1], pal[2], pal[3]

        for y = 0, h do
            local id
            if y == 0 then id = "Bedrock"
            elseif y <= 7 then id = (biome == "Cinder" or biome == "Ashlands") and "Obsidian" or "Cinderstone"
            elseif y <= 24 then id = (biome == "Cinder" or biome == "Ashlands") and "Cinderstone" or "Stone"
            elseif y <= 58 then id = "DeepStone"
            elseif y <= h - 78 then id = "Stone"
            elseif y <= h - 16 then
                if biome == "Sunscar" then id = "Sandstone"
                elseif biome == "Frost" then id = "Snow"
                elseif biome == "Glowfen" then id = "MossStone"
                elseif biome == "Cinder" or biome == "Ashlands" then id = "Cinderstone"
                else id = "Dirt" end
            elseif y < h then
                if biome == "Sunscar" then id = "Sand"
                elseif biome == "Frost" then id = "Snow"
                elseif biome == "Glowfen" then id = "MossStone"
                elseif biome == "Cinder" or biome == "Ashlands" then id = "Cinderstone"
                else id = "Dirt" end
            else
                if biome == "Sunscar" then id = "Sand"
                elseif biome == "Frost" then id = "SnowGrass"
                elseif biome == "Glowfen" then id = "MossStone"
                elseif biome == "Cinder" or biome == "Ashlands" then id = "Cinderstone"
                else id = "Grass" end
            end
            set(x, y, id)

            if y <= h - 2 then
                if y <= 58 then
                    setWallLayers(x, y, DeepWallPalette[1], DeepWallPalette[2], DeepWallPalette[3])
                else
                    setWallLayers(x, y, nearPal, midPal, farPal)
                end
                -- Only underground gets mine/cave category (above surface handled below)
                if y > MINE_DEEP_Y then
                    wallCategories[x + 1][y + 1] = "mine"
                else
                    wallCategories[x + 1][y + 1] = "cave"
                end
            end
        end
        for y = h + 1, H - 1 do
            wallCategories[x + 1][y + 1] = "sky"
        end
    end

    --==========================================================================
    -- PASS 2: reserve hub + galleries (flatten + protect from carvers)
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
                or (biome == "Glowfen" and "MossStone")
                or ((biome == "Cinder" or biome == "Ashlands") and "Cinderstone") or "Grass"
            set(x, HUB_SURFACE_TARGET, topBlock)
        end
    end
    addReservedZone(hubLeft, 1, hubRight, HUB_SURFACE_TARGET + 14, "hub")

    -- Galleries: flatten terrain + reserve from carvers
    local function flattenForGallery(startX, endX, targetSurface)
        for x = startX, endX do
            if x >= 0 and x < W then
                local oldH = surface[x + 1]
                local biome = biomes[x + 1]
                local pal = BiomeWallPalette[biome] or BiomeWallPalette.OceanEdge
                if oldH > targetSurface then
                    for y = targetSurface + 1, oldH do
                        set(x, y, nil)
                        clearWalls(x, y)
                    end
                elseif oldH < targetSurface then
                    for y = oldH + 1, targetSurface do
                        set(x, y, "Dirt")
                        setWallLayers(x, y, pal[1], pal[2], pal[3])
                    end
                end
                surface[x + 1] = targetSurface
                local topBlock = (biome == "Sunscar" and "Sand") or (biome == "Frost" and "SnowGrass")
                    or (biome == "Glowfen" and "MossStone")
                    or ((biome == "Cinder" or biome == "Ashlands") and "Cinderstone") or "Grass"
                set(x, targetSurface, topBlock)
            end
        end
    end
    flattenForGallery(hubRight + 1, galleryEnd + 4, HUB_SURFACE_TARGET)
    addReservedZone(mainGalleryX - 2, 1, mainGalleryX + GALLERY_WIDTH + 1, HUB_SURFACE_TARGET + GALLERY_HEIGHT + 3, "gallery_main")
    addReservedZone(testGalleryX - 2, 1, testGalleryX + GALLERY_WIDTH + 1, HUB_SURFACE_TARGET + GALLERY_HEIGHT + 3, "gallery_test")

    markers.Hub = {X = HUB_X, Y = HUB_SURFACE_TARGET + 2, Surface = HUB_SURFACE_TARGET}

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
    for i = 1, 220 do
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

    for i = 1, 70 do
        local x = rng:NextInteger(30, W - 31)
        local h = surface[x + 1]
        local y = rng:NextInteger(44, math.max(46, h - 12))
        if not isReserved(x, y) then
            carveWorm(x, y, rng:NextInteger(30, 90), rng:NextNumber(1.6, 2.6), 0.9, "tuff", "cave")
        end
    end
    for i = 1, 38 do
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
                    local n2 = math.noise(x * scale * 0.4, y * scale * 0.4, 7.3)
                    local localThreshold = threshold + n2 * 0.06
                    if n > localThreshold and get(x, y) ~= "Bedrock" then
                        set(x, y, nil)
                        setWallNear(x, y, "tuff")
                        wallCategories[x + 1][y + 1] = category or "cave"
                    end
                end
            end
        end
    end
    carveNoiseCaves(28, W - 29, 50, 110, 0.52, 0.055, "cave")
    carveNoiseCaves(28, W - 29, 10, 55, 0.48, 0.045, "cave")

    --==========================================================================
    -- PASS 7: shafts + horizontal tunnels
    --==========================================================================
    for shaft = 1, 9 do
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
        local y = rng:NextInteger(50, math.max(52, h - 20))
        if not isReserved(x, y) then
            local len = rng:NextInteger(25, 70)
            local dir = rng:NextNumber() < 0.5 and -1 or 1
            for step = 1, len do
                local yy = y + math.floor(math.noise(step * 0.12, tunnel) * 5)
                if not isReserved(x, yy) then carveEllipse(x, yy, 2.0, 2.4, "tuff", "cave") end
                x += dir
                if x < 28 or x > W - 29 then break end
            end
        end
    end

    --==========================================================================
    -- PASS 8: crypts
    --==========================================================================
    local function buildCrypt(cx, cy, w, h, biome)
        local x0, y0 = cx - math.floor(w / 2), cy - math.floor(h / 2)
        local x1, y1 = x0 + w - 1, y0 + h - 1
        local wallBlock = (biome == "Frost" and "StoneBrick")
            or (biome == "Sunscar" and "Sandstone")
            or (biome == "Glowfen" and "MossyBrick")
            or ((biome == "Cinder" or biome == "Ashlands") and "Blackstone") or "StoneBrick"
        local wallId = "crypt_" .. tostring(seed) .. "_" .. tostring(cx)
        for x = x0, x1 do
            for y = y0, y1 do
                local edge = x == x0 or x == x1 or y == y0 or y == y1
                if edge then
                    set(x, y, wallBlock)
                else
                    set(x, y, nil)
                    setWallNear(x, y, wallId)
                    wallCategories[x + 1][y + 1] = "structure"
                end
            end
        end
        for x = x0 + 1, x1 - 1 do set(x, y0, "StoneBrick") end
        local doorY = y0 + 1
        local doorSide = rng:NextNumber() < 0.5 and x0 or x1
        set(doorSide, doorY, nil)
        set(doorSide, doorY + 1, nil)
        set(x0 + 2, y0 + 1, "Chest")
        if w >= 8 then set(x1 - 3, y0 + 1, "Sarcophagus") end
        set(x0 + math.floor(w / 2), y0 + 1, "Lantern")
        for _, ox in ipairs({2, w - 3}) do
            if get(x0 + ox, y0 + 2) == nil then set(x0 + ox, y0 + 2, "Torch") end
        end
        markers.Crypts[#markers.Crypts + 1] = {X = cx, Y = cy, Width = w, Height = h, Biome = biome}
        addReservedZone(x0, y0, x1, y1, "crypt")
    end

    for i = 1, 14 do
        local cx = rng:NextInteger(40, W - 41)
        local cy = rng:NextInteger(55, 115)
        if not isReserved(cx, cy) and not inHubZone(cx) then
            local w = rng:NextInteger(7, 11)
            local h = rng:NextInteger(4, 6)
            buildCrypt(cx, cy, w, h, biomes[clamp(cx + 1, 1, W)])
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
    -- PASS 10: biome pockets + lava + water
    --==========================================================================
    for x = 295, 402 do
        for y = 45, math.min(135, surface[x + 1] - 7) do
            if get(x, y) == "Stone" and math.noise(x * 0.11, y * 0.09, seed * 0.004) > 0.42 then
                set(x, y, "Sandstone")
            end
        end
    end
    for x = 408, 556 do
        for y = 48, math.min(132, surface[x + 1] - 7) do
            if get(x, y) == "Stone" and math.noise(x * 0.12, y * 0.11, seed * 0.005) > 0.48 then
                set(x, y, "MossStone")
            end
        end
    end
    for pocket = 1, 24 do
        local x = rng:NextInteger(565, 690)
        local y = rng:NextInteger(44, 118)
        if not isReserved(x, y) then
            local rx, ry = rng:NextNumber(4, 9), rng:NextNumber(2.5, 5)
            carveEllipse(x, y, rx, ry, "mossy_cobblestone", "cave")
            if pocket % 2 == 0 then fillEllipse(x, y - 1, rx * 0.58, ry * 0.38, "Water", true) end
            for ox = -4, 4 do
                if rng:NextNumber() < 0.34 and get(x + ox, y - 3) == nil then
                    set(x + ox, y - 3, rng:NextNumber() < 0.45 and "RedMushroom" or "BrownMushroom")
                end
            end
        end
    end
    for pocket = 1, 15 do
        local x = rng:NextInteger(42, 134)
        local y = rng:NextInteger(48, 142)
        if not isReserved(x, y) then
            carveEllipse(x, y, rng:NextNumber(4, 8), rng:NextNumber(3, 5), "packed_ice", "cave")
            fillEllipse(x, y - 1, 3, 1.4, "Water", true)
            if get(x, y + 2) == nil then set(x, y + 2, "IceCrystal") end
        end
    end
    for pool = 1, 23 do
        local x = rng:NextInteger(30, W - 31)
        local y = rng:NextInteger(10, 26)
        if not isReserved(x, y) then
            local rx, ry = rng:NextNumber(4, 9), rng:NextNumber(2, 3.8)
            carveEllipse(x, y, rx, ry, "netherrack", "cave")
            for ox = -math.ceil(rx), math.ceil(rx) do
                for oy = -math.ceil(ry), 0 do
                    if inBounds(x + ox, y + oy) then
                        local dx, dy = ox / rx, oy / ry
                        if dx * dx + dy * dy <= 1 and get(x + ox, y + oy) == nil then
                            set(x + ox, y + oy, "Lava")
                        end
                    end
                end
            end
        end
    end
    for pool = 1, 14 do
        local x = rng:NextInteger(40, W - 41)
        local y = rng:NextInteger(45, 105)
        if not isReserved(x, y) then
            carveEllipse(x, y, rng:NextNumber(4, 8), rng:NextNumber(2, 4), "tuff", "cave")
            fillEllipse(x, y - 1, rng:NextNumber(2.5, 4.5), 1.8, "Water", true)
        end
    end

    --==========================================================================
    -- PASS 11: surface flora (skips hub + gallery footprints)
    --==========================================================================
    local function inVillageFootprint(x)
        if inHubZone(x) then return true end
        if x >= hubRight + 1 and x <= galleryEnd + 4 then return true end
        return false
    end

    local treeData = {
        Frost = {{Log = "SpruceLog", Leaves = "SpruceLeaves", Sapling = "SpruceSapling", Fence = "SpruceFence"}},
        Rootwood = {
            {Log = "OakLog", Leaves = "OakLeaves", Sapling = "OakSapling", Fence = "OakFence"},
            {Log = "BirchLog", Leaves = "BirchLeaves", Sapling = "BirchSapling", Fence = "BirchFence"},
        },
        Sunscar = {{Log = "AcaciaLog", Leaves = "AcaciaLeaves", Sapling = "AcaciaSapling", Fence = "AcaciaFence"}},
        Verdant = {{Log = "JungleLog", Leaves = "JungleLeaves", Sapling = "JungleSapling", Fence = "JungleFence"}},
        Glowfen = {{Log = "MangroveLog", Leaves = "MangroveLeaves", Sapling = nil, Fence = "MangroveFence"}},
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
        Sunscar = {"DeadBush", "CactusFlower"},
        Verdant = {"PinkPetals", "Cornflower", "BlueOrchid", "OrangeTulip", "PinkTulip", "RedTulip", "LilyOfValley", "Sunflower"},
        Glowfen = {"BrownMushroom", "RedMushroom", "LilyPad", "PinkPetals"},
        Cinder = {"CrimsonFungus", "CrimsonRoots", "WarpedFungus", "WarpedRoots"},
        Ashlands = {"CherrySapling", "PinkPetals", "Lilac", "Peony", "RoseBush"},
    }

    for x = 25, W - 26 do
        if not inVillageFootprint(x) then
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
                    set(x + rng:NextInteger(-2, 2), h + 1,
                        chooseUsable({"RedMushroom", "BrownMushroom", "PinkPetals"}, "BrownMushroom"))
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
                local wallNear = getWallNear(x, y)
                if ceiling and rng:NextNumber() < 0.0035 then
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
                elseif floor and rng:NextNumber() < 0.003 then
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
    -- PASS 13: abandoned mines
    --==========================================================================
    for x = 30, W - 31 do
        local top = surface[x + 1] - 12
        for y = 38, top do
            if get(x, y) == nil and not isReserved(x, y) then
                local floorId = get(x, y - 1)
                local floorDef = floorId and Blocks[floorId]
                local hasSolidFloor = floorDef and floorDef.Solid and not floorDef.Liquid
                if hasSolidFloor and rng:NextNumber() < 0.0025 and blockUsable("Rail") then
                    set(x, y, "Rail")
                    markers.Decor[#markers.Decor + 1] = {
                        BlockId = "Rail", X = x, Y = y,
                        Orientation = Vector3.new(0, 0, 0), Rule = "rail",
                    }
                    if rng:NextNumber() < 0.14 and blockUsable("PoweredRail") and get(x + 1, y) == nil then
                        set(x + 1, y, "PoweredRail")
                    end
                end
                if (getWallNear(x, y) or get(x - 1, y) ~= nil or get(x + 1, y) ~= nil)
                    and rng:NextNumber() < 0.0018 and blockUsable("Ladder") then
                    set(x, y, "Ladder")
                    markers.Decor[#markers.Decor + 1] = {
                        BlockId = "Ladder", X = x, Y = y,
                        Orientation = Vector3.new(0, -90, 0), Rule = "ladder",
                    }
                end
            end
        end
    end

    --==========================================================================
    -- PASS 14: biome towns (away from hub)
    --==========================================================================
    local settlementSpecs = {
        {X = 112, Door = "SpruceDoor", Fence = "SpruceFence", Furniture = {"Bookshelf", "Barrel", "Lantern", "PottedBrownMushroom", "HayBlock"}},
        {X = 250, Door = "OakDoor", Fence = "OakFence", Furniture = {"Bookshelf", "CraftingTable", "Cake", "PottedAzalea", "Pumpkin"}},
        {X = 365, Door = "AcaciaDoor", Fence = "AcaciaFence", Furniture = {"Barrel", "Furnace", "Lantern", "PottedCactus", "Pumpkin"}},
        {X = 470, Door = "BambooDoor", Fence = "BambooFence", Furniture = {"Bookshelf", "CartographyTable", "Barrel", "PottedAzalea", "Beehive"}},
        {X = 585, Door = "MangroveDoor", Fence = "MangroveFence", Furniture = {"Barrel", "SoulLantern", "BrownMushroom", "PottedBrownMushroom", "Beehive"}},
        {X = 730, Door = "WarpedDoor", Fence = "WarpedFence", Furniture = {"Furnace", "Vault", "SoulLantern", "Pumpkin", "PottedCactus"}},
        {X = 820, Door = "CherryDoor", Fence = "CherryFence", Furniture = {"Bookshelf", "SmithingTable", "Cake", "PottedAzalea", "Pumpkin"}},
    }
    for _, spec in ipairs(settlementSpecs) do
        local x0 = spec.X
        if x0 >= 6 and x0 < W - 6 and not inVillageFootprint(x0) and blockUsable(spec.Door) then
            local xL, xR = x0 - 5, x0 + 5
            local groundY = 0
            for x = xL, xR do groundY = math.max(groundY, surface[x + 1]) end
            local biome = biomes[x0 + 1]
            local groundBlock = (biome == "Sunscar" and "Sandstone")
                or (biome == "Frost" and "Snow")
                or (biome == "Glowfen" and "MossStone")
                or ((biome == "Cinder" or biome == "Ashlands") and "Cinderstone") or "Dirt"
            for x = xL, xR do
                local old = surface[x + 1]
                for y = old + 1, groundY do set(x, y, groundBlock) end
                for y = groundY + 1, groundY + 7 do
                    set(x, y, nil)
                    setWallLayers(x, y, "dirt", "rooted_dirt", "stone")
                end
            end
            for x = xL, xR do
                set(x, groundY + 1, "OakPlanks")
                set(x, groundY + 6, "OakPlanks")
                if x == xL or x == xR then
                    for y = groundY + 2, groundY + 5 do set(x, y, "OakPlanks") end
                end
            end
            set(x0, groundY + 2, spec.Door)
            for dx = -4, 4, 4 do
                set(x0 + dx, groundY + 5, "OakLog")
                set(x0 + dx, groundY + 2, "OakFence")
            end
            local fenceId = spec.Fence or "OakFence"
            if blockUsable(fenceId) then
                set(x0 - 6, groundY + 1, fenceId)
                set(x0 + 6, groundY + 1, fenceId)
            end
            local positions = {{-3, 2}, {-1, 2}, {2, 2}, {3, 2}, {-3, 3}}
            for i, furnitureId in ipairs(spec.Furniture) do
                local pos = positions[i]
                if pos and blockUsable(furnitureId) then
                    set(x0 + pos[1], groundY + pos[2], furnitureId)
                end
            end
            markers.SurfaceSettlements[#markers.SurfaceSettlements + 1] = {
                X = x0, Y = groundY, Door = spec.Door, Biome = biome,
            }
        end
    end

    --==========================================================================
    -- PASS 15: sky archipelago
    --==========================================================================
    local function buildFloatingIsland(cx, cy, baseRx, baseRy)
        local rx, ry = baseRx, baseRy
        for x = math.floor(cx - rx), math.ceil(cx + rx) do
            for y = math.floor(cy - ry), math.ceil(cy + ry) do
                if inBounds(x, y) then
                    local nx, ny = (x - cx) / rx, (y - cy) / ry
                    local n = math.noise(x * 0.18, y * 0.18, seed * 0.003 + cx * 0.01)
                    local wobble = 1 + n * 0.18
                    if nx * nx / wobble + ny * ny / wobble <= 1 then
                        local taper = 1
                        if ny > 0 then taper = 1 - ny * 0.45 end
                        if nx * nx <= taper * taper then
                            set(x, y, "Cloudstone")
                            wallCategories[x + 1][y + 1] = "sky"
                        end
                    end
                end
            end
        end
        for flower = 1, math.max(1, math.floor(rx / 3)) do
            local fx = cx + rng:NextInteger(-math.max(1, rx - 2), math.max(1, rx - 2))
            if inBounds(fx, cy + ry + 1) and get(fx, cy + ry + 1) == nil then
                set(fx, cy + ry + 1, "SkyBloomPlant")
            end
        end
        if rng:NextNumber() < 0.45 then
            for ox = -math.floor(rx * 0.5), math.floor(rx * 0.5) do
                if rng:NextNumber() < 0.25 then
                    local hLen = rng:NextInteger(1, 4)
                    for dy = 1, hLen do
                        if get(cx + ox, cy - ry - dy) == nil then
                            set(cx + ox, cy - ry - dy, "Rootwood")
                        end
                    end
                end
            end
        end
        if rng:NextNumber() < 0.22 then
            local lakeRx = rng:NextInteger(2, math.max(2, math.floor(rx * 0.45)))
            for ox = -lakeRx, lakeRx do
                for oy = 1, 2 do
                    if rng:NextNumber() < 0.75 and inBounds(cx + ox, cy + ry + oy) then
                        set(cx + ox, cy + ry + oy, "Water")
                    end
                end
            end
        end
        if rng:NextNumber() < 0.28 then set(cx, cy + ry + 1, "Chest") end
        markers.SpecialRooms[#markers.SpecialRooms + 1] = {
            Id = "SkyIsland", X = cx, Y = cy, Width = rx * 2, Height = ry * 2,
        }
    end

    local skyIslandCount = 0
    for attempt = 1, 80 do
        if skyIslandCount >= 26 then break end
        local cx = rng:NextInteger(32, W - 33)
        local cy = rng:NextInteger(SKY_WALL_Y + 18, H - 18)
        if not isReserved(cx, cy) then
            buildFloatingIsland(cx, cy, rng:NextInteger(6, 16), rng:NextInteger(2, 6))
            skyIslandCount += 1
        end
    end

    local apexX = HUB_X - 9
    local apexY = SKY_WALL_Y + 32
    buildFloatingIsland(apexX, apexY, 12, 4)
    local routeStart = surface[apexX + 1] + 3
    local step = 0
    for y = routeStart, routeStart + 14, 2 do
        local lane = math.floor(math.sin(step * 0.55) * 3)
        for dx = 0, 1 do set(apexX + lane + dx, y, "Platform") end
        step += 1
    end
    local anchorYs = {routeStart + 22, routeStart + 31, routeStart + 40, apexY - 5}
    for index, y in ipairs(anchorYs) do
        if y < apexY - 2 then
            local lane = math.floor(math.sin(index * 1.35) * 5)
            for dx = 0, 1 do set(apexX + lane + dx, y, "Platform") end
            for vy = 1, 3 do set(apexX + lane, y - vy, "Rootwood") end
        end
    end
    for ox = -5, 5, 2 do
        for vy = 1, 4 + (math.abs(ox) % 4) do set(apexX + ox, apexY - vy, "Rootwood") end
    end
    set(apexX, apexY + 2, "Chest")
    markers.Stations[#markers.Stations + 1] = {Id = "AerieCache", X = apexX, Y = apexY + 2}

    --==========================================================================
    -- PASS 16: dungeons
    --==========================================================================
    local function buildDungeon(id, x0, y0, w, h, wall, floor, bossId, decor)
        local x1, y1 = x0 + w - 1, y0 + h - 1
        local wallId = wall .. "Wall"
        for x = x0, x1 do
            for y = y0, y1 do
                if not isReserved(x, y) then
                    local edge = x == x0 or x == x1 or y == y0 or y == y1
                    if edge then
                        set(x, y, wall)
                    else
                        set(x, y, nil)
                        setWallNear(x, y, wallId)
                        wallCategories[x + 1][y + 1] = "structure"
                    end
                end
            end
        end
        for x = x0 + 1, x1 - 1 do set(x, y0, floor) end
        local div1 = x0 + math.floor(w * 0.33)
        local div2 = x0 + math.floor(w * 0.67)
        for y = y0 + 1, y1 - 1 do
            if y ~= y0 + 3 and y ~= y0 + 4 then set(div1, y, wall) end
            if y ~= y0 + math.floor(h * 0.57) then set(div2, y, wall) end
        end
        local center = x0 + math.floor(w * 0.5)
        for y = y0, y0 + 2 do set(center, y, nil) end
        local doorByWall = {
            AncientBrick = "IronDoor", RootwoodBrick = "OakDoor", Sandstone = "AcaciaDoor",
            CrystalBrick = "BirchDoor", JungleBrick = "JungleDoor", MossyBrick = "MangroveDoor",
            SkyBrick = "CherryDoor", CinderBrick = "DarkOakDoor",
        }
        local doorId = doorByWall[wall] or "OakDoor"
        if blockUsable(doorId) then set(center, y0 + 1, doorId) end
        local bossX = x1 - 5
        local bossY = y0 + 3
        set(bossX, bossY, "Spawner")
        set(x0 + 4, y0 + 2, "Chest")
        set(x0 + math.floor(w * 0.5), y1 - 2, "Lantern")
        set(x0 + 3, y1 - 2, "IronBars")
        set(x1 - 3, y1 - 2, "IronBars")
        for _, entry in ipairs(decor or {}) do set(x0 + entry[1], y0 + entry[2], entry[3]) end
        markers.Bosses[#markers.Bosses + 1] = {Id = bossId, X = bossX, Y = bossY + 1, Room = id}
        markers.SpecialRooms[#markers.SpecialRooms + 1] = {Id = id, X = x0, Y = y0, Width = w, Height = h, Wall = wall}
        addReservedZone(x0, y0, x1, y1, "dungeon_" .. id)
        return {Id = id, X = x0, Y = y0, Width = w, Height = h, Wall = wall}
    end

    local function connectDungeon(room, surfaceX, surfaceY)
        local shaftX = room.X - 5
        local meetY = room.Y + 3
        local low, high = math.min(surfaceY - 1, meetY), math.max(surfaceY - 1, meetY)
        for y = low, high do
            for dx = -2, 2 do
                set(shaftX + dx, y, nil)
                setWallNear(shaftX + dx, y, "tuff")
            end
        end
        set(shaftX, surfaceY, nil)
        for y = meetY - 1, meetY + 1 do
            for x = shaftX + 2, room.X do
                set(x, y, nil)
                setWallNear(x, y, room.Wall .. "Wall")
            end
            set(room.X, y, nil)
        end
        local index = 0
        for y = low + 2, high - 1, 3 do
            local side = (index % 2 == 0) and -1 or 1
            set(shaftX + side, y, "Platform")
            if index % 3 == 2 then set(shaftX - side, y, "Platform") end
            index += 1
        end
        markers.DungeonEntrances[#markers.DungeonEntrances + 1] = {Dungeon = room.Id, X = shaftX, Y = surfaceY}
    end

    local frostRoom = buildDungeon("FrostVault", 49, surface[72] - 58, 40, 22, "AncientBrick", "StoneBrick", "FrostboundWarden", {
        {7, 3, "Bookshelf"}, {8, 3, "Bookshelf"}, {30, 3, "Lectern"}, {15, 18, "IceCrystal"},
    })
    local rootRoom = buildDungeon("RootwoodHollow", 177, 112, 44, 22, "RootwoodBrick", "MossyBrick", "RootboundColossus", {
        {7, 3, "BeeNest"}, {31, 3, "Bookshelf"}, {14, 18, "BerryBush"}, {20, 18, "Cake"},
    })
    local sunRoom = buildDungeon("SunscarVault", 300, 92, 42, 21, "Sandstone", "Sandstone", "DuneBurrower", {
        {7, 3, "Barrel"}, {30, 3, "Vault"}, {18, 17, "Cactus"}, {21, 17, "Cake"},
    })
    local crystalRoom = buildDungeon("GlassheartGrotto", 405, 34, 44, 20, "CrystalBrick", "StoneBrick", "PrismSeer", {
        {7, 3, "Lodestone"}, {32, 3, "SoulLantern"}, {19, 16, "CrystalNode"},
    })
    local verdantRoom = buildDungeon("VerdantTemple", 500, 76, 48, 23, "JungleBrick", "StoneBrick", "ThornMatriarch", {
        {7, 3, "BeeNest"}, {33, 3, "ChiseledBookshelf"}, {16, 19, "JungleLeaves"},
    })
    local drownedRoom = buildDungeon("DrownedReliquary", 610, 90, 44, 22, "MossyBrick", "Sandstone", "MireOracle", {
        {7, 3, "Lodestone"}, {32, 3, "SoulLantern"}, {18, 18, "Seagrass"}, {21, 18, "Kelp"},
    })
    local cloudRoom = buildDungeon("CloudSanctum", 680, 214, 38, 18, "SkyBrick", "Cloudstone", "AerieSentinel", {
        {7, 3, "Lodestone"}, {28, 3, "SoulLantern"}, {18, 14, "Cloudstone"},
    })
    local cinderRoom = buildDungeon("CinderForge", 760, 8, 46, 17, "CinderBrick", "Obsidian", "CinderWyrm", {
        {7, 3, "BlastFurnace"}, {31, 3, "SmithingTable"}, {19, 13, "CrimsonFungus"},
    })
    connectDungeon(frostRoom, 44, surface[44 + 1])
    connectDungeon(rootRoom, 172, surface[172 + 1])
    connectDungeon(sunRoom, 295, surface[295 + 1])
    connectDungeon(crystalRoom, 400, surface[400 + 1])
    connectDungeon(verdantRoom, 495, surface[495 + 1])
    connectDungeon(drownedRoom, 605, surface[605 + 1])
    connectDungeon(cloudRoom, 675, surface[675 + 1])
    connectDungeon(cinderRoom, 755, surface[755 + 1])

    --==========================================================================
    -- PASS 17: fixed hub village + showcase galleries
    --==========================================================================
    local hubFloorY = HUB_SURFACE_TARGET + 1
    local hubLeftX = HUB_X - HUB_HALF_WIDTH + 2
    local hubRightX = HUB_X + HUB_HALF_WIDTH - 2
    local biome = biomes[clamp(HUB_X + 1, 1, W)]
    local roadBlock = "Cobblestone"
    local wallBlock = (biome == "Frost" and "SprucePlanks")
        or (biome == "Sunscar" and "Sandstone")
        or (biome == "Glowfen" and "MangrovePlanks")
        or ((biome == "Cinder" or biome == "Ashlands") and "DarkOakPlanks") or "OakPlanks"
    local roofBlock = (biome == "Frost" and "SpruceLog")
        or (biome == "Sunscar" and "Sandstone")
        or ((biome == "Cinder" or biome == "Ashlands") and "DarkOakLog") or "OakLog"

    -- Road
    for x = hubLeftX, hubRightX do set(x, hubFloorY, roadBlock) end

    local function buildHouse(hx, floorY, w, h, doorId, furnitureList)
        local x0, x1 = hx - math.floor(w / 2), hx + math.floor(w / 2)
        local y0, y1 = floorY + 1, floorY + h
        for x = x0, x1 do set(x, floorY, wallBlock) end
        for y = y0, y1 do set(x0, y, wallBlock); set(x1, y, wallBlock) end
        for x = x0, x1 do set(x, y1, roofBlock) end
        set(hx, y0, nil); set(hx, y0 + 1, nil)
        if blockUsable(doorId) then set(hx, y0, doorId) end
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

    set(HUB_X, hubFloorY, "Cobblestone")
    set(HUB_X, hubFloorY + 1, "Water")
    set(HUB_X - 1, hubFloorY, "Cobblestone")
    set(HUB_X + 1, hubFloorY, "Cobblestone")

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

    -- Clear gallery interiors (leave tiles air; WorldService draws visual shells)
    local function clearGalleryVolume(startX, endX, floorY, topY)
        for x = startX, endX do
            if x >= 0 and x < W then
                for y = floorY, math.min(topY, H - 1) do
                    set(x, y, nil)
                    clearWalls(x, y)
                end
            end
        end
    end
    clearGalleryVolume(mainGalleryX - 1, mainGalleryX + GALLERY_WIDTH, hubFloorY, hubFloorY + GALLERY_HEIGHT)
    clearGalleryVolume(testGalleryX - 1, testGalleryX + GALLERY_WIDTH, hubFloorY, hubFloorY + GALLERY_HEIGHT)

    markers.Galleries[#markers.Galleries + 1] = {Id = "NautilusMain", X = mainGalleryX, Y = hubFloorY, Width = GALLERY_WIDTH, Height = GALLERY_HEIGHT}
    markers.Galleries[#markers.Galleries + 1] = {Id = "FaithfulFallback", X = testGalleryX, Y = hubFloorY, Width = GALLERY_WIDTH, Height = GALLERY_HEIGHT}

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