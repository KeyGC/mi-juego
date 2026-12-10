--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local CropConfig = require(Shared:WaitForChild("CropConfig"))
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Server = script.Parent.Parent
local Services = Server:WaitForChild("Services")
local RateLimiter = require(Server:WaitForChild("RateLimiter"))
local PlotService = require(Services:WaitForChild("PlotService"))
local DataService = require(Services:WaitForChild("DataService"))

local PlantingService = {}
local restoring: { [Player]: boolean } = {}

local function getOwnedPlot(player: Player): Model?
	local plot = PlotService.GetPlot(player)
	if not plot or plot:GetAttribute("OwnerUserId") ~= player.UserId then
		return nil
	end
	return plot
end

local function getObjects(plot: Model): Folder?
	local objects = plot:FindFirstChild("Objects")
	if objects and objects:IsA("Folder") then
		return objects
	end
	return nil
end

local function isFinite(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

local function getPlantPart(objects: Folder, plantId: number): BasePart?
	local plant = objects:FindFirstChild("Plant_" .. plantId)
	if plant and plant:IsA("BasePart") and plant:GetAttribute("PlantId") == plantId then
		return plant
	end
	return nil
end

local function createAnchor(plot: Model, plantData: Types.PlantData): BasePart?
	local objects = getObjects(plot)
	local base = plot.PrimaryPart
	if not objects or not base then
		return nil
	end
	local oldPlant = getPlantPart(objects, plantData.Id)
	if oldPlant then
		oldPlant:Destroy()
	end
	local anchor = Instance.new("Part")
	anchor.Name = "Plant_" .. plantData.Id
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = true
	anchor.Transparency = 1
	anchor.Size = Vector3.new(2, 2, 2)
	anchor.CFrame = base.CFrame
		* CFrame.new(plantData.X, base.Size.Y / 2 + anchor.Size.Y / 2, plantData.Z)
	anchor:SetAttribute("PlantId", plantData.Id)
	anchor:SetAttribute("CropId", plantData.CropId)
	anchor:SetAttribute("PlantedAt", plantData.PlantedAt)
	anchor:SetAttribute("X", plantData.X)
	anchor:SetAttribute("Z", plantData.Z)
	anchor.Parent = objects
	return anchor
end

local function restorePlants(player: Player)
	while player.Parent and not DataService.GetData(player) do
		task.wait(0.1)
	end
	if not player.Parent then
		return
	end

	local plot = getOwnedPlot(player)
	while player.Parent and not plot do
		task.wait(0.1)
		plot = getOwnedPlot(player)
	end
	if not plot then
		return
	end

	-- OwnerUserId cleanup runs through task.defer; yield so resetPlot finishes first.
	task.wait()
	local data = DataService.GetData(player)
	local objects = getObjects(plot)
	if not objects or not data or getOwnedPlot(player) ~= plot then
		return
	end

	restoring[player] = true
	local restored: { Types.PlantData } = {}
	for _, plantData in DataService.GetPlants(player) do
		if CropConfig.GetCrop(plantData.CropId) and createAnchor(plot, plantData) then
			table.insert(restored, plantData)
		end
	end
	restoring[player] = nil

	if #restored > 0 then
		task.wait(2)
		for _, plantData in restored do
			if player.Parent and getOwnedPlot(player) == plot then
				Remotes.PlotChanged:FireClient(
					player,
					plantData.Id,
					plantData.CropId,
					plantData.PlantedAt
				)
			end
		end
	end
end

local function resetPlot(plot: Model)
	local objects = getObjects(plot)
	if not objects then
		return
	end
	for _, object in objects:GetChildren() do
		if object:IsA("BasePart") and type(object:GetAttribute("PlantId")) == "number" then
			object:Destroy()
		end
	end
end

local function plantSeed(player: Player, cropId: any, x: any, z: any)
	if type(cropId) ~= "string" or type(x) ~= "number" or type(z) ~= "number" then
		return
	end
	if not isFinite(x) or not isFinite(z) or not RateLimiter.Check(player, "PlantSeed", 10) then
		return
	end
	if restoring[player] then
		return
	end
	local crop = CropConfig.GetCrop(cropId)
	local plot = getOwnedPlot(player)
	local data = DataService.GetData(player)
	local base = plot and plot.PrimaryPart
	local objects = plot and getObjects(plot)
	if not crop or not plot or not base or not objects or not data then
		return
	end
	local plantConfig = GameConfig.Plants
	local limit = GameConfig.Plots.Size / 2 - plantConfig.EdgeMargin
	if math.abs(x) > limit or math.abs(z) > limit then
		return
	end
	local activeCount = 0
	for _, plantData in DataService.GetPlants(player) do
		local dx = plantData.X - x
		local dz = plantData.Z - z
		if dx * dx + dz * dz < plantConfig.MinDistance * plantConfig.MinDistance then
			return
		end
		activeCount += 1
	end
	if activeCount >= plantConfig.MaxPerPlot or not DataService.TryTakeSeed(player, cropId) then
		return
	end
	local plantedAt = os.time()
	local plantId = DataService.AddPlant(player, cropId, plantedAt, x, z)
	if not plantId then
		DataService.AddSeeds(player, cropId, 1)
		return
	end
	local plantData: Types.PlantData =
		{ Id = plantId, CropId = cropId, PlantedAt = plantedAt, X = x, Z = z }
	if not createAnchor(plot, plantData) then
		DataService.RemovePlant(player, plantId)
		DataService.AddSeeds(player, cropId, 1)
		return
	end
	Remotes.PlotChanged:FireClient(player, plantId, cropId, plantedAt)
end

local function harvestCrop(player: Player, plantId: any)
	if type(plantId) ~= "number" or not isFinite(plantId) or plantId % 1 ~= 0 or plantId < 1 then
		return
	end
	if not RateLimiter.Check(player, "HarvestCrop", 10) or restoring[player] then
		return
	end
	local plot = getOwnedPlot(player)
	local objects = plot and getObjects(plot)
	local plant = objects and getPlantPart(objects, plantId)
	if not plant then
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
	DataService.RemovePlant(player, plantId)
	plant:Destroy()
	Remotes.PlotChanged:FireClient(player, plantId, nil, nil)
end

function PlantingService.Init()
	print("[PlantingService] Init")
end

function PlantingService.Start()
	Remotes.PlantSeed.OnServerEvent:Connect(plantSeed)
	Remotes.HarvestCrop.OnServerEvent:Connect(harvestCrop)
	Players.PlayerAdded:Connect(function(player)
		task.spawn(restorePlants, player)
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(restorePlants, player)
	end

	local plotsFolder = Workspace:WaitForChild("Plots", 10)
	if not plotsFolder then
		warn("[PlantingService] No se encontro Workspace.Plots")
		return
	end
	for _, child in plotsFolder:GetChildren() do
		if child:IsA("Model") then
			local plot = child
			plot:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
				task.defer(resetPlot, plot)
			end)
		end
	end
	print("[PlantingService] Plantado libre listo")
end

return PlantingService
