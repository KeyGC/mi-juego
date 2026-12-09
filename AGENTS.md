# Reglas del proyecto (Roblox + Rojo)

## Estructura
- src/server -> ServerScriptService.Server (Services en src/server/Services)
- src/client -> StarterPlayerScripts.Client
- src/shared -> ReplicatedStorage.Shared
- default.project.json mapea las carpetas. No editar sin avisar.

## Reglas obligatorias
1. Todos los archivos .luau empiezan con --!strict.
2. El servidor valida TODO (dinero, dano, inventario). Nunca confiar en el cliente.
3. Los RemoteEvents se declaran solo en src/shared/Remotes.luau.
4. Cada Service es un ModuleScript en src/server/Services con funciones Init() y Start().
5. Un modulo, una responsabilidad. Archivos cortos.
6. No usar APIs obsoletas: usar task.wait / task.spawn, no wait / spawn.
7. No crear ni editar objetos en Studio que deban ir en codigo.

## Forma de trabajar
- Hacer solo lo que se pide. No refactorizar archivos no mencionados.
- Entregar archivos completos, no fragmentos.
- Explicar en maximo 3 lineas que se cambio.
## Juego: Tortuga Errante
- Lee docs/GDD.md antes de crear funciones nuevas. No agregar nada que sea pay-to-win.
- Las constantes van en src/shared/GameConfig.luau.
- PlotService.GetPlot(player) devuelve la parcela (Model) del jugador. Los objetos del jugador van en plot.Objects.
- DataService.GetData(player) y DataService.AddCoins(player, n) manejan los datos y las monedas.
## Flujo de trabajo con issues
- Trabajar SOLO en la issue asignada. Una rama y un PR por issue: agent/Txx-nombre.
- Solo editar los archivos listados en la issue. Si necesitas otro, detente y comentalo en la issue.
- Antes del commit: stylua SOLO sobre los archivos que modificaste (ejemplo: stylua src/shared/CropConfig.luau). Nunca stylua src completo.
- No mergear tu propio PR. Lo revisa y prueba el humano en Studio.

## Dueno de cada archivo compartido (nadie mas lo edita)
- src/shared/Remotes.luau -> T03
- src/shared/CropConfig.luau -> T02
- src/shared/Types.luau y DataService.luau -> T01 (luego T09)
- src/shared/GameConfig.luau -> T04 (luego T10)
- src/client/init.client.luau -> T03
## Verificacion sin Studio
- Los agentes no pueden probar en Studio. Antes de entregar, revisa que cada propiedad, metodo o evento de Roblox que uses exista con ese nombre exacto (ejemplo: KeyboardKeyCode, no KeyboardCode).
- Los Services se inicializan en un orden no garantizado: crear cosas que dependen de otro Service en Start(), no en Init().
- Al terminar, escribe en el PR que debe probar el humano en Studio.