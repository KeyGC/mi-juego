--!strict
local Players = game:GetService("Players")

local WINDOW_SECONDS = 1
local requestsByPlayer: { [Player]: { [string]: { number } } } = {}

local RateLimiter = {}

function RateLimiter.Check(player: Player, key: string, maxPerSecond: number): boolean
	local now = os.clock()
	local playerRequests = requestsByPlayer[player]
	if not playerRequests then
		playerRequests = {}
		requestsByPlayer[player] = playerRequests
	end

	local requestTimes = playerRequests[key]
	if not requestTimes then
		requestTimes = {}
		playerRequests[key] = requestTimes
	end

	local firstValidIndex = 1
	while
		firstValidIndex <= #requestTimes
		and now - requestTimes[firstValidIndex] >= WINDOW_SECONDS
	do
		firstValidIndex += 1
	end
	if firstValidIndex > 1 then
		for index = firstValidIndex, #requestTimes do
			requestTimes[index - firstValidIndex + 1] = requestTimes[index]
		end
		for index = #requestTimes, #requestTimes - firstValidIndex + 2, -1 do
			requestTimes[index] = nil
		end
	end

	if #requestTimes >= maxPerSecond then
		return false
	end

	table.insert(requestTimes, now)
	return true
end

Players.PlayerRemoving:Connect(function(player: Player)
	requestsByPlayer[player] = nil
end)

return RateLimiter
