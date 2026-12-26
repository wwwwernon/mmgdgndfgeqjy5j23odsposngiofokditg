-- Vertical Frontier client: side-view movement, Terraria-like mining loop, pixel HUD and panels.
-- Server remains authoritative for mining, placement, crafting, combat, saves and mobility.
local Players=game:GetService("Players")
local ReplicatedStorage=game:GetService("ReplicatedStorage")
local UserInputService=game:GetService("UserInputService")
local RunService=game:GetService("RunService")
local GuiService=game:GetService("GuiService")
local Workspace=game:GetService("Workspace")

local player=Players.LocalPlayer
local camera=Workspace.CurrentCamera
local Config=require(ReplicatedStorage.Shared.Config)
local ItemCatalog=require(ReplicatedStorage.Shared.ItemCatalog)
local Manifest=require(ReplicatedStorage.Shared.AssetManifest)
local Uploaded=require(ReplicatedStorage.Shared.UploadedAssetIds)
local Remotes=ReplicatedStorage:WaitForChild("FrontierRemotes")
local Action=Remotes:WaitForChild("Action")
local State=Remotes:WaitForChild("State")
local Notify=Remotes:WaitForChild("Notify")
local AssetLibrary=ReplicatedStorage:WaitForChild("AssetLibrary")

local profile={Inventory={},Equipment={},BestDepth=0,BestHeight=0,Quest=nil}
local selectedSlot=1
local moveTargetX=nil
local freeCameraActive=false
local freeCameraFocus=nil
local freeCameraDistance=Config.Camera.Distance
local toggleFreeCamera=nil
local hotbar={"DirtBlock","WoodBlock","StoneBlock","SandBlock","Torch","IceBlock","MossBlock","AncientBlock"}
local panelName=nil
local lastFacing=1
local leftDown=false
local nextMine=0
local nextAttack=0
local currentNotice=nil
local humanoid=nil
local root=nil
local character=nil
local renderConnection=nil
local cameraCFrame=nil

local function validAssetId(value)
    return type(value)=="string" and value~="" and value~="0" and value~="rbxassetid://0"
end

local function lookupAsset(folderName,itemName)
    local categoryMap={
        UI="UI", ItemIcons="ItemIcons", ItemTextures="Items",
        Effects="Particles", Entities="Entities", BlockTextures="Blocks",
    }
    local category=categoryMap[folderName]
    local bucket=category and Uploaded.Textures and Uploaded.Textures[category]
    local uploaded=bucket and bucket[itemName]
    if validAssetId(uploaded) then return uploaded end
    local folder=AssetLibrary:FindFirstChild(folderName)
    local item=folder and folder:FindFirstChild(itemName)
    if item and item:IsA("StringValue") and validAssetId(item.Value) then return item.Value end
    if item and item:IsA("Decal") and validAssetId(item.Texture) then return item.Texture end
    return nil
end

local function uiImage(name)
    return lookupAsset("UI",name)
end

local function itemIcon(itemId)
    local textureName=Manifest.ItemIconByItem[itemId]
    if not textureName then return nil end
    return lookupAsset("ItemIcons",textureName) or lookupAsset("ItemTextures",textureName) or lookupAsset("BlockTextures",textureName)
end

local function create(class,parent,props)
    local obj=Instance.new(class)
    for key,value in pairs(props or {}) do obj[key]=value end
    if obj:IsA("ImageLabel") or obj:IsA("ImageButton") then
        pcall(function() obj.ResampleMode=Enum.ResamplerMode.Pixelated end)
    end
    obj.Parent=parent
    return obj
end

local function applyFaithfulBitmapText(label)
    if not label:IsA("TextLabel") and not label:IsA("TextButton") then return end
    -- Faithful's uploaded bitmap atlas is ASCII-only. Keep Roblox's normal font for
    -- Cyrillic/non-ASCII strings rather than replacing Russian characters with '?'.
    local textValue=tostring(label.Text or "")
    for i=1,#textValue do
        if string.byte(textValue,i)>126 then return end
    end
    local atlas=uiImage("font_ascii")
    if not atlas then return end -- keeps readable Roblox text until the atlas is uploaded.
    local overlay=label:FindFirstChild("FaithfulBitmapText")
    if overlay then overlay:Destroy() end
    overlay=create("Frame",label,{Name="FaithfulBitmapText",BackgroundTransparency=1,BorderSizePixel=0,
        Size=UDim2.fromScale(1,1),Position=UDim2.fromScale(0,0),ZIndex=label.ZIndex+1,Active=false})
    label.TextTransparency=1
    local function redraw()
        for _,child in ipairs(overlay:GetChildren()) do child:Destroy() end
        if not label.Parent then return end
        local fontSize=math.max(8,label.TextSize or 14)
        local glyphH=fontSize
        local glyphW=math.max(4,math.floor(fontSize*0.58))
        local gap=math.max(1,math.floor(fontSize*0.07))
        local available=math.max(glyphW,label.AbsoluteSize.X-4)
        local lines={{}}
        local lineWidths={0}
        local text=tostring(label.Text or "")
        for i=1,#text do
            local code=string.byte(text,i)
            if code==10 then
                table.insert(lines,{})
                table.insert(lineWidths,0)
            else
                if code<32 or code>126 then code=63 end
                local line=#lines
                local nextWidth=lineWidths[line]+(glyphW+gap)
                if nextWidth>available and #lines[line]>0 then
                    table.insert(lines,{})
                    table.insert(lineWidths,0)
                    line=#lines
                    nextWidth=glyphW+gap
                end
                table.insert(lines[line],code)
                lineWidths[line]=nextWidth
            end
        end
        local totalHeight=#lines*(glyphH+2)
        local startY=0
        if label.TextYAlignment==Enum.TextYAlignment.Center then
            startY=math.max(0,(label.AbsoluteSize.Y-totalHeight)*0.5)
        elseif label.TextYAlignment==Enum.TextYAlignment.Bottom then
            startY=math.max(0,label.AbsoluteSize.Y-totalHeight)
        end
        for lineIndex,line in ipairs(lines) do
            local width=lineWidths[lineIndex] or 0
            local startX=2
            if label.TextXAlignment==Enum.TextXAlignment.Center then
                startX=math.max(2,(label.AbsoluteSize.X-width+gap)*0.5)
            elseif label.TextXAlignment==Enum.TextXAlignment.Right then
                startX=math.max(2,label.AbsoluteSize.X-width-2)
            end
            for charIndex,code in ipairs(line) do
                local col=code%16
                local row=math.floor(code/16)
                local image=create("ImageLabel",overlay,{Name="Glyph_"..lineIndex.."_"..charIndex,
                    BackgroundTransparency=1,BorderSizePixel=0,Image=atlas,
                    ImageRectOffset=Vector2.new(col*16,row*16),ImageRectSize=Vector2.new(16,16),
                    ImageColor3=label.TextColor3,ScaleType=Enum.ScaleType.Stretch,
                    Size=UDim2.fromOffset(glyphW,glyphH),
                    Position=UDim2.fromOffset(startX+(charIndex-1)*(glyphW+gap),startY+(lineIndex-1)*(glyphH+2)),
                    ZIndex=overlay.ZIndex,Active=false})
            end
        end
    end
    label:GetPropertyChangedSignal("Text"):Connect(redraw)
    label:GetPropertyChangedSignal("TextSize"):Connect(redraw)
    label:GetPropertyChangedSignal("TextColor3"):Connect(redraw)
    label:GetPropertyChangedSignal("AbsoluteSize"):Connect(redraw)
    task.defer(redraw)
end

local function effectTexture(name)
    return lookupAsset("Effects",name)
end

local function particleAnimationFrames(textureName)
    local prefix=string.match(textureName,"^(.-)_%d+$")
    if not prefix then return {} end
    local bucket=Uploaded.Textures and Uploaded.Textures.Particles or {}
    local frames={}
    local escaped=string.gsub(prefix,"([^%w])","%%%1")
    for key,assetId in pairs(bucket) do
        local number=string.match(key,"^"..escaped.."_(%d+)$")
        if number and validAssetId(assetId) then
            table.insert(frames,{Index=tonumber(number),Texture=assetId})
        end
    end
    table.sort(frames,function(a,b) return a.Index<b.Index end)
    return frames
end

local function spawnParticleEffect(textureName,position,color,count)
    local texture=effectTexture(textureName)
    local emitterPart=create("Part",Workspace,{Name="FaithfulParticleAnchor",Anchored=true,CanCollide=false,
        CanTouch=false,CanQuery=false,Transparency=1,Size=Vector3.new(0.2,0.2,0.2),Position=position})
    local frames=particleAnimationFrames(textureName)
    if #frames>=2 then
        -- Numbered Faithful frames become a short billboard animation, and only Approved frames
        -- exist in UploadedAssetIds.lua. The world never references Reviewing/Rejected frames.
        local billboard=create("BillboardGui",emitterPart,{Name="AnimatedPixelFX",Adornee=emitterPart,
            AlwaysOnTop=false,LightInfluence=0,Size=UDim2.fromOffset(76,76),MaxDistance=260})
        local image=create("ImageLabel",billboard,{Name="Frame",BackgroundTransparency=1,BorderSizePixel=0,
            Size=UDim2.fromScale(1,1),Image=frames[1].Texture,ImageColor3=color or Color3.new(1,1,1),
            ScaleType=Enum.ScaleType.Fit})
        task.spawn(function()
            for _,frame in ipairs(frames) do
                if not image.Parent then break end
                image.Image=frame.Texture
                task.wait(0.045)
            end
            if emitterPart.Parent then emitterPart:Destroy() end
        end)
    elseif texture then
        local emitter=create("ParticleEmitter",emitterPart,{Texture=texture,Rate=0,
            Lifetime=NumberRange.new(0.22,0.58),Speed=NumberRange.new(3,8),
            SpreadAngle=Vector2.new(180,180),Rotation=NumberRange.new(0,360),RotSpeed=NumberRange.new(-120,120),
            LightEmission=0.25,Drag=4,Acceleration=Vector3.new(0,-18,0),
            Size=NumberSequence.new({NumberSequenceKeypoint.new(0,0.38),NumberSequenceKeypoint.new(0.7,0.24),NumberSequenceKeypoint.new(1,0)}),
            Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,0),NumberSequenceKeypoint.new(1,1)})})
        emitter:Emit(count or 8)
        task.delay(0.75,function() if emitterPart.Parent then emitterPart:Destroy() end end)
    else
        for i=1,(count or 5) do
            local bit=create("Part",Workspace,{Name="PixelSpark",Anchored=true,CanCollide=false,CanTouch=false,CanQuery=false,
                Size=Vector3.new(0.25,0.25,0.25),Material=Enum.Material.Neon,Color=color or Color3.fromRGB(255,215,128),
                Position=position+Vector3.new(math.random()-0.5,math.random()-0.5,0)})
            task.delay(0.12+math.random()*0.13,function() if bit.Parent then bit:Destroy() end end)
        end
        task.delay(0.25,function() if emitterPart.Parent then emitterPart:Destroy() end end)
    end
end

local function addStroke(target,color,thickness)
    create("UIStroke",target,{Color=color or Color3.fromRGB(28,27,24),Thickness=thickness or 2,ApplyStrokeMode=Enum.ApplyStrokeMode.Border})
end

local function makePanel(parent,name,size,position)
    local frame=create("Frame",parent,{Name=name,Size=size,Position=position,BackgroundColor3=Color3.fromRGB(34,35,38),BackgroundTransparency=0.07,BorderSizePixel=0,Visible=false})
    addStroke(frame,Color3.fromRGB(12,13,16),3)
    create("UIPadding",frame,{PaddingTop=UDim.new(0,10),PaddingBottom=UDim.new(0,10),PaddingLeft=UDim.new(0,12),PaddingRight=UDim.new(0,12)})
    return frame
end

local function textLabel(parent,text,size,position,fontSize,color)
    local label=create("TextLabel",parent,{BackgroundTransparency=1,Text=text,Size=size,Position=position,TextColor3=color or Color3.fromRGB(237,229,207),Font=Enum.Font.Arcade,TextSize=fontSize or 15,TextWrapped=true,TextXAlignment=Enum.TextXAlignment.Left,TextYAlignment=Enum.TextYAlignment.Center})
    applyFaithfulBitmapText(label)
    return label
end

local function textButton(parent,text,size,position,onClick)
    local button=create("TextButton",parent,{Text=text,Size=size,Position=position,BackgroundColor3=Color3.fromRGB(83,75,59),BorderSizePixel=0,TextColor3=Color3.fromRGB(251,241,213),Font=Enum.Font.Arcade,TextSize=13,AutoButtonColor=true})
    addStroke(button,Color3.fromRGB(20,21,23),2)
    applyFaithfulBitmapText(button)
    button.Activated:Connect(onClick)
    return button
end

local playerGui=player:WaitForChild("PlayerGui")
local oldGui=playerGui:FindFirstChild("VerticalFrontierHUD")
if oldGui then oldGui:Destroy() end
local gui=create("ScreenGui",playerGui,{Name="VerticalFrontierHUD",IgnoreGuiInset=true,ResetOnSpawn=false,DisplayOrder=40,ZIndexBehavior=Enum.ZIndexBehavior.Sibling})
local uiRoot=create("Frame",gui,{Name="ResponsiveRoot",Size=UDim2.fromScale(1,1),BackgroundTransparency=1,BorderSizePixel=0})
local uiCanvas=create("Frame",uiRoot,{Name="ScaledCanvas",Size=UDim2.fromScale(1,1),AnchorPoint=Vector2.new(0.5,0.5),Position=UDim2.fromScale(0.5,0.5),BackgroundTransparency=1,BorderSizePixel=0})
local guiScale=create("UIScale",uiCanvas,{Name="ResponsiveScale",Scale=1})
local function updateGuiScale()
    camera=Workspace.CurrentCamera
    local viewport=camera and camera.ViewportSize or Vector2.new(1600,900)
    local scale=math.min(viewport.X/1440,viewport.Y/810)
    guiScale.Scale=math.clamp(scale,0.42,1.12)
end
if camera then camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateGuiScale) end
Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
    camera=Workspace.CurrentCamera
    if camera then camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateGuiScale) end
    updateGuiScale()
end)
updateGuiScale()

-- Faithful's widgets atlas is cropped into real Minecraft-style pixel slots when imported.
local stats=create("Frame",uiCanvas,{Name="Stats",Size=UDim2.fromOffset(330,93),Position=UDim2.fromOffset(14,14),BackgroundColor3=Color3.fromRGB(25,27,30),BackgroundTransparency=0.12,BorderSizePixel=0})
addStroke(stats,Color3.fromRGB(8,9,10),3)
local statsBg=uiImage("inventory")
if statsBg then
    local img=create("ImageLabel",stats,{Name="PixelFrame",BackgroundTransparency=1,Image=statsBg,ImageRectOffset=Vector2.new(350,334),ImageRectSize=Vector2.new(64,64),ScaleType=Enum.ScaleType.Stretch,Size=UDim2.fromScale(1,1),ZIndex=0})
end
local statsText=textLabel(stats,"DEPTH 0  |  HEIGHT 0\nBEST D 0  |  BEST H 0\nHP 120",UDim2.new(1,-16,1,-10),UDim2.fromOffset(8,5),14,Color3.fromRGB(244,235,211))
statsText.ZIndex=2

local questPanel=create("Frame",uiCanvas,{Name="QuestTracker",Size=UDim2.fromOffset(350,144),Position=UDim2.new(1,-364,0,14),BackgroundColor3=Color3.fromRGB(29,31,34),BackgroundTransparency=0.1,BorderSizePixel=0})
addStroke(questPanel,Color3.fromRGB(8,9,10),3)
local questTitle=textLabel(questPanel,"FRONTIER JOURNAL",UDim2.new(1,-16,0,22),UDim2.fromOffset(8,4),13,Color3.fromRGB(255,215,143))
local questDeep=textLabel(questPanel,"DOWN: Copper in the Roots",UDim2.new(1,-16,0,42),UDim2.fromOffset(8,30),12)
local questHigh=textLabel(questPanel,"UP: Up the Boughs",UDim2.new(1,-16,0,42),UDim2.fromOffset(8,77),12)

local hotbarFrame=create("Frame",uiCanvas,{Name="Hotbar",Size=UDim2.fromOffset(8*44+7*4,50),AnchorPoint=Vector2.new(0.5,1),Position=UDim2.new(0.5,0,1,-14),BackgroundTransparency=1})
local hotbarSlots={}
local widgetsImage=uiImage("widgets")
local function refreshHotbar()
    for index,itemId in ipairs(hotbar) do
        local slot=hotbarSlots[index]
        if slot then
            slot.Item.Text=ItemCatalog.Items[itemId] and ItemCatalog.Items[itemId].Name or itemId
            slot.Count.Text=tostring(profile.Inventory[itemId] or 0)
            local image=itemIcon(itemId)
            slot.Icon.Image=image or ""
            slot.Icon.Visible=image~=nil
            slot.Item.Visible=image==nil
            slot.Frame.BackgroundColor3=index==selectedSlot and Color3.fromRGB(111,95,64) or Color3.fromRGB(37,38,39)
            if widgetsImage then
                slot.Frame.Image=widgetsImage
                slot.Frame.ImageRectOffset=Vector2.new((index-1)*40,0)
                slot.Frame.ImageRectSize=Vector2.new(40,40)
                slot.Frame.ScaleType=Enum.ScaleType.Stretch
            end
        end
    end
end
for index=1,8 do
    local frame=create("ImageButton",hotbarFrame,{Name="Slot"..index,Size=UDim2.fromOffset(44,48),Position=UDim2.fromOffset((index-1)*48,0),BackgroundColor3=Color3.fromRGB(37,38,39),BorderSizePixel=0,AutoButtonColor=false,Image=""})
    if widgetsImage then
        frame.Image=widgetsImage
        frame.ImageRectOffset=Vector2.new((index-1)*40,0)
        frame.ImageRectSize=Vector2.new(40,40)
        frame.ScaleType=Enum.ScaleType.Stretch
    end
    addStroke(frame,index==selectedSlot and Color3.fromRGB(255,212,116) or Color3.fromRGB(13,14,15),2)
    local icon=create("ImageLabel",frame,{Name="Icon",BackgroundTransparency=1,Size=UDim2.fromOffset(28,28),Position=UDim2.fromOffset(8,4),ScaleType=Enum.ScaleType.Fit,Image="",Visible=false})
    local name=create("TextLabel",frame,{Name="Item",BackgroundTransparency=1,Size=UDim2.new(1,-3,1,-3),Position=UDim2.fromOffset(2,1),Text="",TextColor3=Color3.fromRGB(245,231,201),TextWrapped=true,TextScaled=false,TextSize=9,Font=Enum.Font.Arcade})
    local count=create("TextLabel",frame,{Name="Count",BackgroundTransparency=1,Size=UDim2.fromOffset(25,15),Position=UDim2.new(1,-27,1,-16),Text="0",TextColor3=Color3.new(1,1,1),TextStrokeTransparency=0.2,TextSize=12,Font=Enum.Font.Arcade,TextXAlignment=Enum.TextXAlignment.Right})
    applyFaithfulBitmapText(name)
    applyFaithfulBitmapText(count)
    frame.Activated:Connect(function() selectedSlot=index; refreshHotbar() end)
    hotbarSlots[index]={Frame=frame,Icon=icon,Item=name,Count=count}
end

local togglePanel
local menuButtons=create("Frame",uiCanvas,{Name="MenuButtons",Size=UDim2.fromOffset(132,174),AnchorPoint=Vector2.new(1,1),Position=UDim2.new(1,-16,1,-78),BackgroundTransparency=1})
local invButton=textButton(menuButtons,"[I] BAG",UDim2.fromOffset(132,34),UDim2.fromOffset(0,0),function() togglePanel("Inventory") end)
local craftButton=textButton(menuButtons,"[C] CRAFT",UDim2.fromOffset(132,34),UDim2.fromOffset(0,43),function() togglePanel("Craft") end)
local journalButton=textButton(menuButtons,"[J] JOURNAL",UDim2.fromOffset(132,34),UDim2.fromOffset(0,86),function() togglePanel("Journal") end)
local freeCamButton=textButton(menuButtons,"[V] FREE CAM",UDim2.fromOffset(132,34),UDim2.fromOffset(0,129),function() if toggleFreeCamera then toggleFreeCamera() end end)

local panel=makePanel(uiCanvas,"Panel",UDim2.fromOffset(560,400),UDim2.new(0.5,-280,0.5,-200))
local panelHeader=textLabel(panel,"INVENTORY",UDim2.new(1,-58,0,30),UDim2.fromOffset(2,0),18,Color3.fromRGB(255,218,148))
local closeButton=textButton(panel,"X",UDim2.fromOffset(38,30),UDim2.new(1,-42,0,0),function() togglePanel(nil) end)
local panelContent=create("ScrollingFrame",panel,{Name="Content",Size=UDim2.new(1,-10,1,-50),Position=UDim2.fromOffset(4,42),BackgroundTransparency=1,BorderSizePixel=0,CanvasSize=UDim2.fromOffset(0,0),ScrollBarThickness=8})
local panelList=create("UIListLayout",panelContent,{Padding=UDim.new(0,5),SortOrder=Enum.SortOrder.LayoutOrder})
panelList:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function() panelContent.CanvasSize=UDim2.fromOffset(0,panelList.AbsoluteContentSize.Y+10) end)

local notice=textLabel(uiCanvas,"",UDim2.fromOffset(480,42),UDim2.new(0.5,-240,0.14,0),16,Color3.fromRGB(255,228,165))
notice.BackgroundColor3=Color3.fromRGB(26,27,29)
notice.BackgroundTransparency=0.1
notice.Visible=false
addStroke(notice,Color3.fromRGB(12,13,15),2)

local function clearPanelRows()
    for _,child in ipairs(panelContent:GetChildren()) do
        if child:IsA("Frame") or child:IsA("TextLabel") or child:IsA("TextButton") then child:Destroy() end
    end
end

local function recipeCosts(recipe)
    local parts={}
    for id,count in pairs(recipe.Requires or {}) do
        local item=ItemCatalog.Items[id]
        table.insert(parts,(item and item.Name or id).." x"..tostring(count))
    end
    table.sort(parts)
    return table.concat(parts,"  |  ")
end

local function assignBlockToSelectedSlot(itemId)
    local def=ItemCatalog.Items[itemId]
    if not def or def.Type~="Block" then return false end
    hotbar[selectedSlot]=itemId
    refreshHotbar()
    notice.Text="Selected "..(def.Name or itemId).." for slot "..tostring(selectedSlot)
    notice.Visible=true
    currentNotice=os.clock()+2.4
    return true
end

local function equipmentSlotForType(itemType)
    return ({Pickaxe="Pickaxe",Weapon="Weapon",Armor="Armor",Grapple="Grapple",Glider="Glider",Boots="Boots"})[itemType]
end

local function rebuildInventory()
    clearPanelRows()
    local entries={}
    for itemId,count in pairs(profile.Inventory or {}) do
        if count>0 then table.insert(entries,{Id=itemId,Count=count}) end
    end
    table.sort(entries,function(a,b)
        local aa=ItemCatalog.Items[a.Id]; local bb=ItemCatalog.Items[b.Id]
        return (aa and aa.Name or a.Id)<(bb and bb.Name or b.Id)
    end)
    for index,entry in ipairs(entries) do
        local currentItemId=entry.Id
        local currentCount=entry.Count
        local def=ItemCatalog.Items[currentItemId]
        local row=create("Frame",panelContent,{Size=UDim2.new(1,-10,0,42),BackgroundColor3=Color3.fromRGB(49,50,51),BorderSizePixel=0,LayoutOrder=index})
        local iconId=itemIcon(currentItemId)
        if iconId then create("ImageLabel",row,{Image=iconId,BackgroundTransparency=1,Size=UDim2.fromOffset(32,32),Position=UDim2.fromOffset(5,5),ScaleType=Enum.ScaleType.Fit}) end
        local offset=iconId and 44 or 8
        textLabel(row,(def and def.Name or currentItemId).."  x"..currentCount,UDim2.new(1,-150,1,0),UDim2.fromOffset(offset,0),13)
        if def and equipmentSlotForType(def.Type) then
            local slotName=equipmentSlotForType(def.Type)
            local equipped=(profile.Equipment or {})[slotName]==currentItemId
            local actionButton=textButton(row,equipped and "EQUIPPED" or "EQUIP",UDim2.fromOffset(98,30),UDim2.new(1,-106,0.5,-15),function()
                Action:FireServer("Equip",currentItemId)
            end)
            if equipped then actionButton.Active=false; actionButton.AutoButtonColor=false; actionButton.BackgroundColor3=Color3.fromRGB(69,95,61) end
        elseif def and def.Type=="Block" then
            textButton(row,"SELECT",UDim2.fromOffset(98,30),UDim2.new(1,-106,0.5,-15),function()
                assignBlockToSelectedSlot(currentItemId)
            end)
        elseif def and def.Type=="Consumable" then
            textButton(row,"USE",UDim2.fromOffset(98,30),UDim2.new(1,-106,0.5,-15),function() Action:FireServer("UseItem",currentItemId) end)
        end
    end
    if #entries==0 then textLabel(panelContent,"No items yet. Mine blocks to begin.",UDim2.new(1,-10,0,30),UDim2.new(),14) end
end

local function rebuildCrafting()
    clearPanelRows()
    local recipes={}
    for itemId,recipe in pairs(ItemCatalog.Recipes) do table.insert(recipes,{Id=itemId,Recipe=recipe}) end
    table.sort(recipes,function(a,b)
        return (ItemCatalog.Items[a.Id].Name or a.Id)<(ItemCatalog.Items[b.Id].Name or b.Id)
    end)
    for index,entry in ipairs(recipes) do
        local currentRecipeId=entry.Id
        local currentRecipe=entry.Recipe
        local item=ItemCatalog.Items[currentRecipeId]
        local row=create("Frame",panelContent,{Size=UDim2.new(1,-10,0,62),BackgroundColor3=Color3.fromRGB(49,50,51),BorderSizePixel=0,LayoutOrder=index})
        local iconId=itemIcon(currentRecipeId)
        if iconId then create("ImageLabel",row,{Image=iconId,BackgroundTransparency=1,Size=UDim2.fromOffset(38,38),Position=UDim2.fromOffset(5,12),ScaleType=Enum.ScaleType.Fit}) end
        local x=iconId and 50 or 8
        textLabel(row,(item and item.Name or currentRecipeId).."  |  "..currentRecipe.NeedsStation,UDim2.new(1,-145,0,26),UDim2.fromOffset(x,2),13)
        textLabel(row,recipeCosts(currentRecipe),UDim2.new(1,-150,0,28),UDim2.fromOffset(x,29),10,Color3.fromRGB(198,199,192))
        textButton(row,"CRAFT",UDim2.fromOffset(96,34),UDim2.new(1,-104,0.5,-17),function() Action:FireServer("Craft",currentRecipeId) end)
    end
end

local function rebuildJournal()
    clearPanelRows()
    local quest=profile.Quest or {}
    local deep=quest.Deep or {Title="Copper in the Roots",Objective="Mine Copper Ore",Progress=0,Amount=8}
    local high=quest.High or {Title="Up the Boughs",Objective="Reach the canopy",Progress=0,Amount=1}
    local function addQuest(order,track,title,objective,progress,amount)
        local row=create("Frame",panelContent,{Size=UDim2.new(1,-10,0,86),BackgroundColor3=Color3.fromRGB(49,50,51),BorderSizePixel=0,LayoutOrder=order})
        textLabel(row,track.." — "..title,UDim2.new(1,-12,0,28),UDim2.fromOffset(7,3),14,Color3.fromRGB(255,218,148))
        textLabel(row,objective,UDim2.new(1,-12,0,28),UDim2.fromOffset(7,31),11)
        local denom=math.max(1,amount or 1)
        textLabel(row,tostring(progress or 0).." / "..tostring(amount or 1),UDim2.new(1,-12,0,22),UDim2.fromOffset(7,59),11,Color3.fromRGB(189,211,169))
    end
    addQuest(1,"DOWN",deep.Title or "Frontier Completed",deep.Objective or "",deep.Progress,deep.Amount)
    addQuest(2,"UP",high.Title or "Frontier Completed",high.Objective or "",high.Progress,high.Amount)
end

togglePanel=function(name)
    if panelName==name then name=nil end
    panelName=name
    panel.Visible=name~=nil
    if not name then return end
    panelHeader.Text=string.upper(name)
    if name=="Inventory" then rebuildInventory()
    elseif name=="Craft" then rebuildCrafting()
    elseif name=="Journal" then rebuildJournal() end
end

local function showNotice(message,kind)
    notice.Text=tostring(message)
    notice.TextColor3=(kind=="Warning" and Color3.fromRGB(255,169,116)) or (kind=="Success" and Color3.fromRGB(188,241,154)) or Color3.fromRGB(255,228,165)
    notice.Visible=true
    currentNotice=os.clock()+3.2
end

State.OnClientEvent:Connect(function(data)
    if type(data)~="table" then return end
    if data.Type=="Profile" then
        profile.Inventory=data.Inventory or {}
        profile.Equipment=data.Equipment or {}
        profile.BestDepth=data.BestDepth or 0
        profile.BestHeight=data.BestHeight or 0
        profile.Quest=data.Quest
        refreshHotbar()
        if panelName=="Inventory" then rebuildInventory()
        elseif panelName=="Craft" then rebuildCrafting()
        elseif panelName=="Journal" then rebuildJournal() end
    elseif data.Type=="BlockDamage" then
        local position=Vector3.new(data.X*Config.TileSize,data.Y*Config.TileSize,Config.PlayerZ-1)
        spawnParticleEffect("spark_0",position,Color3.fromRGB(255,218,128),4)
    elseif data.Type=="BlockMined" then
        local position=Vector3.new(data.X*Config.TileSize,data.Y*Config.TileSize,Config.PlayerZ-1)
        spawnParticleEffect("explosion_0",position,Color3.fromRGB(210,190,154),9)
    elseif data.Type=="EnemyHit" then
        spawnParticleEffect("critical_hit",data.Position or Vector3.zero,Color3.fromRGB(255,220,170),7)
    elseif data.Type=="EnemyDefeated" then
        spawnParticleEffect("big_smoke_0",data.Position or Vector3.zero,Color3.fromRGB(198,199,179),12)
    end
end)

Notify.OnClientEvent:Connect(function(data)
    if type(data)=="table" then showNotice(data.Message or "",data.Kind) end
end)

local function getCharacter()
    character=player.Character
    humanoid=character and character:FindFirstChildOfClass("Humanoid")
    root=character and character:FindFirstChild("HumanoidRootPart")
    return character and humanoid and root
end

local function setupCharacter(char)
    character=char
    humanoid=char:WaitForChild("Humanoid")
    root=char:WaitForChild("HumanoidRootPart")
    humanoid.AutoRotate=false
    humanoid.WalkSpeed=Config.Movement.WalkSpeed
    humanoid.UseJumpPower=true
    humanoid.JumpPower=Config.Movement.JumpPower
    -- Disable Roblox's default 3D WASD controller; the side-view controller below owns X/Y only.
    task.spawn(function()
        local playerScripts=player:WaitForChild("PlayerScripts")
        local module=playerScripts:FindFirstChild("PlayerModule") or playerScripts:WaitForChild("PlayerModule",8)
        if module then
            local ok,controls=pcall(function() return require(module):GetControls() end)
            if ok and controls then pcall(function() controls:Disable() end) end
        end
    end)
    camera=Workspace.CurrentCamera
    camera.CameraType=Enum.CameraType.Scriptable
    camera.FieldOfView=Config.Camera.FieldOfView
    cameraCFrame=nil
    if freeCameraActive then freeCameraFocus=root.Position end
end
player.CharacterAdded:Connect(setupCharacter)
if player.Character then setupCharacter(player.Character) end

toggleFreeCamera=function()
    freeCameraActive=not freeCameraActive
    if freeCameraActive then
        freeCameraFocus=root and root.Position or Vector3.new(Config.World.SpawnX*Config.TileSize,Config.World.SurfaceBase*Config.TileSize,Config.PlayerZ)
        freeCameraDistance=Config.Camera.Distance
        camera=Workspace.CurrentCamera
        if camera then camera.CameraType=Enum.CameraType.Scriptable end
        freeCamButton.Text="[V] EXIT FREE CAM"
        showNotice("Free camera enabled — WASD pan, Q/E depth, wheel zoom.","Info")
    else
        camera=Workspace.CurrentCamera
        if camera then
            camera.CameraType=Enum.CameraType.Scriptable
            camera.FieldOfView=Config.Camera.FieldOfView
        end
        freeCameraFocus=nil
        moveTargetX=nil
        freeCamButton.Text="[V] FREE CAM"
        showNotice("Free camera disabled.","Info")
    end
end

local rayParams=RaycastParams.new()
rayParams.FilterType=Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater=false

local function mouseRaycast()
    camera=Workspace.CurrentCamera
    if not camera then return nil end
    local mousePos=UserInputService:GetMouseLocation()
    local ray=camera:ScreenPointToRay(mousePos.X,mousePos.Y)
    local excluded={}
    for _,other in ipairs(Players:GetPlayers()) do if other.Character then table.insert(excluded,other.Character) end end
    rayParams.FilterDescendantsInstances=excluded
    return Workspace:Raycast(ray.Origin,ray.Direction*320,rayParams)
end

local function cursorWorldOnPlayerPlane()
    camera=Workspace.CurrentCamera
    if not camera then return nil end
    local mousePos=UserInputService:GetMouseLocation()
    local ray=camera:ScreenPointToRay(mousePos.X,mousePos.Y)
    local dz=ray.Direction.Z
    if math.abs(dz)<0.0001 then return nil end
    local t=(Config.PlayerZ-ray.Origin.Z)/dz
    if t<0 then return nil end
    return ray.Origin+ray.Direction*t
end

local function guiUnderMouse()
    local pos=UserInputService:GetMouseLocation()
    for _,obj in ipairs(GuiService:GetGuiObjectsAtPosition(pos.X,pos.Y)) do
        if obj:IsDescendantOf(gui) and obj.Visible then return true end
    end
    return false
end

local function findAttribute(instance,name)
    local current=instance
    while current and current~=Workspace do
        local value=current:GetAttribute(name)
        if value~=nil then return value end
        current=current.Parent
    end
    return nil
end

local function performMining()
    if guiUnderMouse() then return end
    local hit=mouseRaycast()
    if not hit then
        local cursorWorld=cursorWorldOnPlayerPlane()
        if cursorWorld then moveTargetX=math.clamp(cursorWorld.X,0,(Config.World.Width-1)*Config.TileSize) end
        return
    end
    local enemyId=findAttribute(hit.Instance,"EnemyId")
    if enemyId then
        if os.clock()>=nextAttack then
            nextAttack=os.clock()+Config.Combat.Cooldown
            Action:FireServer("Attack",enemyId)
        end
        return
    end
    local x=findAttribute(hit.Instance,"GridX")
    local y=findAttribute(hit.Instance,"GridY")
    if x==nil or y==nil then
        local cursorWorld=cursorWorldOnPlayerPlane()
        if cursorWorld then moveTargetX=math.clamp(cursorWorld.X,0,(Config.World.Width-1)*Config.TileSize) end
        return
    end
    moveTargetX=nil
    if x~=nil and y~=nil and os.clock()>=nextMine then
        nextMine=os.clock()+Config.Mining.RepeatDelay
        Action:FireServer("Mine",x,y)
    end
end

local function performPlace()
    if guiUnderMouse() then return end
    local hit=mouseRaycast()
    if not hit then return end
    local x=findAttribute(hit.Instance,"GridX")
    local y=findAttribute(hit.Instance,"GridY")
    if x==nil or y==nil then return end
    local center=Vector3.new(x*Config.TileSize,y*Config.TileSize,Config.PlayerZ)
    local dx=hit.Position.X-center.X
    local dy=hit.Position.Y-center.Y
    if math.abs(dx)<0.15 and math.abs(dy)<0.15 and root then
        dx=root.Position.X-center.X
        dy=root.Position.Y-center.Y
    end
    local tx,ty
    if math.abs(dx)>=math.abs(dy) then tx=x+(dx>=0 and 1 or -1); ty=y
    else tx=x; ty=y+(dy>=0 and 1 or -1) end
    local itemId=hotbar[selectedSlot]
    if itemId and (profile.Inventory[itemId] or 0)>0 then Action:FireServer("Place",tx,ty,itemId) end
end

local function doGrapple()
    if guiUnderMouse() then return end
    local hit=mouseRaycast()
    if hit then Action:FireServer("Grapple",Vector3.new(hit.Position.X,hit.Position.Y,Config.PlayerZ)) end
end

local function setSelected(index)
    if index>=1 and index<=#hotbar then selectedSlot=index; refreshHotbar() end
end

UserInputService.InputBegan:Connect(function(input,processed)
    if processed then return end
    if input.UserInputType==Enum.UserInputType.MouseButton1 then leftDown=true; performMining(); return end
    if input.UserInputType==Enum.UserInputType.MouseButton2 then if not freeCameraActive then performPlace() end; return end
    if input.KeyCode==Enum.KeyCode.V then if toggleFreeCamera then toggleFreeCamera() end; return end
    if freeCameraActive then return end
    if input.KeyCode==Enum.KeyCode.Space then
        if humanoid then humanoid.Jump=true end
    elseif input.KeyCode==Enum.KeyCode.E then doGrapple()
    elseif input.KeyCode==Enum.KeyCode.Q then Action:FireServer("Glide")
    elseif input.KeyCode==Enum.KeyCode.LeftShift then Action:FireServer("Dash",lastFacing)
    elseif input.KeyCode==Enum.KeyCode.I then togglePanel("Inventory")
    elseif input.KeyCode==Enum.KeyCode.C then togglePanel("Craft")
    elseif input.KeyCode==Enum.KeyCode.J then togglePanel("Journal")
    elseif input.KeyCode==Enum.KeyCode.One then setSelected(1)
    elseif input.KeyCode==Enum.KeyCode.Two then setSelected(2)
    elseif input.KeyCode==Enum.KeyCode.Three then setSelected(3)
    elseif input.KeyCode==Enum.KeyCode.Four then setSelected(4)
    elseif input.KeyCode==Enum.KeyCode.Five then setSelected(5)
    elseif input.KeyCode==Enum.KeyCode.Six then setSelected(6)
    elseif input.KeyCode==Enum.KeyCode.Seven then setSelected(7)
    elseif input.KeyCode==Enum.KeyCode.Eight then setSelected(8) end
end)
UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType==Enum.UserInputType.MouseButton1 then leftDown=false end
end)

UserInputService.InputChanged:Connect(function(input,processed)
    if freeCameraActive and input.UserInputType==Enum.UserInputType.MouseWheel then
        freeCameraDistance=math.clamp(freeCameraDistance-input.Position.Z*Config.TileSize*2,Config.TileSize*5,Config.TileSize*36)
    end
end)

local appliedFacing=0
local function updateHud()
    if not root or not root.Parent then return end
    local tileY=math.floor(root.Position.Y/Config.TileSize+0.5)
    local tileX=math.clamp(math.floor(root.Position.X/Config.TileSize+0.5),0,Config.World.Width-1)
    local world=Workspace:FindFirstChild("GeneratedWorld")
    local bestDepth=player:GetAttribute("BestDepth") or profile.BestDepth or 0
    local bestHeight=player:GetAttribute("BestHeight") or profile.BestHeight or 0
    local depth=player:GetAttribute("CurrentDepth") or math.max(0,Config.World.SurfaceBase-tileY)
    local height=player:GetAttribute("CurrentHeight") or math.max(0,tileY-Config.World.SurfaceBase)
    local health=humanoid and humanoid.Health or 0
    local maxHealth=humanoid and humanoid.MaxHealth or 120
    statsText.Text=string.format("DEPTH %d  |  HEIGHT %d\nBEST D %d  |  BEST H %d\nHP %d / %d  |  X %d",depth,height,bestDepth,bestHeight,math.floor(health),math.floor(maxHealth),tileX)
    local q=profile.Quest or {}
    local d=q.Deep or {Title="Copper in the Roots",Progress=0,Amount=8}
    local h=q.High or {Title="Up the Boughs",Progress=0,Amount=1}
    questDeep.Text="DOWN: "..tostring(d.Title).."  "..tostring(d.Progress or 0).."/"..tostring(d.Amount or 1)
    questHigh.Text="UP: "..tostring(h.Title).."  "..tostring(h.Progress or 0).."/"..tostring(h.Amount or 1)
    if currentNotice and os.clock()>currentNotice then notice.Visible=false; currentNotice=nil end
end

local function renderStep(dt)
    if freeCameraActive then
        camera=Workspace.CurrentCamera
        if camera and freeCameraFocus then
            if humanoid then humanoid:Move(Vector3.zero,false) end
            local moveX=0
            local moveY=0
            local moveZ=0
            if UserInputService:IsKeyDown(Enum.KeyCode.A) or UserInputService:IsKeyDown(Enum.KeyCode.Left) then moveX-=1 end
            if UserInputService:IsKeyDown(Enum.KeyCode.D) or UserInputService:IsKeyDown(Enum.KeyCode.Right) then moveX+=1 end
            if UserInputService:IsKeyDown(Enum.KeyCode.W) or UserInputService:IsKeyDown(Enum.KeyCode.Up) then moveY+=1 end
            if UserInputService:IsKeyDown(Enum.KeyCode.S) or UserInputService:IsKeyDown(Enum.KeyCode.Down) then moveY-=1 end
            if UserInputService:IsKeyDown(Enum.KeyCode.Q) then moveZ-=1 end
            if UserInputService:IsKeyDown(Enum.KeyCode.E) then moveZ+=1 end
            local speed=Config.TileSize*10*(UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) and 2.5 or 1)
            freeCameraFocus+=Vector3.new(moveX,moveY,moveZ)*speed*dt
            freeCameraFocus=Vector3.new(math.clamp(freeCameraFocus.X,0,Config.World.Width*Config.TileSize),math.clamp(freeCameraFocus.Y,-Config.TileSize*2,Config.World.Height*Config.TileSize),freeCameraFocus.Z)
            local target=freeCameraFocus
            local cameraPosition=target+Vector3.new(Config.Camera.SideOffset,Config.Camera.HeightOffset,freeCameraDistance)
            camera.CFrame=CFrame.lookAt(cameraPosition,target,Vector3.yAxis)
            camera.FieldOfView=Config.Camera.FieldOfView
        end
        updateHud()
        return
    end

    if getCharacter() then
        local axis=0
        if UserInputService:IsKeyDown(Enum.KeyCode.A) or UserInputService:IsKeyDown(Enum.KeyCode.Left) then axis-=1 end
        if UserInputService:IsKeyDown(Enum.KeyCode.D) or UserInputService:IsKeyDown(Enum.KeyCode.Right) then axis+=1 end
        local cursorWorld=cursorWorldOnPlayerPlane()
        -- The avatar always faces the cursor; clicking empty space also sets a horizontal follow target.
        if cursorWorld and math.abs(cursorWorld.X-root.Position.X)>Config.TileSize*0.12 then
            lastFacing=cursorWorld.X>root.Position.X and 1 or -1
        end
        local manualAxis=axis
        if manualAxis~=0 then moveTargetX=nil end
        if axis==0 and moveTargetX then
            local delta=moveTargetX-root.Position.X
            if math.abs(delta)<=Config.TileSize*0.22 then
                moveTargetX=nil
            else
                axis=delta>0 and 1 or -1
            end
        end
        if not cursorWorld and axis~=0 then lastFacing=axis>0 and 1 or -1 end
        humanoid:Move(Vector3.new(axis,0,0),false)
        local velocity=root.AssemblyLinearVelocity
        root.AssemblyLinearVelocity=Vector3.new(velocity.X,velocity.Y,0)
        if appliedFacing~=lastFacing or math.abs(root.Position.Z-Config.PlayerZ)>Config.Movement.PlaneTolerance then
            local position=Vector3.new(root.Position.X,root.Position.Y,Config.PlayerZ)
            root.CFrame=CFrame.lookAt(position,position+Vector3.new(lastFacing,0,0),Vector3.yAxis)
            appliedFacing=lastFacing
        end
        local target=Vector3.new(root.Position.X,root.Position.Y+Config.TileSize*1.1,Config.PlayerZ)
        local cameraPosition=target+Vector3.new(Config.Camera.SideOffset,Config.Camera.HeightOffset,Config.Camera.Distance)
        local desired=CFrame.lookAt(cameraPosition,target,Vector3.yAxis)
        local alpha=1-math.exp(-Config.Camera.Smoothness*dt)
        cameraCFrame=cameraCFrame and cameraCFrame:Lerp(desired,alpha) or desired
        camera.CFrame=cameraCFrame
        camera.FieldOfView=Config.Camera.FieldOfView
        if leftDown and os.clock()>=nextMine then performMining() end
    end
    updateHud()
end
if renderConnection then renderConnection:Disconnect() end
renderConnection=RunService.RenderStepped:Connect(renderStep)

refreshHotbar()
Action:FireServer("RequestState")
