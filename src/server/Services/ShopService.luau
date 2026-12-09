--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CropConfig = require(Shared:WaitForChild("CropConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local RateLimiter = require(script.Parent.Parent:WaitForChild("RateLimiter"))
local DataService = require(script.Parent:WaitForChild("DataService"))

local MAX_BUY_AMOUNT = 50

local ShopService = {}

-- Los precios siempre los calcula el servidor desde CropConfig.
-- cropId y amount llegan sin confiar desde el cliente: se validan aqui.
function ShopService.BuySeed(player: Player, cropId: any, amount: any): boolean
	if type(cropId) ~= "string" then
		return false
	end
	if type(amount) ~= "number" then
		return false
	end
	if amount ~= math.floor(amount) or amount < 1 or amount > MAX_BUY_AMOUNT then
		return false
	end

	local crop = CropConfig.GetCrop(cropId)
	if not crop then
		return false
	end

	if not DataService.TrySpendCoins(player, crop.SeedPrice * amount) then
		return false
	end
	DataService.AddSeeds(player, cropId, amount)
	return true
end

function ShopService.SellHarvest(player: Player): number
	local harvest = DataService.TakeAllHarvest(player)
	local total = 0
	for cropId, amount in harvest do
		local crop = CropConfig.GetCrop(cropId)
		if crop then
			total += crop.SellPrice * amount
		end
	end

	if total > 0 then
		DataService.AddCoins(player, total)
	end
	return total
end

function ShopService.Init()
	print("[ShopService] Init")
end

function ShopService.Start()
	Remotes.BuySeed.OnServerEvent:Connect(function(player: Player, cropId: any, amount: any)
		if type(cropId) ~= "string" or type(amount) ~= "number" then
			return
		end
		if not RateLimiter.Check(player, "BuySeed", 5) then
			return
		end
		ShopService.BuySeed(player, cropId, amount)
	end)
	Remotes.SellHarvest.OnServerEvent:Connect(function(player: Player)
		if not RateLimiter.Check(player, "SellHarvest", 3) then
			return
		end
		ShopService.SellHarvest(player)
	end)
end

return ShopService
