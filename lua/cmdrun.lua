if vim.g.loaded_cmdrun then
	return
end
vim.g.loaded_cmdrun = true

local M = {}

-- State
local state = {
	buf = nil,
	win = nil,
	term_job = nil,
	last_cmd = nil,
	split_width = 60,
	open_on_run = true,
}

local function is_buf_valid(buf)
	return buf and vim.api.nvim_buf_is_valid(buf)
end

local function is_win_valid(win)
	return win and vim.api.nvim_win_is_valid(win)
end

local function ensure_buffer()
	if is_buf_valid(state.buf) then
		return state.buf
	end
	local buf = vim.api.nvim_create_buf(false, true) -- scratch, nofile
	vim.api.nvim_buf_set_name(buf, "CmdRun Output")
	vim.bo[buf].buftype = "nofile"
	vim.bo[buf].swapfile = false
	vim.bo[buf].bufhidden = "hide"
	vim.bo[buf].modifiable = true
	vim.bo[buf].filetype = "cmdrun"
	state.buf = buf

	-- Keymaps local to the buffer (optional)
	-- q to close window
	vim.keymap.set("n", "q", function()
		M.toggle(false)
	end, { buffer = buf, nowait = true, silent = true })

	return buf
end

local function open_split(focus)
	local buf = ensure_buffer()

	-- If already visible, just focus
	if is_win_valid(state.win) and vim.api.nvim_win_get_buf(state.win) == buf then
		return state.win
	end

	-- Find if buffer is visible in any window
	for _, win in ipairs(vim.api.nvim_list_wins()) do
		if vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_buf(win) == buf then
			state.win = win
			return win
		end
	end

	-- Create right split
	vim.cmd("botright vsplit")
	state.win = vim.api.nvim_get_current_win()
	-- set width
	pcall(vim.api.nvim_win_set_width, state.win, state.split_width)

	vim.api.nvim_win_set_buf(state.win, buf)

	-- Window-local options
	vim.wo[state.win].number = false
	vim.wo[state.win].relativenumber = false
	vim.wo[state.win].cursorline = false
	vim.wo[state.win].wrap = false

	return state.win
end

local function close_split()
	if is_win_valid(state.win) then
		-- only close our owned window, keep buffer hidden
		pcall(vim.api.nvim_win_close, state.win, true)
	end
	state.win = nil
end

-- Toggle visibility of the output split
function M.toggle(force_open)
	if force_open == nil then
		if is_win_valid(state.win) then
			close_split()
		else
			open_split()
		end
	elseif force_open then
		open_split()
	else
		close_split()
	end
end

-- Append lines to buffer safely
local function append_to_buf(buf, lines)
	if not is_buf_valid(buf) then return end
	local mod = vim.bo[buf].modifiable
	vim.bo[buf].modifiable = true
	-- Insert at end
	vim.api.nvim_buf_set_lines(buf, -1, -1, false, lines)
	vim.bo[buf].modifiable = mod
end

-- Clear buffer
local function clear_buf(buf)
	if not is_buf_valid(buf) then return end
	local mod = vim.bo[buf].modifiable
	vim.bo[buf].modifiable = true
	vim.api.nvim_buf_set_lines(buf, 0, -1, false, {})
	vim.bo[buf].modifiable = mod
end

-- Run a command (array form) and stream output
function M.run(cmd)
	if type(cmd) ~= "table" or #cmd == 0 then
		vim.notify("[cmdrun] run() expects a list-like table, e.g. {'zig','build','run'}", vim.log.levels.ERROR)
		return
	end
	state.last_cmd = cmd

	local buf = ensure_buffer()
	if state.open_on_run then
		open_split()
	end
	clear_buf(buf)

	append_to_buf(buf, { "$ " .. table.concat(cmd, " ") })

	local stdout = vim.loop.new_pipe(false)
	local stderr = vim.loop.new_pipe(false)

	local function on_read_factory(prefix)
		return function(err, data)
			if err then
				vim.schedule(function()
					append_to_buf(buf, { prefix .. "ERR: " .. tostring(err) })
				end)
				return
			end
			if data then
				-- Split on CRLF/ LF
				local lines = {}
				for s in data:gmatch("([^\r\n]+)") do
					table.insert(lines, prefix .. s)
				end
				-- Handle trailing newline
				if data:sub(-1) == "\n" then
					-- Ensure a line break
					table.insert(lines, "")
				end
				vim.schedule(function()
					append_to_buf(buf, lines)
					-- Keep cursor at end if window is focused
					if is_win_valid(state.win) and vim.api.nvim_win_get_buf(state.win) == buf then
						local line_count = vim.api.nvim_buf_line_count(buf)
						pcall(vim.api.nvim_win_set_cursor, state.win, { line_count, 0 })
					end
				end)
			end
		end
	end

	local handle
	handle = vim.loop.spawn(cmd[1], { args = { unpack(cmd, 2) }, stdio = { nil, stdout, stderr } },
		function(code, signal)
			stdout:read_stop()
			stderr:read_stop()
			stdout:close()
			stderr:close()
			if handle and not handle:is_closing() then
				handle:close()
			end
			vim.schedule(function()
				append_to_buf(buf, { "", string.format("[exit %d] (signal %d)", code or -1, signal or 0) })
			end)
			state.term_job = nil
		end)

	if not handle then
		vim.notify("[cmdrun] Failed to start process: " .. vim.inspect(cmd), vim.log.levels.ERROR)
		return
	end

	state.term_job = handle
	stdout:read_start(on_read_factory(""))
	stderr:read_start(on_read_factory("[stderr] "))

	-- return buffer/window ids for convenience
	return { buf = buf, win = state.win }
end

-- User command entry point: :CmdRun {args...}
local function cmdrun_user_cmd(opts)
	local args = opts.fargs or {}
	if #args == 0 then
		vim.notify("[cmdrun] Usage: :CmdRun {cmd} [args...]", vim.log.levels.WARN)
		return
	end
	M.run(args)
end

function M.setup(opts)
	opts = opts or {}
	if type(opts.split_width) == "number" then
		state.split_width = opts.split_width
	end
	if type(opts.open_on_run) == "boolean" then
		state.open_on_run = opts.open_on_run
	end

	-- Create user command once
	vim.api.nvim_create_user_command("CmdRun", cmdrun_user_cmd, {
		nargs = "+",
		complete = "shellcmd",
	})
end

return M
