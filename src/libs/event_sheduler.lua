local runtime = 0
local onEvent
do
	local os_time = os.time
	local math_floor = math.floor
	local runtime_check = 0
	local events = {}
	local scheduled = {_count = 0, _pointer = 1}
	local paused = false
	local runtime_threshold = 40
	local _paused = false

	-- Orçamento de runtime por jogador, para que um único jogador (ou poucos)
	-- spammando inputs não consiga consumir o orçamento global da sala e
	-- forçar a mensagem de "Processing...".
	-- Posição do argumento que contém o nome do jogador em cada evento de input.
	local INPUT_PLAYER_ARG = {
		Keyboard = 1, Mouse = 1, ChatCommand = 1, ChatMessage = 1,
		EmotePlayed = 1, TextAreaCallback = 2, PopupAnswer = 2,
	}
	-- Eventos em que o 4º argumento indica uma chamada interna do script
	-- (autoplay / bots / callbacks encadeados), que não devem ser limitadas.
	local INTERNAL_FLAG_ARG = {Mouse = true, TextAreaCallback = true}
	local player_threshold = 20 -- ms "cobrados" por jogador a cada ciclo de 4s (metade do global)
	local player_event_cost = 0.1 -- custo mínimo de cada evento (os.time tem resolução de 1ms)
	local player_block_time = 5000 -- tempo (ms) que os inputs ficam ignorados ao estourar
	local player_block_max = 30000 -- bloqueio máximo para quem reincide
	local player_strike_reset = 60000 -- reincidências são esquecidas após esse tempo
	local player_max_queued = 3 -- eventos de um jogador guardados enquanto a sala está pausada
	local player_paused_cost = 1 -- custo de cada input enviado enquanto a sala está pausada
	local pressure_threshold = 28 -- a partir desse runtime global a sala está "sob pressão"
	local pressure_player_limit = 5 -- sob pressão, inputs de quem já gastou isso na janela são ignorados
	local player_usage = {}
	local player_queued = {}
	local player_blocked = {}
	local player_strikes = {}
	local player_check = 0

	local function blockPlayer(player)
		local now = os_time()
		local strike = player_strikes[player]
		if not strike or strike.time + player_strike_reset < now then
			strike = {count = 0}
			player_strikes[player] = strike
		end
		strike.count = strike.count + 1
		strike.time = now
		player_usage[player] = 0
		player_blocked[player] = now + math.min(player_block_time * strike.count, player_block_max)
		tfm.exec.chatMessage("<r>"..translate(player, "SLOW_DOWN"), player)
	end

	local function chargePlayer(player, cost)
		local usage = (player_usage[player] or 0) + cost
		player_usage[player] = usage
		if usage >= player_threshold then
			blockPlayer(player)
		end
	end

	local function runScheduledEvents()
		local count, pointer = scheduled._count, scheduled._pointer

		local data
		while pointer <= count do
			data = scheduled[pointer]
			-- An event can have up to 5 arguments. In this case, this is faster than table.unpack.
			data[1](data[2], data[3], data[4], data[5], data[6])
			pointer = pointer + 1

			if runtime >= runtime_threshold then
				scheduled._count = count
				scheduled._pointer = pointer
				return false
			end
		end
		scheduled._pointer = pointer
		return true
	end

	--[[
	local function emergencyShutdown(limit_players, err)
		if limit_players then
			message = 'Game crashed :/ Please go to another room'
			tfm.exec.setRoomMaxPlayers(1)
		end
		room.requiredPlayers = 1000
		--genLobby()

		for _, event in next, events do
			event._count = 0
		end
	end]]--

	function onEvent(name, callback)
		local evt
		if events[name] then
			evt = events[name]
		else
			evt = {_count = 0}
			events[name] = evt

			-- An event can have up to 5 arguments. In this case, this is faster than `...`
			local function caller(when, a, b, c, d, e)
				for index = 1, evt._count do
					evt[index](a, b, c, d, e)

					if os_time() >= when then
						break
					end
				end
			end

			local schedule = name ~= "Loop"
			local player_arg = INPUT_PLAYER_ARG[name]
			local internal_flag = INTERNAL_FLAG_ARG[name]
			local done, result
			local event_fnc
			event_fnc = function(a, b, c, d, e)
				if ERROR then return false end
				local start = os_time()

				local player
				if player_arg and not (internal_flag and d) then
					player = player_arg == 1 and a or b
					if type(player) ~= "string" or (BOT and BOT[player]) then
						player = nil
					elseif player_blocked[player] then
						if player_blocked[player] > start then
							return false
						end
						player_blocked[player] = nil
					end
				end

				local this_check = math_floor(start / 4000)
				if player_check ~= this_check then
					-- janela própria, para não acumular durante as pausas (que duram 8s)
					player_check = this_check
					player_usage = {}
				end
				if runtime_check < this_check then
					runtime_check = this_check
					runtime = 0
					paused = false
					player_queued = {}

					if not runScheduledEvents() then
						runtime_check = this_check + 1
						paused = true
						return
					end

					if _paused then
						--message = 'Resuming game...'
						--tfm.exec.chatMessage('Resuming game...')
						ui.removeTextArea(9999999999999)
						ui.removeTextArea(9999999999998)
						_paused = false
					end
				elseif paused then
					if player then
						-- spammar durante a pausa também consome o orçamento do jogador
						chargePlayer(player, player_paused_cost)
					end
					if schedule then
						if player then
							-- não deixa um jogador encher a fila durante a pausa
							local queued = player_queued[player] or 0
							if queued >= player_max_queued then
								return false
							end
							player_queued[player] = queued + 1
						end
						scheduled._count = scheduled._count + 1
						scheduled[scheduled._count] = {event_fnc, a, b, c, d, e}
					end
					return
				end

				if player and runtime >= pressure_threshold and (player_usage[player] or 0) >= pressure_player_limit then
					-- sala perto de pausar: prioriza quem gastou pouco e descarta quem já gastou bastante
					chargePlayer(player, player_paused_cost)
					return false
				end

				-- os eventos atrasados já contabilizaram o próprio tempo; não cobrar de novo
				start = os_time()
				done, result = pcall(caller, start + runtime_threshold - runtime, a, b, c, d, e)
				if not done then
					--TFM.chatMessage(result)

					return stopScript(result, name, a, b, c, d, e)
				end

				local elapsed = os_time() - start
				runtime = runtime + elapsed

				if player then
					chargePlayer(player, elapsed + player_event_cost)
				end

				if runtime >= runtime_threshold then
					if not _paused then
						--message = 'Pausing game...'
						--tfm.exec.chatMessage('Pausing game...')
						ui.addTextArea(9999999999999, "", nil, 0, 0, 800, 400, nil, nil, 0.4, true)
						for i, v in pairs(PLAYER) do
							ui.addTextArea(9999999999998, "<p align='center'><font size='20px'>\n<j>"..translate(i, "PROCESSING"), i, 0, 0, 800, nil, nil, nil, 0.7, true)
						end
					end

					runtime_check = this_check + 1
					paused = true
					_paused = true
					scheduled._count = 0
					scheduled._pointer = 1
				end
			end

			_G["event" .. name] = event_fnc
		end

		evt._count = evt._count + 1
		evt[evt._count] = callback
	end
end