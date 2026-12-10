--!strict
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local CropConfig = require(Shared:WaitForChild("CropConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local STORE_NAME = "PlayerData_v1"
local AUTOSAVE_INTERVAL = 60
local MAX_RETRIES = 3

local store = DataStoreService:GetDataStore(STORE_NAME)
local cache: { [Player]: Types.PlayerData } = {}
local loaded: { [Player]: boolean } = {}
local statsChanged = Remotes.StatsChanged

local DataService = {}

local function isValidAmount(amount: number): boolean
	return amount == amount and amount >= 0 and amount < math.huge
end

local function copyCropAmounts(value: any): Types.CropAmounts
	local amounts: Types.CropAmounts = {}
	if type(value) ~= "table" then
		return amounts
	end

	for cropId, amount in value do
		if type(cropId) == "string" and type(amount) == "number" and isValidAmount(amount) then
			amounts[cropId] = amount
		end
	end
	return amounts
end

local function defaultData(): Types.PlayerData
	local firstCrop = CropConfig.GetAll()[1]
	local seeds: Types.CropAmounts = {}
	if firstCrop then
		seeds[firstCrop.Id] = 5
	end

	return {
		Coins = 0,
		Seeds = seeds,
		Harvest = {},
		TurtleDonated = 0,
		Plants = {},
		NextPlantId = 1,
	}
end

local function copyPlants(value: any): { Types.PlantData }
	local plants: { Types.PlantData } = {}
	if type(value) ~= "table" then
		return plants
	end

	for _, plant in value do
		if
			type(plant) == "table"
			and type(plant.Id) == "number"
			and isValidAmount(plant.Id)
			and plant.Id >= 1
			and plant.Id % 1 == 0
			and type(plant.CropId) == "string"
			and CropConfig.GetCrop(plant.CropId) ~= nil
			and type(plant.PlantedAt) == "number"
			and isValidAmount(plant.PlantedAt)
			and type(plant.X) == "number"
			and isValidAmount(math.abs(plant.X))
			and type(plant.Z) == "number"
			and isValidAmount(math.abs(plant.Z))
		then
			table.insert(plants, {
				Id = plant.Id,
				CropId = plant.CropId,
				PlantedAt = plant.PlantedAt,
				X = plant.X,
				Z = plant.Z,
			})
		end
	end
	return plants
end

local function normalizeData(result: any): Types.PlayerData
	local data = defaultData()
	if type(result) ~= "table" then
		return data
	end

	if type(result.Coins) == "number" and isValidAmount(result.Coins) then
		data.Coins = result.Coins
	end
	if type(result.Seeds) == "table" then
		data.Seeds = copyCropAmounts(result.Seeds)
	end
	if type(result.Harvest) == "table" then
		data.Harvest = copyCropAmounts(result.Harvest)
	end
	if type(result.TurtleDonated) == "number" and isValidAmount(result.TurtleDonated) then
		data.TurtleDonated = result.TurtleDonated
	end
	data.Plants = copyPlants(result.Plants)
	if
		type(result.NextPlantId) == "number"
		and result.NextPlantId >= 1
		and result.NextPlantId % 1 == 0
	then
		data.NextPlantId = result.NextPlantId
	end
	for _, plant in data.Plants do
		data.NextPlantId = math.max(data.NextPlantId, plant.Id + 1)
	end
	return data
end

local function withRetries(fn: () -> any): (boolean, any)
	local ok: boolean, result: any = false, nil
	for attempt = 1, MAX_RETRIES do
		ok, result = pcall(fn)
		if ok then
			return true, result
		end
		warn("[DataService] Intento " .. attempt .. " fallo: " .. tostring(result))
		task.wait(attempt * 2)
	end
	return false, result
end

local function keyFor(player: Player): string
	return "Player_" .. player.UserId
end

local function fireStatsChanged(player: Player, data: Types.PlayerData)
	statsChanged:FireClient(player, data.Coins, table.clone(data.Seeds), table.clone(data.Harvest))
end

local function createLeaderstats(player: Player, data: Types.PlayerData)
	local folder = Instance.new("Folder")
	folder.Name = "leaderstats"

	local coins = Instance.new("IntValue")
	coins.Name = "Coins"
	coins.Value = data.Coins
	coins.Parent = folder

	folder.Parent = player
end

local function updateLeaderstats(player: Player, data: Types.PlayerData)
	local leaderstats = player:FindFirstChild("leaderstats")
	local coinsValue = leaderstats and leaderstats:FindFirstChild("Coins")
	if coinsValue and coinsValue:IsA("IntValue") then
		coinsValue.Value = data.Coins
	end
end

local function loadData(player: Player)
	local ok, result = withRetries(function()
		return store:GetAsync(keyFor(player))
	end)

	if not ok then
		warn("[DataService] No se pudo cargar a " .. player.Name)
		player:Kick("No se pudieron cargar tus datos. Intenta de nuevo.")
		return
	end

	-- Si el jugador salio mientras cargaba, no hacemos nada
	if player.Parent ~= Players then
		return
	end

	local data = normalizeData(result)
	cache[player] = data
	loaded[player] = true
	createLeaderstats(player, data)
	fireStatsChanged(player, data)
	print("[DataService] Datos cargados de " .. player.Name .. " | Coins = " .. data.Coins)
end

local function saveData(player: Player)
	-- Solo guardamos si los datos se cargaron bien (evita pisar datos reales con los por defecto)
	if not loaded[player] then
		return
	end
	local data = cache[player]
	if not data then
		return
	end

	local ok = withRetries(function()
		store:SetAsync(keyFor(player), data)
	end)

	if ok then
		print("[DataService] Guardado: " .. player.Name .. " | Coins = " .. data.Coins)
	else
		warn("[DataService] NO se pudo guardar a " .. player.Name)
	end
end

local function onPlayerRemoving(player: Player)
	saveData(player)
	cache[player] = nil
	loaded[player] = nil
end

-- API publica para otros Services
function DataService.GetData(player: Player): Types.PlayerData?
	if not loaded[player] then
		return nil
	end
	return cache[player]
end

function DataService.AddCoins(player: Player, amount: number)
	if not isValidAmount(amount) then
		return
	end
	local data = DataService.GetData(player)
	if not data then
		return
	end
	data.Coins += amount
	updateLeaderstats(player, data)
	fireStatsChanged(player, data)
end

function DataService.AddSeeds(player: Player, cropId: string, amount: number)
	local data = DataService.GetData(player)
	if not data or not CropConfig.GetCrop(cropId) or not isValidAmount(amount) then
		return
	end
	data.Seeds[cropId] = (data.Seeds[cropId] or 0) + amount
	fireStatsChanged(player, data)
end

function DataService.AddHarvest(player: Player, cropId: string, amount: number)
	local data = DataService.GetData(player)
	if not data or not CropConfig.GetCrop(cropId) or not isValidAmount(amount) then
		return
	end
	data.Harvest[cropId] = (data.Harvest[cropId] or 0) + amount
	fireStatsChanged(player, data)
end

function DataService.TryTakeSeed(player: Player, cropId: string): boolean
	local data = DataService.GetData(player)
	if not data or not CropConfig.GetCrop(cropId) then
		return false
	end
	local count = data.Seeds[cropId] or 0
	if count < 1 then
		return false
	end
	data.Seeds[cropId] = count - 1
	fireStatsChanged(player, data)
	return true
end

function DataService.TakeAllHarvest(player: Player): Types.CropAmounts
	local data = DataService.GetData(player)
	if not data then
		return {}
	end
	local harvest = table.clone(data.Harvest)
	data.Harvest = {}
	fireStatsChanged(player, data)
	return harvest
end

function DataService.TrySpendCoins(player: Player, amount: number): boolean
	local data = DataService.GetData(player)
	if not data or not isValidAmount(amount) or data.Coins < amount then
		return false
	end
	data.Coins -= amount
	updateLeaderstats(player, data)
	fireStatsChanged(player, data)
	return true
end

function DataService.AddTurtleDonated(player: Player, amount: number)
	local data = DataService.GetData(player)
	if not data or not isValidAmount(amount) then
		return
	end
	data.TurtleDonated += amount
	fireStatsChanged(player, data)
end

function DataService.AddPlant(
	player: Player,
	cropId: string,
	plantedAt: number,
	x: number,
	z: number
): number?
	local data = DataService.GetData(player)
	if
		not data
		or type(cropId) ~= "string"
		or not CropConfig.GetCrop(cropId)
		or type(plantedAt) ~= "number"
		or not isValidAmount(plantedAt)
		or type(x) ~= "number"
		or not isValidAmount(math.abs(x))
		or type(z) ~= "number"
		or not isValidAmount(math.abs(z))
	then
		return nil
	end
	local plantId = data.NextPlantId
	data.NextPlantId += 1
	table.insert(
		data.Plants,
		{ Id = plantId, CropId = cropId, PlantedAt = plantedAt, X = x, Z = z }
	)
	return plantId
end

function DataService.RemovePlant(player: Player, plantId: number)
	local data = DataService.GetData(player)
	if not data then
		return
	end
	for index, plant in data.Plants do
		if plant.Id == plantId then
			table.remove(data.Plants, index)
			return
		end
	end
end

function DataService.GetPlants(player: Player): { Types.PlantData }
	local data = DataService.GetData(player)
	return data and data.Plants or {}
end

function DataService.Init()
	print("[DataService] Init")
end

function DataService.Start()
	Players.PlayerAdded:Connect(loadData)
	for _, player in Players:GetPlayers() do
		task.spawn(loadData, player)
	end

	Players.PlayerRemoving:Connect(onPlayerRemoving)

	game:BindToClose(function()
		for _, player in Players:GetPlayers() do
			saveData(player)
		end
	end)

	task.spawn(function()
		while true do
			task.wait(AUTOSAVE_INTERVAL)
			for _, player in Players:GetPlayers() do
				saveData(player)
			end
		end
	end)
end

return DataService
