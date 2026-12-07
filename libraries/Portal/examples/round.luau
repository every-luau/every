--!strict
-- A round everyone sees, replicated by hand, with a team portal under it for each team that follows every change.

local RunService = game:GetService("RunService")

local Portal = require("../src")

if RunService:IsServer() then
	local round = Portal.server("Round")
		:set_data({ map = "Desert", time_left = 300, scores = { red = 0, blue = 0 } })
		:set_replication_filter("Blacklist")
		:build()
		:replicate()

	-- A team portal goes only to its players, under the round.
	local function team(name: string, players: { Player })
		return Portal.server("Team"):set_tags({ team = name }):set_data({ plan = "" }):set_parent(round):set_players(players):replicate_on_change():build()
	end

	-- The round is replicated by hand: a goal changes the score and the time, and clients get both at once.
	local function score(color: string, time_left: number)
		round:increment_value(`scores/{color}`, 1)
		round:set_value("time_left", time_left)
		round:replicate()
		round:perform_action("Scored", color)
	end

	round:observe_action("Scored", function(color)
		print(`{color} scored`)
	end)

	-- Destroying the round destroys the team portals under it, here and on clients.
	task.delay(300, function()
		round:destroy()
	end)

	return { team = team, score = score }
else
	local round = Portal.client("Round"):await()

	round:observe_values("scores", function(scores)
		print(`red {scores.red} - blue {scores.blue}`)
	end)

	round:observe_action("Scored", function(color)
		print(`{color} scored`)
	end)

	-- The team portal of this client, once it arrives.
	local ok, team = round:get_child("Team"):await()
	if ok then
		team:observe_value("plan", function(plan)
			print(`plan: {plan}`)
		end)
	end
end
