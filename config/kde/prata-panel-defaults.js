// Factory layout for the stock bottom panel. Run once by Plasma's update mechanism.
// Preserve widgets and pinned apps; skip panels already customized by the user.
{
    const kickoff = 'org.kde.plasma.kickoff';
    const tasks = 'org.kde.plasma.icontasks';
    const spacer = 'org.kde.plasma.panelspacer';
    const tray = 'org.kde.plasma.systemtray';
    const clock = 'org.kde.plasma.digitalclock';
    const stock = [kickoff, tasks, tray, clock, 'org.kde.plasma.pager',
        'org.kde.plasma.marginsseparator', 'org.kde.plasma.kimpanel',
        'org.kde.plasma.showdesktop'];
    panels().forEach(function (panel) {
        if (panel.location !== 'bottom' || panel.locked) return;
        const widgets = panel.widgetIds.map(id => panel.widgetById(id));
        if (widgets.some(w => !w || stock.indexOf(w.type) === -1)) return;
        if ([kickoff, tasks, tray, clock].some(type =>
            widgets.filter(w => w.type === type).length !== 1)) return;
        if (!knownWidgetTypes.includes(spacer)) return;
        // Configure only a stock panel; do not remove or recreate its task manager.
        const menu = widgets.find(w => w.type === kickoff);
        const taskbar = widgets.find(w => w.type === tasks);
        const right = widgets.filter(w => w !== menu && w !== taskbar)
            .sort((a, b) => a.index - b.index);
        const leftSpace = panel.addWidget(spacer);
        const rightSpace = panel.addWidget(spacer);
        if (!leftSpace || !rightSpace) {
            if (leftSpace) leftSpace.remove();
            if (rightSpace) rightSpace.remove();
            return;
        }
        [leftSpace, rightSpace].forEach(w => {
            w.currentConfigGroup = ['General'];
            w.writeConfig('expanding', true);
            w.reloadConfig();
        });
        taskbar.currentConfigGroup = ['General'];
        taskbar.writeConfig('fill', false);
        taskbar.reloadConfig();
        [leftSpace, menu, taskbar, rightSpace].concat(right).forEach((w, i) => { w.index = i; });
        panel.alignment = 'center';
        panel.lengthMode = 'fill';
        panel.floating = true;
        panel.opacity = 'adaptive';
        panel.reloadConfig();
    });
}
