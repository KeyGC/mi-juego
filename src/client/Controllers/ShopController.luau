--!strict
-- Controlador de tienda del cliente: boton "Tienda" para abrir/cerrar el panel,
-- lista de cultivos con precio y boton "Comprar x1", y boton "Vender todo".
-- Usa los remotes BuySeed(cropId, amount) y SellHarvest() definidos en Remotes.luau.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local CropConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CropConfig"))

local player = Players.LocalPlayer

type BuyEntry = {
	CropId: string,
	Button: TextButton,
}

local shopPanel: Frame? = nil
local toggleButton: TextButton? = nil
local closeButton: TextButton? = nil
local sellAllButton: TextButton? = nil
local buyEntries: { BuyEntry } = {}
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

local function makeButton(
	parent: Instance,
	name: string,
	text: string,
	bgColor: Color3,
	textColor: Color3,
	cornerRadius: number
): TextButton
	local button = Instance.new("TextButton")
	button.Name = name
	button.Text = text
	button.BackgroundColor3 = bgColor
	button.BorderSizePixel = 0
	button.Font = Enum.Font.GothamBold
	button.TextColor3 = textColor
	button.TextScaled = true
	button.AutoButtonColor = true
	button.Parent = parent

	addCorner(button, cornerRadius)
	addPadding(button, 0.14, 0.08)

	return button
end

local function createCropRow(parent: Instance, crop: CropConfig.Crop, order: number): BuyEntry
	local row = Instance.new("Frame")
	row.Name = crop.Id .. "Row"
	row.LayoutOrder = order
	row.Size = UDim2.new(1, 0, 0.29, 0)
	row.BackgroundColor3 = Color3.fromRGB(34, 58, 44)
	row.BackgroundTransparency = 0.2
	row.BorderSizePixel = 0
	row.Parent = parent

	local rowConstraint = Instance.new("UISizeConstraint")
	rowConstraint.MinSize = Vector2.new(0, 44)
	rowConstraint.MaxSize = Vector2.new(1000, 72)
	rowConstraint.Parent = row

	addCorner(row, 0.14)
	addPadding(row, 0.14, 0.03)

	local infoLabel = Instance.new("TextLabel")
	infoLabel.Name = "InfoLabel"
	infoLabel.Size = UDim2.fromScale(0.64, 1)
	infoLabel.Position = UDim2.fromScale(0, 0)
	infoLabel.BackgroundTransparency = 1
	infoLabel.Font = Enum.Font.Gotham
	infoLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	infoLabel.TextScaled = true
	infoLabel.TextWrapped = true
	infoLabel.TextXAlignment = Enum.TextXAlignment.Left
	infoLabel.Text = crop.Name .. " - " .. tostring(crop.SeedPrice) .. " monedas"
	infoLabel.Parent = row

	local buyBtn = makeButton(
		row,
		"BuyButton",
		"Comprar x1",
		Color3.fromRGB(58, 132, 82),
		Color3.fromRGB(255, 255, 255),
		0.18
	)
	buyBtn.AnchorPoint = Vector2.new(1, 0.5)
	buyBtn.Position = UDim2.fromScale(1, 0.5)
	buyBtn.Size = UDim2.fromScale(0.32, 0.88)

	return {
		CropId = crop.Id,
		Button = buyBtn,
	}
end

local function buildGui()
	local playerGui = player:WaitForChild("PlayerGui")

	local existing = playerGui:FindFirstChild("ShopGui")
	if existing then
		existing:Destroy()
	end

	buyEntries = {}

	local gui = Instance.new("ScreenGui")
	gui.Name = "ShopGui"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 11
	gui.Parent = playerGui

	local toggle = makeButton(
		gui,
		"ShopToggleButton",
		"Tienda",
		Color3.fromRGB(24, 42, 32),
		Color3.fromRGB(255, 214, 102),
		0.22
	)
	toggle.AnchorPoint = Vector2.new(1, 0)
	toggle.Position = UDim2.fromScale(0.98, 0.03)
	toggle.Size = UDim2.fromScale(0.16, 0.07)
	toggle.BackgroundTransparency = 0.2

	local toggleConstraint = Instance.new("UISizeConstraint")
	toggleConstraint.MinSize = Vector2.new(96, 36)
	toggleConstraint.MaxSize = Vector2.new(180, 56)
	toggleConstraint.Parent = toggle
	toggleButton = toggle

	local panel = Instance.new("Frame")
	panel.Name = "ShopPanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.52)
	panel.Size = UDim2.fromScale(0.52, 0.56)
	panel.BackgroundColor3 = Color3.fromRGB(24, 42, 32)
	panel.BackgroundTransparency = 0.15
	panel.BorderSizePixel = 0
	panel.Visible = false
	panel.Parent = gui
	shopPanel = panel

	local panelConstraint = Instance.new("UISizeConstraint")
	panelConstraint.MinSize = Vector2.new(280, 240)
	panelConstraint.MaxSize = Vector2.new(540, 420)
	panelConstraint.Parent = panel

	addCorner(panel, 0.05)
	addPadding(panel, 0.04, 0.04)

	local panelLayout = Instance.new("UIListLayout")
	panelLayout.SortOrder = Enum.SortOrder.LayoutOrder
	panelLayout.Padding = UDim.new(0.03, 0)
	panelLayout.Parent = panel

	local header = Instance.new("Frame")
	header.Name = "Header"
	header.LayoutOrder = 1
	header.Size = UDim2.fromScale(1, 0.13)
	header.BackgroundTransparency = 1
	header.Parent = panel

	local title = Instance.new("TextLabel")
	title.Name = "TitleLabel"
	title.Size = UDim2.fromScale(0.82, 1)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBold
	title.TextColor3 = Color3.fromRGB(255, 214, 102)
	title.TextScaled = true
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = "Tienda"
	title.Parent = header

	local closeBtn = makeButton(
		header,
		"CloseButton",
		"X",
		Color3.fromRGB(130, 52, 52),
		Color3.fromRGB(255, 255, 255),
		0.22
	)
	closeBtn.AnchorPoint = Vector2.new(1, 0.5)
	closeBtn.Position = UDim2.fromScale(1, 0.5)
	closeBtn.Size = UDim2.fromScale(0.12, 0.9)
	closeButton = closeBtn

	local list = Instance.new("ScrollingFrame")
	list.Name = "CropList"
	list.LayoutOrder = 2
	list.Size = UDim2.fromScale(1, 0.65)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 6
	list.CanvasSize = UDim2.fromOffset(0, 0)
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.Parent = panel

	local listLayout = Instance.new("UIListLayout")
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Padding = UDim.new(0.04, 0)
	listLayout.Parent = list

	for index, crop in CropConfig.GetAll() do
		table.insert(buyEntries, createCropRow(list, crop, index))
	end

	local sellBtn = makeButton(
		panel,
		"SellAllButton",
		"Vender todo",
		Color3.fromRGB(186, 134, 42),
		Color3.fromRGB(255, 255, 255),
		0.18
	)
	sellBtn.LayoutOrder = 3
	sellBtn.Size = UDim2.fromScale(1, 0.15)
	sellAllButton = sellBtn
end

local ShopController = {}

function ShopController.Init()
	buildGui()
end

function ShopController.Start()
	if started then
		return
	end
	started = true

	if toggleButton then
		toggleButton.Activated:Connect(function()
			if shopPanel then
				shopPanel.Visible = not shopPanel.Visible
			end
		end)
	end

	if closeButton then
		closeButton.Activated:Connect(function()
			if shopPanel then
				shopPanel.Visible = false
			end
		end)
	end

	for _, entry in buyEntries do
		entry.Button.Activated:Connect(function()
			Remotes.BuySeed:FireServer(entry.CropId, 1)
		end)
	end

	if sellAllButton then
		sellAllButton.Activated:Connect(function()
			Remotes.SellHarvest:FireServer()
		end)
	end
end

return ShopController
