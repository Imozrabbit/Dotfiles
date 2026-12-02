function workspaceKey(workspace) {
    if (workspace?.address)
        return workspace.address;
    const id = workspace?.id;
    if (!Number.isInteger(id) || id === 0)
        return "";
    // Legacy special-workspace events identify the workspace by name.
    return id >= -99 && id <= -2 ? workspace.name : String(id);
}

function buildMaps(toplevels, monitors, specialWorkspaces) {
    const viewports = new Map();
    for (const monitor of monitors) {
        const info = monitor.lastIpcObject;
        if (!info)
            continue;
        const {id, x, y, width, height, scale, transform} = info;
        if (!Number.isInteger(id) || id < 0 || ![x, y, width, height, scale].every(Number.isFinite) ||
                width <= 0 || height <= 0 || scale <= 0 || !Number.isInteger(transform) || transform < 0 || transform > 7)
            continue;

        // Hyprland reports monitor dimensions in pixels, but client coordinates are logical.
        const rotated = transform % 2 !== 0;
        const logicalWidth = Math.round((rotated ? height : width) / scale);
        const logicalHeight = Math.round((rotated ? width : height) / scale);
        if (logicalWidth <= 0 || logicalHeight <= 0)
            continue;

        const groups = new Map();
        const active = workspaceKey(monitor.activeWorkspace);
        if (active)
            groups.set(active, []);
        const special = specialWorkspaces.get(monitor.name) ?? (info.specialWorkspace?.address || info.specialWorkspace?.name);
        if (special)
            groups.set(special, []);

        viewports.set(id, {left: x, right: x + logicalWidth, top: y, bottom: y + logicalHeight, groups});
    }

    for (const window of toplevels) {
        const info = window?.lastIpcObject;
        if (!window?.address || !info?.mapped || info.hidden || info.floating !== false)
            continue;
        const viewport = viewports.get(info.monitor);
        const group = viewport?.groups.get(workspaceKey(info.workspace));
        if (!group)
            continue;

        const x = info.at?.[0], y = info.at?.[1];
        const width = info.size?.[0], height = info.size?.[1];
        if (![x, y, width, height].every(Number.isFinite) || width <= 0 || height <= 0)
            continue;
        group.push({key: window.address, left: x, right: x + width, top: y, bottom: y + height});
    }

    const maps = new Map();
    for (const viewport of viewports.values()) {
        for (const group of viewport.groups.values()) {
            addAxisMaps(maps, viewport, group, false);
            addAxisMaps(maps, viewport, group, true);
        }
    }
    return maps;
}

function addAxisMaps(maps, viewport, windows, vertical) {
    const start = vertical ? "top" : "left";
    const end = vertical ? "bottom" : "right";
    const crossStart = vertical ? "left" : "top";
    const crossEnd = vertical ? "right" : "bottom";
    const before = [];
    const after = [];
    for (const window of windows) {
        // A window outside both axes doesn't give a reliable scroll direction.
        if (window[crossEnd] <= viewport[crossStart] || window[crossStart] >= viewport[crossEnd])
            continue;
        if (window[end] <= viewport[start])
            before.push(window);
        else if (window[start] >= viewport[end])
            after.push(window);
    }

    // Keep the tape readable by grouping neighboring windows in crowded workspaces.
    const beforeSlots = Math.min(4, before.length);
    const afterSlots = Math.min(4, after.length);
    const slotCount = beforeSlots + 1 + afterSlots;
    for (const [side, slots, offset, direction] of [
        [before, beforeSlots, 0, vertical ? "up" : "left"],
        [after, afterSlots, beforeSlots + 1, vertical ? "down" : "right"]
    ]) {
        side.sort((a, b) => a[start] - b[start]);
        for (let i = 0; i < side.length; ++i) {
            maps.set(side[i].key, {
                slotCount,
                viewportIndex: beforeSlots,
                windowIndex: offset + Math.floor(i * slots / side.length),
                direction
            });
        }
    }
}
