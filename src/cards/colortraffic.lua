function clearColorTrafficDisplay()
	if ROUND and ROUND.colorTrafficImages then
		for i, v in pairs(ROUND.colorTrafficImages) do
			tfm.exec.removeImage(v)
		end
	end
	if ROUND then
		ROUND.colorTrafficImages = {}
	end
end

function showColorTrafficDisplay(p)
	if not p then
		clearColorTrafficDisplay()
	end
	if not ROUND or not ROUND.colorTrafficList or #ROUND.colorTrafficList == 0 then
		return
	end
	local side = (ROUND.portal and ROUND.portal.side) or "orange"
	local baseX = ROUND.traffic and 210 or 265
	ROUND.colorTrafficImages = ROUND.colorTrafficImages or {}
	for idx, color in ipairs(ROUND.colorTrafficList) do
		if idx > 4 then break end
		local colOff = math.floor((idx - 1) / 2)
		local rowOff = (idx - 1) % 2
		local qx = baseX - colOff * 52
		local qy = 195 + rowOff * 50
		local sprite = IMG.colorTraffic[side] and IMG.colorTraffic[side][color]
		if sprite then
			table.insert(ROUND.colorTrafficImages, tfm.exec.addImage(sprite, "!500", qx, qy, p))
		end
	end
end

function colortraffic(n)
	if ROUND.gameMode.hell and ROUND.accumulated then
		ROUND.accumulated = nil
		addBlockPoint(ROUND.chair[n].owner)
	end
	local pool = {"red", "blue", "yellow", "green"}
	local count = math.max(1, math.min(CONFIG.colorTrafficCount or 2, #pool))
	local chosen = {}
	local chosenMap = {}
	for i = 1, count do
		local c = table.remove(pool, math.random(#pool))
		table.insert(chosen, c)
		chosenMap[c] = true
	end
	ROUND.colorTraffic = chosenMap
	ROUND.colorTrafficList = chosen
	showColorTrafficDisplay()
	ROUND.chair[n].action = {
		name = "COLORTRAFFIC",
	}
	local styles = {
		orange = {
			red = {hex = "#ee1d29", key = "COLOR_RED", fx = 13},
			blue = {hex = "#006db8", key = "COLOR_BLUE", fx = 1},
			yellow = {hex = "#fdc02b", key = "COLOR_YELLOW", fx = 11},
			green = {hex = "#3da549", key = "COLOR_GREEN", fx = 9},
		},
		blue = {
			red = {hex = "#369aab", key = "COLOR_DARK_RED", fx = 1},
			blue = {hex = "#ff9e5a", key = "COLOR_DARK_BLUE", fx = 2},
			yellow = {hex = "#6156ff", key = "COLOR_DARK_YELLOW", fx = 29},
			green = {hex = "#9d55a7", key = "COLOR_DARK_GREEN", fx = 13},
		},
	}
	local side = (ROUND.portal and ROUND.portal.side) or "orange"
	local styleMap = styles[side] or styles.orange
	for i, v in pairs(tfm.get.room.playerList) do
		local parts = {}
		for _, color in ipairs(chosen) do
			local st = styleMap[color]
			if st then
				table.insert(parts, string.format("<font color='%s'><b>%s</b></font>", st.hex, translate(i, st.key)))
			end
		end
		local listText = ""
		if #parts == 1 then
			listText = parts[1]
		elseif #parts > 1 then
			listText = table.concat(parts, ", ", 1, #parts - 1) .. " " .. translate(i, "FORBIDEN_COLORS_JOIN") .. " " .. parts[#parts]
		end
		ui.addTextArea(71, "<p align='center'><font color='#ffffff' size='18px'>"..string.format(translate(i, "FORBIDEN_COLORS"), listText), i, 130, 240, 540, nil, 1, 1, 0.75, false)
	end
	local baseX = ROUND.traffic and 210 or 265
	for idx, color in ipairs(chosen) do
		if idx > 4 then break end
		local st = styleMap[color]
		if st then
			local colOff = math.floor((idx - 1) / 2)
			local rowOff = (idx - 1) % 2
			local x = baseX - colOff * 52 + 25
			local y = 195 + rowOff * 50 + 25
			explosion(st.fx, x, y, 15, 15)
		end
	end
	addFunctionTimer(function()
		if ROUND and ROUND.chair and ROUND.chair[n] then
			ROUND.chair[n].action = false
			ui.removeTextArea(71)
			passTurn()
			updateShadow(n)
		end
	end, 4000)
end
