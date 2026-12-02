return {
	"stevearc/conform.nvim",
	opts = {
		formatters_by_ft = {
			lua = { "stylua" },
			c = { "clang-format" },
			cpp = { "clang-format" },
			arduino = { "clang-format" },
			verilog = { "verible" },
			systemverilog = { "verible" },
			python = { "ruff_format" },
		},

		formatters = {
			["clang-format"] = dofile(vim.fn.stdpath("config") .. "/after/formatters/clang-format.lua"),
		},

		format_on_save = {
			-- Format the file on save
			timeout_ms = 500,
			lsp_format = "fallback",
		},
	},
}
