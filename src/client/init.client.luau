--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Controllers = script.Parent:FindFirstChild("Controllers")
local loaded: { [string]: any } = {}

if Controllers then
	for _, module in Controllers:GetChildren() do
		if module:IsA("ModuleScript") then
			local ok, result = pcall(require, module)
			if ok then
				loaded[module.Name] = result
			else
				warn("[Client] Error cargando " .. module.Name .. ": " .. tostring(result))
			end
		end
	end
end

for _, controller in loaded do
	if type(controller) == "table" and controller.Init then
		controller.Init()
	end
end

for _, controller in loaded do
	if type(controller) == "table" and controller.Start then
		task.spawn(controller.Start)
	end
end

if Controllers then
	print("[Client] Controllers cargados:", #Controllers:GetChildren())
end
