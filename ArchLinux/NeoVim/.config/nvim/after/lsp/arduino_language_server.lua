return {
	cmd = {
		"arduino-language-server",
		"-clangd",
		vim.fn.exepath("clangd"),
		"-cli",
		vim.fn.exepath("arduino-cli"),
		"-cli-config",
		vim.fn.expand("$HOME/.config/arduino/arduino-cli.yaml"),
	},
	filetypes = { "arduino" },
}
