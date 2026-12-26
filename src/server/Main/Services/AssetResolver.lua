local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Manifest = require(ReplicatedStorage.Shared.AssetManifest)
local Config = require(ReplicatedStorage.Shared.Config)
local Uploaded = require(ReplicatedStorage.Shared.UploadedAssetIds)
local VisualCatalog = require(ReplicatedStorage.Shared.VisualCatalog)
local AssetService = game:GetService("AssetService")

local AssetResolver = {}
local AssetLibrary = ReplicatedStorage:WaitForChild("AssetLibrary")
local modelLoads = {}
local modelAssetLoads = {}
local modelAssetCache = {}

local function validAssetId(value)
    return type(value)=="string" and value~="" and value~="0" and value~="rbxassetid://0"
end

local function uploadedTexture(group,key)
    local groupTable = Uploaded.Textures and Uploaded.Textures[group]
    local value = groupTable and groupTable[key]
    if validAssetId(value) then return value end
    return nil
end

local function getNautilusFolder()
    local models = AssetLibrary:FindFirstChild("Models")
    if not models then models=Instance.new("Folder"); models.Name="Models"; models.Parent=AssetLibrary end
    local folder = models:FindFirstChild("Nautilus")
    if not folder then folder=Instance.new("Folder"); folder.Name="Nautilus"; folder.Parent=models end
    return folder
end

local function getValue(folderName,itemName,propertyNames)
    local folder=AssetLibrary
    for segment in string.gmatch(folderName,"[^/]+") do
        folder=folder and folder:FindFirstChild(segment)
    end
    local item=folder and folder:FindFirstChild(itemName)
    if not item then return nil end
    if item:IsA("StringValue") and validAssetId(item.Value) then return item.Value end
    for _,property in ipairs(propertyNames or {}) do
        local ok,value=pcall(function() return item[property] end)
        if ok and validAssetId(value) then return value end
    end
    return nil
end

local FAITHFUL_NAMES={}
for name in pairs(Manifest.FaithfulTextures) do
    table.insert(FAITHFUL_NAMES,name)
end
-- Longest match first so e.g. deepslate_copper_ore is never mistaken for copper_ore.
table.sort(FAITHFUL_NAMES,function(a,b)
    if #a==#b then return a<b end
    return #a>#b
end)

function AssetResolver:GetFaithfulTexture(textureName)
    if not textureName then return nil end
    if type(textureName)=="string" then
        if string.match(textureName, "^%d+$") then return "rbxassetid://" .. textureName end
        if string.match(textureName, "^rbxassetid://%d+$") then return textureName end
    end
    -- The ID registry is generated from roblox_asset_ids.json and filtered by
    -- upload_state.json. Prefer it over the source manifest's placeholder IDs.
    local resolved=Manifest.TextureFallback[textureName] or textureName
    return uploadedTexture("Blocks",resolved)
        or uploadedTexture("Blocks",textureName)
        or getValue("Textures/Faithful",resolved,{"Texture","Image"})
        or getValue("Faithful",resolved,{"Texture","Image"})
end

function AssetResolver:GetNautilusModel(modelId)
    if not modelId then return nil end
    local folder=getNautilusFolder()
    local template=folder:FindFirstChild(modelId)
    if template and (template:IsA("Model") or template:IsA("BasePart")) then return template end

    local numericId=Uploaded.Models and Uploaded.Models.Nautilus and Uploaded.Models.Nautilus[modelId]
    if not numericId then return nil end
    numericId=tostring(numericId):gsub("rbxassetid://","")

    -- Content-deduplicated Nautilus filenames can share one published Model ID.
    -- Load that package once and clone the cached template for every semantic name.
    if modelAssetCache[numericId] then
        local alias=modelAssetCache[numericId]:Clone()
        alias.Name=modelId
        alias.Parent=folder
        return alias
    end
    while modelAssetLoads[numericId] do
        task.wait(0.05)
        template=folder:FindFirstChild(modelId)
        if template then return template end
        if modelAssetCache[numericId] then
            local alias=modelAssetCache[numericId]:Clone()
            alias.Name=modelId
            alias.Parent=folder
            return alias
        end
    end
    modelAssetLoads[numericId]=true
    local ok,loaded=pcall(AssetService.LoadAssetAsync,AssetService,tonumber(numericId))
    modelAssetLoads[numericId]=nil
    if not ok or not loaded then
        warn("[Assets] Nautilus model unavailable: "..modelId.." (asset "..tostring(numericId)..")")
        return nil
    end
    loaded.Name=modelId
    loaded.Parent=folder
    modelAssetCache[numericId]=loaded
    return loaded
end

local function decorateModel(model,attributes,visualRule,modelId)
    -- Optional generated per-model texture. GLB still embeds the same PNG; this separate
    -- upload is a recovery path for imports that arrive with white/default materials.
    local modelTexture=uploadedTexture("Models",modelId)
    if model:IsA("Model") then
        for key,value in pairs(attributes or {}) do model:SetAttribute(key,value) end
    end
    local parts={}
    if model:IsA("BasePart") then table.insert(parts,model) end
    for _,obj in ipairs(model:GetDescendants()) do
        if obj:IsA("BasePart") then table.insert(parts,obj) end
    end
    for _,part in ipairs(parts) do
        part.Anchored=true
        part.CanCollide=false
        part.CanTouch=false
        part.CanQuery=false
        part.CastShadow=not (visualRule and visualRule.castShadow==false)
        part.Massless=true
        if part:IsA("MeshPart") then
            local surface=part:FindFirstChildOfClass("SurfaceAppearance")
            if modelTexture then
                if not surface then
                    pcall(function() part.TextureID=modelTexture end)
                else
                    local mapped=pcall(function() surface.ColorMap=modelTexture end)
                    if not mapped then
                        surface:Destroy()
                        pcall(function() part.TextureID=modelTexture end)
                        surface=nil
                    end
                end
            end
            local textureId=part.TextureID
            -- Imported GLBs often declare OPAQUE even when their embedded PNG is RGBA.
            -- Honour the alpha channel on all model materials; opaque textures remain opaque.
            if not surface and validAssetId(textureId) then
                surface=Instance.new("SurfaceAppearance")
                pcall(function() surface.ColorMap=textureId end)
                surface.Parent=part
            end
            if surface then
                pcall(function() surface.AlphaMode=Enum.AlphaMode.Transparency end)
                pcall(function() surface.ResampleMode=Enum.ResamplerMode.Pixelated end)
                pcall(function() part.DoubleSided=true end)
            end
        end
        if visualRule and visualRule.tint then
            local tint=visualRule.tint
            if type(tint)=="table" and #tint>=3 then part.Color=Color3.new(tint[1],tint[2],tint[3]) end
        end
        for key,value in pairs(attributes or {}) do part:SetAttribute(key,value) end
    end
end

local function faithfulFallbackName(modelId)
    if not modelId then return nil end
    if Manifest.FaithfulFallback[modelId] then return Manifest.FaithfulFallback[modelId] end
    if Manifest.TextureFallback[modelId] then return Manifest.TextureFallback[modelId] end
    if string.match(modelId,"_door$") then return modelId.."_bottom" end
    if string.match(modelId,"_leaves$") or string.match(modelId,"_ore$") then return modelId end
    return modelId
end

local FACE_NAMES={
    Enum.NormalId.Top,Enum.NormalId.Bottom,Enum.NormalId.Left,
    Enum.NormalId.Right,Enum.NormalId.Front,Enum.NormalId.Back,
}

function AssetResolver:CreateCube(parent,blockId,x,y,tileSize,blockDef,visualZ)
    local part=Instance.new("Part")
    part.Name="Visual_"..blockId
    part.Anchored=true
    part.Size=Vector3.new(tileSize,tileSize,Config.VisualDepth or 12)
    part.Position=Vector3.new(x*tileSize,y*tileSize,visualZ)
    part.Material=blockDef.Material or Enum.Material.SmoothPlastic
    part.Color=blockDef.Color or Color3.fromRGB(180,180,180)
    part.TopSurface=Enum.SurfaceType.Smooth
    part.BottomSurface=Enum.SurfaceType.Smooth
    part.CanCollide=false
    part.CanTouch=false
    part.CanQuery=false
    part.CastShadow=true
    part:SetAttribute("GridX",x)
    part:SetAttribute("GridY",y)
    part:SetAttribute("BlockId",blockId)

    local textureBase=blockDef.Texture
    local topTexture=blockDef.TopTexture or textureBase
    local sideTexture=blockDef.SideTexture or textureBase
    for _,face in ipairs(FACE_NAMES) do
        local textureName
        if face==Enum.NormalId.Top then textureName=topTexture
        elseif face==Enum.NormalId.Bottom then textureName=blockDef.BottomTexture or sideTexture
        elseif face==Enum.NormalId.Back or face==Enum.NormalId.Front then textureName=blockDef.FrontTexture or sideTexture
        else textureName=sideTexture end
        local asset=self:GetFaithfulTexture(textureName)
        if asset then
            local decal=Instance.new("Decal")
            decal.Name="Faithful_"..tostring(textureName)
            decal.Face=face
            decal.Texture=asset
            decal.Color3=Color3.new(1,1,1)
            -- Decal renders the uploaded PNG's intrinsic alpha (including indexed PNG tRNS transparency).
            decal.Transparency=0
            pcall(function() decal.ResampleMode=Enum.ResamplerMode.Pixelated end)
            decal.Parent=part
        end
    end
    part.Parent=parent
    return part
end

function AssetResolver:CreateWall(parent,wallId,x,y,tileSize,backgroundZ,category,depthFactor)
    if type(wallId)=="table" then wallId=wallId[1] end
    if wallId==nil or wallId==false or category=="sky" then return nil end
    depthFactor=math.clamp(tonumber(depthFactor) or 0,0,1)

    local oldMap={
        CaveWall="stone_bricks", StoneWall="stone", DirtWall="dirt",
        SandstoneWall="sandstone", MossWall="moss_block",
        DungeonWall="gilded_blackstone", AncientBrickWall="gilded_blackstone",
        RootwoodBrickWall="mossy_stone_bricks", CrystalBrickWall="calcite",
        JungleBrickWall="mossy_stone_bricks", MossyBrickWall="mossy_stone_bricks",
        SkyBrickWall="calcite", CinderBrickWall="blackstone",
        IceWall="packed_ice", CinderWall="blackstone",
    }
    local textureName=oldMap[wallId] or wallId
    local generic={stone=true,tuff=true,stone_bricks=true}
    if generic[textureName] and (category=="mine" or category=="cave") then
        if depthFactor<0.12 then textureName="calcite"
        elseif depthFactor<0.28 then textureName="smooth_stone"
        elseif depthFactor<0.52 then textureName="stone"
        elseif depthFactor<0.76 then textureName="cobbled_deepslate"
        else textureName="deepslate" end
    end

    local part=Instance.new("Part")
    part.Name="Wall_"..tostring(wallId)
    part.Anchored=true
    part.Size=Vector3.new(tileSize,tileSize,0.12)
    part.Position=Vector3.new(x*tileSize,y*tileSize,backgroundZ)
    part.Material=Enum.Material.Slate
    local light=Color3.fromRGB(237,235,228)
    local dark=Color3.fromRGB(65,70,78)
    local tint=light:Lerp(dark,math.clamp(depthFactor*0.9,0,0.9))
    if category=="cave" then tint=tint:Lerp(Color3.fromRGB(92,99,108),0.12) end
    part.Color=tint
    part.CanCollide=false
    part.CanTouch=false
    part.CanQuery=false
    part.CastShadow=false
    local asset=self:GetFaithfulTexture(textureName)
    if asset then
        local decal=Instance.new("Decal")
        decal.Name="DepthGradientWall"
        decal.Face=Enum.NormalId.Back
        decal.Texture=asset
        decal.Color3=tint
        pcall(function() decal.ResampleMode=Enum.ResamplerMode.Pixelated end)
        decal.Parent=part
    end
    part.Parent=parent
    return part
end

function AssetResolver:CreateSprite(parent,blockId,x,y,tileSize,blockDef,visualZ,visualRule)
    visualRule=visualRule or {}
    -- Use a 	-space BillboardGui on an invisible anchor instead of a Decal on a solid Part.
    -- This is important for RGBA / palette-tRNS sprites: transparent pixels must reveal the world,
    -- not the white/colored rectangular face of a backing Part.
    local function makePanel(name,textureName,cellY)
        local anchor=Instance.new("Part")
        anchor.Name=name
        anchor.Anchored=true
        anchor.Size=Vector3.new(0.05,0.05,0.05)
        -- A sprite in the air cell below a ceiling naturally touches the ceiling at its top edge.
        anchor.Position=Vector3.new(x*tileSize,cellY*tileSize,visualZ)
        anchor.Transparency=1
        anchor.Material=Enum.Material.SmoothPlastic
        anchor.CanCollide=false
        anchor.CanTouch=false
        anchor.CanQuery=false
        anchor.CastShadow=false
        anchor:SetAttribute("GridX",x)
        anchor:SetAttribute("GridY",cellY)
        anchor:SetAttribute("BlockId",blockId)
        anchor.Parent=parent

        local asset=self:GetFaithfulTexture(textureName)
        if asset then
            local billboard=Instance.new("BillboardGui")
            billboard.Name="AlphaSprite"
            billboard.Adornee=anchor
            billboard.AlwaysOnTop=false
            billboard.LightInfluence=0.85
            billboard.MaxDistance=0
            billboard.Size=UDim2.fromScale(tileSize*(visualRule.widthTiles or 0.92),tileSize*(visualRule.heightTiles or 0.96))
            billboard.StudsOffsetWorldSpace=Vector3.zero
            billboard.Parent=anchor

            local image=Instance.new("ImageLabel")
            image.Name="PixelSprite"
            image.BackgroundTransparency=1
            image.BorderSizePixel=0
            image.Size=UDim2.fromScale(1,1)
            image.Position=UDim2.fromScale(0,0)
            image.Image=asset
            image.ImageColor3=Color3.new(1,1,1)
            image.ImageTransparency=0
            if blockDef.Door and parent:GetAttribute("DoorOpen")==true then image.Rotation=90 end
            image.ScaleType=Enum.ScaleType.Stretch
            image.ResampleMode=Enum.ResamplerMode.Pixelated
            image.Parent=billboard
        end
        return anchor
    end

    local bottom=makePanel("Sprite_"..tostring(blockId),visualRule.texture or blockDef.Texture,y)
    -- A two-block door is assembled from original bottom/top PNG sprites.
    local topSprite=visualRule.topTexture or blockDef.SpriteTopTexture or (blockDef.Door and blockDef.TopTexture)
    if topSprite then
        makePanel("Sprite_"..tostring(blockId).."_Top",topSprite,y+1)
    end
    return bottom
end

function AssetResolver:CreateVisual(parent,blockId,x,y,tileSize,blockDef,visualZ)
    local catalogEntry=VisualCatalog.Blocks and VisualCatalog.Blocks[blockId]
    local visualRule=catalogEntry and catalogEntry.visual or {}
    local resolved=table.clone(blockDef)

    if visualRule.id then resolved.AssetModel=visualRule.id end
    if visualRule.texture then resolved.Texture=visualRule.texture end
    if visualRule.topTexture then resolved.SpriteTopTexture=visualRule.topTexture end
    if resolved.Sprite and visualRule.alpha==nil then
        visualRule=table.clone(visualRule)
        visualRule.alpha="transparency"
        visualRule.castShadow=false
    end
    if visualRule.type=="sprite" then
        resolved.Sprite=true
        return self:CreateSprite(parent,blockId,x,y,tileSize,resolved,visualZ,visualRule),false
    elseif visualRule.type=="cube" then
        return self:CreateCube(parent,blockId,x,y,tileSize,resolved,visualZ),false
    end

    local modelId=resolved.AssetModel
    if not modelId and resolved.Texture and Manifest.NautilusModels[resolved.Texture] then
        modelId=resolved.Texture
    end
    local template=self:GetNautilusModel(modelId)
    if template then
        local clone=template:Clone()
        clone.Name="Visual_"..blockId
        clone.Parent=parent
        decorateModel(clone,{GridX=x,GridY=y,BlockId=blockId,AssetModel=modelId},visualRule,modelId)
        local target=Vector3.new(x*tileSize,y*tileSize,visualZ)
        local yaw=visualRule.yaw or resolved.SideViewYaw or (blockId=="Ladder" and -90) or 0
        local facing=CFrame.Angles(0,math.rad(yaw),0)

        if clone:IsA("Model") then
            pcall(function() clone:ScaleTo(tileSize/6) end)
            local pivot=clone:GetPivot()
            local rotation=pivot-pivot.Position
            clone:PivotTo(CFrame.new(target)*facing*rotation)
            local bounds,boundsSize=clone:GetBoundingBox()
            local targetY=target.Y
            if visualRule.align=="floor" then
                targetY=target.Y-tileSize*0.5+boundsSize.Y*0.5
            elseif visualRule.align=="ceiling" then
                targetY=target.Y+tileSize*0.5-boundsSize.Y*0.5
            end
            clone:PivotTo(clone:GetPivot()+Vector3.new(0,targetY-bounds.Position.Y,0))
        else
            clone.Size=clone.Size*(tileSize/6)
            clone.CFrame=CFrame.new(target)*facing*clone.CFrame.Rotation
            local targetY=target.Y
            if visualRule.align=="floor" then
                targetY=target.Y-tileSize*0.5+clone.Size.Y*0.5
            elseif visualRule.align=="ceiling" then
                targetY=target.Y+tileSize*0.5-clone.Size.Y*0.5
            end
            clone.Position=Vector3.new(clone.Position.X,targetY,clone.Position.Z)
        end
        return clone,true
    end
    if resolved.Sprite then
        return self:CreateSprite(parent,blockId,x,y,tileSize,resolved,visualZ,visualRule),false
    end
    return self:CreateCube(parent,blockId,x,y,tileSize,resolved,visualZ),false
end

function AssetResolver:ApplyFaithfulOverride(model,modelId)
    -- Faithful is applied only in the dedicated comparison room. Native Nautilus
    -- textures remain untouched when Faithful has no corresponding block/part texture.
    local defaultTextureName=faithfulFallbackName(modelId)
    local defaultTexture=self:GetFaithfulTexture(defaultTextureName)
    local parts={}
    if model:IsA("BasePart") then table.insert(parts,model) end
    for _,obj in ipairs(model:GetDescendants()) do
        if obj:IsA("BasePart") then table.insert(parts,obj) end
    end
    local changed=false
    for _,part in ipairs(parts) do
        local partName=string.lower(part.Name)
        local selected=nil
        for _,textureName in ipairs(FAITHFUL_NAMES) do
            if partName==textureName or string.find(partName,textureName,1,true) then
                selected=self:GetFaithfulTexture(textureName)
                if selected then break end
            end
        end
        selected=selected or defaultTexture
        if selected and part:IsA("MeshPart") then
            local surface=part:FindFirstChildOfClass("SurfaceAppearance")
            if surface then
                local assigned=pcall(function() surface.ColorMap=selected end)
                if assigned then
                    pcall(function() surface.AlphaMode=Enum.AlphaMode.Transparency end)
                    pcall(function() surface.ResampleMode=Enum.ResamplerMode.Pixelated end)
                else
                    part.TextureID=selected
                end
            else
                part.TextureID=selected
            end
            changed=true
        elseif selected then
            -- Imported composite models may contain MeshParts nested in non-MeshPart
            -- containers; this branch also supports single-part exports with a Decal.
            for _,child in ipairs(part:GetChildren()) do
                if child:IsA("Decal") then
                    child.Texture=selected
                    pcall(function() child.ResampleMode=Enum.ResamplerMode.Pixelated end)
                    changed=true
                end
            end
        end
    end
    return changed
end

function AssetResolver:GetItemIcon(itemId)
    local textureName=Manifest.ItemIconByItem[itemId]
    if not textureName then return nil end
    return uploadedTexture("ItemIcons",textureName)
        or uploadedTexture("Items",textureName)
        or uploadedTexture("Blocks",textureName)
        or (validAssetId(Manifest.ItemIcons[textureName]) and Manifest.ItemIcons[textureName])
        or getValue("ItemIcons",textureName,{"Texture","Image"})
        or getValue("ItemTextures",textureName,{"Texture","Image"})
end

function AssetResolver:GetUIImage(name)
    return uploadedTexture("UI",name) or getValue("UI",name,{"Texture","Image"})
        or (validAssetId(Manifest.UI[name]) and Manifest.UI[name])
end

function AssetResolver:GetEffect(name)
    return uploadedTexture("Particles",name) or getValue("Effects",name,{"Texture","Image"})
        or (Manifest.Effects and validAssetId(Manifest.Effects[name]) and Manifest.Effects[name])
end

function AssetResolver:GetEntityTexture(name)
    return uploadedTexture("Entities",name) or getValue("Entities",name,{"Texture","Image"})
        or (validAssetId(Manifest.EntityTextures[name]) and Manifest.EntityTextures[name])
end

return AssetResolver
