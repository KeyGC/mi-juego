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