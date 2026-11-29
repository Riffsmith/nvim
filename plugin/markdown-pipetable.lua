vim.pack.add({ "https://github.com/dominic-righthere/markdown-pipetable.nvim" })

vim.api.nvim_create_autocmd({ "BufWinEnter", "CursorHold", "InsertLeave" }, {
	pattern = "*.md",
	callback = function()
		vim.wo.wrap = true
	end,
})
vim.keymap.set("n", "<leader>tp", "<cmd>Pipetable<CR>", { desc = "Toggle Pipetable" })
