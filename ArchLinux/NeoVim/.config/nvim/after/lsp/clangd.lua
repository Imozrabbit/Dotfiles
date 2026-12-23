return {
	cmd = {
		"clangd",
		"--query-driver="
			.. vim.env.HOME
			.. "/.local/share/arduino/packages/arduino/tools/arm-none-eabi-gcc/*/bin/arm-none-eabi-g++",
	},
}
