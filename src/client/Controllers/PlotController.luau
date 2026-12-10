--!strict
-- Controlador de parcela del jugador local (plantado libre v2):
-- - Marcador local (disco plano en CurrentCamera) verde/rojo sobre la base de su parcela.
-- - Raycast para plantar (base de la parcela propia) y cosechar (anclas Plant_*).
-- - Boton "Cosechar todo" (0.12s entre disparos) y aviso flotante de tiempo restante.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CropConfig = require(Shared:WaitForChild("CropConfig"))
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local SeedBarController = require(script.Parent:WaitForChild("SeedBarController"))

local localPlayer = Players.LocalPlayer

local GUI_NAME = "PlotGui"
local PLANT_PREFIX = "Plant_"
local MAX_RAY_DISTANCE = 500
local TAP_MAX_DISTANCE_PX = 10
local TAP_MAX_DURATION_SEC = 0.35
local HARVEST_ALL_INTERVAL_SEC = 0.12
local NOTICE_DURATION_SEC = 1.8
local HARVEST_DEBOUNCE_SEC = 1.0
local MARKER_HEIGHT = 0.15

local COLOR_MARKER_VALID = Color3.fromRGB(76, 217, 100)
local COLOR_MARKER_INVALID = Color3.fromRGB(235, 78, 78)
local COLOR_BUTTON_BG = Color3.fromRGB(58, 132, 82)
local COLOR_BUTTON_IDLE_BG = Color3.fromRGB(34, 58, 44)
local COLOR_NOTICE_BG = Color3.fromRGB(24, 42, 32)

type PlantConfig = {
	MinDistance: number,
	MaxPerPlot: number,
	EdgeMargin: number,
}

type TrackedInput = {
	StartPos: Vector2,
	StartTime: number,
}

local PlotController = {}

local activePlot: Model? = nil
local activeObjects: Folder? = nil
local plantAnchors: { BasePart } = {}
local plotConnections: { RBXScriptConnection } = {}
local activeInputs: { [InputObject]: TrackedInput } = {}
local pendingHarvests: { [number]: number } = {}

local placementMarker: Part? = nil
local harvestAllButton: TextButton? = nil
local noticeLabel: TextLabel? = nil
local noticeToken = 0
local isHarvestingAll = false
local started = false

local baseRaycastParams = RaycastParams.new()
baseRaycastParams.FilterType = Enum.RaycastFilterType.Include
baseRaycastParams.IgnoreWater = true

local harvestRaycastParams = RaycastParams.new()
harvestRaycastParams.FilterType = Enum.RaycastFilterType.Include
harvestRaycastParams.IgnoreWater = true

-- Ganchos de feedback visual/sonoro (para conectar sonido y efectos en futuras issues).
local function onPlantPlaced(_cropId: string, _x: number, _z: number) end

local function onPlantHarvested(_plantId: number, _cropId: string) end

local function onPlantNotReady(_plantId: number, _cropId: string, _remainingSeconds: number) end

local function onPlacementInvalid(_cropId: string, _x: number, _z: number) end

local function getPlantConfig(): PlantConfig
	local plants = (GameConfig :: any).Plants
	if type(plants) == "table" then
		return {
			MinDistance = if type(plants.MinDistance) == "number" then plants.MinDistance else 2.5,
			MaxPerPlot = if type(plants.MaxPerPlot) == "number" then plants.MaxPerPlot else 60,
			EdgeMargin = if type(plants.EdgeMargin) == "number" then plants.EdgeMargin else 2,
		}
	end
	return {
		MinDistance = 2.5,
		MaxPerPlot = 60,
		EdgeMargin = 2,
	}
end

local function isPlantAnchor(instance: Instance): boolean
	return instance:IsA("BasePart") and string.sub(instance.Name, 1, #PLANT_PREFIX) == PLANT_PREFIX
end

local function toViewportPoint(inputPos: Vector3): Vector2
	local topLeftInset = GuiService:GetGuiInset()
	return Vector2.new(inputPos.X + topLeftInset.X, inputPos.Y + topLeftInset.Y)
end

local function formatRemainingTime(seconds: number): string
	local rounded = math.max(1, math.ceil(seconds))
	if rounded >= 60 then
		local mins = math.floor(rounded / 60)
		local secs = rounded % 60
		return string.format("%dm %ds", mins, secs)
	end
	return tostring(rounded) .. "s"
end

local function showNotice(text: string)
	if not noticeLabel then
		return
	end
	noticeToken += 1
	local currentToken = noticeToken
	noticeLabel.Text = text
	noticeLabel.Visible = true

	task.delay(NOTICE_DURATION_SEC, function()
		if noticeLabel and noticeToken == currentToken then
			noticeLabel.Visible = false
		end
	end)
end

local function readAnchorInfo(anchor: BasePart): (number?, string?, number?)
	local rawId = anchor:GetAttribute("PlantId")
	local plantId: number? = nil
	if type(rawId) == "number" then
		plantId = rawId
	else
		local matched = string.match(anchor.Name, "^Plant_(%d+)$")
		if matched then
			plantId = tonumber(matched)
		end
	end

	local rawCropId = anchor:GetAttribute("CropId")
	local cropId = if type(rawCropId) == "string" then rawCropId else nil

	local rawPlantedAt = anchor:GetAttribute("PlantedAt")
	local plantedAt = if type(rawPlantedAt) == "number" then rawPlantedAt else nil

	return plantId, cropId, plantedAt
end

local function getAnchorLocalXZ(anchor: BasePart, base: BasePart): (number, number)
	local attrX = anchor:GetAttribute("X")
	local attrZ = anchor:GetAttribute("Z")
	if type(attrX) == "number" and type(attrZ) == "number" then
		return attrX, attrZ
	end
	local localPos = base.CFrame:PointToObjectSpace(anchor.Position)
	return localPos.X, localPos.Z
end

local function isPlantReady(
	cropId: string,
	plantedAt: number,
	nowServerTime: number
): (boolean, number)
	local crop = CropConfig.GetCrop(cropId)
	if not crop then
		return false, 0
	end
	local remaining = (plantedAt + crop.GrowSeconds) - nowServerTime
	return remaining <= 0, math.max(0, remaining)
end

local function countReadyPlants(): number
	local now = Workspace:GetServerTimeNow()
	local readyCount = 0
	for _, anchor in plantAnchors do
		if anchor.Parent then
			local _plantId, cropId, plantedAt = readAnchorInfo(anchor)
			if cropId and plantedAt then
				local ready = isPlantReady(cropId, plantedAt, now)
				if ready then
					readyCount += 1
				end
			end
		end
	end
	return readyCount
end

local function updateHarvestAllButton()
	if not harvestAllButton then
		return
	end
	local readyCount = countReadyPlants()
	if readyCount > 0 then
		harvestAllButton.Text = "Cosechar todo (" .. tostring(readyCount) .. ")"
		harvestAllButton.BackgroundColor3 = COLOR_BUTTON_BG
	else
		harvestAllButton.Text = "Cosechar todo"
		harvestAllButton.BackgroundColor3 = COLOR_BUTTON_IDLE_BG
	end
end

local function isPlacementValid(base: BasePart, localX: number, localZ: number): boolean
	local cfg = getPlantConfig()
	if #plantAnchors >= cfg.MaxPerPlot then
		return false
	end

	local halfX = base.Size.X / 2 - cfg.EdgeMargin
	local halfZ = base.Size.Z / 2 - cfg.EdgeMargin
	if halfX < 0 or halfZ < 0 then
		return false
	end
	if math.abs(localX) > halfX or math.abs(localZ) > halfZ then
		return false
	end

	local minDistSq = cfg.MinDistance * cfg.MinDistance
	for _, anchor in plantAnchors do
		if anchor.Parent then
			local px, pz = getAnchorLocalXZ(anchor, base)
			local dx = localX - px
			local dz = localZ - pz
			if (dx * dx + dz * dz) < minDistSq then
				return false
			end
		end
	end

	return true
end

local function getOrCreateMarker(): Part
	if placementMarker then
		return placementMarker
	end
	local cfg = getPlantConfig()
	local diameter = math.max(1, cfg.MinDistance)

	local part = Instance.new("Part")
	part.Name = "PlantPlacementMarker"
	part.Shape = Enum.PartType.Cylinder
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Material = Enum.Material.Neon
	part.Transparency = 0.4
	part.Size = Vector3.new(MARKER_HEIGHT, diameter, diameter)
	part.Color = COLOR_MARKER_VALID
	placementMarker = part
	return part
end

local function hideMarker()
	if placementMarker and placementMarker.Parent then
		placementMarker.Parent = nil
	end
end

local function raycastPlotBase(viewportPos: Vector2): (BasePart?, RaycastResult?)
	local plot = activePlot
	if not plot then
		return nil, nil
	end
	local base = plot.PrimaryPart
	local camera = Workspace.CurrentCamera
	if not base or not camera then
		return nil, nil
	end

	baseRaycastParams.FilterDescendantsInstances = { base }
	local ray = camera:ViewportPointToRay(viewportPos.X, viewportPos.Y)
	local result =
		Workspace:Raycast(ray.Origin, ray.Direction * MAX_RAY_DISTANCE, baseRaycastParams)
	return base, result
end

local function raycastPlantAnchor(viewportPos: Vector2): BasePart?
	if #plantAnchors == 0 then
		return nil
	end
	local camera = Workspace.CurrentCamera
	if not camera then
		return nil
	end

	harvestRaycastParams.FilterDescendantsInstances = plantAnchors
	local ray = camera:ViewportPointToRay(viewportPos.X, viewportPos.Y)
	local result =
		Workspace:Raycast(ray.Origin, ray.Direction * MAX_RAY_DISTANCE, harvestRaycastParams)
	if result and result.Instance:IsA("BasePart") and isPlantAnchor(result.Instance) then
		return result.Instance
	end
	return nil
end

local function updateMarkerAt(viewportPos: Vector2)
	local selectedCrop = SeedBarController.GetSelectedCrop()
	if not selectedCrop then
		hideMarker()
		return
	end

	local base, hit = raycastPlotBase(viewportPos)
	if not base or not hit then
		hideMarker()
		return
	end

	local localPos = base.CFrame:PointToObjectSpace(hit.Position)
	local valid = isPlacementValid(base, localPos.X, localPos.Z)

	local camera = Workspace.CurrentCamera
	if not camera then
		hideMarker()
		return
	end

	local marker = getOrCreateMarker()
	local cfg = getPlantConfig()
	local diameter = math.max(1, cfg.MinDistance)
	marker.Size = Vector3.new(MARKER_HEIGHT, diameter, diameter)
	marker.Color = if valid then COLOR_MARKER_VALID else COLOR_MARKER_INVALID
	marker.CFrame = base.CFrame
		* CFrame.new(localPos.X, base.Size.Y / 2 + MARKER_HEIGHT / 2 + 0.02, localPos.Z)
		* CFrame.Angles(0, 0, math.rad(90))
	if marker.Parent ~= camera then
		marker.Parent = camera
	end
end

local function tryHarvestAnchor(anchor: BasePart)
	local plantId, cropId, plantedAt = readAnchorInfo(anchor)
	if not plantId or not cropId or not plantedAt then
		return
	end

	local ready, remaining = isPlantReady(cropId, plantedAt, Workspace:GetServerTimeNow())
	if ready then
		local lastFired = pendingHarvests[plantId]
		if lastFired and (os.clock() - lastFired) < HARVEST_DEBOUNCE_SEC then
			return
		end
		pendingHarvests[plantId] = os.clock()
		Remotes.HarvestCrop:FireServer(plantId)
		onPlantHarvested(plantId, cropId)
	else
		local crop = CropConfig.GetCrop(cropId)
		local name = if crop then crop.Name else cropId
		showNotice(name .. ": falta " .. formatRemainingTime(remaining))
		onPlantNotReady(plantId, cropId, remaining)
	end
end

local function handleTap(viewportPos: Vector2)
	if not activePlot or not activePlot.PrimaryPart then
		return
	end

	local hitAnchor = raycastPlantAnchor(viewportPos)
	if hitAnchor then
		tryHarvestAnchor(hitAnchor)
		return
	end

	local selectedCrop = SeedBarController.GetSelectedCrop()
	if not selectedCrop then
		return
	end

	local base, hit = raycastPlotBase(viewportPos)
	if not base or not hit then
		return
	end

	local localPos = base.CFrame:PointToObjectSpace(hit.Position)
	if isPlacementValid(base, localPos.X, localPos.Z) then
		Remotes.PlantSeed:FireServer(selectedCrop, localPos.X, localPos.Z)
		onPlantPlaced(selectedCrop, localPos.X, localPos.Z)
	else
		onPlacementInvalid(selectedCrop, localPos.X, localPos.Z)
	end
end

local function harvestAllReady()
	if isHarvestingAll then
		return
	end

	local now = Workspace:GetServerTimeNow()
	local toHarvest: { { Id: number, CropId: string, Anchor: BasePart } } = {}

	for _, anchor in plantAnchors do
		if anchor.Parent then
			local plantId, cropId, plantedAt = readAnchorInfo(anchor)
			if plantId and cropId and plantedAt then
				local ready = isPlantReady(cropId, plantedAt, now)
				if ready then
					table.insert(toHarvest, {
						Id = plantId,
						CropId = cropId,
						Anchor = anchor,
					})
				end
			end
		end
	end

	if #toHarvest == 0 then
		showNotice("No hay plantas listas")
		return
	end

	isHarvestingAll = true
	task.spawn(function()
		for index, item in toHarvest do
			if not activeObjects or item.Anchor.Parent ~= activeObjects then
				continue
			end
			pendingHarvests[item.Id] = os.clock()
			Remotes.HarvestCrop:FireServer(item.Id)
			onPlantHarvested(item.Id, item.CropId)
			if index < #toHarvest then
				task.wait(HARVEST_ALL_INTERVAL_SEC)
			end
		end
		isHarvestingAll = false
		updateHarvestAllButton()
	end)
end

local function rebuildPlantAnchors()
	table.clear(plantAnchors)
	if activeObjects then
		for _, child in activeObjects:GetChildren() do
			if isPlantAnchor(child) then
				table.insert(plantAnchors, child :: BasePart)
			end
		end
	end
	updateHarvestAllButton()
end

local function clearBoundPlot()
	for _, conn in plotConnections do
		conn:Disconnect()
	end
	table.clear(plotConnections)
	table.clear(plantAnchors)
	table.clear(pendingHarvests)
	activeObjects = nil
	activePlot = nil
	hideMarker()
	updateHarvestAllButton()
end

local function bindObjectsFolder(objects: Folder)
	activeObjects = objects
	rebuildPlantAnchors()

	table.insert(
		plotConnections,
		objects.ChildAdded:Connect(function(child: Instance)
			if isPlantAnchor(child) then
				table.insert(plantAnchors, child :: BasePart)
				updateHarvestAllButton()
			end
		end)
	)

	table.insert(
		plotConnections,
		objects.ChildRemoved:Connect(function(child: Instance)
			local idx = table.find(plantAnchors, child :: BasePart)
			if idx then
				table.remove(plantAnchors, idx)
			end
			local plantId = child:GetAttribute("PlantId")
			if type(plantId) == "number" then
				pendingHarvests[plantId] = nil
			end
			updateHarvestAllButton()
		end)
	)
end

local function bindPlot(plot: Model)
	if activePlot == plot then
		return
	end
	clearBoundPlot()
	activePlot = plot

	local objects = plot:FindFirstChild("Objects")
	if objects and objects:IsA("Folder") then
		bindObjectsFolder(objects)
	else
		table.insert(
			plotConnections,
			plot.ChildAdded:Connect(function(child: Instance)
				if child.Name == "Objects" and child:IsA("Folder") then
					bindObjectsFolder(child)
				end
			end)
		)
	end
end

local function evaluatePlotOwnership(plot: Instance)
	if not plot:IsA("Model") then
		return
	end
	local ownerUserId = plot:GetAttribute("OwnerUserId")
	if ownerUserId == localPlayer.UserId then
		bindPlot(plot)
	elseif activePlot == plot then
		clearBoundPlot()
	end
end

local function watchPlot(plot: Instance)
	if not plot:IsA("Model") then
		return
	end
	evaluatePlotOwnership(plot)
	plot:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
		evaluatePlotOwnership(plot)
	end)
end

local function buildGui()
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local existing = playerGui:FindFirstChild(GUI_NAME)
	if existing then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = GUI_NAME
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	gui.Parent = playerGui

	local harvestBtn = Instance.new("TextButton")
	harvestBtn.Name = "HarvestAllButton"
	harvestBtn.AnchorPoint = Vector2.new(1, 0)
	harvestBtn.Position = UDim2.fromScale(0.98, 0.15)
	harvestBtn.Size = UDim2.fromScale(0.16, 0.07)
	harvestBtn.BackgroundColor3 = COLOR_BUTTON_IDLE_BG
	harvestBtn.BackgroundTransparency = 0.15
	harvestBtn.BorderSizePixel = 0
	harvestBtn.Font = Enum.Font.GothamBold
	harvestBtn.TextColor3 = Color3.new(1, 1, 1)
	harvestBtn.TextScaled = true
	harvestBtn.TextWrapped = true
	harvestBtn.Text = "Cosechar todo"
	harvestBtn.AutoButtonColor = true
	harvestBtn.Parent = gui

	local btnConstraint = Instance.new("UISizeConstraint")
	btnConstraint.MinSize = Vector2.new(96, 36)
	btnConstraint.MaxSize = Vector2.new(180, 56)
	btnConstraint.Parent = harvestBtn

	local btnCorner = Instance.new("UICorner")
	btnCorner.CornerRadius = UDim.new(0.22, 0)
	btnCorner.Parent = harvestBtn

	local btnPadding = Instance.new("UIPadding")
	btnPadding.PaddingTop = UDim.new(0.14, 0)
	btnPadding.PaddingBottom = UDim.new(0.14, 0)
	btnPadding.PaddingLeft = UDim.new(0.08, 0)
	btnPadding.PaddingRight = UDim.new(0.08, 0)
	btnPadding.Parent = harvestBtn

	harvestAllButton = harvestBtn

	local notice = Instance.new("TextLabel")
	notice.Name = "PlantNoticeLabel"
	notice.AnchorPoint = Vector2.new(0.5, 1)
	notice.Position = UDim2.fromScale(0.5, 0.85)
	notice.Size = UDim2.fromScale(0.36, 0.06)
	notice.BackgroundColor3 = COLOR_NOTICE_BG
	notice.BackgroundTransparency = 0.15
	notice.BorderSizePixel = 0
	notice.Font = Enum.Font.GothamBold
	notice.TextColor3 = Color3.fromRGB(255, 214, 102)
	notice.TextScaled = true
	notice.TextWrapped = true
	notice.Text = ""
	notice.Visible = false
	notice.Parent = gui

	local noticeConstraint = Instance.new("UISizeConstraint")
	noticeConstraint.MinSize = Vector2.new(180, 30)
	noticeConstraint.MaxSize = Vector2.new(400, 50)
	noticeConstraint.Parent = notice

	local noticeCorner = Instance.new("UICorner")
	noticeCorner.CornerRadius = UDim.new(0.25, 0)
	noticeCorner.Parent = notice

	local noticePadding = Instance.new("UIPadding")
	noticePadding.PaddingTop = UDim.new(0.12, 0)
	noticePadding.PaddingBottom = UDim.new(0.12, 0)
	noticePadding.PaddingLeft = UDim.new(0.06, 0)
	noticePadding.PaddingRight = UDim.new(0.06, 0)
	noticePadding.Parent = notice

	noticeLabel = notice
end

function PlotController.Init()
	buildGui()
end

function PlotController.Start()
	if started then
		return
	end
	started = true

	if harvestAllButton then
		harvestAllButton.Activated:Connect(harvestAllReady)
	end

	Remotes.PlotChanged.OnClientEvent:Connect(function(plantId: any, cropId: any, _plantedAt: any)
		if type(plantId) == "number" and cropId == nil then
			pendingHarvests[plantId] = nil
		end
		updateHarvestAllButton()
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessedEvent: boolean)
		if gameProcessedEvent then
			return
		end
		if
			input.UserInputType ~= Enum.UserInputType.MouseButton1
			and input.UserInputType ~= Enum.UserInputType.Touch
		then
			return
		end
		activeInputs[input] = {
			StartPos = Vector2.new(input.Position.X, input.Position.Y),
			StartTime = os.clock(),
		}
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject, gameProcessedEvent: boolean)
		local tracked = activeInputs[input]
		activeInputs[input] = nil
		if gameProcessedEvent or not tracked then
			return
		end
		if
			input.UserInputType ~= Enum.UserInputType.MouseButton1
			and input.UserInputType ~= Enum.UserInputType.Touch
		then
			return
		end

		local endPos = Vector2.new(input.Position.X, input.Position.Y)
		local distance = (endPos - tracked.StartPos).Magnitude
		local duration = os.clock() - tracked.StartTime
		if distance < TAP_MAX_DISTANCE_PX and duration < TAP_MAX_DURATION_SEC then
			handleTap(toViewportPoint(input.Position))
		end
	end)

	RunService.RenderStepped:Connect(function()
		local activeTouchPos: Vector3? = nil
		for inputObj in activeInputs do
			if inputObj.UserInputType == Enum.UserInputType.Touch then
				activeTouchPos = inputObj.Position
				break
			end
		end

		if activeTouchPos then
			updateMarkerAt(toViewportPoint(activeTouchPos))
		elseif UserInputService.MouseEnabled then
			updateMarkerAt(UserInputService:GetMouseLocation())
		else
			hideMarker()
		end
	end)

	task.spawn(function()
		local plotsFolder = Workspace:WaitForChild("Plots")
		for _, plot in plotsFolder:GetChildren() do
			watchPlot(plot)
		end
		plotsFolder.ChildAdded:Connect(watchPlot)
	end)

	task.spawn(function()
		while true do
			task.wait(0.5)
			updateHarvestAllButton()
		end
	end)
end

return PlotController
