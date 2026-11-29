-- Add blur for multiple bar module panel windows
hl.layer_rule({
	match = {
		namespace = "^(calendar-menu|battery-menu|bluetooth-menu|wifi-menu|proton-manager|quickshell-bottom-bar)$",
	},
	blur = true,
	ignore_alpha = 0.5,
	animation = "slide bottom",
})

hl.layer_rule({
	match = {
		namespace = "quickshell-top-media",
	},
	blur = true,
	ignore_alpha = 0.1,
	animation = "slide top",
})

hl.layer_rule({
	match = {
		namespace = "quickshell-bar-tooltip",
	},
	blur = true,
	ignore_alpha = 0.5,
	animation = "fade",
})

-- Add blur and transparency to calendar moduel
hl.layer_rule({
	match = { namespace = "quickshell-calendar" },
	animation = "slide",
	blur = true,
	ignore_alpha = 0.5,
})

-- Add blur for the notification center
hl.layer_rule({
	match = { namespace = "quickshell-command-center" },
	blur = true,
	ignore_alpha = 0.5,
	animation = "slide",
})

-- Add blur for the floating media card
hl.layer_rule({
	match = { namespace = "quickshell-command-center-media-copy" },
	blur = true,
	ignore_alpha = 0.5,
	animation = "slide",
})

-- Add blur for the lockscreen music display
hl.layer_rule({
	match = { namespace = "quickshell-command-center-lock-media" },
	above_lock = 1,
})

-- Add blur for popup notifications
hl.layer_rule({
	match = { namespace = "quickshell-command-center-toast" },
	blur = true,
	ignore_alpha = 0.2,
	animation = "slide top",
})

-- Make volume-osd by quickshell blur and change its awful animation
hl.layer_rule({
	match = { namespace = "volume-osd" },
	blur = true,
	ignore_alpha = 0.3,
	animation = "slide bottom",
})

-- Make alt-tab-view by quickshell dim around and blur
hl.layer_rule({
	match = { namespace = "quickshell:expose" },
	blur = true,
	ignore_alpha = 0.5,
	dim_around = true,
	animation = "fade",
})

-- Set screenshot's animation
hl.layer_rule({
	match = { namespace = "selection" },
	animation = "fade",
})

-- Make rofi blur and change its animation
hl.layer_rule({
	match = { namespace = "rofi" },
	blur = true,
	ignore_alpha = 0.1,
	animation = "popin",
})

-- Make GPU & CPU OSD blur and always on screen
hl.layer_rule({
	match = { namespace = "system-osd" },
	blur = true,
	ignore_alpha = 0,
	above_lock = 1,
})

-- Make the rest of the third monitor items always on screen
hl.layer_rule({
	match = {
		namespace = "^(weather|clock|ram-osd|desktop-status)$",
	},
	above_lock = 1,
})

-- Make hex-hud appear from the edge
hl.layer_rule({
	match = {
		namespace = "hex-hud",
	},
	animation = "popin",
})
