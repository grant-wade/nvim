local DocView = {}

DocView.config = {
	width = 80,
	height = 20,
	remove_go_to_links = true,
	update_delay = 100,
	window_type = "floating", -- "floating" or "split"
	split_position = "right", -- "left", "right", "top", "bottom"
	buf_opts = {
		buftype = "nofile",
		bufhidden = "hide",
		swapfile = false,
		filetype = "docview",
	},
}

DocView.state = {
	buf = nil,
	win = nil,
	current_doc = nil,
	pinned = {},
	timer = nil,
	cancel_request = nil,
}

local ns = vim.api.nvim_create_namespace("docview")

local split_directions = {
	left = "left",
	right = "right",
	top = "above",
	bottom = "below",
}

local function find_buffer()
	if DocView.state.buf and vim.api.nvim_buf_is_valid(DocView.state.buf) then
		return DocView.state.buf
	end
	for _, buf in ipairs(vim.api.nvim_list_bufs()) do
		if vim.bo[buf].filetype == DocView.config.buf_opts.filetype then
			DocView.state.buf = buf
			return buf
		end
	end
end

local function find_window()
	local win = DocView.state.win
	if win and vim.api.nvim_win_is_valid(win) then
		return win
	end
	local buf = find_buffer()
	DocView.state.win = buf and vim.fn.win_findbuf(buf)[1] or nil
	return DocView.state.win
end

local function ensure_buffer()
	local buf = find_buffer()
	if buf then
		return buf
	end
	buf = vim.api.nvim_create_buf(false, true)
	for option, value in pairs(DocView.config.buf_opts) do
		vim.bo[buf][option] = value
	end
	pcall(vim.treesitter.start, buf, "markdown")
	DocView.state.buf = buf
	return buf
end

local function set_window_options(win)
	local wo = vim.wo[win]
	wo.wrap = true
	wo.linebreak = true
	wo.number = false
	wo.relativenumber = false
	wo.signcolumn = "no"
	wo.cursorline = false
	wo.conceallevel = 2
end

local function float_config()
	return {
		relative = "editor",
		width = DocView.config.width,
		height = DocView.config.height,
		row = 1,
		col = math.max(0, vim.o.columns - DocView.config.width - 1),
		style = "minimal",
	}
end

local function split_config()
	local position = DocView.config.split_position
	local config = { split = split_directions[position] or "right", win = -1 }
	if position == "top" or position == "bottom" then
		config.height = DocView.config.height
	else
		config.width = DocView.config.width
	end
	return config
end

function DocView.setup(opts)
	DocView.config = vim.tbl_deep_extend("force", DocView.config, opts or {})
	vim.api.nvim_create_user_command("DocViewToggle", DocView.toggle, {})
	vim.api.nvim_create_user_command("DocViewPin", DocView.pin_current, {})
	vim.api.nvim_create_user_command("DocViewUnpin", DocView.unpin_current, {})
	vim.api.nvim_create_user_command("DocViewClear", DocView.clear_pinned, {})
end

function DocView.toggle()
	local win = find_window()
	if win then
		pcall(vim.api.nvim_win_close, win, true)
		DocView.state.win = nil
	else
		DocView.open_window()
		DocView._perform_update()
	end
end

function DocView.open_window()
	local buf = ensure_buffer()
	local config = DocView.config.window_type == "split" and split_config() or float_config()
	DocView.state.win = vim.api.nvim_open_win(buf, false, config)
	set_window_options(DocView.state.win)
	DocView.render_documentation()
end

function DocView.update_documentation()
	if not find_window() then
		return
	end
	if not DocView.state.timer then
		DocView.state.timer = vim.uv.new_timer()
	end
	DocView.state.timer:stop()
	DocView.state.timer:start(DocView.config.update_delay, 0, vim.schedule_wrap(DocView._perform_update))
end

function DocView._perform_update()
	if not find_window() then
		return
	end
	local buf = vim.api.nvim_get_current_buf()
	if buf == DocView.state.buf then
		return
	end
	if #vim.lsp.get_clients({ bufnr = buf, method = "textDocument/hover" }) == 0 then
		return
	end
	if DocView.state.cancel_request then
		DocView.state.cancel_request()
	end

	local win = vim.api.nvim_get_current_win()
	local symbol = DocView.get_current_symbol()
	DocView.state.cancel_request = vim.lsp.buf_request_all(buf, "textDocument/hover", function(client)
		return vim.lsp.util.make_position_params(win, client.offset_encoding)
	end, function(results)
		DocView.state.cancel_request = nil
		local doc = {}
		for _, response in pairs(results) do
			local contents = response.result and response.result.contents
			if contents then
				local lines = vim.lsp.util.convert_input_to_markdown_lines(contents)
				if #doc > 0 and #lines > 0 then
					table.insert(doc, "---")
				end
				vim.list_extend(doc, lines)
			end
		end
		if DocView.config.remove_go_to_links then
			doc = DocView.remove_go_to_links(doc)
		end

		if vim.trim(table.concat(doc, "\n")) == "" then
			DocView.state.current_doc = nil
		else
			DocView.state.current_doc = {
				key = symbol .. ":" .. buf,
				symbol = symbol,
				doc = doc,
				bufnr = buf,
			}
		end
		DocView.render_documentation()
	end)
end

function DocView.remove_go_to_links(lines)
	local filtered_lines = {}
	local in_code_block = false

	for _, line in ipairs(lines) do
		if line:match("^```") then
			in_code_block = not in_code_block
			table.insert(filtered_lines, line)
		elseif in_code_block or not line:match("^%s*[Gg]o to %[[^%]]+%]%(.+%)$") then
			table.insert(filtered_lines, line)
		end
	end

	return filtered_lines
end

--- Appends `doc_data` to `lines` in at most `max_lines` lines and records its header row in `headers`.
local function add_documentation(lines, headers, doc_data, max_lines, is_pinned)
	table.insert(lines, (is_pinned and " " or " ") .. doc_data.symbol)
	table.insert(headers, #lines - 1)

	local body_lines = math.max(1, max_lines - 1)
	for _, line in ipairs(vim.list_slice(doc_data.doc, 1, body_lines)) do
		table.insert(lines, "  " .. line)
	end
	if #doc_data.doc > body_lines then
		table.insert(lines, "  ...")
	end
	table.insert(lines, "")
end

function DocView.render_documentation()
	local buf = find_buffer()
	if not buf then
		return
	end

	local win = find_window()
	local available_height = (win and vim.api.nvim_win_get_height(win) or DocView.config.height) - 2
	local pinned = DocView.state.pinned
	local current = DocView.state.current_doc
	local lines, headers = {}, {}

	if not current and #pinned == 0 then
		lines = { "No documentation available" }
	else
		local pinned_lines = available_height
		local current_lines = available_height
		if current and #pinned > 0 then
			pinned_lines = math.max(5, math.floor(available_height * 0.7))
			current_lines = available_height - pinned_lines
		end

		for _, doc_data in ipairs(pinned) do
			add_documentation(lines, headers, doc_data, math.floor(pinned_lines / #pinned), true)
		end
		if current then
			if #pinned > 0 then
				table.insert(lines, "---")
			end
			add_documentation(lines, headers, current, current_lines, false)
		end
	end

	vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
	vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
	for _, row in ipairs(headers) do
		vim.api.nvim_buf_set_extmark(buf, ns, row, 0, { line_hl_group = "Title" })
	end
end

function DocView.get_current_symbol()
	local line = vim.api.nvim_get_current_line()
	local col = vim.api.nvim_win_get_cursor(0)[2] + 1

	local patterns = {
		{ "[a-zA-Z_][a-zA-Z0-9_]*%.[a-zA-Z_][a-zA-Z0-9_]*", 0 },
		{ "[a-zA-Z_][a-zA-Z0-9_]*%([a-zA-Z0-9_, ]*%)", -1 },
		{ "[a-zA-Z_][a-zA-Z0-9_]*", 0 },
	}

	for _, entry in ipairs(patterns) do
		local pattern, offset = entry[1], entry[2]
		local init = 1
		while true do
			local first, last = line:find(pattern, init)
			if not first then
				break
			end
			if col >= first and col <= last + offset then
				return line:sub(first, last)
			end
			init = last + 1
		end
	end

	return vim.fn.expand("<cword>")
end

local function find_pinned(key)
	for i, doc_data in ipairs(DocView.state.pinned) do
		if doc_data.key == key then
			return i
		end
	end
end

function DocView.pin_current()
	local current = DocView.state.current_doc
	if not current then
		vim.notify("No documentation to pin", vim.log.levels.WARN)
		return
	end

	local index = find_pinned(current.key) or #DocView.state.pinned + 1
	DocView.state.pinned[index] = vim.deepcopy(current)
	DocView.render_documentation()
end

function DocView.unpin_current()
	local symbol = DocView.get_current_symbol()
	local index = find_pinned(symbol .. ":" .. vim.api.nvim_get_current_buf())

	if index then
		table.remove(DocView.state.pinned, index)
		DocView.render_documentation()
	else
		vim.notify("Symbol not pinned: " .. symbol, vim.log.levels.INFO)
	end
end

function DocView.clear_pinned()
	DocView.state.pinned = {}
	DocView.render_documentation()
end

local group = vim.api.nvim_create_augroup("DocView", { clear = true })

vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI", "InsertLeave" }, {
	group = group,
	callback = function()
		DocView.update_documentation()
	end,
})

vim.api.nvim_create_autocmd("VimResized", {
	group = group,
	callback = function()
		local win = find_window()
		if win and DocView.config.window_type ~= "split" then
			vim.api.nvim_win_set_config(win, float_config())
		end
	end,
})

return DocView
