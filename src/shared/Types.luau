--!strict

export type CropAmounts = { [string]: number }
export type PlantData = {
	CropId: string,
	PlantedAt: number,
}

export type PlayerData = {
	Coins: number,
	Seeds: CropAmounts,
	Harvest: CropAmounts,
	TurtleDonated: number,
	Plants: { [string]: PlantData },
}

return {}
