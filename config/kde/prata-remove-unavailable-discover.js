// BL-001: Plasma 6.7.6 pins Discover by default, even when it is absent.
{
    const desktopId = "org.kde.discover.desktop";
    if (!applicationExists(desktopId)) {
        const discoverLauncher = "applications:" + desktopId;
        const defaultLaunchers = [
            "applications:systemsettings.desktop",
            discoverLauncher,
            "preferred://filemanager",
            "preferred://browser",
        ];

        panels().forEach(function (panel) {
            panel.widgetIds.forEach(function (id) {
                const widget = panel.widgetById(id);
                if (!widget || (widget.type !== "org.kde.plasma.icontasks"
                    && widget.type !== "org.kde.plasma.taskmanager")) {
                    return;
                }

                widget.currentConfigGroup = ["General"];
                const launchers = widget.readConfig("launchers", defaultLaunchers);
                const availableLaunchers = launchers.filter(function (launcher) {
                    return launcher !== discoverLauncher;
                });
                if (availableLaunchers.length !== launchers.length) {
                    widget.writeConfig("launchers", availableLaunchers);
                    widget.reloadConfig();
                }
            });
        });
    }
}
