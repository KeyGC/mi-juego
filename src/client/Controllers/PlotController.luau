--!strict
-- Controlador de parcela del jugador local:
-- Crea ProximityPrompts solo en los slots de la parcela propia para plantar y cosechar,
-- escucha PlotChanged para actualizar el estado visual y StatsChanged para las semillas.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CropConfig = require(Shared:WaitForChild("CropConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local localPlayer = Players.LocalPlayer

local PROMPT_NAME = "PlotSlotPrompt"
local OUTLINE_NAME = "PlotSlotOutline"
local GUI_NAME = "SeedSelectorGui"
local TICK_SECONDS = 0.5

local COLOR_GROWING = Color3.fromRGB(255, 196, 61)
local COLOR_READY = Color3.fromRGB(92, 224, 110)
local COLOR_SELECTED_BG = Color3.fromRGB(54, 128, 76)
local COLOR_UNSELECTED_BG = Color3.fromRGB(28, 42, 34)

type SlotState = {
	CropId: string,
	PlantedAt: number,
}

type SlotEntry = {
	Index: number,
	Part: BasePart,
	Prompt: ProximityPrompt,
	Outline: SelectionBox,
}

type SeedButton = {
	CropId: string,
	CropName: string,
	Button: TextButton,
	Stroke: UIStroke,
}

local PlotController = {}

local allCrops = CropConfig.GetAll()
local selectedCropId: string = if #allCrops > 0 then allCrops[1].Id else "musgo"
local seedsInventory: { [string]: number } = {}
local slotStates: { [number]: SlotState } = {}
local slotEntries: { [number]: SlotEntry } = {}
local seedButtons: { SeedButton } = {}

local activePlot: Model? = nil
local plotConnections: { RBXScriptConnection } = {}
local started = false

local function getSeedCount(cropId: string): number
	local count = seedsInventory[cropId]
	if type(count) == "number" then
		return math.max(0, math.floor(count))
	end
	return 0
end

local function getCropName(cropId: string): string
	local crop = CropConfig.GetCrop(cropId)
	if crop then
		return crop.Name
	end
	return cropId
end

local function getSlotIndex(instance: Instance): number?
	local attr = instance:GetAttribute("SlotIndex")
	if type(attr) == "number" then
		return math.floor(attr)
	end
	local matched = string.match(instance.Name, "^Slot_(%d+)$")
	if matched then
		return tonumber(matched)
	end
	return nil
end

local function getRemainingSeconds(state: SlotState): number
	local crop = CropConfig.GetCrop(state.CropId)
	if not crop then
		return 0
	end
	local elapsed = Workspace:GetServerTimeNow() - state.PlantedAt
	return math.max(0, math.ceil(crop.GrowSeconds - elapsed))
end

local function updateSlotVisual(entry: SlotEntry)
	local state = slotStates[entry.Index]
	if not state then
		local seedCount = getSeedCount(selectedCropId)
		local cropName = getCropName(selectedCropId)
		entry.Prompt.ObjectText = "Slot " .. tostring(entry.Index)
		entry.Prompt.ActionText = "Plantar " .. cropName .. " (" .. tostring(seedCount) .. ")"
		entry.Prompt.Enabled = true
		entry.Outline.Visible = false
		return
	end

	local cropName = getCropName(state.CropId)
	local remaining = getRemainingSeconds(state)
	if remaining > 0 then
		entry.Prompt.ObjectText = cropName
		entry.Prompt.ActionText = "Creciendo (" .. tostring(remaining) .. "s)"
		entry.Prompt.Enabled = true
		entry.Outline.Color3 = COLOR_GROWING
		entry.Outline.Visible = true
	else
		entry.Prompt.ObjectText = cropName .. " listo"
		entry.Prompt.ActionText = "Cosechar " .. cropName
		entry.Prompt.Enabled = true
		entry.Outline.Color3 = COLOR_READY
		entry.Outline.Visible = true
	end
end

local function refreshAllSlots()
	for _, entry in slotEntries do
		updateSlotVisual(entry)
	end
end

local function refreshSeedSelector()
	for _, item in seedButtons do
		local count = getSeedCount(item.CropId)
		local isSelected = item.CropId == selectedCropId
		item.Button.Text = item.CropName .. " (" .. tostring(count) .. ")"
		item.Button.BackgroundColor3 = if isSelected then COLOR_SELECTED_BG else COLOR_UNSELECTED_BG
		item.Stroke.Thickness = if isSelected then 2 else 1
		item.Stroke.Color = if isSelected
			then Color3.fromRGB(145, 240, 165)
			else Color3.fromRGB(80, 100, 88)
	end
end

local function ensureValidSelectedCrop()
	if getSeedCount(selectedCropId) > 0 then
		return
	end
	for _, crop in allCrops do
		if getSeedCount(crop.Id) > 0 then
			selectedCropId = crop.Id
			return
		end
	end
end

local function onSlotTriggered(slotIndex: number)
	local state = slotStates[slotIndex]
	if not state then
		Remotes.PlantSeed:FireServer(selectedCropId, slotIndex)
		return
	end
	if getRemainingSeconds(state) <= 0 then
		Remotes.HarvestCrop:FireServer(slotIndex)
	end
end

local function unbindSlot(slotIndex: number)
	local entry = slotEntries[slotIndex]
	if not entry then
		return
	end
	if entry.Prompt.Parent then
		entry.Prompt:Destroy()
	end
	if entry.Outline.Parent then
		entry.Outline:Destroy()
	end
	slotEntries[slotIndex] = nil
end

local function bindSlot(instance: Instance)
	if not instance:IsA("BasePart") then
		return
	end
	local slotIndex = getSlotIndex(instance)
	if not slotIndex then
		return
	end
	if slotEntries[slotIndex] and slotEntries[slotIndex].Part == instance then
		return
	end
	unbindSlot(slotIndex)

	local existingPrompt = instance:FindFirstChild(PROMPT_NAME)
	if existingPrompt then
		existingPrompt:Destroy()
	end
	local existingOutline = instance:FindFirstChild(OUTLINE_NAME)
	if existingOutline then
		existingOutline:Destroy()
	end

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = PROMPT_NAME
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.ClickablePrompt = true
	prompt.Parent = instance

	local outline = Instance.new("SelectionBox")
	outline.Name = OUTLINE_NAME
	outline.Adornee = instance
	outline.LineThickness = 0.05
	outline.SurfaceTransparency = 0.85
	outline.Visible = false
	outline.Parent = instance

	local entry: SlotEntry = {
		Index = slotIndex,
		Part = instance,
		Prompt = prompt,
		Outline = outline,
	}
	slotEntries[slotIndex] = entry

	prompt.Triggered:Connect(function()
		onSlotTriggered(slotIndex)
	end)

	-- Si el slot ya traia atributos de estado antes de conectarse al remote, leerlos como respaldo.
	if not slotStates[slotIndex] then
		local attrCrop = instance:GetAttribute("CropId")
		local attrPlantedAt = instance:GetAttribute("PlantedAt")
		if type(attrCrop) == "string" then
			slotStates[slotIndex] = {
				CropId = attrCrop,
				PlantedAt = if type(attrPlantedAt) == "number"
					then attrPlantedAt
					else Workspace:GetServerTimeNow(),
			}
		end
	end

	updateSlotVisual(entry)
end

local function clearBoundPlot()
	for _, conn in plotConnections do
		conn:Disconnect()
	end
	table.clear(plotConnections)

	for slotIndex in slotEntries do
		unbindSlot(slotIndex)
	end
	table.clear(slotStates)
	activePlot = nil
end

local function bindObjectsFolder(objects: Instance)
	for _, child in objects:GetChildren() do
		bindSlot(child)
	end

	table.insert(
		plotConnections,
		objects.ChildAdded:Connect(function(child)
			bindSlot(child)
			if child:IsA("BasePart") and not getSlotIndex(child) then
				table.insert(
					plotConnections,
					child:GetAttributeChangedSignal("SlotIndex"):Connect(function()
						bindSlot(child)
					end)
				)
			end
		end)
	)

	table.insert(
		plotConnections,
		objects.ChildRemoved:Connect(function(child)
			local slotIndex = getSlotIndex(child)
			if slotIndex and slotEntries[slotIndex] and slotEntries[slotIndex].Part == child then
				unbindSlot(slotIndex)
			end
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
	if objects then
		bindObjectsFolder(objects)
	else
		table.insert(
			plotConnections,
			plot.ChildAdded:Connect(function(child)
				if child.Name == "Objects" then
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

local function buildSeedSelectorGui()
	if #allCrops == 0 then
		return
	end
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

	local bar = Instance.new("Frame")
	bar.Name = "SeedBar"
	bar.AnchorPoint = Vector2.new(0.5, 1)
	bar.Position = UDim2.fromScale(0.5, 0.97)
	bar.Size = UDim2.fromScale(0.52, 0.08)
	bar.BackgroundColor3 = Color3.fromRGB(18, 28, 22)
	bar.BackgroundTransparency = 0.2
	bar.BorderSizePixel = 0
	bar.Parent = gui

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(240, 38)
	sizeConstraint.MaxSize = Vector2.new(560, 64)
	sizeConstraint.Parent = bar

	local barCorner = Instance.new("UICorner")
	barCorner.CornerRadius = UDim.new(0.18, 0)
	barCorner.Parent = bar

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0.12, 0)
	padding.PaddingBottom = UDim.new(0.12, 0)
	padding.PaddingLeft = UDim.new(0.02, 0)
	padding.PaddingRight = UDim.new(0.02, 0)
	padding.Parent = bar

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0.02, 0)
	layout.Parent = bar

	table.clear(seedButtons)
	local buttonWidthScale = (1 - 0.02 * (#allCrops - 1)) / #allCrops
	for index, crop in allCrops do
		local button = Instance.new("TextButton")
		button.Name = crop.Id .. "Button"
		button.LayoutOrder = index
		button.Size = UDim2.fromScale(buttonWidthScale, 1)
		button.Font = Enum.Font.GothamBold
		button.TextColor3 = Color3.new(1, 1, 1)
		button.TextScaled = true
		button.AutoButtonColor = true
		button.BorderSizePixel = 0
		button.Parent = bar

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.16, 0)
		corner.Parent = button

		local stroke = Instance.new("UIStroke")
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Parent = button

		button.Activated:Connect(function()
			PlotController.SetSelectedCrop(crop.Id)
		end)

		table.insert(seedButtons, {
			CropId = crop.Id,
			CropName = crop.Name,
			Button = button,
			Stroke = stroke,
		})
	end

	refreshSeedSelector()
end

function PlotController.GetSelectedCrop(): string
	return selectedCropId
end

function PlotController.SetSelectedCrop(cropId: string)
	if not CropConfig.GetCrop(cropId) then
		return
	end
	selectedCropId = cropId
	refreshSeedSelector()
	refreshAllSlots()
end

function PlotController.Init()
	print("[PlotController] Init")
end

function PlotController.Start()
	if started then
		return
	end
	started = true

	Remotes.PlotChanged.OnClientEvent:Connect(function(slotIndex: any, cropId: any, plantedAt: any)
		if type(slotIndex) ~= "number" then
			return
		end
		local idx = math.floor(slotIndex)
		if cropId == nil then
			slotStates[idx] = nil
		elseif type(cropId) == "string" then
			slotStates[idx] = {
				CropId = cropId,
				PlantedAt = if type(plantedAt) == "number"
					then plantedAt
					else Workspace:GetServerTimeNow(),
			}
		else
			return
		end

		local entry = slotEntries[idx]
		if entry then
			updateSlotVisual(entry)
		end
	end)

	Remotes.StatsChanged.OnClientEvent:Connect(function(_coins: any, newSeeds: any, _harvest: any)
		if type(newSeeds) ~= "table" then
			return
		end
		local updated: { [string]: number } = {}
		for cropId, count in newSeeds do
			if type(cropId) == "string" and type(count) == "number" then
				updated[cropId] = math.max(0, math.floor(count))
			end
		end
		seedsInventory = updated
		ensureValidSelectedCrop()
		refreshSeedSelector()
		refreshAllSlots()
	end)

	task.spawn(buildSeedSelectorGui)

	task.spawn(function()
		local plotsFolder = Workspace:WaitForChild("Plots")
		for _, plot in plotsFolder:GetChildren() do
			watchPlot(plot)
		end
		plotsFolder.ChildAdded:Connect(watchPlot)
	end)

	task.spawn(function()
		while true do
			task.wait(TICK_SECONDS)
			for slotIndex in slotStates do
				local entry = slotEntries[slotIndex]
				if entry then
					updateSlotVisual(entry)
				end
			end
		end
	end)
end

return PlotController
