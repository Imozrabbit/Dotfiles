hl.config({
	misc = {
		font_family = "JetBrainsMono Nerd Font Mono",
		-- Disable middle-click paste
		middle_click_paste = false,
		-- Set to 0 or 1 to disable the anime mascot wallpapers
		force_default_wallpaper = -1,
		-- If true disables the random hyprland logo / anime girl background. :(
		disable_hyprland_logo = false,
	},

	binds = {
		-- Disable delay inbetween scrolls to have a smooth experience
		scroll_event_delay = 0,
		drag_center_window = false,
	},
})

hl.config({
	quirks = {
		prefer_hdr = 1,
	},
	render = {
		-- Glitches for 0.57, need further improvement
		-- use_shader_blur_blend = true,

		-- Disable fade animation on hyprsunset
		ctm_animation = 0,

		-- HDR Optimization
		-- Allows color management without shader-based processing whenever possible
		non_shader_cm = 1,
		-- Disables retaining an additional unmodified SDR framebuffer for screen capture
		keep_unmodified_copy = 0,
		-- Allows eligible fullscreen games to bypass normal compositor rendering, potentially reducing latency and GPU overhead
		direct_scanout = 2,
	},
})
