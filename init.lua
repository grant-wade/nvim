
local loader = require("loader")
loader.load(vim.fn.stdpath("config") .. "/lua/plugins", {
	overwrite = true
})

local config_path = vim.fn.stdpath("config")
local fennel = require("fennel").install()

fennel.dofile(config_path .. "/settings.fnl")

-- display diagnostic at end of line
vim.diagnostic.config({
	virtual_text = {
		prefix = '*',
		suffix = '',
	},
})


vim.api.nvim_create_autocmd('LspAttach', {
	group = vim.api.nvim_create_augroup('lsp-completion', { clear = true }),
	callback = function(ev)
		local client = vim.lsp.get_client_by_id(ev.data.client_id)
		if client ~= nil and client:supports_method('textDocument/completion') then
			vim.lsp.completion.enable(true, client.id, ev.buf, { autotrigger = true })
		end
	end,
})

vim.api.nvim_create_autocmd('TextYankPost', {
	desc = 'Highlight when yanking text',
	group = vim.api.nvim_create_augroup('highlight-yank', { clear = true }),
	callback = function()
		vim.hl.on_yank()
	end,
})
