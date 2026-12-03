-- Appearance and layout settings for Hyprland 0.57+.
local home = os.getenv("HOME") or ""
local palettePath = home .. "/.cache/wal/hypr-colors.lua"
local palette = nil
local paletteFile = io.open(palettePath, "r")
if paletteFile then
    paletteFile:close()
    local ok, value = pcall(dofile, palettePath)
    if ok and type(value) == "table" then palette = value end
end

local active1 = palette and palette.active1 or "rgba(004ac1ee)"
local active2 = palette and palette.active2 or "rgba(0246ffee)"
local inactive1 = palette and palette.inactive1 or "rgba(8c47feaa)"
local inactive2 = palette and palette.inactive2 or "rgba(0067f3aa)"

hl.config({
    general = {
        gaps_in = 3,
        gaps_out = 5,
        border_size = 2,
        col = {
            active_border = { colors = { active1, active2 }, angle = 45 },
            inactive_border = { colors = { inactive1, inactive2 }, angle = 45 },
        },
        resize_on_border = false,
        allow_tearing = false,
        layout = "dwindle",
    },
    decoration = {
        rounding = 20,
        rounding_power = 2,
        active_opacity = 0.9,
        inactive_opacity = 0.8,
        fullscreen_opacity = 1.0,
        shadow = {
            enabled = true,
            range = 4,
            render_power = 3,
            color = "rgba(1a1a1aee)",
        },
        blur = {
            enabled = true,
            size = 3,
            passes = 4,
            vibrancy = 0.8,
	    new_optimizations = true,
        },
    },
    dwindle = {
        preserve_split = true,
    },
    master = {
        new_status = "master",
    },
    misc = {
        force_default_wallpaper = 0,
        disable_hyprland_logo = true,
    },
})
-- Original layer effect: blur rofi and ignore alpha.
hl.layer_rule({
    name = "rofi-blur",
    match = { namespace = "rofi" },
    blur = true,
    ignore_alpha = 1,
})
