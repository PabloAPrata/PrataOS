// One-time Plasma shell update, also for a new profile's default panel.
// Keep the native Kickoff and respect an explicitly customized icon.
{
    const defaults = ["start-here-kde", "start-here-kde-symbolic", "start-here", "start-here-symbolic"];
    panels().forEach(function (panel) {
        panel.widgetIds.forEach(function (id) {
            const widget = panel.widgetById(id);
            if (!widget || widget.type !== "org.kde.plasma.kickoff") {
                return;
            }
            widget.currentConfigGroup = ["General"];
            const icon = widget.readConfig("icon", "start-here-kde-symbolic");
            if (defaults.indexOf(icon) !== -1) {
                widget.writeConfig("icon", "prata-launcher-symbolic");
                widget.reloadConfig();
            }
        });
    });
}
