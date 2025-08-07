-- lua/docview.lua
local DocView = {}

DocView.config = {
  width = 80,
  height = 20,
  pinned = {},
  remove_go_to_links = true,
  update_delay = 100,
  window_type = "floating", -- "floating" or "split"
  split_position = "right",  -- "left", "right", "top", "bottom"
  buf_opts = {
    buftype = "nofile",
    bufhidden = "hide",
    swapfile = false,
    filetype = "docview"
  }
}

DocView.state = {
  buf = nil,
  win = nil,
  current_doc = nil,
  pinned = {},
  last_request_time = 0,
  pending_request = nil,
  render_scheduled = false
}

function DocView.setup(opts)
  DocView.config = vim.tbl_deep_extend("force", DocView.config, opts or {})
  vim.api.nvim_create_user_command("DocViewToggle", DocView.toggle, {})
  vim.api.nvim_create_user_command("DocViewPin", DocView.pin_current, {})
  vim.api.nvim_create_user_command("DocViewUnpin", DocView.unpin_current, {})
  vim.api.nvim_create_user_command("DocViewClear", DocView.clear_pinned, {})
end

function DocView.toggle()
  if DocView.state.win and vim.api.nvim_win_is_valid(DocView.state.win) then
    vim.api.nvim_win_close(DocView.state.win, true)
    DocView.state.win = nil
  else
    DocView.open_window()
    DocView.update_documentation()
  end
end

function DocView.open_window()
  -- Create buffer if it doesn't exist or is invalid
  if not DocView.state.buf or not vim.api.nvim_buf_is_valid(DocView.state.buf) then
    DocView.state.buf = vim.api.nvim_create_buf(false, true)
    for option, value in pairs(DocView.config.buf_opts) do
      vim.api.nvim_buf_set_option(DocView.state.buf, option, value)
    end
  end

  -- Handle different window types
  if DocView.config.window_type == "split" then
    DocView._open_split_window()
  else
    DocView._open_floating_window()
  end
end

function DocView._open_floating_window()
  local win_opts = {
    relative = "editor",
    width = DocView.config.width,
    height = DocView.config.height,
    row = 1,
    col = vim.o.columns - DocView.config.width - 1,
    style = "minimal",
    border = "rounded"
  }

  DocView.state.win = vim.api.nvim_open_win(DocView.state.buf, true, win_opts)
  vim.api.nvim_win_set_option(DocView.state.win, "wrap", true)
  vim.api.nvim_win_set_option(DocView.state.win, "linebreak", true)
end

function DocView._open_split_window()
  -- Save current window to return to it after creating split
  local original_win = vim.api.nvim_get_current_win()
  
  -- Create the split based on configuration
  local cmd = ""
  if DocView.config.split_position == "left" then
    cmd = "topleft vsp"
  elseif DocView.config.split_position == "right" then
    cmd = "botright vsp"
  elseif DocView.config.split_position == "top" then
    cmd = "topleft sp"
  elseif DocView.config.split_position == "bottom" then
    cmd = "botright sp"
  end
  
  -- Execute the split command
  vim.cmd(cmd)
  
  -- Get the newly created window
  local new_win = vim.api.nvim_get_current_win()
  DocView.state.win = new_win
  
  -- Set the buffer in the new window
  vim.api.nvim_win_set_buf(new_win, DocView.state.buf)
  
  -- Configure the window size
  if DocView.config.split_position == "left" or DocView.config.split_position == "right" then
    vim.cmd("vertical resize " .. DocView.config.width)
  else
    vim.cmd("resize " .. DocView.config.height)
  end
  
  -- Set window options
  vim.api.nvim_win_set_option(new_win, "wrap", true)
  vim.api.nvim_win_set_option(new_win, "linebreak", true)
  
  -- Move back to original window
  vim.api.nvim_set_current_win(original_win)
end

function DocView.update_documentation()
  if not DocView.state.win or not vim.api.nvim_win_is_valid(DocView.state.win) then
    return
  end

  local current_time = vim.loop.hrtime() / 1000000
  local time_since_last = current_time - DocView.state.last_request_time

  if DocView.state.pending_request then
    DocView.state.pending_request = nil
  end

  if time_since_last < DocView.config.update_delay then
    local delay = DocView.config.update_delay - time_since_last
    vim.defer_fn(function()
      if DocView.state.win and vim.api.nvim_win_is_valid(DocView.state.win) then
        DocView._perform_update()
      end
    end, delay)
    return
  end

  DocView._perform_update()
end

function DocView._perform_update()
  DocView.state.last_request_time = vim.loop.hrtime() / 1000000

  local cursor = vim.api.nvim_win_get_cursor(0)
  local params = {
    textDocument = vim.lsp.util.make_text_document_params(),
    position = { line = cursor[1] - 1, character = cursor[2] }
  }

  DocView.state.pending_request = vim.lsp.buf_request(0, "textDocument/hover", params, function(err, result, ctx, config)
    DocView.state.pending_request = nil
    
    if err or not result or not result.contents then 
      DocView.state.current_doc = nil
      DocView.schedule_render()
      return 
    end
    
    local doc = vim.lsp.util.convert_input_to_markdown_lines(result.contents)
    
    if DocView.config.remove_go_to_links then
      doc = DocView.remove_go_to_links(doc)
    end
    
    local symbol = DocView.get_current_symbol()
    local key = symbol .. ":" .. ctx.bufnr
    
    DocView.state.current_doc = {
      symbol = symbol,
      doc = doc,
      bufnr = ctx.bufnr
    }
    
    DocView.schedule_render()
  end)
end

function DocView.schedule_render()
  if DocView.state.render_scheduled then
    return
  end
  
  DocView.state.render_scheduled = true
  vim.schedule(function()
    DocView.state.render_scheduled = false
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
    elseif not in_code_block then
      if not line:match("^%s*[Gg]o to %[[^%]]+%]%(.+%)$") then
        table.insert(filtered_lines, line)
      end
    else
      table.insert(filtered_lines, line)
    end
  end
  
  return filtered_lines
end

function DocView.render_documentation()
  if not DocView.state.buf or not vim.api.nvim_buf_is_valid(DocView.state.buf) then
    return
  end

  local lines = {}
  local pinned_count = vim.tbl_count(DocView.state.pinned)
  local has_current = DocView.state.current_doc ~= nil
  
  -- Calculate available space differently for split windows
  local available_height
  if DocView.config.window_type == "split" and DocView.state.win and vim.api.nvim_win_is_valid(DocView.state.win) then
    available_height = vim.api.nvim_win_get_height(DocView.state.win) - 2
  else
    available_height = DocView.config.height - 2
  end
  
  local pinned_lines = available_height
  local current_lines = 0
  
  if has_current and pinned_count > 0 then
    pinned_lines = math.max(5, math.floor(available_height * 0.7))
    current_lines = available_height - pinned_lines
  elseif has_current then
    current_lines = available_height
  elseif pinned_count == 0 then
    lines = { "No documentation available" }
    vim.api.nvim_buf_set_lines(DocView.state.buf, 0, -1, false, lines)
    return
  end

  if pinned_count > 0 then
    local max_pinned_lines = pinned_lines / math.max(1, pinned_count)
    
    for key, doc_data in pairs(DocView.state.pinned) do
      lines = DocView.add_documentation(
        lines, 
        doc_data, 
        math.floor(max_pinned_lines), 
        true
      )
    end
  end

  if has_current then
    if pinned_count > 0 then
      table.insert(lines, "---")
    end
    
    lines = DocView.add_documentation(
      lines, 
      DocView.state.current_doc, 
      current_lines, 
      false
    )
  end

  vim.api.nvim_buf_set_lines(DocView.state.buf, 0, -1, false, lines)
end

function DocView.add_documentation(lines, doc_data, max_lines, is_pinned)
  local header = (is_pinned and " " or " ") .. doc_data.symbol
  table.insert(lines, header)
  
  local content_lines = vim.list_slice(doc_data.doc, 1, max_lines - 1)
  for _, line in ipairs(content_lines) do
    table.insert(lines, "  " .. line)
  end
  
  if #doc_data.doc > max_lines - 1 then
    table.insert(lines, "  ...")
  end
  
  table.insert(lines, "")
  return lines
end

function DocView.get_current_symbol()
  local word = vim.fn.expand("<cword>")
  local line = vim.api.nvim_get_current_line()
  local cursor = vim.api.nvim_win_get_cursor(0)
  
  local patterns = {
    {"[a-zA-Z_][a-zA-Z0-9_]*%.[a-zA-Z_][a-zA-Z0-9_]*", 0},
    {"[a-zA-Z_][a-zA-Z0-9_]*%([a-zA-Z0-9_, ]*%)", -1},
    {"[a-zA-Z_][a-zA-Z0-9_]*", 0}
  }
  
  for _, pattern in ipairs(patterns) do
    local p, offset = pattern[1], pattern[2]
    for match in line:gmatch(p) do
      local start_pos = line:find(match, 1, true)
      local end_pos = start_pos + #match - 1
      if cursor[2] + 1 >= start_pos and cursor[2] + 1 <= end_pos + offset then
        return match
      end
    end
  end
  
  return word
end

function DocView.pin_current()
  if not DocView.state.current_doc then
    vim.notify("No documentation to pin", vim.log.levels.WARN)
    return
  end

  local key = DocView.state.current_doc.symbol .. ":" .. DocView.state.current_doc.bufnr
  
  DocView.state.pinned[key] = vim.deepcopy(DocView.state.current_doc)
  DocView.schedule_render()
end

function DocView.unpin_current()
  local symbol = DocView.get_current_symbol()
  local key = symbol .. ":" .. vim.api.nvim_get_current_buf()
  
  if DocView.state.pinned[key] then
    DocView.state.pinned[key] = nil
    DocView.schedule_render()
  else
    vim.notify("Symbol not pinned: " .. symbol, vim.log.levels.INFO)
  end
end

function DocView.clear_pinned()
	DocView.state.pinned = {}
end

-- Setup cursor autocmds
local function setup_cursor_autocmds()
  local group = vim.api.nvim_create_augroup("DocView", { clear = true })
  
  vim.api.nvim_create_autocmd({"CursorMoved", "CursorMovedI"}, {
    group = group,
    callback = function()
      if DocView.state.win and vim.api.nvim_win_is_valid(DocView.state.win) then
        DocView.update_documentation()
      end
    end
  })
  
  vim.api.nvim_create_autocmd("InsertLeave", {
    group = group,
    callback = function()
      if DocView.state.win and vim.api.nvim_win_is_valid(DocView.state.win) then
        DocView.update_documentation()
      end
    end
  })
  
  -- Handle window resizing for floating windows
  vim.api.nvim_create_autocmd("VimResized", {
    group = group,
    callback = function()
      if DocView.state.win and vim.api.nvim_win_is_valid(DocView.state.win) 
         and DocView.config.window_type == "floating" then
        -- Reopen floating window in new position
        if DocView.state.win and vim.api.nvim_win_is_valid(DocView.state.win) then
          vim.api.nvim_win_close(DocView.state.win, true)
        end
        DocView.open_window()
      end
    end
  })
end

setup_cursor_autocmds()

return DocView
