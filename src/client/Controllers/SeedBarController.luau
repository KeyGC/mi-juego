--!strict
-- Barra de semillas del cliente (abajo al centro):
-- Muestra las semillas disponibles segun StatsChanged, permite elegir por clic/toque
-- o con las teclas 1, 2, 3 en PC, y expone la semilla seleccionada a PlotController.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CropConfig = require(Shared:WaitForChild("CropConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local localPlayer = Players.LocalPlayer

local GUI_NAME = "SeedBarGui"

local COLOR_BAR_BG = Color3.fromRGB(24, 42, 32)
local COLOR_SELECTED_BG = Color3.fromRGB(58, 132, 82)
local COLOR_UNSELECTED_BG = Color3.fromRGB(34, 58, 44)
local COLOR_EMPTY_BG = Color3.fromRGB(22, 30, 26)
local COLOR_SELECTED_STROKE = Color3.fromRGB(145, 240, 165)
local COLOR_UNSELECTED_STROKE = Color3.fromRGB(80, 100, 88)
local COLOR_TEXT_ACTIVE = Color3.fromRGB(255, 255, 255)
local COLOR_TEXT_EMPTY = Color3.fromRGB(160, 172, 164)

local KEY_TO_INDEX: { [Enum.KeyCode]: number } = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
}

type SeedButton = {
	CropId: string,
	CropName: string,
	Index: number,
	Button: TextButton,
	Stroke: UIStroke,
}

local SeedBarController = {}

local allCrops = CropConfig.GetAll()
local seedsInventory: { [string]: number } = {}
local selectedCropId: string? = nil
local hasReceivedInitialStats = false
local seedButtons: { SeedButton } = {}
local started = false

local function getSeedCount(cropId: string): number
	local count = seedsInventory[cropId]
	if type(count) == "number" then
		return math.max(0, math.floor(count))
	end
	return 0
end

local function renderBar()
	for _, item in seedButtons do
		local count = getSeedCount(item.CropId)
		local isSelected = item.CropId == selectedCropId and count > 0
		item.Button.Text = "["
			.. tostring(item.Index)
			.. "] "
			.. item.CropName
			.. " ("
			.. tostring(count)
			.. ")"

		if isSelected then
			item.Button.BackgroundColor3 = COLOR_SELECTED_BG
			item.Button.TextColor3 = COLOR_TEXT_ACTIVE
			item.Stroke.Thickness = 2
			item.Stroke.Color = COLOR_SELECTED_STROKE
		elseif count > 0 then
			item.Button.BackgroundColor3 = COLOR_UNSELECTED_BG
			item.Button.TextColor3 = COLOR_TEXT_ACTIVE
			item.Stroke.Thickness = 1
			item.Stroke.Color = COLOR_UNSELECTED_STROKE
		else
			item.Button.BackgroundColor3 = COLOR_EMPTY_BG
			item.Button.TextColor3 = COLOR_TEXT_EMPTY
			item.Stroke.Thickness = 1
			item.Stroke.Color = COLOR_UNSELECTED_STROKE
		end
	end
end

local function pickFirstAvailableCrop(): string?
	for _, crop in allCrops do
		if getSeedCount(crop.Id) > 0 then
			return crop.Id
		end
	end
	return nil
end

local function syncSelectionWithInventory()
	if not hasReceivedInitialStats then
		hasReceivedInitialStats = true
		if selectedCropId == nil then
			selectedCropId = pickFirstAvailableCrop()
			return
		end
	end

	if selectedCropId ~= nil and getSeedCount(selectedCropId) <= 0 then
		selectedCropId = pickFirstAvailableCrop()
	end
end

local function selectOrToggleCrop(cropId: string)
	if not CropConfig.GetCrop(cropId) then
		return
	end
	if selectedCropId == cropId then
		SeedBarController.SetSelectedCrop(nil)
		return
	end
	if getSeedCount(cropId) <= 0 then
		return
	end
	SeedBarController.SetSelectedCrop(cropId)
end

local function buildGui()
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
	bar.Size = UDim2.fromScale(0.54, 0.09)
	bar.BackgroundColor3 = COLOR_BAR_BG
	bar.BackgroundTransparency = 0.2
	bar.BorderSizePixel = 0
	bar.Parent = gui

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(250, 42)
	sizeConstraint.MaxSize = Vector2.new(600, 68)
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
		button.TextColor3 = COLOR_TEXT_ACTIVE
		button.TextScaled = true
		button.TextWrapped = true
		button.AutoButtonColor = true
		button.BorderSizePixel = 0
		button.Parent = bar

		local buttonPadding = Instance.new("UIPadding")
		buttonPadding.PaddingTop = UDim.new(0.1, 0)
		buttonPadding.PaddingBottom = UDim.new(0.1, 0)
		buttonPadding.PaddingLeft = UDim.new(0.05, 0)
		buttonPadding.PaddingRight = UDim.new(0.05, 0)
		buttonPadding.Parent = button

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.18, 0)
		corner.Parent = button

		local stroke = Instance.new("UIStroke")
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Parent = button

		button.Activated:Connect(function()
			selectOrToggleCrop(crop.Id)
		end)

		table.insert(seedButtons, {
			CropId = crop.Id,
			CropName = crop.Name,
			Index = index,
			Button = button,
			Stroke = stroke,
		})
	end

	renderBar()
end

function SeedBarController.GetSelectedCrop(): string?
	if selectedCropId and getSeedCount(selectedCropId) > 0 then
		return selectedCropId
	end
	return nil
end

function SeedBarController.GetSeedCount(cropId: string): number
	return getSeedCount(cropId)
end

function SeedBarController.SetSelectedCrop(cropId: string?)
	if cropId ~= nil then
		if not CropConfig.GetCrop(cropId) or getSeedCount(cropId) <= 0 then
			return
		end
	end

	if selectedCropId == cropId then
		return
	end

	selectedCropId = cropId
	renderBar()
end

function SeedBarController.Init()
	buildGui()
end

function SeedBarController.Start()
	if started then
		return
	end
	started = true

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
		syncSelectionWithInventory()
		renderBar()
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessedEvent: boolean)
		if gameProcessedEvent then
			return
		end
		if input.UserInputType ~= Enum.UserInputType.Keyboard then
			return
		end

		local index = KEY_TO_INDEX[input.KeyCode]
		if not index then
			return
		end

		local crop = allCrops[index]
		if crop then
			selectOrToggleCrop(crop.Id)
		end
	end)
end

return SeedBarController
