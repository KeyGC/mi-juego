--!strict
-- Todos los RemoteEvents del juego se declaran aqui, en un solo lugar.
-- Para agregar uno nuevo, solo anade su nombre a la lista NAMES.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local NAMES = {
	-- PlantSeed(cropId: string, x: number, z: number) en coordenadas locales de la parcela.
	"PlantSeed",
	-- HarvestCrop(plantId: number)
	"HarvestCrop",
	-- SellHarvest()
	"SellHarvest",
	-- BuySeed(cropId: string, amount: number)
	"BuySeed",
	-- DonateToTurtle()
	"DonateToTurtle",
	-- StatsChanged(coins: number, seeds: tabla, harvest: tabla)
	"StatsChanged",
	-- PlotChanged(plantId: number, cropId: string?, plantedAt: number?); cropId nil indica que desaparecio.
	"PlotChanged",
	-- TurtleChanged(food: number, goal: number, biome: number)
	"TurtleChanged",
	-- Ping(): prueba de conectividad cliente-servidor.
	"Ping",
}

local folder: Folder

if RunService:IsServer() then
	folder = Instance.new("Folder")
	folder.Name = "Remotes"
	for _, name in NAMES do
		local remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = folder
	end
	folder.Parent = ReplicatedStorage
else
	folder = ReplicatedStorage:WaitForChild("Remotes") :: Folder
end

local Remotes: { [string]: RemoteEvent } = {}
for _, name in NAMES do
	Remotes[name] = folder:WaitForChild(name) :: RemoteEvent
end

return Remotes
