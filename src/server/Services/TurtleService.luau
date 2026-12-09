--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CropConfig = require(Shared:WaitForChild("CropConfig"))
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local RateLimiter = require(script.Parent.Parent:WaitForChild("RateLimiter"))
local DataService = require(script.Parent:WaitForChild("DataService"))

local GOAL = GameConfig.Turtle.FoodPerBiome

local food = 0
local biome = 1

local TurtleService = {}

local function isValidAmount(amount: any): boolean
	return type(amount) == "number" and amount == amount and amount > 0 and amount < math.huge
end

local function fireTurtleChanged(player: Player?)
	if player then
		Remotes.TurtleChanged:FireClient(player, food, GOAL, biome)
	else
		Remotes.TurtleChanged:FireAllClients(food, GOAL, biome)
	end
end

-- La donacion siempre se calcula en el servidor desde la cosecha real
-- del jugador (DataService) y TurtleValue (CropConfig). El cliente
-- no envia cantidades ni valores.
function TurtleService.DonateToTurtle(player: Player): number
	local harvest = DataService.TakeAllHarvest(player)
	local total = 0
	for cropId, amount in harvest do
		local crop = CropConfig.GetCrop(cropId)
		if crop and isValidAmount(amount) then
			total += crop.TurtleValue * amount
		end
	end

	-- Donar sin cosecha (o solo con cultivos desconocidos) no hace nada.
	if total <= 0 then
		return 0
	end

	DataService.AddTurtleDonated(player, total)

	food += total
	while food >= GOAL do
		food -= GOAL
		biome += 1
	end

	fireTurtleChanged()
	return total
end

local function onPlayerAdded(player: Player)
	task.spawn(function()
		task.wait(2)
		-- Si el jugador salio mientras esperabamos, no hacemos nada.
		if player.Parent ~= Players then
			return
		end
		fireTurtleChanged(player)
	end)
end

function TurtleService.Init()
	print("[TurtleService] Init")
end

function TurtleService.Start()
	Remotes.DonateToTurtle.OnServerEvent:Connect(function(player: Player)
		if not RateLimiter.Check(player, "DonateToTurtle", 3) then
			return
		end
		TurtleService.DonateToTurtle(player)
	end)
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
end

return TurtleService
