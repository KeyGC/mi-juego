--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CropConfig = require(Shared:WaitForChild("CropConfig"))
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Server = script.Parent.Parent
local Services = Server:WaitForChild("Services")
local PlotService = require(Services:WaitForChild("PlotService"))
local DataService = require(Services:WaitForChild("DataService"))

local PlantingService = {}
local slotsPerSide = GameConfig.Plots.SlotsPerSide
local slotCount = slotsPerSide * slotsPerSide

local function getOwnedPlot(player: Player): Model?
	local plot = PlotService.GetPlot(player)
	if not plot or plot:GetAttribute("OwnerUserId") ~= player.UserId then
		return nil
	end
	return plot
end

local function ensureSlots(plot: Model): Folder?
	local objects = plot:FindFirstChild("Objects")
	local base = plot.PrimaryPart
	if not objects or not objects:IsA("Folder") or not base then
		return nil
	end

	local spacing = math.min(8, (base.Size.X - 8) / slotsPerSide)
	local startOffset = -((slotsPerSide - 1) * spacing) / 2
	for index = 1, slotCount do
		local name = "Slot_" .. index
		local slot = objects:FindFirstChild(name)
		if not slot then
			local row = math.floor((index - 1) / slotsPerSide)
			local column = (index - 1) % slotsPerSide
			local part = Instance.new("Part")
			part.Name = name
			part.Anchored = true
			part.Size = Vector3.new(spacing - 1, 0.5, spacing - 1)
			part.Material = Enum.Material.Ground
			part.Color = Color3.fromRGB(117, 85, 58)
			part.CFrame = base.CFrame
				* CFrame.new(
					startOffset + column * spacing,
					base.Size.Y / 2 + part.Size.Y / 2,
					startOffset + row * spacing
				)
			part:SetAttribute("SlotIndex", index)
			part.Parent = objects
		end
	end
	return objects
end

local function getSlot(plot: Model, index: number): BasePart?
	if index ~= index or index % 1 ~= 0 or index < 1 or index > slotCount then
		return nil
	end
	local objects = ensureSlots(plot)
	local slot = objects and objects:FindFirstChild("Slot_" .. index)
	if slot and slot:IsA("BasePart") and slot:GetAttribute("SlotIndex") == index then
		return slot
	end
	return nil
end

local function getPlant(slot: BasePart): BasePart?
	local plant = slot:FindFirstChild("CropPlant")
	if plant and plant:IsA("BasePart") then
		return plant
	end
	return nil
end

-- Deja la parcela lista para un nuevo dueno: slots completos y sin plantas
local function resetPlot(plot: Model)
	local objects = ensureSlots(plot)
	if not objects then
		return
	end
	for _, slot in objects:GetChildren() do
		local plant = slot:FindFirstChild("CropPlant")
		if plant then
			plant:Destroy()
		end
	end
end

local function plantSeed(player: Player, cropId: any, slotIndex: any)
	if type(cropId) ~= "string" or type(slotIndex) ~= "number" then
		return
	end
	local crop = CropConfig.GetCrop(cropId)
	local plot = getOwnedPlot(player)
	if not crop or not plot then
		return
	end
	local slot = getSlot(plot, slotIndex)
	if not slot or getPlant(slot) then
		return
	end
	if not DataService.TryTakeSeed(player, cropId) then
		return
	end

	local plantedAt = os.time()
	local plant = Instance.new("Part")
	plant.Name = "CropPlant"
	plant.Anchored = true
	plant.Size = Vector3.new(1.5, 2, 1.5)
	plant.Material = Enum.Material.Grass
	plant.Color = Color3.fromRGB(72, 145, 74)
	plant.CFrame = slot.CFrame * CFrame.new(0, slot.Size.Y / 2 + plant.Size.Y / 2, 0)
	plant:SetAttribute("CropId", cropId)
	plant:SetAttribute("PlantedAt", plantedAt)
	plant.Parent = slot
	Remotes.PlotChanged:FireClient(player, slotIndex, cropId, plantedAt)
end

local function harvestCrop(player: Player, slotIndex: any)
	if type(slotIndex) ~= "number" then
		return
	end
	local plot = getOwnedPlot(player)
	if not plot then
		return
	end
	local slot = getSlot(plot, slotIndex)
	local plant = slot and getPlant(slot)
	if not slot or not plant then
		return
	end
	local cropId = plant:GetAttribute("CropId")
	local plantedAt = plant:GetAttribute("PlantedAt")
	if type(cropId) ~= "string" or type(plantedAt) ~= "number" then
		return
	end
	local crop = CropConfig.GetCrop(cropId)
	if not crop or os.time() - plantedAt < crop.GrowSeconds then
		return
	end

	DataService.AddHarvest(player, cropId, 1)
	plant:Destroy()
	Remotes.PlotChanged:FireClient(player, slotIndex, nil, nil)
end

function PlantingService.Init()
	print("[PlantingService] Init")
end

function PlantingService.Start()
	Remotes.PlantSeed.OnServerEvent:Connect(plantSeed)
	Remotes.HarvestCrop.OnServerEvent:Connect(harvestCrop)

	local plotsFolder = Workspace:WaitForChild("Plots", 10)
	if not plotsFolder then
		warn("[PlantingService] No se encontro Workspace.Plots")
		return
	end

	for _, child in plotsFolder:GetChildren() do
		if child:IsA("Model") then
			local plot = child
			ensureSlots(plot)
			plot:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
				-- defer: se ejecuta despues de que PlotService termine de limpiar la parcela
				task.defer(resetPlot, plot)
			end)
		end
	end
	print("[PlantingService] Slots creados")
end

return PlantingService
