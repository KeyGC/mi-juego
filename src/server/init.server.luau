--!strict
local Services = script:WaitForChild("Services")

local loaded: { [string]: any } = {}

for _, module in Services:GetChildren() do
    if module:IsA("ModuleScript") then
        local ok, result = pcall(require, module)
        if ok then
            loaded[module.Name] = result
        else
            warn("[Server] Error cargando " .. module.Name .. ": " .. tostring(result))
        end
    end
end

for _, service in loaded do
    if type(service) == "table" and service.Init then
        service.Init()
    end
end

for _, service in loaded do
    if type(service) == "table" and service.Start then
        task.spawn(service.Start)
    end
end

print("[Server] Servicios cargados:", #Services:GetChildren())