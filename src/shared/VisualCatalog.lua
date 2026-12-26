--[[
    Vertical Frontier visual declarations.
    Edit this file to swap a model, PNG texture, orientation or attachment rule
    without changing world-generation or interaction code.

    Entry format:
    Blocks.<BlockId> = {
        name = "Readable name",
        visual = {
            type = "model" | "sprite" | "cube",
            id = "Nautilus model name",       -- model type
            texture = "texture key or rbxassetid://...",
            topTexture = "upper sprite texture", -- two-cell sprite (e.g. doors)
            align = "center" | "floor" | "ceiling",
            yaw = 0,                         -- degrees around Y
            alpha = "transparency",         -- honour PNG alpha in GLB
            castShadow = false,
        },
    }

    Backgrounds.ByBiome maps biome names to the uploaded sky/backdrop image IDs.
    Fallback is used for biomes without an explicit image.
]]

return {
    Backgrounds = {
        Fallback = "rbxassetid://77459996615707", -- valley
        ByBiome = {
            Frost = "rbxassetid://77459996615707",
            Rootwood = "rbxassetid://77459996615707",
            Sunscar = "rbxassetid://81715556597013", -- sand_biom
            Verdant = "rbxassetid://77459996615707",
            Glowfen = "rbxassetid://113448382018111", -- mushroom_biom
            Cinder = "rbxassetid://77459996615707",
            Ashlands = "rbxassetid://77459996615707",
            Mushroom = "rbxassetid://113448382018111",
            Jungle = "rbxassetid://77459996615707",
            Toxic = "rbxassetid://113448382018111",
            OceanEdge = "rbxassetid://77459996615707",
        },
    },

    -- GenerationAliases changes the block ID written by WorldGenerator:set().
    -- Use only blocks with compatible collision/liquid behavior, e.g. Stone = "Basalt".
    -- For a texture/model-only swap, edit Blocks.<BlockId>.visual below instead.
    GenerationAliases = {
        -- Stone = "Basalt",
    },

    Blocks = {
        -- Doors are deliberately rendered from the two original PNG halves.
        -- The GLB door exports are only one block tall, so they cannot be used as
        -- a complete two-block door without inventing a second mesh.
        OakDoor = {name = "Oak Door", visual = {type = "sprite", texture = "oak_door_bottom", topTexture = "oak_door_top", align = "floor", widthTiles = 1, heightTiles = 1.04}},
        SpruceDoor = {name = "Spruce Door", visual = {type = "sprite", texture = "spruce_door_bottom", topTexture = "spruce_door_top", align = "floor", widthTiles = 1, heightTiles = 1.04}},
        BirchDoor = {name = "Birch Door", visual = {type = "sprite", texture = "birch_door_bottom", topTexture = "birch_door_top", align = "floor", widthTiles = 1, heightTiles = 1.04}},
        JungleDoor = {name = "Jungle Door", visual = {type = "sprite", texture = "jungle_door_bottom", topTexture = "jungle_door_top", align = "floor", widthTiles = 1, heightTiles = 1.04}},
        AcaciaDoor = {name = "Acacia Door", visual = {type = "sprite", texture = "acacia_door_bottom", topTexture = "acacia_door_top", align = "floor", widthTiles = 1, heightTiles = 1.04}},
        MangroveDoor = {name = "Mangrove Door", visual = {type = "sprite", texture = "mangrove_door_bottom", topTexture = "mangrove_door_top", align = "floor", widthTiles = 1, heightTiles = 1.04}},
        CherryDoor = {name = "Cherry Door", visual = {type = "sprite", texture = "cherry_door_bottom", topTexture = "cherry_door_top", align = "floor", widthTiles = 1, heightTiles = 1.04}},
        DarkOakDoor = {name = "Dark Oak Door", visual = {type = "sprite", texture = "dark_oak_door_bottom", topTexture = "dark_oak_door_top", align = "floor", widthTiles = 1, heightTiles = 1.04}},
        BambooDoor = {name = "Bamboo Door", visual = {type = "sprite", texture = "bamboo_door_bottom", topTexture = "bamboo_door_top", align = "floor", widthTiles = 1, heightTiles = 1.04}},
        WarpedDoor = {name = "Warped Door", visual = {type = "sprite", texture = "warped_door_bottom", topTexture = "warped_door_top", align = "floor", widthTiles = 1, heightTiles = 1.04}},
        CrimsonDoor = {name = "Crimson Door", visual = {type = "sprite", texture = "crimson_door_bottom", topTexture = "crimson_door_top", align = "floor", widthTiles = 1, heightTiles = 1.04}},
        IronDoor = {name = "Iron Door", visual = {type = "sprite", texture = "iron_door_bottom", topTexture = "iron_door_top", align = "floor", widthTiles = 1, heightTiles = 1.04}},

        -- Floor-aligned props: the GLB's bottom is placed on the cell's floor edge.
        BrownMushroom = {name = "Brown Mushroom", visual = {type = "model", id = "brown_mushroom", align = "floor", alpha = "transparency", castShadow = false}},
        RedMushroom = {name = "Red Mushroom", visual = {type = "model", id = "red_mushroom", align = "floor", alpha = "transparency", castShadow = false}},
        MushroomStem = {name = "Mushroom Stem", visual = {type = "cube", texture = "mushroom_stem"}},
        MushroomBlock = {name = "Mushroom Cap", visual = {type = "cube", texture = "red_mushroom_block"}},
        BarrelCommon = {name = "Common Barrel", visual = {type = "model", id = "barrel", align = "floor", tint = {1,1,1}}},
        BarrelUncommon = {name = "Uncommon Barrel", visual = {type = "model", id = "barrel", align = "floor", tint = {0.82,1,0.82}}},
        BarrelRare = {name = "Rare Barrel", visual = {type = "model", id = "barrel", align = "floor", tint = {0.72,0.82,1}}},
        BarrelEpic = {name = "Epic Barrel", visual = {type = "model", id = "barrel", align = "floor", tint = {1,0.76,0.48}}},
        RedMushroom = {name = "Red Mushroom", visual = {type = "model", id = "red_mushroom", align = "floor", alpha = "transparency", castShadow = false}},
        PottedBrownMushroom = {name = "Potted Brown Mushroom", visual = {type = "model", id = "potted_brown_mushroom", align = "floor", alpha = "transparency", castShadow = false}},
        OakLeaves = {name = "Oak Leaves", visual = {type = "model", id = "oak_leaves", align = "center", alpha = "transparency", castShadow = false}},
        BirchLeaves = {name = "Birch Leaves", visual = {type = "model", id = "birch_leaves", align = "center", alpha = "transparency", castShadow = false}},
        SpruceLeaves = {name = "Spruce Leaves", visual = {type = "model", id = "spruce_leaves", align = "center", alpha = "transparency", castShadow = false}},
        JungleLeaves = {name = "Jungle Leaves", visual = {type = "model", id = "jungle_leaves", align = "center", alpha = "transparency", castShadow = false}},
        AcaciaLeaves = {name = "Acacia Leaves", visual = {type = "model", id = "acacia_leaves", align = "center", alpha = "transparency", castShadow = false}},
        DarkOakLeaves = {name = "Dark Oak Leaves", visual = {type = "model", id = "dark_oak_leaves", align = "center", alpha = "transparency", castShadow = false}},
        CherryLeaves = {name = "Cherry Leaves", visual = {type = "model", id = "cherry_leaves", align = "center", alpha = "transparency", castShadow = false}},
        MangroveLeaves = {name = "Mangrove Leaves", visual = {type = "model", id = "mangrove_leaves", align = "center", alpha = "transparency", castShadow = false}},
        FloweringShrub = {name = "Flowering Shrub", visual = {type = "model", id = "flowering_azalea_leaves", align = "floor", alpha = "transparency", castShadow = false}},
        DeadBush = {name = "Dead Bush", visual = {type = "model", id = "dead_bush", align = "floor", alpha = "transparency", castShadow = false}},
        Cactus = {name = "Cactus", visual = {type = "model", id = "cactus", align = "floor"}},

        -- Mine fixtures are aligned to the supporting floor and turned toward the camera.
        Ladder = {name = "Mine Ladder", visual = {type = "model", id = "ladder", align = "center", yaw = -90}},
        Rail = {name = "Mine Rail", visual = {type = "model", id = "rail", align = "floor", yaw = 0}},
        PoweredRail = {name = "Powered Mine Rail", visual = {type = "model", id = "powered_rail", align = "floor", yaw = 0}},

        -- Ceiling attachments live in the cell directly below the ceiling tile.
        HangingRoots = {name = "Hanging Roots", visual = {type = "sprite", texture = "hanging_roots", align = "ceiling"}},
        CaveVines = {name = "Cave Vines", visual = {type = "sprite", texture = "cave_vines", align = "ceiling"}},
        WeepingVines = {name = "Weeping Vines", visual = {type = "sprite", texture = "weeping_vines", align = "ceiling"}},
        TwistingVines = {name = "Twisting Vines", visual = {type = "sprite", texture = "twisting_vines", align = "ceiling"}},
        Vine = {name = "Vine", visual = {type = "sprite", texture = "vine", align = "ceiling"}},
        SporeBlossom = {name = "Spore Blossom", visual = {type = "sprite", texture = "spore_blossom", align = "ceiling"}},
    },
}
