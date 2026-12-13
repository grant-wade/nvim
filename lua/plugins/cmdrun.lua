local M = {}

local state = {
	buf = nil,
	win = nil,
	job = nil,
	run_id = 0,
	last_cmd = nil,
	output = {},
	split_width = 60,
	open_on_run = true,
}

local ns = vim.api.nvim_create_namespace("cmdrun")

local function is_buf_valid(buf)
	return buf ~= nil and vim.api.nvim_buf_is_valid(buf)
end

local function is_win_valid(win)
	return win ~= nil and vim.api.nvim_win_is_valid(win)
end

local function find_output_buffer()
	for _, buf in ipairs(vim.api.nvim_list_bufs()) do
		if vim.bo[buf].filetype == "cmdrun" then
			return buf
		end
	end
end

local function ensure_buffer()
	if is_buf_valid(state.buf) then
		return state.buf
	end
	local buf = find_output_buffer()
	if not buf then
		buf = vim.api.nvim_create_buf(false, true)
		vim.api.nvim_buf_set_name(buf, "CmdRun Output")
		vim.bo[buf].bufhidden = "hide"
		vim.bo[buf].modifiable = false
		vim.bo[buf].filetype = "cmdrun"
	end
	vim.keymap.set("n", "q", function()
		M.toggle(false)
	end, { buffer = buf, nowait = true, silent = true })
	state.buf = buf
	return buf
end

local function open_split()
	local buf = ensure_buffer()
	if is_win_valid(state.win) and vim.api.nvim_win_get_buf(state.win) == buf then
		return state.win
	end
	local shown = vim.fn.win_findbuf(buf)
	if #shown > 0 then
		state.win = shown[1]
		return state.win
	end
	local win = vim.api.nvim_open_win(buf, false, { split = "right", win = -1, width = state.split_width })
	vim.wo[win].number = false
	vim.wo[win].relativenumber = false
	vim.wo[win].signcolumn = "no"
	vim.wo[win].cursorline = false
	vim.wo[win].wrap = true
	state.win = win
	return win
end

local function close_split()
	if is_win_valid(state.win) then
		pcall(vim.api.nvim_win_close, state.win, true)
	end
	state.win = nil
end

--- `force_open` is nil to toggle, true to open, false to close.
function M.toggle(force_open)
	if force_open == nil then
		force_open = not is_win_valid(state.win)
	end
	if force_open then
		open_split()
	else
		close_split()
	end
end

local function set_lines(buf, first, last, lines)
	vim.bo[buf].modifiable = true
	vim.api.nvim_buf_set_lines(buf, first, last, false, lines)
	vim.bo[buf].modifiable = false
end

local function follow_output()
	local win = state.win
	if is_win_valid(win) and win ~= vim.api.nvim_get_current_win() and vim.api.nvim_win_get_buf(win) == state.buf then
		vim.api.nvim_win_set_cursor(win, { vim.api.nvim_buf_line_count(state.buf), 0 })
	end
end

local function append(id, lines, hl_group)
	if id ~= state.run_id or not is_buf_valid(state.buf) then
		return
	end
	vim.list_extend(state.output, lines)
	set_lines(state.buf, -1, -1, lines)
	if hl_group then
		local last = vim.api.nvim_buf_line_count(state.buf) - 1
		vim.api.nvim_buf_set_extmark(state.buf, ns, last, 0, { line_hl_group = hl_group })
	end
	follow_output()
end

local function line_reader(id)
	local partial = ""
	return function(err, data)
		if err then
			vim.schedule(function()
				append(id, { "[cmdrun] " .. err }, "DiagnosticError")
			end)
		elseif data then
			local lines = vim.split(partial .. data, "\n", { plain = true })
			partial = table.remove(lines)
			if #lines > 0 then
				vim.schedule(function()
					append(id, lines)
				end)
			end
		elseif partial ~= "" then
			local rest = partial
			partial = ""
			vim.schedule(function()
				append(id, { rest })
			end)
		end
	end
end

local function update_quickfix(title)
	local parsed = vim.fn.getqflist({ lines = state.output, efm = vim.o.errorformat }).items
	local items = vim.tbl_filter(function(item)
		return item.valid == 1
	end, parsed)
	local context = vim.fn.getqflist({ context = 0 }).context
	local owned = type(context) == "table" and context.cmdrun == true
	if #items > 0 or owned then
		vim.fn.setqflist({}, owned and "r" or " ", { title = title, items = items, context = { cmdrun = true } })
	end
	return #items
end

local function finish(id, title, code, signal)
	if id ~= state.run_id then
		return
	end
	state.job = nil
	local count = update_quickfix(title)
	local status = signal ~= 0 and ("[signal %d]"):format(signal) or ("[exit %d]"):format(code)
	if count > 0 then
		status = status .. (" %d quickfix %s"):format(count, count == 1 and "entry" or "entries")
	end
	append(id, { "", status }, code == 0 and signal == 0 and "DiagnosticOk" or "DiagnosticError")
end

--- `cmd` is a list of program and arguments, e.g. {"zig", "build", "run"}.
function M.run(cmd)
	if type(cmd) ~= "table" or #cmd == 0 then
		vim.notify("[cmdrun] run() expects a list-like table, e.g. {'zig','build','run'}", vim.log.levels.ERROR)
		return
	end
	state.run_id = state.run_id + 1
	local id = state.run_id
	if state.job then
		state.job:kill("sigterm")
		state.job = nil
	end
	state.last_cmd = cmd
	state.output = {}

	local buf = ensure_buffer()
	if state.open_on_run then
		open_split()
	end
	local title = "$ " .. table.concat(cmd, " "):gsub("\n", " ")
	vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
	set_lines(buf, 0, -1, { title })

	local ok, job = pcall(vim.system, cmd, {
		text = true,
		stdout = line_reader(id),
		stderr = line_reader(id),
	}, function(result)
		vim.schedule(function()
			finish(id, title, result.code, result.signal)
		end)
	end)
	if not ok then
		append(id, { "", "[cmdrun] " .. tostring(job):gsub("^.-:%d+: ", "") }, "DiagnosticError")
		return
	end
	state.job = job
	return { buf = buf, win = state.win }
end

function M.rerun()
	if not state.last_cmd then
		vim.notify("[cmdrun] No command has been run yet", vim.log.levels.WARN)
		return
	end
	M.run(state.last_cmd)
end

function M.stop()
	if state.job then
		state.job:kill("sigterm")
	end
end

local function cmdrun_user_cmd(opts)
	M.run(opts.fargs)
end

function M.setup(opts)
	opts = opts or {}
	if type(opts.split_width) == "number" then
		state.split_width = opts.split_width
	end
	if type(opts.open_on_run) == "boolean" then
		state.open_on_run = opts.open_on_run
	end

	vim.api.nvim_create_user_command("CmdRun", cmdrun_user_cmd, {
		nargs = "+",
		complete = "shellcmd",
	})
	vim.api.nvim_create_user_command("CmdRunRerun", M.rerun, {})
	vim.api.nvim_create_user_command("CmdRunStop", M.stop, {})
end

return M
