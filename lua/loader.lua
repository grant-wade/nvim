-- lua/loader.lua
local uv = vim and vim.uv or require("luv")

local M = {}

local SEP = package.config:sub(1, 1)

local function join(...)
	return table.concat({ ... }, SEP)
end

local function is_dir(path)
	local stat = uv.fs_stat(path)
	return stat and stat.type == "directory" or false
end

local function is_file(path)
	local stat = uv.fs_stat(path)
	return stat and stat.type == "file" or false
end

local function sanitize_basename(name)
	-- turn "my-plugin.lua" -> "my_plugin"
	name = name:gsub("%.lua$", "")
	name = name:gsub("[^%w_]+", "_")
	return name
end

local function notify(msg, level)
	if vim and vim.notify then
		vim.notify(msg, level or vim.log.levels.INFO)
	else
		-- fallback
		io.stderr:write((level or "INFO") .. ": " .. msg .. "\n")
	end
end

--- Preload a single file as a module.
local function preload_file(path, modname, overwrite)
	if (not overwrite) and package.preload[modname] then
		notify(("loader: package.preload['%s'] already set; skipping %s")
			:format(modname, path), vim.log.levels.WARN)
		return
	end

	local chunk, err = loadfile(path)
	if not chunk then
		notify(("loader: failed to load %s: %s"):format(path, err), vim.log.levels.ERROR)
		return
	end

	package.preload[modname] = function()
		return chunk()
	end
	if overwrite then
		package.loaded[modname] = nil
	end
end

--- Evaluate init.lua safely (errors surface but are annotated).
local function eval_init(path)
	local ok, err = pcall(dofile, path)
	if not ok then
		notify(("loader: error while evaluating %s:\n%s"):format(path, err), vim.log.levels.ERROR)
	end
end

--- Recursively search subdirectories for init.lua and evaluate them.
local function scan_inits(dir)
	local fd = uv.fs_scandir(dir)
	if not fd then return end
	while true do
		local name, typ = uv.fs_scandir_next(fd)
		if not name then break end
		local abs = join(dir, name)
		if typ == "directory" then
			local init = join(abs, "init.lua")
			if is_file(init) then
				eval_init(init)
			end
			-- recurse further to catch nested subdirs' init.lua too
			scan_inits(abs)
		end
	end
end

--- Load a folder
function M.load(folder, opts)
	opts = opts or {}
	local overwrite = not not opts.overwrite

	-- expand ~ and friends if in Neovim
	if vim and vim.fn and folder:match("^~") then
		folder = vim.fn.expand(folder)
	end

	if not is_dir(folder) then
		notify(("loader: '%s' is not a directory"):format(folder), vim.log.levels.ERROR)
		return
	end

	local fd = uv.fs_scandir(folder)
	if not fd then
		notify(("loader: cannot scan '%s'"):format(folder), vim.log.levels.ERROR)
		return
	end

	-- 1) Preload all top-level .lua files (excluding init.lua)
	while true do
		local name, typ = uv.fs_scandir_next(fd)
		if not name then break end
		local abs = join(folder, name)
		if typ == "file" and name:sub(-4) == ".lua" and name ~= "init.lua" then
			local base = sanitize_basename(name)
			local modname = opts.namespace and (opts.namespace .. "." .. base) or base
			preload_file(abs, modname, overwrite)
		end
	end

	-- 2) Recursively evaluate any subdir init.lua
	scan_inits(folder)
end

return M
