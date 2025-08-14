-- nvim options
vim.opt.number = true
vim.opt.relativenumber = true
vim.opt.signcolumn = "yes"
vim.opt.shiftwidth = 4
vim.opt.tabstop = 4
vim.opt.wrap = false
vim.opt.swapfile = false
vim.g.mapleader = " "
vim.g.maplocalleader = ","
vim.opt.winborder = "rounded"
vim.opt.cmdheight = 0

local config_dir = vim.fn.stdpath('config')
local settings = require("fennel").install().dofile(config_dir .. "/lua/settings.fnl")
local map = settings.map

-- configure some non-plugin keymap
map('<leader>o', ':source ~/.config/nvim/init.lua<CR>', 'Realod nvim config')
map('<leader>w', ':write<CR>', 'Write changes')
map('<leader>q', ':quit<CR>', 'Quit')

-- buffer prefix
map('<leader>bd', ':BufferClose<CR>', 'Buffer delete')
map('<leader>bp', ':BufferPin<CR>', 'Buffer pin')

map('<leader>vs', ':vs<CR>', 'Vertical Split')
map('<BS>', '<C-o>', 'Goto previous checkpoint')
map('<leader>r', vim.diagnostic.open_float, 'Error messages')
map('<leader>x', ':.lua<CR>', "Run Lua on line")
map('<leader>x', ':lua<CR>', "Run Lua on line", 'v')

-- next previous buffer
map('H', ':BufferPrevious<CR>', "Previous buffer")
map('L', ':BufferNext<CR>', "Next buffer")

map('<C-h>', '<C-w>h', "Previous Split")
map('<C-l>', '<C-w>l', "Next Split")
map('T', ':NvimTreeToggle<CR>', "Open File Tree")


-- add plugins with built in plugin manager nvim v0.12.*
vim.pack.add({
	{ src = "https://github.com/vague2k/vague.nvim" },
	{ src = "https://github.com/stevearc/oil.nvim" },
	{ src = "https://github.com/neovim/nvim-lspconfig" },
	{ src = "https://github.com/windwp/nvim-autopairs" },
	{ src = "https://github.com/nvim-lua/plenary.nvim" },
	{ src = "https://github.com/nvim-telescope/telescope.nvim" },
	{ src = "https://github.com/folke/lazydev.nvim" },
	{ src = "https://github.com/folke/which-key.nvim" },
	{ src = "https://github.com/nvim-tree/nvim-web-devicons" },
	{ src = "https://github.com/romgrk/barbar.nvim" },
	{ src = "https://github.com/nvim-tree/nvim-tree.lua" },
	-- { src = "https://github.com/Olical/conjure" },
	{ src = "https://github.com/bakpakin/fennel.vim" },
	{ src = "https://github.com/gpanders/nvim-parinfer" },
})

-- plugin setup
require("oil").setup()
require("nvim-autopairs").setup()
require("vague").setup({ transparent = true })
require("lazydev").setup()
require("barbar").setup()

require("nvim-tree").setup {
	view = {
		width = 24
	}
}

local cmdrun = require("cmdrun")
cmdrun.setup {
	split_width = 48,
	open_on_run = true,
}

map('<leader>zr', function() cmdrun.run { "zig", "build", "run" } end, "Zig [R]un")
map('<leader>zb', function() cmdrun.run { "zig", "build" } end, "Zig [B]uild")
map('<leader>zt', function() cmdrun.run { "zig", "build", "test" } end, "Zig [T]est")
map('<leader>cb', function() cmdrun.run { "./cbuild" } end, "cbuild")
map('<leader>cr', function() cmdrun.run { "./cbuild", "run" } end, "cbuild")
map('<leader>ct', function() cmdrun.toggle() end, "Toggle CmdRun Window")

local docview = require("docview")
docview.setup {
	-- window_type = "split",
	-- split_position = "right",
	width = 60
}
map("<leader>dv", docview.toggle, "Toggle DocView")
map("<leader>dp", docview.pin_current, "Pin current symbol")
map("<leader>du", docview.unpin_current, "Unpin current symbol")
map("<leader>dc", docview.clear_pinned, "Clear symbols")

vim.lsp.enable({ "lua_ls", "zls", "clangd", "fennel" })

-- basic completions from LSP
vim.api.nvim_create_autocmd('LspAttach', {
	callback = function(ev)
		local client = vim.lsp.get_client_by_id(ev.data.client_id)
		if client ~= nil and client:supports_method('textDocument/completion') then
			vim.lsp.completion.enable(true, client.id, ev.buf, { autotrigger = true })
		end
	end,
})
vim.cmd("set completeopt+=noselect")


local builtin = require("telescope.builtin")


map('<leader><leader>', builtin.find_files, 'Find files')
map('gd', builtin.lsp_definitions, 'Goto Definition')
map('gr', builtin.lsp_references, 'Goto References')
map('gi', builtin.lsp_implementations, 'Goto Implementations')
-- map('<leader>e', ":Oil<CR>", "Oil File Manager")
map('<leader>cf', vim.lsp.buf.format, "Format File")
map("<leader>sf", "<cmd>Telescope find_files<cr>", "Find File")
map("<leader>sb", "<cmd>Telescope buffers<cr>", "Find Buffer")
map("<leader>sg", "<cmd>Telescope live_grep<cr>", "Live Grep")

map("<leader>le", "<cmd>ConjureEval<cr>", "Evaluate Line")


-- set color scheme and statusline color to none
vim.cmd("colorscheme vague")
vim.cmd(":hi statusline guibg=NONE")

-- display diagnostic at end of line
vim.diagnostic.config({
	virtual_text = {
		prefix = '*',
		suffix = '',
	},
})

vim.api.nvim_create_autocmd('TextYankPost', {
	desc = 'Highlight when yanking text',
	group = vim.api.nvim_create_augroup('highlight-yank', { clear = true }),
	callback = function()
		vim.highlight.on_yank()
	end,
})


local wk = require("which-key")

-- helix preset puts which-key on the far right
wk.setup({
	preset = "helix"
})

-- configure which-key popup to display subcommands
wk.add({
	{ "<leader>z", group = "Zig" },
	{ "<leader>s", group = "Search" },
	{ "<leader>b", group = "Buffer" },
	{ "<leader>v", group = "View" },
	{ "<leader>c", group = "Code" },
	{ "<leader>d", group = "Docs" },
})
