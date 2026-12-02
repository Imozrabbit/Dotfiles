return {
	cmd = {
		"arduino-language-server",
		"-cli-config",
		vim.fn.expand("$HOME/.config/arduino/arduino-cli.yaml"),
	},
}
