--!strict
-- HUD del jugador: monedas, semillas por cultivo y cosecha pendiente.
-- Se actualiza con el remote StatsChanged(coins, seeds, harvest), donde
-- seeds y harvest son tablas cropId -> cantidad (ver src/shared/Remotes.luau).
-- La ScreenGui se crea por codigo, sin assets, y usa Scale (no solo Offset)
-- para verse bien en PC y en celular.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local CropConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CropConfig"))

local player = Players.LocalPlayer

type Row = {
	Name: string,
	Label: TextLabel,
}

local coins = 0
local seeds: { [string]: any } = {}
local harvest: { [string]: any } = {}

local coinsLabel: TextLabel? = nil
local rows: { [string]: Row } = {}
local started = false

local function countIn(tabla: { [string]: any }, cropId: string): number
	local value = tabla[cropId]
	if type(value) == "number" then
		return math.max(0, math.floor(value))
	end
	return 0
end

local function render()
	if coinsLabel then
		coinsLabel.Text = "Monedas: " .. tostring(math.floor(coins))
	end
	for cropId, row in rows do
		local seedCount = countIn(seeds, cropId)
		local harvestCount = countIn(harvest, cropId)
		row.Label.Text = row.Name
			.. ": semillas "
			.. tostring(seedCount)
			.. ", cosecha "
			.. tostring(harvestCount)
	end
end

local function applyStats(newCoins: any, newSeeds: any, newHarvest: any)
	if type(newCoins) == "number" then
		coins = newCoins
	end
	if type(newSeeds) == "table" then
		seeds = newSeeds
	end
	if type(newHarvest) == "table" then
		harvest = newHarvest
	end
	render()
end

local function makeLabel(
	parent: Frame,
	name: string,
	order: number,
	font: Enum.Font,
	color: Color3,
	heightScale: number
): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.LayoutOrder = order
	label.Size = UDim2.new(1, 0, heightScale, 0)
	label.BackgroundTransparency = 1
	label.Font = font
	label.TextColor3 = color
	label.TextScaled = true
	label.TextWrapped = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = parent
	return label
end

local function buildGui()
	local playerGui = player:WaitForChild("PlayerGui")

	local existing = playerGui:FindFirstChild("HudGui")
	if existing then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "HudGui"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	gui.Parent = playerGui

	local panel = Instance.new("Frame")
	panel.Name = "HudPanel"
	panel.AnchorPoint = Vector2.new(0, 0)
	panel.Position = UDim2.fromScale(0.02, 0.03)
	panel.Size = UDim2.fromScale(0.36, 0.24)
	panel.BackgroundColor3 = Color3.fromRGB(24, 42, 32)
	panel.BackgroundTransparency = 0.2
	panel.BorderSizePixel = 0
	panel.Parent = gui

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(180, 110)
	sizeConstraint.MaxSize = Vector2.new(380, 260)
	sizeConstraint.Parent = panel

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.06, 0)
	corner.Parent = panel

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0.04, 0)
	padding.PaddingBottom = UDim.new(0.04, 0)
	padding.PaddingLeft = UDim.new(0.06, 0)
	padding.PaddingRight = UDim.new(0.06, 0)
	padding.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0.03, 0)
	layout.Parent = panel

	coinsLabel =
		makeLabel(panel, "CoinsLabel", 1, Enum.Font.GothamBold, Color3.fromRGB(255, 214, 102), 0.22)

	local order = 2
	for _, crop in CropConfig.GetAll() do
		local label = makeLabel(
			panel,
			crop.Id .. "Label",
			order,
			Enum.Font.Gotham,
			Color3.fromRGB(255, 255, 255),
			0.2
		)
		rows[crop.Id] = { Name = crop.Name, Label = label }
		order += 1
	end

	render()
end

-- Respaldo de monedas mientras el servidor no dispare StatsChanged al entrar:
-- DataService ya publica las monedas en leaderstats.Coins.
local function watchLeaderstatsCoins()
	task.spawn(function()
		local leaderstats = player:WaitForChild("leaderstats", 10)
		if not leaderstats then
			return
		end
		local coinsValue = leaderstats:WaitForChild("Coins", 10)
		if coinsValue and coinsValue:IsA("IntValue") then
			local coinsInt = coinsValue :: IntValue
			coins = coinsInt.Value
			render()
			coinsInt:GetPropertyChangedSignal("Value"):Connect(function()
				coins = coinsInt.Value
				render()
			end)
		end
	end)
end

local HudController = {}

function HudController.Init()
	buildGui()
end

function HudController.Start()
	if started then
		return
	end
	started = true

	Remotes.StatsChanged.OnClientEvent:Connect(
		function(newCoins: any, newSeeds: any, newHarvest: any)
			applyStats(newCoins, newSeeds, newHarvest)
		end
	)

	watchLeaderstatsCoins()
end

return HudController
