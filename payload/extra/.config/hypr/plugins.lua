-- Optional GloView overview plugin. The AUR package builds against the
-- installed Hyprland and places the module at /usr/lib/gloview.so.
local pluginPath = "/usr/lib/gloview.so"
local file = io.open(pluginPath, "r")
if file then
    file:close()
    local ok, err = pcall(function()
        hl.plugin.load(pluginPath)
    end)
    if not ok then
        print("[RyW] GloView could not be loaded: " .. tostring(err))
    end
end
