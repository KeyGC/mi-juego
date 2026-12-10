--!strict

export type CropAmounts = { [string]: number }
export type PlantData = {
	Id: number,
	CropId: string,
	PlantedAt: number,
	X: number,
	Z: number,
}

export type PlayerData = {
	Coins: number,
	Seeds: CropAmounts,
	Harvest: CropAmounts,
	TurtleDonated: number,
	Plants: { PlantData },
	NextPlantId: number,
}

return {}
