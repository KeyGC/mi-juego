# Tortuga Errante - Documento de diseno (v0)

## Concepto
Simulador cooperativo de parcela. Cada servidor es una tortuga gigante que viaja.
Cada jugador tiene una parcela en su caparazon donde cultiva, coleccciona y decora.

## Bucle principal
1. Plantar / coleccionar en la parcela.
2. Esperar (temporizadores) y cosechar.
3. Vender o donar a la tortuga (meta del servidor).
4. Mejorar y decorar la parcela.
5. Visitar parcelas de otros jugadores.

## Meta cooperativa
Barra de comida de la tortuga. Al llenarse, viaja a un bioma nuevo (cielo, clima, semillas nuevas).

## Monetizacion (SIN pay-to-win)
- Permitido: skins de parcela, decoracion, mascotas cosmeticas, efectos, emotes, pase de temporada cosmetico, servidores privados, comodidad (mas espacio).
- Prohibido: vender poder, velocidad de progreso exclusiva o ventajas sobre otros jugadores.

## Primer prototipo (alcance)
- Parcelas por jugador (hecho: PlotService)
- Guardado de datos (hecho: DataService)
- Plantar y cosechar 1 tipo de cultivo
- Moneda y venta
- Barra de la tortuga (sin bioma nuevo todavia)

## Fuera de alcance por ahora
Mascotas, biomas, trading, tienda con Robux, UI bonita.