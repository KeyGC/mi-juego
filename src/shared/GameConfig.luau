--!strict
-- Constantes del juego. Cambiar numeros aqui, no dentro de los Services.

return {
	Plots = {
		Count = 12, -- maximo de jugadores con parcela por servidor
		Size = 40, -- lado de cada parcela (studs)
		Radius = 90, -- distancia al centro
		Height = 1, -- grosor de la parcela
	},
	Plants = {
		MinDistance = 2.5,
		MaxPerPlot = 60,
		EdgeMargin = 2,
	},
	Turtle = {
		FoodPerBiome = 200, -- comida total del servidor para pasar de bioma
	},
}
