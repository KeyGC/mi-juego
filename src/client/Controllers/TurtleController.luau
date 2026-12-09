--!strict
-- Barra de progreso de la tortuga: muestra el bioma actual, el progreso
-- de comida (food / goal) y el boton Donar para alimentar a la tortuga.
-- Se actualiza con TurtleChanged(food, goal, biome) y dispara DonateToTurtle().

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))

local player = Players.LocalPlayer

local food = 0
local goal = 0
local biome = 1

local biomeLabel: TextLabel? = nil
local progressLabel: TextLabel? = nil
local fillBar: Frame? = nil
local donateButton: TextButton? = nil
local started = false

local function addCorner(parent: GuiObject, radiusScale: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(radiusScale, 0)
	corner.Parent = parent
end

local function addPadding(parent: GuiObject, verticalScale: number, horizontalScale: number)
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(verticalScale, 0)
	padding.PaddingBottom = UDim.new(verticalScale, 0)
	padding.PaddingLeft = UDim.new(horizontalScale, 0)
	padding.PaddingRight = UDim.new(horizontalScale, 0)
	padding.Parent = parent
end

local function isValidNumber(value: any): boolean
	return type(value) == "number" and value == value
end

local function render()
	if biomeLabel then
		biomeLabel.Text = "Bioma " .. tostring(biome)
	end

	local ratio = 0
	if goal > 0 then
		ratio = math.clamp(food / goal, 0, 1)
	end

	if fillBar then
		fillBar.Size = UDim2.fromScale(ratio, 1)
	end

	if progressLabel then
		progressLabel.Text = tostring(math.floor(food)) .. " / " .. tostring(math.floor(goal))
	end
end

local function applyTurtleState(newFood: any, newGoal: any, newBiome: any)
	if isValidNumber(newFood) then
		food = math.max(0, newFood)
	end
	if isValidNumber(newGoal) then
		goal = math.max(0, newGoal)
	end
	if isValidNumber(newBiome) then
		biome = math.max(0, math.floor(newBiome))
	end
	render()
end

local function buildGui()
	local playerGui = player:WaitForChild("PlayerGui")

	local existing = playerGui:FindFirstChild("TurtleGui")
	if existing then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "TurtleGui"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	gui.Parent = playerGui

	local panel = Instance.new("Frame")
	panel.Name = "TurtlePanel"
	panel.AnchorPoint = Vector2.new(0.5, 0)
	panel.Position = UDim2.fromScale(0.5, 0.03)
	panel.Size = UDim2.fromScale(0.22, 0.13)
	panel.BackgroundColor3 = Color3.fromRGB(24, 42, 32)
	panel.BackgroundTransparency = 0.2
	panel.BorderSizePixel = 0
	panel.Parent = gui

	local panelConstraint = Instance.new("UISizeConstraint")
	panelConstraint.MinSize = Vector2.new(160, 74)
	panelConstraint.MaxSize = Vector2.new(340, 110)
	panelConstraint.Parent = panel

	addCorner(panel, 0.14)
	addPadding(panel, 0.1, 0.05)

	local topRow = Instance.new("Frame")
	topRow.Name = "TopRow"
	topRow.Position = UDim2.fromScale(0, 0)
	topRow.Size = UDim2.fromScale(1, 0.46)
	topRow.BackgroundTransparency = 1
	topRow.Parent = panel

	local biomeText = Instance.new("TextLabel")
	biomeText.Name = "BiomeLabel"
	biomeText.Position = UDim2.fromScale(0, 0)
	biomeText.Size = UDim2.fromScale(0.56, 1)
	biomeText.BackgroundTransparency = 1
	biomeText.Font = Enum.Font.GothamBold
	biomeText.TextColor3 = Color3.fromRGB(255, 214, 102)
	biomeText.TextScaled = true
	biomeText.TextWrapped = true
	biomeText.TextXAlignment = Enum.TextXAlignment.Left
	biomeText.Parent = topRow
	biomeLabel = biomeText

	local donateBtn = Instance.new("TextButton")
	donateBtn.Name = "DonateButton"
	donateBtn.AnchorPoint = Vector2.new(1, 0.5)
	donateBtn.Position = UDim2.fromScale(1, 0.5)
	donateBtn.Size = UDim2.fromScale(0.4, 0.92)
	donateBtn.BackgroundColor3 = Color3.fromRGB(58, 132, 82)
	donateBtn.BorderSizePixel = 0
	donateBtn.Font = Enum.Font.GothamBold
	donateBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	donateBtn.TextScaled = true
	donateBtn.Text = "Donar"
	donateBtn.AutoButtonColor = true
	donateBtn.Parent = topRow
	addCorner(donateBtn, 0.24)
	addPadding(donateBtn, 0.12, 0.08)
	donateButton = donateBtn

	local barTrack = Instance.new("Frame")
	barTrack.Name = "ProgressTrack"
	barTrack.AnchorPoint = Vector2.new(0, 1)
	barTrack.Position = UDim2.fromScale(0, 1)
	barTrack.Size = UDim2.fromScale(1, 0.42)
	barTrack.BackgroundColor3 = Color3.fromRGB(16, 28, 22)
	barTrack.BorderSizePixel = 0
	barTrack.ClipsDescendants = true
	barTrack.Parent = panel
	addCorner(barTrack, 0.3)

	local fill = Instance.new("Frame")
	fill.Name = "ProgressFill"
	fill.Position = UDim2.fromScale(0, 0)
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = Color3.fromRGB(76, 175, 106)
	fill.BorderSizePixel = 0
	fill.ZIndex = 1
	fill.Parent = barTrack
	addCorner(fill, 0.3)
	fillBar = fill

	local progressText = Instance.new("TextLabel")
	progressText.Name = "ProgressLabel"
	progressText.Position = UDim2.fromScale(0, 0)
	progressText.Size = UDim2.fromScale(1, 1)
	progressText.BackgroundTransparency = 1
	progressText.Font = Enum.Font.GothamBold
	progressText.TextColor3 = Color3.fromRGB(255, 255, 255)
	progressText.TextStrokeTransparency = 0.6
	progressText.TextScaled = true
	progressText.TextXAlignment = Enum.TextXAlignment.Center
	progressText.ZIndex = 2
	progressText.Parent = barTrack
	progressLabel = progressText

	render()
end

local TurtleController = {}

function TurtleController.Init()
	buildGui()
end

function TurtleController.Start()
	if started then
		return
	end
	started = true

	Remotes.TurtleChanged.OnClientEvent:Connect(function(newFood: any, newGoal: any, newBiome: any)
		applyTurtleState(newFood, newGoal, newBiome)
	end)

	if donateButton then
		donateButton.Activated:Connect(function()
			Remotes.DonateToTurtle:FireServer()
		end)
	end
end

return TurtleController
