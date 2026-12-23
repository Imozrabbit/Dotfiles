return {
	"nvim-lualine/lualine.nvim",
	dependencies = { "nvim-tree/nvim-web-devicons" },
	config = function()
		local is_ssh = vim.env.SSH_CONNECTION ~= nil or vim.env.SSH_TTY ~= nil
		local lazy_status = require("lazy.status") -- to configure lazy pending updates count
		local mc_ns = vim.api.nvim_create_namespace("nvim.multicursor")
		local function mc_active()
			return #vim.api.nvim_buf_get_extmarks(0, mc_ns, 0, -1, { limit = 1 }) > 0
		end
		-- Theme setup
		local custom_dark = require(is_ssh and "lualine.themes.gruvbox_dark" or "lualine.themes.ayu_dark")
		-- Change the background of lualine_c section for normal mode
		custom_dark.normal.c.fg = "#FF61EF"
		require("lualine").setup({
			options = {
				globalstatus = true,
				theme = custom_dark,
				section_separators = { left = " ", right = " " },
				component_separators = { left = "", right = "" },
			},
			sections = {
				lualine_a = {
					{
						"mode",
						fmt = function(str)
							return mc_active() and "MULTI" or str
						end,
					},
				},
				lualine_c = {
					{
						"filename",
						newfile_status = true,
						path = 3,
						symbols = {
							modified = "󰷥 ", -- Text to show when the file is modified.
							readonly = " ", -- Text to show when the file is non-modifiable or readonly.
							unnamed = "[No Name]", -- Text to show for unnamed buffers.
							newfile = "󰎔 ", -- Text to show for newly created file before first write
						},
					},
				},

				lualine_x = {
					{
						lazy_status.updates,
						cond = lazy_status.has_updates,
						color = { fg = "#ff9e64" },
					},
					{ require("opencode").statusline },
					{
						"lsp_status",
						icon = "󰒋", -- f013
						symbols = {
							spinner = { "⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏" }, -- Standard unicode symbols to cycle through for LSP progress
							done = " ", -- Standard unicode symbol for when LSP is done:
							separator = " ", -- Delimiter inserted between LSP names:
							-- ignore_lsp = {}, -- List of LSP names to ignore (e.g., `null-ls`):
							show_name = true, -- Display the LSP name
						},
					},
					{ "filetype" },
					{
						function()
							return "SSH"
						end,
						cond = function()
							return vim.env.SSH_CONNECTION ~= nil or vim.env.SSH_TTY ~= nil
						end,
					},
				},
			},
		})
	end,
}
