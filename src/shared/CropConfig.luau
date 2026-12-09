--!strict
-- Configuracion de cultivos. Balance: el cultivo lento rinde mas por segundo
-- (musgo 0.50/s, flor de coral 0.75/s, hongo luminoso 1.10/s de ganancia),
-- para recompensar a quienes entran poco.

export type Crop = {
	Id: string,
	Name: string,
	GrowSeconds: number,
	SeedPrice: number,
	SellPrice: number,
	TurtleValue: number,
}

local CROPS: { Crop } = {
	{
		Id = "musgo",
		Name = "Musgo",
		GrowSeconds = 30,
		SeedPrice = 10,
		SellPrice = 25,
		TurtleValue = 5,
	},
	{
		Id = "flor_coral",
		Name = "Flor de Coral",
		GrowSeconds = 120,
		SeedPrice = 50,
		SellPrice = 140,
		TurtleValue = 20,
	},
	{
		Id = "hongo_luminoso",
		Name = "Hongo Luminoso",
		GrowSeconds = 300,
		SeedPrice = 150,
		SellPrice = 480,
		TurtleValue = 55,
	},
}

local byId: { [string]: Crop } = {}
for _, crop in CROPS do
	byId[crop.Id] = crop
end

local CropConfig = {}

function CropConfig.GetCrop(id: string): Crop?
	return byId[id]
end

function CropConfig.GetAll(): { Crop }
	return table.clone(CROPS)
end

return CropConfig
