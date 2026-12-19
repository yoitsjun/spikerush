-- Tells the server which screen you're on, when it changes (WatchService counts time on each, and
-- where people leave). The screens are PadNav's roots: every page, modal and panel that takes a
-- controller has one, so a new screen is counted without doing anything here.

local UserInputService = game:GetService("UserInputService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local State = require(script.Parent.State)

local WatchController = {}

local IDLE = 60 -- seconds without any input: not really on that screen
local REPEAT = 60 -- say it again this often, in case one was dropped

function WatchController.screen(mods, idleFor)
	if mods.LoungeMenu.isOpen() then
		return "AFK Lounge"
	elseif idleFor >= IDLE then
		return "Idle"
	elseif State.isPlaying then
		return State.match.practice and "Practising" or "Playing a match"
	elseif State.spectating then
		return "Spectating"
	end
	return mods.PadNav.showing() or "Other"
end

function WatchController.init(mods)
	local lastInput = os.clock()
	local function touched()
		lastInput = os.clock()
	end
	UserInputService.InputBegan:Connect(touched)
	UserInputService.InputChanged:Connect(touched)
	task.spawn(function()
		local remote = Net.get("Watch")
		local sent, at = nil, 0
		while true do
			task.wait(1)
			local ok, name = pcall(WatchController.screen, mods, os.clock() - lastInput)
			if ok and (name ~= sent or os.clock() - at > REPEAT) then
				sent, at = name, os.clock()
				remote:FireServer(name)
			end
		end
	end)
end

return WatchController
